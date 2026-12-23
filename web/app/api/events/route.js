import { isTodayIn } from "../../../lib/time.js";
import { withFamily } from "../../../lib/db.js";
import { relayFor } from "../../../lib/relay";
import { addEvent, getFamily, getMember, getSchedule, reset, takenToday } from "../../../lib/store";

export const dynamic = "force-dynamic";

// The member's own device (Lola's watch) reads and writes here. Defaults to Lola for the watch app.
export const GET = (req) => withFamily(req, {}, async () => {
  try {
    const m = getMember(new URL(req.url).searchParams.get("member") || "lola");
    return Response.json({ ...m, schedule: getSchedule(m), takenToday: takenToday(m) });
  } catch (err) {
    return Response.json({ error: String(err.message || err) }, { status: 404 });
  }
});

export const POST = (req) => withFamily(req, { write: true }, async () => {
  try {
    const body = await req.json();
    if (body.type === "claim" || body.type === "checked") {
      // Answers to the missed-dose relay: from another family member, for the dose being asked about.
      const { members } = getFamily();
      const relay = relayFor(getMember(body.member), members);
      if (!members[body.byId] || body.byId === body.member) throw new Error("Another family member has to answer this.");
      if (relay?.time !== body.detail || relay.status === "checked") throw new Error("Nasagot na ito. (Already handled.)");
    }
    if (body.type === "tasks") throw new Error("This is recorded automatically.");
    if (body.type === "cheer") {
      const m = getMember(body.member), { members } = getFamily();
      if (!members[body.byId] || body.byId === m.id || !m.sharing.checkins) throw new Error("Hindi mapalakpakan ngayon.");
      const again = m.events.find((e) => e.type === "cheer" && e.byId === body.byId && isTodayIn(e.date, m.timeZone));
      if (again) return Response.json(again);
    }
    const event = addEvent(body.member || "lola", body);
    return Response.json(event, { status: 201 });
  } catch (err) {
    return Response.json({ error: String(err.message || err) }, { status: 400 });
  }
});

export const DELETE = (req) => withFamily(req, { write: true }, async () => {
  reset();
  return Response.json({ ok: true });
});
