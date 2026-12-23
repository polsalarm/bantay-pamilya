// Privacy filter: what one family member is allowed to see of another.
// Applied on the server, so hidden data never reaches the other person's browser.
// NOTE: in this prototype the viewer is chosen with "Viewing as" (no login). A real
// app must take the viewer from an authenticated session instead.

import { relayFor } from "./relay.js";
import { routine } from "./tasks.js";
import { SHARE_KEYS, getFamily, getSchedule, takenToday } from "./store.js";

const CATEGORY = { dose: "meds", snooze: "meds", rx: "meds", claim: "meds", checked: "meds", mood: "checkins", tasks: "checkins", cheer: "checkins", unwell: "alerts", ack: "alerts", consult: "alerts" };

export function viewMember(m, viewerId) {
  const self = viewerId === m.id;
  const can = Object.fromEntries(SHARE_KEYS.map((k) => [k, self || m.sharing[k]]));
  const hidden = Object.fromEntries(SHARE_KEYS.map((k) => [k, !can[k]]));
  const relay = can.meds ? relayFor(m, getFamily().members) : null;
  // Others get only the count: a task like "Silipin ang mga paa" would give away a condition.
  const { list, ...progress } = routine(m, getFamily().members);
  return {
    id: m.id, name: m.name, short: m.short, relation: m.relation, age: m.age, avatar: m.avatar, place: m.place, device: m.device,
    timeZone: m.timeZone,
    helpers: m.helpers,
    relay: relay && { ...relay, youAsked: !self && (relay.everyone || relay.asked.some((a) => a.id === viewerId)) },
    routine: self ? { ...progress, list, someOff: Boolean(m.tasksOff?.length) } : can.checkins ? progress : null,
    isSelf: self,
    sharing: m.sharing,
    hidden,
    // Conditions and allergies travel with "medicines" sharing.
    conditions: can.meds ? m.conditions : [],
    allergies: can.meds ? m.allergies : null,
    meds: can.meds ? m.meds : [],
    doses: can.meds ? m.doses : [],
    schedule: can.meds ? getSchedule(m) : [],
    takenToday: can.meds ? takenToday(m) : {},
    bp: can.vitals ? m.bp : [],
    hr: can.vitals ? m.hr : [],
    sleep: can.vitals ? m.sleep : [],
    steps: can.vitals ? m.steps : [],
    events: m.events.filter((e) => can[CATEGORY[e.type]]),
    nextVisit: m.nextVisit,
    vitalsSource: can.vitals ? m.vitalsSource || "simulated" : null,
  };
}
