import { sealData, unsealData } from "iron-session";
import type { FastifyReply, FastifyRequest } from "fastify";

/**
 * Session cookie, sealed and unsealed by iron-session (no hand-rolled crypto).
 *
 * The cookie store adapter that iron-session offers for custom frameworks did not
 * survive a plain `curl -c jar -b jar` round trip in this stack, so the cookie is
 * read and written here explicitly and only the sealing/unsealing comes from the
 * library. Attributes: HttpOnly, SameSite=Lax, Path=/, explicit Max-Age.
 */
export interface SessionData {
  userId?: number;
  orgId?: number;
  role?: string;
  email?: string;
}

const COOKIE = "jj_session";
const TTL_SEC = 8 * 60 * 60;

export class Session {
  constructor(
    private readonly reply: FastifyReply,
    private readonly secret: string,
    public data: SessionData,
  ) {}

  get userId(): number | undefined {
    return this.data.userId;
  }
  get orgId(): number | undefined {
    return this.data.orgId;
  }
  get role(): string | undefined {
    return this.data.role;
  }
  set userId(v: number | undefined) {
    this.data.userId = v;
  }
  set orgId(v: number | undefined) {
    this.data.orgId = v;
  }
  set role(v: string | undefined) {
    this.data.role = v;
  }
  set email(v: string | undefined) {
    this.data.email = v;
  }

  async save(): Promise<void> {
    const sealed = await sealData(this.data, { password: this.secret, ttl: TTL_SEC });
    this.reply.header(
      "set-cookie",
      `${COOKIE}=${sealed}; Path=/; HttpOnly; SameSite=Lax; Max-Age=${TTL_SEC}`,
    );
  }

  destroy(): void {
    this.data = {};
    this.reply.header("set-cookie", `${COOKIE}=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0`);
  }
}

function readCookie(req: FastifyRequest): string | undefined {
  const header = req.headers.cookie;
  if (!header) return undefined;
  for (const part of header.split(";")) {
    const idx = part.indexOf("=");
    if (idx < 0) continue;
    if (part.slice(0, idx).trim() === COOKIE) return part.slice(idx + 1).trim();
  }
  return undefined;
}

export async function getSession(
  req: FastifyRequest,
  reply: FastifyReply,
  secret: string,
): Promise<Session> {
  if (secret.length < 32) throw new Error("env: SESSION_SECRET must be at least 32 characters");
  const raw = readCookie(req);
  let data: SessionData = {};
  if (raw) {
    try {
      data = await unsealData<SessionData>(raw, { password: secret, ttl: TTL_SEC });
    } catch {
      data = {};                      // tampered, expired, or rotated secret
    }
  }
  return new Session(reply, secret, data);
}
