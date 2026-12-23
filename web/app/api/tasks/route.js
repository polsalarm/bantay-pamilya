import { withFamily } from "../../../lib/db.js";
import { doTask, setTaskOff } from "../../../lib/store.js";

export const dynamic = "force-dynamic";

// POST /api/tasks { member, viewer, task, delta: 1 | -1 }  -> do (or undo) one step of a task
// POST /api/tasks { member, viewer, task, off: true }      -> "Hindi para sa akin": swap it for another
// Only the person themselves may do either.
export const POST = (req) => withFamily(req, { write: true }, async () => {
  try {
    const { member, viewer, task, delta, off } = await req.json();
    if (!member || member !== viewer) return Response.json({ error: "Ikaw lang ang makakapagtapos ng sarili mong gawain." }, { status: 403 });
    return Response.json(typeof off === "boolean" ? setTaskOff(member, task, off) : doTask(member, task, delta === -1 ? -1 : 1));
  } catch (err) {
    return Response.json({ error: String(err.message || err) }, { status: 400 });
  }
});
