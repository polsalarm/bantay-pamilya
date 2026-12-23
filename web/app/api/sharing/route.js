import { withFamily } from "../../../lib/db.js";
import { setSharing } from "../../../lib/store";

export const dynamic = "force-dynamic";

// PATCH /api/sharing { member, viewer, sharing: { meds, vitals, checkins, alerts } }
// Only the member themselves may change what they share.
export const PATCH = (req) => withFamily(req, { write: true }, async () => {
  try {
    const { member, viewer, sharing } = await req.json();
    if (!member || member !== viewer) return Response.json({ error: "Only the member can change their own sharing." }, { status: 403 });
    return Response.json({ sharing: setSharing(member, sharing) });
  } catch (err) {
    return Response.json({ error: String(err.message || err) }, { status: 400 });
  }
});
