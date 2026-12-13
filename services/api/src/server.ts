import Fastify from "fastify";
import { createPool } from "./db.js";
import { loadEnv } from "./env.js";
import { RateLimiter } from "./rateLimit.js";
import { registerRoutes } from "./routes.js";

const env = loadEnv();
const db = createPool(env.databaseUrl);

const app = Fastify({
  logger: { level: env.logLevel },
  // The API listens on 127.0.0.1 only; requests reach it directly or through the
  // frontend's proxy on the same machine. Trusting X-Forwarded-For from loopback lets the
  // rate limits see the real client instead of one shared 127.0.0.1 for everyone.
  trustProxy: ["127.0.0.1", "::1"],
  bodyLimit: 1024 * 1024 + 4096,     // GPX max 1 MB plus envelope
});

// GPX arrives as XML; keep it as a string so the parser can reject DOCTYPE first.
for (const type of ["application/gpx+xml", "application/xml", "text/xml", "text/plain"]) {
  app.addContentTypeParser(type, { parseAs: "string" }, (_req, body, done) => {
    done(null, body);
  });
}

// JSON is parsed here so an empty body counts as {}. Endpoints such as /api/ack/:code
// and /api/auth/logout take no body, and a client that still sends
// Content-Type: application/json must not get a 500. Malformed JSON stays a 400.
app.addContentTypeParser("application/json", { parseAs: "string" }, (_req, body, done) => {
  const raw = typeof body === "string" ? body.trim() : "";
  if (raw === "") {
    done(null, {});
    return;
  }
  try {
    done(null, JSON.parse(raw));
  } catch {
    done(Object.assign(new Error("request body is not valid JSON"), { statusCode: 400 }));
  }
});

// Security headers owned by the API (page CSP is the frontend's job).
app.addHook("onSend", async (_req, reply) => {
  reply.header("x-content-type-options", "nosniff");
  reply.header("referrer-policy", "same-origin");
  reply.header("x-frame-options", "DENY");
  reply.header("permissions-policy", "geolocation=(), microphone=(), camera=()");
});

// CORS is OFF unless ALLOWED_ORIGINS lists explicit origins (never "*").
if (env.allowedOrigins.length > 0) {
  app.addHook("onRequest", async (req, reply) => {
    const origin = req.headers.origin;
    if (!origin) return;
    if (!env.allowedOrigins.includes(origin)) return;
    reply.header("access-control-allow-origin", origin);
    reply.header("vary", "origin");
    reply.header("access-control-allow-credentials", "true");
    reply.header("access-control-allow-headers", "content-type");
    reply.header("access-control-allow-methods", "GET,POST,OPTIONS");
    if (req.method === "OPTIONS") {
      reply.code(204).send();
    }
  });
}

await registerRoutes(app, { db, env, limiter: new RateLimiter() });

app.get("/healthz", async () => ({ ok: true, mode: process.env.WORKER_MODE ?? "fixtures" }));

// Opening the API address in a browser is a normal thing to do after setup. Answer
// with what this service is and where the app lives, instead of "Route GET:/ not found".
app.get("/", async (_req, reply) => {
  reply.header("content-type", "text/html; charset=utf-8");
  return `<!doctype html><html lang="id"><head><meta charset="utf-8">
<title>JagaJalur API</title>
<style>body{font:16px/1.6 -apple-system,Segoe UI,Roboto,sans-serif;margin:0;padding:48px 24px;background:#0F1B21;color:#E8EEF1}
main{max-width:640px;margin:0 auto}a{color:#5FC8CF}code{background:#16262E;padding:2px 6px;border-radius:4px}
h1{font-size:22px;margin:0 0 4px}p{margin:12px 0}</style></head><body><main>
<h1>JagaJalur API</h1>
<p>Layanan ini berjalan. Ini API, bukan aplikasi yang dibuka di browser.</p>
<p>Buka aplikasinya di <a href="http://localhost:3000">http://localhost:3000</a></p>
<p>Pemeriksaan cepat: <a href="/healthz">/healthz</a></p>
<p style="opacity:.7;font-size:14px;margin-top:32px">Sumber: MAGMA Indonesia, PVMBG.
JagaJalur bukan kanal peringatan resmi PVMBG.</p>
</main></body></html>`;
});

const close = async (signal: string): Promise<void> => {
  app.log.info({ signal }, "shutting down");
  await app.close();
  await db.end();
  process.exit(0);
};
process.on("SIGINT", () => void close("SIGINT"));
process.on("SIGTERM", () => void close("SIGTERM"));

await app.listen({ host: env.host, port: env.port });
app.log.info({ host: env.host, port: env.port }, "jagajalur api listening");
