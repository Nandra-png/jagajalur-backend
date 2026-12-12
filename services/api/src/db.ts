import pg from "pg";

/**
 * Single connection pool. Every write goes through withTx() so a failed step
 * rolls the whole action back (no half-written decisions or deliveries).
 */
export function createPool(databaseUrl: string): pg.Pool {
  const pool = new pg.Pool({
    connectionString: databaseUrl,
    max: 8,
    idleTimeoutMillis: 30_000,
    // keep timestamptz rendering stable and UTC everywhere
    options: "-c timezone=UTC",
  });
  // A dropped backend (db-reset, check-all, a killed psql session) emits 'error' on the
  // idle client. Without a listener Node treats it as an unhandled error and exits the
  // whole API — a maintenance window must not take the process down.
  pool.on("error", (err) => {
    process.stderr.write(`[db] idle client error: ${err.message}\n`);
  });
  return pool;
}

export type Db = pg.Pool;

export async function withTx<T>(
  db: Db,
  fn: (c: pg.PoolClient) => Promise<T>,
): Promise<T> {
  const client = await db.connect();
  try {
    await client.query("BEGIN");
    const out = await fn(client);
    await client.query("COMMIT");
    return out;
  } catch (err) {
    try {
      await client.query("ROLLBACK");
    } catch {
      /* the original error is what matters */
    }
    throw err;
  } finally {
    client.release();
  }
}

/** pg returns bigint/numeric as strings: compare through this, never directly. */
export function num(v: string | number | null | undefined): number | null {
  if (v === null || v === undefined) return null;
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
}
