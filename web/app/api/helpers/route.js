import { withFamily } from "../../../lib/db.js";
import { setHelpers } from "../../../lib/store";

export const dynamic = "force-dynamic";

// PATCH /api/helpers { member, viewer, helpers: ["tita", "ana"] }  (order = who is asked first)
// The member picks their own helpers. Anyone else may only add or remove themselves.
export const PATCH = (req) => withFamily(req, { write: true }, async () => {
  try {
    const { member, viewer, helpers } = await req.json();
    return Response.json({ helpers: setHelpers(member, viewer, helpers) });
  } catch (err) {
    return Response.json({ error: String(err.message || err) }, { status: err.status || 400 });
  }
});
