import {
  createCipheriv,
  createDecipheriv,
  createHmac,
  randomBytes,
  timingSafeEqual,
} from "node:crypto";

/**
 * Group-leader phone handling: AES-256-GCM for the value, HMAC-SHA-256 for
 * equality without decryption. No name, no NIK, no address is ever stored.
 */
export interface EncryptedPhone {
  enc: Buffer;
  hash: string;
}

/** Normalise an Indonesian number to +62 form; reject anything implausible. */
export function normalisePhone(raw: string): string {
  const digits = raw.replace(/[^0-9+]/g, "");
  let n = digits;
  if (n.startsWith("+62")) n = n.slice(3);
  else if (n.startsWith("62")) n = n.slice(2);
  else if (n.startsWith("0")) n = n.slice(1);
  if (!/^8[1-9][0-9]{6,11}$/.test(n)) {
    throw new Error("phone must be a valid Indonesian mobile number (+62 8xx)");
  }
  return `+62${n}`;
}

export function encryptPhone(phone: string, encKey: Buffer, hmacKey: Buffer): EncryptedPhone {
  const iv = randomBytes(12);
  const cipher = createCipheriv("aes-256-gcm", encKey, iv);
  const ct = Buffer.concat([cipher.update(phone, "utf8"), cipher.final()]);
  const tag = cipher.getAuthTag();
  const enc = Buffer.concat([iv, tag, ct]);
  const hash = createHmac("sha256", hmacKey).update(phone).digest("hex");
  return { enc, hash };
}

export function decryptPhone(blob: Buffer, encKey: Buffer): string {
  const iv = blob.subarray(0, 12);
  const tag = blob.subarray(12, 28);
  const ct = blob.subarray(28);
  const decipher = createDecipheriv("aes-256-gcm", encKey, iv);
  decipher.setAuthTag(tag);
  return Buffer.concat([decipher.update(ct), decipher.final()]).toString("utf8");
}

export function phoneHashEquals(a: string, b: string): boolean {
  const ba = Buffer.from(a, "hex");
  const bb = Buffer.from(b, "hex");
  return ba.length === bb.length && timingSafeEqual(ba, bb);
}
