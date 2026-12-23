// Missed-dose relay: who gets asked when a dose isn't logged. FIXED RULES, never AI.
// The server works this out for every client, so web, iPhone and widgets always agree.
//
//   due + 30 min            -> ask the first helper
//   15 min later, no answer -> ask the next helper, and so on
//   after the last helper   -> ask the whole family
//
// "Not logged" is all we know. We never say "not taken" until a person has checked.

import { getSchedule, takenToday } from "./store.js";
import { isTodayIn, local, zoned } from "./time.js";

const MIN = 60 * 1000;
export const REAL = { first: 30 * MIN, next: 15 * MIN, hold: 15 * MIN };
export const DEMO = { first: 0, next: 30 * 1000, hold: 60 * 1000 }; // "Simulate a missed dose" only

export function relayFor(m, members, now = Date.now()) {
  if (!m.sharing.meds) return null; // medicines are private, so nobody may be asked about them
  const taken = takenToday(m, now);
  const today = local(now, m.timeZone).day;

  let pick = null;
  for (const slot of getSchedule(m, now)) {
    if (taken[slot.time]) continue;
    const isDemo = m.demoMiss?.time === slot.time && isTodayIn(m.demoMiss.at, m.timeZone, now);
    const due = isDemo ? Date.parse(m.demoMiss.at) : zoned(today, slot.time, m.timeZone);
    // A medicine added at 3 PM can't have been missed at 8 AM.
    const existed = slot.meds.some((x) => { const med = m.meds.find((y) => y.id === x.id); return !med?.addedAt || Date.parse(med.addedAt) <= due; });
    if (!isDemo && !existed) continue;
    const rule = isDemo ? DEMO : REAL;
    if (due + rule.first > now) continue;
    pick = { slot, due, rule, isDemo };
    if (isDemo) break;
  }
  if (!pick) return null;

  const { slot, due, rule, isDemo } = pick;
  const answers = m.events.filter((e) => e.detail === slot.time && Date.parse(e.date) >= due); // newest first
  const checked = answers.find((e) => e.type === "checked");
  const claim = answers.find((e) => e.type === "claim");
  const claimAt = claim ? Date.parse(claim.date) : null;
  const stop = checked ? Date.parse(checked.date) : now;

  // null = the whole family
  const chain = [...m.helpers.filter((id) => members[id] && id !== m.id), null];
  const asked = [];
  let next = null, everyone = false, t = due + rule.first;
  chain.forEach((id, i) => {
    if (i) t += rule.next;
    if (claimAt && t > claimAt) t = Math.max(t, claimAt + rule.hold); // someone is on it: hold off
    const who = { id, short: id ? members[id].short : null, at: new Date(t).toISOString() };
    if (t <= stop) { if (id) asked.push(who); else everyone = true; } else if (!next && !checked) next = who;
  });
  const askedAfterClaim = claimAt && (asked.some((a) => Date.parse(a.at) > claimAt) || (everyone && t > claimAt));
  const status = checked ? "checked" : claim && !askedAfterClaim ? "claimed" : "asked";
  const by = checked || (status === "claimed" ? claim : null);

  return {
    time: slot.time, due: new Date(due).toISOString(), demo: isDemo, status, asked, everyone, next,
    by: by ? { id: by.byId || null, short: by.by || "Pamilya", at: by.date } : null,
  };
}
