// Loads the right family before a request and saves it after.
// With DATABASE_URL: one Postgres row per demo family. Without it: in memory, one family (local dev).
//
// Which family? 1) the x-bantay-family header (iPhone, Settings > Demo code)  2) the bp_family cookie (web)
// 3) a new private sandbox for a first web visit  4) "main" (the watch, and the live demo at /?family=main)

import { attachDatabasePool } from "@vercel/functions";
import pg from "pg";
import { localState, reseed, runWith, seed } from "./store.js";
import { local } from "./time.js";

const KEY = /^[a-z0-9-]{4,40}$/;
const g = globalThis;
export const hasDb = () => Boolean(process.env.DATABASE_URL);

function pool() {
  if (!g.__bantayPool) {
    g.__bantayPool = new pg.Pool({ connectionString: process.env.DATABASE_URL, max: 5, idleTimeoutMillis: 5000 });
    attachDatabasePool(g.__bantayPool);
  }
  return g.__bantayPool;
}

// Demo data is dated relative to today, so each family starts fresh every day (Manila time).
const fresh = (state) => state?.seededDay === local(Date.now()).day;

const read = async (q, id, lock = "") => (await q.query(`SELECT state FROM families WHERE id = $1 ${lock}`, [id])).rows[0]?.state;

async function change(id, fn) {
  const c = await pool().connect();
  try {
    await c.query("BEGIN");
    await c.query("INSERT INTO families (id, state) VALUES ($1, $2) ON CONFLICT (id) DO NOTHING", [id, JSON.stringify(seed())]);
    const saved = await read(c, id, "FOR UPDATE"); // two taps at once wait for each other
    const holder = { state: fresh(saved) ? saved : reseed(saved) };
    const res = await runWith(holder, fn);
    if (res.status >= 400) { await c.query("ROLLBACK"); return res; }
    await c.query("UPDATE families SET state = $2, updated_at = now() WHERE id = $1", [id, JSON.stringify(holder.state)]);
    await c.query("COMMIT");
    return res;
  } catch (err) {
    await c.query("ROLLBACK").catch(() => {});
    throw err;
  } finally {
    c.release();
  }
}

function cookie(req) {
  return /(?:^|;\s*)bp_family=([^;]+)/.exec(req.headers.get("cookie") || "")?.[1];
}

/**
 * Run a route handler with its family loaded. `write` saves the result, unless the response is an error.
 * `sandbox` lets a first web visit create its own family; `join` switches this browser to an existing one.
 */
export async function withFamily(req, { write = false, sandbox = false, join = null } = {}, fn) {
  if (!hasDb()) return runWith(localState(), () => fn("main"));
  try {
    const header = req.headers.get("x-bantay-family");
    const wanted = [join, header, cookie(req)].find((k) => k && KEY.test(k));
    let id = wanted && (wanted === "main" || (await read(pool(), wanted))) ? wanted : null;
    let created = false;
    if (!id && sandbox && !header) {
      id = `demo-${crypto.randomUUID().replaceAll("-", "").slice(0, 8)}`;
      created = true;
      await pool().query("DELETE FROM families WHERE id LIKE 'demo-%' AND updated_at < now() - interval '14 days'");
    }
    id ??= "main";

    let res;
    const state = write || created ? null : await read(pool(), id);
    if (state && fresh(state)) res = await runWith({ state }, () => fn(id));
    else res = await change(id, () => fn(id));
    if ((created || join) && !header) {
      res.headers.append("set-cookie", `bp_family=${id}; Path=/; Max-Age=${14 * 86400}; HttpOnly; SameSite=Lax${process.env.VERCEL ? "; Secure" : ""}`);
    }
    return res;
  } catch (err) {
    console.error("database error:", err?.message);
    return Response.json({ error: "Hindi ma-abot ang database. Subukan ulit. (Database unavailable.)" }, { status: 503 });
  }
}
