/**
 * Environment configuration. Secrets come from the environment only.
 * Nothing here is ever logged.
 */
export interface Env {
  databaseUrl: string;
  host: string;
  port: number;
  sessionSecret: string;
  phoneEncKey: Buffer;
  phoneHmacKey: Buffer;
  allowedOrigins: string[];
  logLevel: string;
}

function need(name: string): string {
  const v = process.env[name];
  if (!v || !v.trim()) throw new Error(`env: ${name} is required`);
  return v.trim();
}

function key(name: string): Buffer {
  const raw = need(name);
  const buf = Buffer.from(raw, "base64");
  if (buf.length !== 32) {
    throw new Error(`env: ${name} must be 32 bytes base64 (got ${buf.length} bytes)`);
  }
  return buf;
}

export function loadEnv(): Env {
  const origins = (process.env.ALLOWED_ORIGINS ?? "")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean);
  if (origins.includes("*")) {
    throw new Error('env: ALLOWED_ORIGINS must never contain "*"');
  }
  return {
    databaseUrl: need("DATABASE_URL"),
    host: process.env.API_HOST?.trim() || "127.0.0.1",
    port: Number(process.env.API_PORT ?? 4000),
    sessionSecret: need("SESSION_SECRET"),
    phoneEncKey: key("PHONE_ENC_KEY"),
    phoneHmacKey: key("PHONE_HMAC_KEY"),
    allowedOrigins: origins,
    logLevel: process.env.LOG_LEVEL?.trim() || "info",
  };
}
