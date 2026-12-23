import { withFamily } from "../../../lib/db.js";
import { addMeds, removeMed } from "../../../lib/store";

export const dynamic = "force-dynamic";

export const POST = (req) => withFamily(req, { write: true }, async () => {
  try {
    const { member, meds, by } = await req.json();
    const added = addMeds(member, meds, by);
    return Response.json({ added }, { status: 201 });
  } catch (err) {
    return Response.json({ error: String(err.message || err) }, { status: 400 });
  }
});

export const DELETE = (req) => withFamily(req, { write: true }, async () => {
  const q = new URL(req.url).searchParams;
  const member = q.get("member"), id = q.get("id");
  if (!member || !id) return Response.json({ error: "member and id are required" }, { status: 400 });
  try {
    return removeMed(member, id) ? Response.json({ ok: true }) : Response.json({ error: "not found" }, { status: 404 });
  } catch (err) {
    return Response.json({ error: String(err.message || err) }, { status: 404 });
  }
});
