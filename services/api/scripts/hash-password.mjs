#!/usr/bin/env node
/**
 * Print an Argon2id hash for the seed. The password is read from the prompt or
 * from stdin — never from argv, so it never lands in shell history or `ps`.
 *
 *   node scripts/hash-password.mjs            (prompts)
 *   printf '%s' "$PW" | node scripts/hash-password.mjs
 */
import { hash } from "@node-rs/argon2";
import { createInterface } from "node:readline/promises";

async function readPassword() {
  if (!process.stdin.isTTY) {
    const chunks = [];
    for await (const chunk of process.stdin) chunks.push(chunk);
    return Buffer.concat(chunks).toString("utf8").trim();
  }
  const rl = createInterface({ input: process.stdin, output: process.stderr });
  const answer = await rl.question("password (not echoed to history): ");
  rl.close();
  return answer.trim();
}

const password = await readPassword();
if (password.length < 10) {
  console.error("refusing: use at least 10 characters");
  process.exit(2);
}

const h = await hash(password, {
  algorithm: 2,          // Argon2id
  memoryCost: 19456,     // 19 MiB
  timeCost: 2,
  parallelism: 1,
});
console.log(h);
