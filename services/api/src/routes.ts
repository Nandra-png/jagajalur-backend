import { createHash } from "node:crypto";
import type { FastifyInstance, FastifyReply, FastifyRequest } from "fastify";
import { verify as argonVerify } from "@node-rs/argon2";
import { z } from "zod";
import { num, withTx, type Db } from "./db.js";
import type { Env } from "./env.js";
import { parseGpx } from "./gpx.js";
import { encryptPhone, normalisePhone } from "./phone.js";
import { problem, Problem, toBody } from "./problem.js";
import { LIMITS, RateLimiter } from "./rateLimit.js";
import { getSession, type SessionData } from "./session.js";

const LEVEL_LABEL: Record<number, string> = {
  1: "Level I (Normal)",
  2: "Level II (Waspada)",
  3: "Level III (Siaga)",
  4: "Level IV (Awas)",
};

const ATTRIBUTION =
  "Sumber: MAGMA Indonesia, PVMBG · JagaJalur bukan kanal peringatan resmi PVMBG";

const FORBIDDEN_WORDS = /\b(aman|diprediksi|akan terjadi)\b/i;

function sha256(s: string): string {
  return createHash("sha256").update(s).digest("hex");
}

function clientIp(req: FastifyRequest): string {
  return req.ip || "unknown";
}

/**
 * Our own wording must never say "aman", "diprediksi" or "akan terjadi". Official PVMBG
 * text is NOT checked here: it is shown exactly as published (Ketentuan Teknis 8.2–8.3),
 * and refusing it would hide the recommendation from the manager.
 */
function guardOwnText(text: string, where: string): void {
  if (FORBIDDEN_WORDS.test(text)) {
    throw problem.internal(`${where}: own wording contains a forbidden word`);
  }
}

function toNum(row: Record<string, unknown>, keys: string[]): Record<string, unknown> {
  const out = { ...row };
  for (const k of keys) out[k] = num(row[k] as string | number | null | undefined);
  return out;
}

export interface Deps {
  db: Db;
  env: Env;
  limiter: RateLimiter;
}

