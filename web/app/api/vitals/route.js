import { withFamily } from "../../../lib/db.js";
import { setVitals } from "../../../lib/store";

export const dynamic = "force-dynamic";

// POST /api/vitals { member, bp, hr, sleep, steps } -> the member's own phone uploads Apple Health readings.
// Like /api/events this is a device endpoint; who may see the vitals is still decided by lib/view.js.
// NOTE: no auth in this prototype. A real app must check the caller is that member's device.
export const POST = (req) => withFamily(req, { write: true }, async () => {
  try {
    const { member, ...vitals } = await req.json();
    return Response.json({ saved: setVitals(member, vitals) });
  } catch (err) {
    return Response.json({ error: String(err.message || err) }, { status: 400 });
  }
});
