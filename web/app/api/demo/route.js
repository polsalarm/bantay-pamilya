import { withFamily } from "../../../lib/db.js";
import { simulateMiss } from "../../../lib/store";

export const dynamic = "force-dynamic";

// POST /api/demo { member } -> pretend that member's latest dose was just missed (short demo waits).
export const POST = (req) => withFamily(req, { write: true }, async () => {
  try {
    const { member } = await req.json();
    return Response.json(simulateMiss(member));
  } catch (err) {
    return Response.json({ error: String(err.message || err) }, { status: 400 });
  }
});