export async function registerRoutes(app: FastifyInstance, deps: Deps): Promise<void> {
  const { db, env, limiter } = deps;
  const session = (req: FastifyRequest, reply: FastifyReply) =>
    getSession(req, reply, env.sessionSecret);

  const currentUser = async (req: FastifyRequest, reply: FastifyReply) => {
    const s = await session(req, reply);
    if (!s.userId || !s.orgId || !s.role) throw problem.unauthorized();
    return s as SessionData & { userId: number; orgId: number; role: string };
  };

  /** Actions that change data are for the gate manager role only. */
  const currentManager = async (req: FastifyRequest, reply: FastifyReply) => {
    const s = await currentUser(req, reply);
    if (s.role !== "pengelola") throw problem.forbidden("only a gate manager (pengelola) can do this");
    return s;
  };

  /** A gate is visible only to its own organisation; others get 404 (no existence leak). */
  const assertOwnGate = async (q: Pick<Db, "query">, gateId: number, orgId: number) => {
    const { rows } = await q.query(`SELECT org_id FROM gate WHERE id = $1`, [gateId]);
    if (!rows[0] || Number(rows[0].org_id) !== orgId) throw problem.notFound("gate not found");
  };

  // ---------------------------------------------------------------- auth
  const loginBody = z.object({
    email: z.string().email(),
    password: z.string().min(1).max(200),
  });

  app.post("/api/auth/login", async (req, reply) => {
    const rlKey = `login:${clientIp(req)}`;
    const rl = limiter.peek(rlKey, LIMITS.login);
    if (!rl.ok) {
      reply.header("retry-after", String(rl.retryAfter));
      throw problem.tooMany("too many login attempts, slow down");
    }
    const body = loginBody.parse(req.body);
    const { rows } = await db.query<{
      id: string; org_id: string; pw_hash: string; role: string; email: string;
    }>(
      `SELECT id, org_id, pw_hash, role, email FROM org_user WHERE lower(email) = lower($1)`,
      [body.email],
    );
    const row = rows[0];
    // identical error whether the email exists or the password is wrong
    const ok = row ? await argonVerify(row.pw_hash, body.password).catch(() => false) : false;
    if (!row || !ok) {
      limiter.record(rlKey);              // only failed attempts count toward the limit
      throw problem.unauthorized("email or password is wrong");
    }

    const s = await session(req, reply);
    s.userId = Number(row.id);
    s.orgId = Number(row.org_id);
    s.role = row.role;
    s.email = row.email;
    await s.save();
    await db.query(`UPDATE org_user SET last_login_at = now() WHERE id = $1`, [row.id]);
    await db.query(
      `INSERT INTO audit_log(actor_id, action, target, detail) VALUES ($1,'auth.login',$2,'{}'::jsonb)`,
      [row.id, row.email],
    );
    // The organiser's own name belongs on the board header; without it the screen
    // shows a signed-in account with no organisation.
    const org = await db.query<{ name: string }>(`SELECT name FROM org WHERE id = $1`, [row.org_id]);
    return {
      user: {
        email: row.email,
        role: row.role,
        org_id: Number(row.org_id),
        org_name: org.rows[0]?.name ?? null,
      },
    };
  });

  app.post("/api/auth/logout", async (req, reply) => {
    const s = await session(req, reply);
    s.destroy();
    return { ok: true };
  });

  /**
   * Who the caller is, plus the counters the shell needs before any gate is
   * chosen. Returns 200 with authenticated:false when there is no session, so the
   * frontend can render the login screen without treating it as an error.
   */
  app.get("/api/session", async (req, reply) => {
    reply.header("cache-control", "no-store");
    const s = await session(req, reply);
    if (!s.userId || !s.orgId) {
      return { authenticated: false, user: null, gateCount: 0, pendingCount: 0 };
    }

    const org = await db.query(`SELECT name FROM org WHERE id = $1`, [s.orgId]);
    const gates = await db.query(
      `SELECT count(*) AS total,
              count(*) FILTER (WHERE vb.needs_check) AS pending
         FROM gate g JOIN v_gate_board vb ON vb.gate_id = g.id
        WHERE g.org_id = $1`,
      [s.orgId],
    );

    return {
      authenticated: true,
      user: {
        email: s.data.email ?? null,
        role: s.role ?? null,
        orgName: org.rows[0]?.name ?? null,
      },
      gateCount: Number(gates.rows[0]?.total ?? 0),
      pendingCount: Number(gates.rows[0]?.pending ?? 0),
    };
  });

  // ---------------------------------------------------------------- board
  app.get("/api/gates", async (req, reply) => {
    const s = await currentUser(req, reply);
    const { rows } = await db.query(
      `SELECT g.id, g.name, g.short_name, g.emergency_contact, g.volcano_code,
              v.name AS volcano_name, v.province, v.regency, v.elevation_m,
              vb.level, vb.is_stale, vb.needs_check,
              (SELECT count(*) FROM v_trip_active t WHERE t.gate_id = g.id) AS active_trip_count,
              EXISTS (SELECT 1 FROM trail tr WHERE tr.gate_id = g.id) AS has_trail
         FROM gate g
         JOIN volcano v ON v.code = g.volcano_code
         JOIN v_gate_board vb ON vb.gate_id = g.id
        WHERE g.org_id = $1
        ORDER BY g.id`,
      [s.orgId],
    );
    reply.header("cache-control", "no-store");
    return {
      gates: rows.map((r) => ({
        id: Number(r.id),
        name: r.name,
        short_name: r.short_name ?? r.name,
        volcano_code: r.volcano_code,
        volcano_name: r.volcano_name,
        province: r.province,
        regency: r.regency,
        elevation_m: r.elevation_m == null ? null : Number(r.elevation_m),
        emergency_contact: r.emergency_contact ?? null,
        level: Number(r.level),
        level_label: LEVEL_LABEL[Number(r.level)] ?? `Level ${r.level}`,
        is_stale: r.is_stale,
        needs_check: r.needs_check,
        active_trip_count: Number(r.active_trip_count),
        has_trail: r.has_trail,
      })),
      atribusi: ATTRIBUTION,
    };
  });

  app.get("/api/gates/:id/board", async (req, reply) => {
    const s = await currentUser(req, reply);
    const gateId = z.coerce.number().int().positive().parse((req.params as { id: string }).id);
    await assertOwnGate(db, gateId, s.orgId);

    const board = await db.query(
      `SELECT gate_id, name, volcano_code, level, is_stale, active_zone_id,
              last_check_id, checked_zone_id, decision, checked_at, needs_check
         FROM v_gate_board WHERE gate_id = $1`,
      [gateId],
    );
    const g = board.rows[0];
    if (!g) throw problem.notFound("gate not found");
    if (!g.volcano_code) throw problem.internal("gate has no volcano");

    const level = Number(g.level);
    const stale = await db.query(
      `SELECT fetched_at, stale_after FROM v_volcano_status WHERE code = $1`,
      [g.volcano_code],
    );

    // Gate-level fields and the volcano's own point. The board shows where the
    // gate sits and where the summit is, so the API sends both rather than
    // letting the client guess from the trail's last vertex.
    const meta = await db.query(
      `SELECT g.short_name, g.emergency_contact,
              ST_Y(g.geom::geometry) AS gate_lat, ST_X(g.geom::geometry) AS gate_lon,
              v.name AS volcano_name, v.province, v.regency, v.elevation_m,
              ST_Y(v.geom::geometry) AS volcano_lat, ST_X(v.geom::geometry) AS volcano_lon
         FROM gate g JOIN volcano v ON v.code = g.volcano_code
        WHERE g.id = $1`,
      [gateId],
    );
    const m = meta.rows[0] ?? {};

    const zone = await db.query(
      `SELECT id, noticenumber, tanggal, rekomendasi_text,
              ST_AsGeoJSON(geom)::json AS geojson,
              (parsed->>'radius_km') AS radius_km,
              jsonb_array_length(COALESCE(parsed->'sectors','[]'::jsonb)) AS sectors
         FROM v_active_zone WHERE volcano_code = $1`,
      [g.volcano_code],
    );
    const zrow = zone.rows[0];

    const trail = await db.query(
      `SELECT id, name, round((length_m/1000)::numeric, 2) AS length_km,
              ST_AsGeoJSON(geom)::json AS geojson
         FROM trail WHERE gate_id = $1 ORDER BY id DESC LIMIT 1`,
      [gateId],
    );
    const t = trail.rows[0];

    let poi: unknown[] = [];
    let potongan: unknown[] = [];
    if (t) {
      const poiRes = await db.query(
        `SELECT id, name, km, ST_AsGeoJSON(geom)::json AS geojson
           FROM trail_poi WHERE trail_id = $1 ORDER BY km`,
        [t.id],
      );
      poi = poiRes.rows.map((r) => toNum(r, ["id", "km"]));
      const cut = await db.query(
        `SELECT c.part_id, c.kind, c.label, c.noticenumber, c.from_km, c.to_km, c.length_km,
                ST_AsGeoJSON(ST_Intersection(tr.geom::geometry, zp.geom::geometry))::json AS geojson
           FROM jt_trail_check($1) c
           JOIN reco_zone_part zp ON zp.id = c.part_id
           JOIN trail tr ON tr.id = $1
          ORDER BY c.from_km`,
        [t.id],
      );
      potongan = cut.rows.map((r) => toNum(r, ["part_id", "from_km", "to_km", "length_km"]));
    }

    const trips = await db.query(
      `SELECT id, booking_ref, group_size, status,
              (leader_phone_enc IS NOT NULL) AS bisa_sms
         FROM v_trip_active WHERE gate_id = $1 ORDER BY id`,
      [gateId],
    );

    // ack_code comes from the delivery the manager can confirm, so the board can link
    // straight to /a/<code> instead of printing a link with an empty code.
    const alerts = await db.query(
      `SELECT a.id, a.severity, a.created_at, a.body,
              (e.simulated) AS simulated,
              (SELECT d.ack_code FROM delivery d
                WHERE d.alert_id = a.id AND d.ack_code IS NOT NULL
                ORDER BY d.id LIMIT 1) AS ack_code
         FROM alert a JOIN event e ON e.id = a.event_id
        WHERE e.volcano_code = $1
          AND NOT EXISTS (SELECT 1 FROM org_ack oa WHERE oa.alert_id = a.id AND oa.org_id = $2)
        ORDER BY a.created_at DESC LIMIT 5`,
      [g.volcano_code, s.orgId],
    );

    const lastCheck = g.last_check_id
      ? await db.query(`SELECT level_seen, open_until_poi_id FROM gate_check WHERE id = $1`, [g.last_check_id])
      : { rows: [] as Record<string, unknown>[] };

    const dataTime = await db.query(
      `SELECT route, last_ok_at FROM route_check ORDER BY route`,
    );

    const punyaJarak =
      zrow !== undefined && (zrow.radius_km !== null || Number(zrow.sectors) > 0);

    const payload = {
      gate: {
        id: Number(g.gate_id),
        name: g.name,
        short_name: m.short_name ?? g.name,
        volcano_code: g.volcano_code,
        level,
        level_label: LEVEL_LABEL[level] ?? `Level ${level}`,
        is_stale: g.is_stale,
        stale_after: stale.rows[0]?.stale_after ?? null,
        data_fetched_at: stale.rows[0]?.fetched_at ?? null,
        emergency_contact: m.emergency_contact ?? null,
        gate_point: m.gate_lat != null && m.gate_lon != null
          ? [num(m.gate_lon), num(m.gate_lat)]
          : null,
        volcano: {
          name: m.volcano_name ?? null,
          province: m.province ?? null,
          regency: m.regency ?? null,
          elevation_m: m.elevation_m == null ? null : Number(m.elevation_m),
          point: m.volcano_lat != null && m.volcano_lon != null
            ? [num(m.volcano_lon), num(m.volcano_lat)]
            : null,
        },
      },
      rekomendasi: zrow
        ? {
            text: zrow.rekomendasi_text,
            noticenumber: zrow.noticenumber,
            tanggal: zrow.tanggal,
            punya_jarak: punyaJarak,
          }
        : null,
      zona: zrow ? { id: Number(zrow.id), geojson: zrow.geojson } : null,
      jalur: t
        ? { id: Number(t.id), name: t.name, length_km: num(t.length_km), geojson: t.geojson, poi }
        : null,
      potongan,
      keputusan: g.last_check_id
        ? {
            id: Number(g.last_check_id),
            decision: g.decision,
            zone_id: num(g.checked_zone_id),
            level_seen: num(lastCheck.rows[0]?.level_seen as number | null | undefined),
            open_until_poi_id: num(lastCheck.rows[0]?.open_until_poi_id as number | null | undefined),
            checked_at: g.checked_at,
          }
        : null,
      perlu_diperiksa: g.needs_check,
      rombongan_aktif: trips.rows.map((r) => ({
        id: Number(r.id),
        booking_ref: r.booking_ref,
        group_size: Number(r.group_size),
        status: r.status,
        bisa_sms: r.bisa_sms,
      })),
      alert_belum_konfirmasi: alerts.rows.map((r) => ({
        id: Number(r.id),
        severity: r.severity,
        created_at: r.created_at,
        simulated: r.simulated,
        ack_code: r.ack_code ?? null,
      })),
      data_time: dataTime.rows,
      atribusi: ATTRIBUTION,
    };
    return payload;
  });

  // ------------------------------------------------------------- decision
  const decisionBody = z
    .object({
      zone_id: z.number().int().positive(),
      level_seen: z.number().int().min(1).max(4),
      decision: z.enum(["buka_penuh", "buka_sampai", "tutup"]),
      open_until_poi_id: z.number().int().positive().nullish(),
      note: z.string().max(1000).nullish(),
    })
    .refine(
      (b) => (b.decision === "buka_sampai") === (b.open_until_poi_id !== null && b.open_until_poi_id !== undefined),
      { message: "open_until_poi_id is required exactly when decision is buka_sampai" },
    );

  app.post("/api/gates/:id/checks", async (req, reply) => {
    const s = await currentManager(req, reply);
    const gateId = z.coerce.number().int().positive().parse((req.params as { id: string }).id);
    const body = decisionBody.parse(req.body);

    return withTx(db, async (c) => {
      await assertOwnGate(c, gateId, s.orgId);
      await c.query(`SELECT id FROM gate WHERE id = $1 FOR UPDATE`, [gateId]); // serialise per gate
      const gate = await c.query(
        `SELECT gate_id, volcano_code, level, active_zone_id, needs_check
           FROM v_gate_board WHERE gate_id = $1`,
        [gateId],
      );
      const g = gate.rows[0];
      if (!g) throw problem.notFound("gate not found");

      const activeZone = num(g.active_zone_id);
      const level = Number(g.level);
      if (activeZone === null || Number(body.zone_id) !== activeZone || Number(body.level_seen) !== level) {
        throw problem.conflict("the recommendation or status has changed; reload the board", {
          active_zone_id: activeZone,
          level,
          level_label: LEVEL_LABEL[level] ?? null,
        });
      }

      if (body.open_until_poi_id != null) {
        // the boundary point must lie on this gate's current trail
        const poiOk = await c.query(
          `SELECT 1 FROM trail_poi p
            WHERE p.id = $1
              AND p.trail_id = (SELECT id FROM trail WHERE gate_id = $2 ORDER BY id DESC LIMIT 1)`,
          [body.open_until_poi_id, gateId],
        );
        if (!poiOk.rowCount) {
          throw problem.badRequest("open_until_poi_id is not a point on this gate's current trail");
        }
      }

      const check = await c.query(
        `SELECT COALESCE(jsonb_agg(to_jsonb(x)), '[]'::jsonb)::text AS trail_check
           FROM jt_trail_check((SELECT id FROM trail WHERE gate_id = $1 ORDER BY id DESC LIMIT 1)) x`,
        [gateId],
      );

      const ins = await c.query(
        `INSERT INTO gate_check(gate_id, zone_id, trail_check, level_seen, decision,
                                open_until_poi_id, note, checked_by)
         VALUES ($1,$2,$3::jsonb,$4,$5,$6,$7,$8) RETURNING id, checked_at`,
        [gateId, body.zone_id, check.rows[0].trail_check, body.level_seen, body.decision,
         body.open_until_poi_id ?? null, body.note ?? null, s.userId],
      );
      await c.query(
        `INSERT INTO audit_log(actor_id, action, target, detail)
         VALUES ($1,'gate.decision',$2,$3)`,
        [s.userId, `gate:${gateId}`,
         JSON.stringify({ decision: body.decision, zone_id: body.zone_id, level_seen: body.level_seen })],
      );
      return {
        check: {
          id: Number(ins.rows[0].id),
          checked_at: ins.rows[0].checked_at,
          decision: body.decision,
          trail_check: JSON.parse(check.rows[0].trail_check as string),
        },
      };
    });
  });

  // ----------------------------------------------------------------- gpx
  app.post("/api/gates/:id/trails", async (req, reply) => {
    const s = await currentManager(req, reply);
    const gateId = z.coerce.number().int().positive().parse((req.params as { id: string }).id);
    await assertOwnGate(db, gateId, s.orgId);
    const raw = typeof req.body === "string" ? req.body : "";
    if (!raw) throw problem.badRequest("send the GPX file as the request body");

    const gate = await db.query(
      `SELECT g.id, ST_Y(v.geom::geometry) AS lat, ST_X(v.geom::geometry) AS lon
         FROM gate g JOIN volcano v ON v.code = g.volcano_code WHERE g.id = $1`,
      [gateId],
    );
    const g = gate.rows[0];
    if (!g) throw problem.notFound("gate not found");

    let parsed;
    try {
      parsed = parseGpx(raw, { lat: Number(g.lat), lon: Number(g.lon) });
    } catch (err) {
      throw problem.badRequest(`GPX rejected: ${(err as Error).message}`);
    }

    const line = parsed.points.map((p) => `${p.lon} ${p.lat}`).join(",");
    return withTx(db, async (c) => {
      const ins = await c.query(
        `INSERT INTO trail(gate_id, name, source, geom)
         VALUES ($1,$2,'gpx_pengelola', ST_GeogFromText($3)) RETURNING id, round((length_m/1000)::numeric,2) AS length_km`,
        [gateId, `GPX ${new Date().toISOString().slice(0, 10)}`, `SRID=4326;LINESTRING(${line})`],
      );
      const trailId = ins.rows[0].id;
      for (const p of parsed.pois) {
        await c.query(
          `INSERT INTO trail_poi(trail_id, name, geom, km)
           SELECT $1,$2,ST_MakePoint($3,$4)::geography,
                  round((ST_LineLocatePoint(t.geom::geometry, ST_SetSRID(ST_MakePoint($3,$4), 4326)) * t.length_m / 1000)::numeric, 2)
             FROM trail t WHERE t.id = $1
             ON CONFLICT (trail_id, name) DO NOTHING`,
          [trailId, p.name, p.lon, p.lat],
        );
      }
      await c.query(
        `INSERT INTO audit_log(actor_id, action, target, detail) VALUES ($1,'gate.trail',$2,$3)`,
        [s.userId, `gate:${gateId}`,
         JSON.stringify({ points: parsed.points.length, pois: parsed.pois.length })],
      );
      return { trail: { id: Number(trailId), length_km: num(ins.rows[0].length_km), points: parsed.points.length, pois: parsed.pois.length } };
    });
  });

  // --------------------------------------------------------------- trips
  const tripBody = z
    .object({
      booking_ref: z.string().min(1).max(64),
      group_size: z.number().int().min(1).max(50),
      start_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
      end_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
      leader_phone: z.string().max(24).nullish(),
      consent: z.boolean().nullish(),
    })
    .refine((b) => b.end_date >= b.start_date, { message: "end_date must be >= start_date" })
    .refine((b) => !b.leader_phone || b.consent === true, {
      message: "leader_phone requires consent = true",
    });

  app.post("/api/gates/:id/trips", async (req, reply) => {
    const s = await currentManager(req, reply);
    const gateId = z.coerce.number().int().positive().parse((req.params as { id: string }).id);
    const body = tripBody.parse(req.body);

    // validate the phone before opening a transaction: a bad number is a 400, not a 500
    let phone: string | null = null;
    if (body.leader_phone) {
      try {
        phone = normalisePhone(body.leader_phone);
      } catch (err) {
        throw problem.badRequest((err as Error).message);
      }
    }

    return withTx(db, async (c) => {
      await assertOwnGate(c, gateId, s.orgId);
      await c.query(`SELECT id FROM gate WHERE id = $1 FOR UPDATE`, [gateId]); // serialise per gate
      const board = await c.query(
        `SELECT gb.gate_id, gb.name, gb.volcano_code, gb.level, gb.needs_check,
                gb.active_zone_id, gb.last_check_id, gb.decision, gb.checked_at,
                g.emergency_contact, g.short_name,
                v.name AS volcano_name, v.elevation_m, v.province
           FROM v_gate_board gb
           JOIN gate g ON g.id = gb.gate_id
           LEFT JOIN volcano v ON v.code = gb.volcano_code
          WHERE gb.gate_id = $1`,
        [gateId],
      );
      const g = board.rows[0];
      if (!g) throw problem.notFound("gate not found");
      if (g.needs_check) {
        throw problem.conflict("decide on the board first: the last decision is no longer valid");
      }

      let enc: Buffer | null = null;
      let hash: string | null = null;
      if (phone) {
        const e = encryptPhone(phone, env.phoneEncKey, env.phoneHmacKey);
        enc = e.enc;
        hash = e.hash;
      }

      const trip = await c.query(
        `INSERT INTO trip(gate_id, booking_ref, group_size, leader_phone_enc,
                          leader_phone_hash, consent_at, start_date, end_date)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8) RETURNING id, status`,
        [gateId, body.booking_ref, body.group_size, enc, hash,
         phone ? new Date() : null, body.start_date, body.end_date],
      );
      const tripId = trip.rows[0].id;

      const check = await c.query(
        `SELECT gc.id, gc.decision, gc.checked_at, gc.level_seen, gc.zone_id,
                p.name AS poi_name, r.noticenumber, r.tanggal, r.rekomendasi_text
           FROM gate_check gc
           JOIN var_report r ON r.id = (SELECT var_report_id FROM reco_zone WHERE id = gc.zone_id)
           LEFT JOIN trail_poi p ON p.id = gc.open_until_poi_id
          WHERE gc.gate_id = $1 ORDER BY gc.checked_at DESC LIMIT 1`,
        [gateId],
      );
      const chk = check.rows[0];
      if (!chk) throw problem.conflict("decide on the board first: no decision recorded yet");

      const content = {
        gerbang: g.name,
        gerbang_singkat: g.short_name ?? g.name,
        gunung: g.volcano_code,
        gunung_nama: g.volcano_name ?? g.volcano_code,
        elevasi_m: g.elevation_m == null ? null : Number(g.elevation_m),
        provinsi: g.province ?? null,
        status_label: LEVEL_LABEL[Number(g.level)] ?? `Level ${g.level}`,
        kontak_darurat: g.emergency_contact ?? null,
        rekomendasi: {
          text: chk.rekomendasi_text,
          noticenumber: chk.noticenumber,
          tanggal: chk.tanggal,
        },
        keputusan: chk.decision,
        buka_sampai: chk.poi_name ?? null,
        diputuskan_pada: chk.checked_at,
        rombongan: {
          booking_ref: body.booking_ref,
          jumlah: body.group_size,
          mulai: body.start_date,
          selesai: body.end_date,
        },
        atribusi: ATTRIBUTION,
        sumber: "MAGMA Indonesia, PVMBG",
      };
      const json = JSON.stringify(content);
      guardOwnText(ATTRIBUTION, "card attribution");

      const card = await c.query(
        `INSERT INTO trip_card(trip_id, gate_check_id, content, content_hash)
         VALUES ($1,$2,$3,$4) RETURNING card_code, issued_at`,
        [tripId, chk.id, json, sha256(json)],
      );
      await c.query(
        `INSERT INTO audit_log(actor_id, action, target, detail) VALUES ($1,'trip.create',$2,$3)`,
        [s.userId, `trip:${tripId}`,
         JSON.stringify({ gate: gateId, phone: Boolean(body.leader_phone) })],
      );
      return {
        trip: { id: Number(tripId), status: trip.rows[0].status },
        card: { code: card.rows[0].card_code, issued_at: card.rows[0].issued_at },
      };
    });
  });

  const statusBody = z.object({ status: z.enum(["naik", "turun", "batal"]) });

  app.post("/api/trips/:id/status", async (req, reply) => {
    const s = await currentManager(req, reply);
    const tripId = z.coerce.number().int().positive().parse((req.params as { id: string }).id);
    const body = statusBody.parse(req.body);
    return withTx(db, async (c) => {
      const cur = await c.query(
        `SELECT t.id, t.status FROM trip t JOIN gate g ON g.id = t.gate_id
          WHERE t.id = $1 AND g.org_id = $2 FOR UPDATE OF t`,
        [tripId, s.orgId],
      );
      if (!cur.rows[0]) throw problem.notFound("trip not found");
      const set =
        body.status === "naik"
          ? "checked_in_at = COALESCE(checked_in_at, now())"
          : body.status === "turun"
            ? "checked_out_at = COALESCE(checked_out_at, now())"
            : "1 = 1";
      await c.query(`UPDATE trip SET status = $2, ${set} WHERE id = $1`, [tripId, body.status]);
      await c.query(
        `INSERT INTO audit_log(actor_id, action, target, detail) VALUES ($1,'trip.status',$2,$3)`,
        [s.userId, `trip:${tripId}`, JSON.stringify({ status: body.status })],
      );
      return { trip: { id: tripId, status: body.status } };
    });
  });

  // --------------------------------------------------------------- cards
  app.get("/api/cards/:code", async (req, reply) => {
    const rl = limiter.check(`card:${clientIp(req)}`, LIMITS.card);
    if (!rl.ok) {
      reply.header("retry-after", String(rl.retryAfter));
      throw problem.tooMany("too many card requests");
    }
    const code = z.string().regex(/^[0-9A-Za-z]{10}$/).parse((req.params as { code: string }).code);
    const { rows } = await db.query(
      `SELECT tc.content, tc.content_hash, tc.issued_at, tc.gate_check_id,
              gb.last_check_id
         FROM trip_card tc
         JOIN trip t ON t.id = tc.trip_id
         JOIN v_gate_board gb ON gb.gate_id = t.gate_id
        WHERE tc.card_code = $1
        ORDER BY tc.issued_at DESC LIMIT 1`,
      [code],
    );
    const r = rows[0];
    if (!r) throw problem.notFound("card not found");
    reply.header("cache-control", "no-store");
    return {
      card: r.content,
      content_hash: r.content_hash,
      issued_at: r.issued_at,
      newer_available: num(r.gate_check_id) !== num(r.last_check_id),
    };
  });

  // ----------------------------------------------------------------- ack
  /**
   * Whether the card still matches the gate's latest decision. The /k screen asks
   * this so a trekker with an old card is told to re-check, without the card
   * payload being refetched.
   */
  app.get("/api/cards/:code/status", async (req, reply) => {
    const code = z.string().regex(/^[0-9A-Za-z]{10}$/).parse((req.params as { code: string }).code);
    const { rows } = await db.query(
      `SELECT tc.gate_check_id, tc.issued_at, gb.last_check_id, gb.active_zone_id,
              r.noticenumber, r.tanggal, r.rekomendasi_text
         FROM trip_card tc
         JOIN trip t ON t.id = tc.trip_id
         JOIN v_gate_board gb ON gb.gate_id = t.gate_id
         LEFT JOIN reco_zone rz ON rz.id = gb.active_zone_id
         LEFT JOIN var_report r ON r.id = rz.var_report_id
        WHERE tc.card_code = $1
        ORDER BY tc.issued_at DESC LIMIT 1`,
      [code],
    );
    const r = rows[0];
    if (!r) throw problem.notFound("card not found");
    reply.header("cache-control", "no-store");
    return {
      noticenumber: r.noticenumber ?? "-",
      tanggal: r.tanggal ?? null,
      text: r.rekomendasi_text ?? "",
      newer_available: num(r.gate_check_id) !== num(r.last_check_id),
      issued_at: r.issued_at,
    };
  });

  app.get("/api/ack/:code", async (req, reply) => {
    const code = z.string().regex(/^[0-9A-Za-z]{10}$/).parse((req.params as { code: string }).code);
    const { rows } = await db.query(
      `SELECT body_rendered, status, sent_at, acked_at FROM delivery WHERE ack_code = $1`,
      [code],
    );
    const r = rows[0];
    if (!r) throw problem.notFound("ack code not found");
    reply.header("cache-control", "no-store");
    // read only: this must never change a delivery (message apps pre-fetch links)
    return { message: r.body_rendered, status: r.status, sent_at: r.sent_at, acked_at: r.acked_at };
  });

  app.post("/api/ack/:code", async (req, reply) => {
    const rl = limiter.check(`ack:${clientIp(req)}`, LIMITS.ack);
    if (!rl.ok) {
      reply.header("retry-after", String(rl.retryAfter));
      throw problem.tooMany("too many acknowledgements");
    }
    const code = z.string().regex(/^[0-9A-Za-z]{10}$/).parse((req.params as { code: string }).code);
    return withTx(db, async (c) => {
      const cur = await c.query(
        `SELECT id, status FROM delivery WHERE ack_code = $1 FOR UPDATE`,
        [code],
      );
      const d = cur.rows[0];
      if (!d) throw problem.notFound("ack code not found");
      if (d.status === "acked") return { ok: true, already: true };
      if (d.status !== "sent") {
        throw problem.conflict(`cannot acknowledge a delivery in status ${d.status}`);
      }
      await c.query(`UPDATE delivery SET status='acked', acked_at=now() WHERE id=$1`, [d.id]);
      return { ok: true };
    });
  });

  app.post("/api/alerts/:id/ack", async (req, reply) => {
    const s = await currentManager(req, reply);
    const alertId = z.coerce.number().int().positive().parse((req.params as { id: string }).id);
    return withTx(db, async (c) => {
      // only alerts about a volcano where this organisation has a gate
      const a = await c.query(
        `SELECT a.id FROM alert a JOIN event e ON e.id = a.event_id
          WHERE a.id = $1
            AND EXISTS (SELECT 1 FROM gate g WHERE g.volcano_code = e.volcano_code AND g.org_id = $2)`,
        [alertId, s.orgId],
      );
      if (!a.rows[0]) throw problem.notFound("alert not found");
      await c.query(
        `INSERT INTO org_ack(alert_id, org_id, acked_by) VALUES ($1,$2,$3)
         ON CONFLICT (alert_id, org_id, coalesce(place_id, 0)) DO NOTHING`,
        [alertId, s.orgId, s.userId],
      );
      await c.query(
        `UPDATE delivery SET status='acked', acked_at=now()
          WHERE alert_id = $1 AND sms_contact_id IN (SELECT id FROM sms_contact WHERE org_id = $2)
            AND status = 'sent'`,
        [alertId, s.orgId],
      );
      await c.query(
        `INSERT INTO audit_log(actor_id, action, target, detail) VALUES ($1,'alert.ack',$2,'{}'::jsonb)`,
        [s.userId, `alert:${alertId}`],
      );
      return { ok: true };
    });
  });

  app.post("/api/gates/:id/notify-trips", async (req, reply) => {
    const s = await currentManager(req, reply);
    const gateId = z.coerce.number().int().positive().parse((req.params as { id: string }).id);
    const body = z.object({ alert_id: z.number().int().positive() }).parse(req.body);
    return withTx(db, async (c) => {
      await assertOwnGate(c, gateId, s.orgId);
      // the alert must be about this gate's volcano
      const al = await c.query(
        `SELECT e.simulated FROM alert a JOIN event e ON e.id = a.event_id
           JOIN gate g ON g.volcano_code = e.volcano_code
          WHERE a.id = $1 AND g.id = $2`,
        [body.alert_id, gateId],
      );
      if (!al.rows[0]) throw problem.notFound("alert not found for this gate");
      const prefix = al.rows[0].simulated ? "SIMULASI: " : "";
      const created = await c.query(
        `INSERT INTO delivery(alert_id, trip_id, channel, body_rendered, ack_code, round_no)
         SELECT $1, t.id, 'sms', $2, jt_code(10),
                COALESCE((SELECT max(d.round_no) FROM delivery d
                           WHERE d.alert_id = $1 AND d.trip_id = t.id), 0) + 1
           FROM v_trip_active t
          WHERE t.gate_id = $3 AND t.leader_phone_enc IS NOT NULL
         RETURNING id`,
        [body.alert_id,
         prefix + "Rekomendasi atau status gunung berubah. Buka kartu rombongan Anda. " + ATTRIBUTION,
         gateId],
      );
      await c.query(
        `INSERT INTO audit_log(actor_id, action, target, detail) VALUES ($1,'gate.notify_trips',$2,$3)`,
        [s.userId, `gate:${gateId}`, JSON.stringify({ alert_id: body.alert_id, created: created.rowCount })],
      );
      return { queued: created.rowCount };
    });
  });

  // ----------------------------------------------------------------- ops
  app.get("/api/ops/health", async (req, reply) => {
    await currentUser(req, reply);
    const routes = await db.query(
      `SELECT route, last_ok_at, last_status,
              round(EXTRACT(EPOCH FROM (now() - last_ok_at)) / 60.0, 1) AS age_min
         FROM route_check ORDER BY route`,
    );
    const quota = await db.query(`SELECT last_minute, today_utc FROM v_magma_quota`);
    const consistency = await db.query(
      `SELECT volcano_code, shown_level, source_level, ok, checked_at
         FROM consistency_check ORDER BY checked_at DESC LIMIT 5`,
    );
    const stale = await db.query(
      `SELECT count(*) FILTER (WHERE is_stale) AS stale, count(*) AS total FROM v_volcano_status`,
    );
    return {
      worker_mode: process.env.WORKER_MODE ?? "fixtures",
      routes: routes.rows,
      quota: quota.rows[0] ?? { last_minute: 0, today_utc: 0 },
      consistency: consistency.rows,
      volcanoes: stale.rows[0],
    };
  });

  app.get("/api/impact", async (req, reply) => {
    const { rows } = await db.query(
      `SELECT g.id AS gate_id, g.name,
              COALESCE(v.name, g.volcano_code) AS volcano_name,
              v.province,
              (SELECT count(*) FROM gate_check gc WHERE gc.gate_id = g.id AND gc.checked_at::date = current_date) AS decisions_today,
              (SELECT count(*) FROM trip t WHERE t.gate_id = g.id AND t.start_date = current_date) AS trips_today,
              (SELECT count(*) FROM trip t WHERE t.gate_id = g.id AND t.status = 'naik') AS trips_on_trail,
              (SELECT count(*) FROM delivery d JOIN alert a ON a.id = d.alert_id
                 JOIN event e ON e.id = a.event_id
                WHERE e.volcano_code = g.volcano_code AND d.status = 'acked') AS acks
         FROM gate g
         LEFT JOIN volcano v ON v.code = g.volcano_code
        ORDER BY g.id`,
    );
    reply.header("cache-control", "no-store");
    return { gates: rows };
  });

  // ------------------------------------------------------------- errors
  app.setErrorHandler((err, req, reply) => {
    if (err instanceof Problem) {
      reply.code(err.status).type("application/problem+json").send(toBody(err));
      return;
    }
    if (err instanceof z.ZodError) {
      reply.code(400).type("application/problem+json").send(
        toBody(problem.badRequest("invalid request", { issues: err.issues })),
      );
      return;
    }
    const anyErr = err as { status?: number; statusCode?: number; message?: string; code?: string };
    const httpStatus = anyErr.status ?? anyErr.statusCode;
    if (anyErr.code === "23514" || anyErr.code === "23505" || anyErr.code === "23503") {
      reply.code(409).type("application/problem+json").send(
        toBody(problem.conflict("database rule rejected this change", { rule: anyErr.code })),
      );
      return;
    }
    if (httpStatus === 400) {
      reply.code(400).type("application/problem+json").send(
        toBody(problem.badRequest(anyErr.message ?? "invalid request")),
      );
      return;
    }
    if (httpStatus === 413) {
      reply.code(413).type("application/problem+json").send(
        toBody(new Problem(413, "Payload Too Large", "the request body is larger than allowed (GPX max 1 MB)")),
      );
      return;
    }
    if (httpStatus === 415) {
      reply.code(415).type("application/problem+json").send(
        toBody(new Problem(415, "Unsupported Media Type",
          "send JSON, or a GPX file as the raw body with Content-Type application/gpx+xml")),
      );
      return;
    }
    if (httpStatus === 401) {
      reply.code(401).type("application/problem+json").send(toBody(problem.unauthorized()));
      return;
    }
    if (httpStatus === 403) {
      reply.code(403).type("application/problem+json").send(toBody(problem.forbidden()));
      return;
    }
    req.log.error({ err: anyErr.message }, "unhandled error");
    reply.code(500).type("application/problem+json").send(toBody(problem.internal()));
  });
}
