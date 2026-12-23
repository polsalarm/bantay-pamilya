import { hasDb, withFamily } from "../../../lib/db.js";
import { getFamily, join, reset } from "../../../lib/store";
import { garden } from "../../../lib/tasks.js";
import { viewMember } from "../../../lib/view";

export const dynamic = "force-dynamic";

// GET /api/family?viewer=ana -> every member as that viewer is allowed to see them.
export const GET = (req) => withFamily(req, { sandbox: true, join: new URL(req.url).searchParams.get("family") }, async (demoKey) => {
  const s = getFamily();
  const viewer = new URL(req.url).searchParams.get("viewer");
  if (!s.members[viewer]) return Response.json({ error: "Unknown viewer." }, { status: 400 });
  return Response.json({
    family: s.family,
    viewer,
    garden: garden(s, viewer),
    demoKey: hasDb() ? demoKey : null,
    roster: s.order.map((id) => ({ id, name: s.members[id].name, short: s.members[id].short, avatar: s.members[id].avatar })),
    members: s.order.map((id) => viewMember(s.members[id], viewer)),
  });
});

// POST /api/family { code, name, relation, avatar } -> simulated invite join.
export const POST = (req) => withFamily(req, { write: true }, async () => {
  try {
    const m = join(await req.json());
    return Response.json({ id: m.id }, { status: 201 });
  } catch (err) {
    return Response.json({ error: String(err.message || err) }, { status: 400 });
  }
});

export const DELETE = (req) => withFamily(req, { write: true }, async () => {
  reset();
  return Response.json({ ok: true });
});
