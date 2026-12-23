// The family and everything that can happen to it, as plain functions over one state object.
// lib/db.js loads that object from Postgres per request (or keeps it in memory for local dev).
// All data here is FICTIONAL. No real patient information.

import { AsyncLocalStorage } from "node:async_hooks";
import { addFlower, award, recordDay, routine, tasksFor, unwellToday } from "./tasks.js";
import { DEFAULT_TZ, isTodayIn, local, validZone, zoned } from "./time.js";

const DAY = 24 * 60 * 60 * 1000;
const LABELS = {
  dose: "Nainom ang gamot",
  snooze: "Mamaya na (snooze)",
  mood: "Check-in",
  unwell: "Masama ang pakiramdam",
  ack: "Tatawag",
  consult: "Teleconsult requested",
  rx: "Bagong reseta idinagdag",
  claim: "Titingnan ang gamot",
  checked: "Na-check: hindi pa nainom",
  tasks: "Natapos ang lahat ng gawain ngayon",
  cheer: "Pinalakpakan",
};

export const SHARE_KEYS = ["meds", "vitals", "checkins", "alerts"];

/** That hour on the member's own clock, some days ago. */
function atIn(tz, daysAgo, hour, minute = 0) {
  const { day } = local(Date.now() - daysAgo * DAY, tz);
  return new Date(zoned(day, `${String(hour).padStart(2, "0")}:${String(minute).padStart(2, "0")}`, tz)).toISOString();
}

let medSeq = 0;
const med = (name, dose, purpose, times, left) => ({ id: `m-${++medSeq}`, name, dose, purpose, times, left, source: "existing" });

function makeMember(p) {
  const timeZone = validZone(p.timeZone) ? p.timeZone : DEFAULT_TZ;
  const at = (...a) => atIn(timeZone, ...a);
  // index 0 = 6 days ago ... index 6 = today
  const reading = (i) => (i === 6 ? new Date(Math.min(new Date(at(0, 7, 30)).getTime(), Date.now() - 30 * 60 * 1000)).toISOString() : at(6 - i, 7, 30));
  const doseTimes = [...new Set(p.meds.flatMap((m) => m.times))].sort();
  const doses = [];
  for (let d = 6; d >= 1; d--) {
    for (const time of doseTimes) {
      doses.push({ date: at(d, Number(time.slice(0, 2)), 5), daysAgo: d, time, taken: !(p.missed || []).includes(`${d}-${time}`) });
    }
  }
  return {
    id: p.id, name: p.name, short: p.short, relation: p.relation, age: p.age, avatar: p.avatar, place: p.place,
    conditions: p.conditions || [], allergies: p.allergies || "None known", device: p.device || "phone", timeZone,
    helpers: p.helpers || [], // asked in this order when a dose isn't logged (lib/relay.js)
    sharing: { meds: true, vitals: true, checkins: true, alerts: true, ...(p.sharing || {}) },
    meds: p.meds,
    bp: (p.bp || []).map(([sys, dia], i) => ({ date: reading(i), sys, dia })),
    hr: (p.hr || []).map((v, i) => ({ date: reading(i), value: v })),
    sleep: (p.sleep || []).map((v, i) => ({ date: at(6 - i, 6), value: v })),
    steps: (p.steps || []).map((v, i) => ({ date: at(6 - i, 21), value: v })),
    doses,
    nextVisit: p.nextVisit ?? null,
    scheduleVersion: 1,
    lastAdded: null,
    events: [],
  };
}

export function seed() {
  medSeq = 0;
  const members = [
    makeMember({
      id: "lola", name: "Lola Remedios", short: "Lola", relation: "Lola", age: 74, avatar: "👵🏽", place: "Lipa, Batangas",
      conditions: ["Hypertension", "Type 2 diabetes"], allergies: "Penicillin", device: "watch",
      meds: [med("Losartan", "50mg", "Para sa BP", ["08:00"], 4), med("Metformin", "500mg", "Para sa sugar", ["08:00", "20:00"], 22)],
      missed: ["5-20:00", "2-08:00", "1-20:00"],
      bp: [[134, 86], [133, 85], [142, 91], [135, 87], [140, 90], [138, 88], [152, 95]],
      hr: [72, 74, 79, 73, 76, 75, 84], sleep: [6.8, 6.5, 4.9, 6.9, 6.2, 5.6, 4.6], steps: [2400, 3100, 1800, 2900, 2200, 1500, 900],
      nextVisit: atIn(DEFAULT_TZ, -5, 10), helpers: ["tita", "ana"],
    }),
    makeMember({
      id: "lolo", name: "Lolo Ben", short: "Lolo Ben", relation: "Lolo", age: 77, avatar: "👴🏽", place: "Lipa, Batangas",
      conditions: ["High cholesterol", "Arthritis"], allergies: "None known", device: "phone", helpers: ["tita", "ana"],
      meds: [med("Celecoxib", "200mg", "Para sa rayuma", ["08:00"], 9), med("Atorvastatin", "20mg", "Para sa cholesterol", ["20:00"], 18)],
      missed: ["3-20:00"],
      bp: [[128, 80], [130, 82], [126, 79], [131, 83], [129, 81], [127, 80], [130, 82]],
      hr: [66, 68, 67, 70, 66, 69, 68], sleep: [7.1, 6.9, 7.4, 7.0, 6.8, 7.2, 7.0], steps: [4100, 3900, 4500, 3600, 4200, 3800, 2100],
    }),
    makeMember({
      id: "tita", name: "Tita Baby", short: "Tita Baby", relation: "Caregiver, lives with Lola", age: 49, avatar: "👩🏽", place: "Lipa, Batangas",
      conditions: ["Type 2 diabetes"], allergies: "Sulfa", device: "phone", helpers: ["ana", "lolo"],
      meds: [med("Metformin", "500mg", "Para sa sugar", ["08:00", "20:00"], 40), med("Glimepiride", "2mg", "Para sa sugar", ["08:00"], 25)],
      missed: ["4-08:00"],
      bp: [[124, 80], [126, 81], [122, 78], [125, 80], [127, 82], [123, 79], [124, 80]],
      hr: [74, 73, 75, 72, 76, 74, 73], sleep: [5.9, 6.2, 5.5, 6.0, 5.8, 6.1, 5.7], steps: [6800, 7200, 6500, 7000, 6900, 7400, 3000],
      sharing: { vitals: false },
    }),
    makeMember({
      id: "ana", name: "Ana Santos", short: "Ana", relation: "Daughter", age: 26, avatar: "👩🏻", place: "Dubai (UTC+4)", timeZone: "Asia/Dubai", helpers: ["tita"],
      conditions: [], allergies: "None known", device: "phone",
      meds: [med("Vitamin D", "1000 IU", "Vitamins", ["08:00"], 50)],
      bp: [[112, 72], [110, 70], [114, 73], [111, 71], [113, 72], [112, 70], [110, 71]],
      hr: [62, 64, 61, 63, 65, 62, 63], sleep: [6.5, 7.0, 6.2, 7.3, 6.8, 6.4, 6.9], steps: [8200, 9100, 7600, 8800, 9500, 7800, 4000],
      sharing: { vitals: false },
    }),
  ];
  // Everyone but Lola has already logged today's earlier doses, so a fresh demo tells one story.
  for (const m of members.filter((x) => x.id !== "lola")) {
    const now = local(Date.now(), m.timeZone);
    for (const { time } of getSchedule(m)) {
      if (time > now.hm) continue;
      const date = new Date(Math.min(zoned(now.day, time, m.timeZone) + 5 * 60 * 1000, Date.now())).toISOString();
      m.events.unshift({ id: crypto.randomUUID(), member: m.id, type: "dose", label: LABELS.dose, detail: time, by: m.short, byId: m.id, source: "phone", date });
    }
  }
  // Some of today's tasks are done already and a few stickers earned, so the tree has a story.
  for (const [id, counts, album] of [["lola", {}, 3], ["lolo", { lakad: 1, tubig: 4 }, 2], ["tita", { tubig: 4 }, 4], ["ana", { tubig: 2 }, 1]]) {
    const m = members.find((x) => x.id === id);
    m.tasks = { day: local(Date.now(), m.timeZone).day, counts };
    m.album = album;
  }
  // Six earlier days of finished tasks, so the tree arrives already growing (synthetic).
  const past = { lola: [3, 2, 5, 2, 3, 5], lolo: [4, 3, 2, 5, 4, 1], tita: [5, 4, 2, 4, 5, 2], ana: [2, 1, 3, 2, 2, 5] };
  const days = {}, flowers = [];
  for (let d = 6; d >= 1; d--) {
    const day = local(Date.now() - d * DAY).day;
    for (const [id, counts] of Object.entries(past)) {
      days[day] = { ...days[day], [id]: counts[6 - d] };
      if (counts[6 - d] === 5) flowers.push({ member: id, day });
    }
  }
  const state = {
    garden: { days, flowers }, // every finished task, by day and member (lib/tasks.js)
    seededDay: local(Date.now()).day,
    family: { name: "Pamilya Santos", code: "SANTOS-4821" },
    order: members.map((m) => m.id),
    members: Object.fromEntries(members.map((m) => [m.id, m])),
  };
  for (const m of members) recordDay(state, m);
  return state;
}

const g = globalThis;
g.__bantayLocal ??= { state: seed() };
export const localState = () => g.__bantayLocal;
// Per request, so two families handled by one server process never mix.
const current = (g.__bantayCurrent ??= new AsyncLocalStorage());
export const runWith = (holder, fn) => current.run(holder, fn);
const holder = () => current.getStore() ?? g.__bantayLocal;
const S = () => holder().state;

export function getFamily() {
  return S();
}

export function getMember(id) {
  const m = S().members[id];
  if (!m) throw new Error(`no family member "${id}"`);
  return m;
}

/** Medicines grouped by time of day: [{ time: "08:00", meds: [...] }] */
export function getSchedule(m, now = Date.now()) {
  const byTime = new Map();
  for (const x of m.meds) {
    if (x.endsAt && new Date(x.endsAt) < new Date(now)) continue;
    for (const t of x.times) {
      if (!byTime.has(t)) byTime.set(t, []);
      byTime.get(t).push({ id: x.id, name: x.name, dose: x.dose, note: x.instructions || "" });
    }
  }
  return [...byTime.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([time, meds]) => ({ time, meds }));
}

/** Which schedule time a dose event belongs to. New watches send the time; older ones sent a name. */
export function slotForEvent(e, schedule, tz = DEFAULT_TZ) {
  if (schedule.some((s) => s.time === e.detail)) return e.detail;
  const [hh, mm] = local(e.date, tz).hm.split(":").map(Number);
  const mins = hh * 60 + mm;
  let best = schedule[0]?.time ?? null;
  for (const s of schedule) {
    const [h, m] = s.time.split(":").map(Number);
    if (h * 60 + m <= mins + 120) best = s.time; // up to 2h early still counts for that slot
  }
  return best;
}

/** Doses logged today, on the member's own calendar day. */
export function takenToday(m, now = Date.now()) {
  const schedule = getSchedule(m, now);
  const taken = {};
  for (const e of m.events) {
    if (e.type !== "dose" || !isTodayIn(e.date, m.timeZone, now)) continue;
    const slot = slotForEvent(e, schedule, m.timeZone);
    if (slot && !taken[slot]) taken[slot] = e.date;
  }
  return taken; // { "08:00": isoDate }
}

export function addEvent(memberId, { type, detail = "", source = "web", by = "", byId = "" }) {
  if (!LABELS[type]) throw new Error(`unknown event type: ${type}`);
  const m = getMember(memberId);
  const actor = S().members[byId];
  const e = { id: crypto.randomUUID(), member: m.id, type, label: LABELS[type], detail: String(detail).slice(0, 160), by: actor?.short ?? String(by).slice(0, 40), byId: actor?.id ?? "", source, date: new Date().toISOString() };
  if (type === "dose") {
    // Lola and a helper may both tap: count the dose (and the stock) once.
    const slot = slotForEvent(e, getSchedule(m), m.timeZone);
    const already = m.events.find((x) => x.type === "dose" && isTodayIn(x.date, m.timeZone) && slotForEvent(x, getSchedule(m), m.timeZone) === slot);
    if (slot && already) return already;
  }
  m.events.unshift(e);
  m.events = m.events.slice(0, 200);
  if (type === "dose") {
    const slot = slotForEvent(e, getSchedule(m), m.timeZone);
    for (const x of m.meds) if (x.times.includes(slot) && x.left > 0) x.left -= 1;
  }
  if (type === "mood") {
    recordDay(S(), m);
    if (award(m, S().members)) { addFlower(S(), m); addEvent(m.id, { type: "tasks", source, byId: m.id }); }
  }
  return e;
}

const TIME_RE = /^([01]\d|2[0-3]):[0-5]\d$/;

/** Add medicines a person has reviewed. Throws on invalid input. */
export function addMeds(memberId, list, by = "") {
  if (!Array.isArray(list) || list.length === 0 || list.length > 10) throw new Error("meds must be a list of 1-10 items");
  const m = getMember(memberId);
  if (m.meds.length + list.length > 40) throw new Error("That's the most medicines this demo can hold.");
  const added = list.map((x) => {
    const name = String(x.name || "").trim().slice(0, 60);
    const dose = String(x.dose || "").trim().slice(0, 40);
    const times = [...new Set((x.times || []).map(String))].filter((t) => TIME_RE.test(t)).sort();
    if (!name) throw new Error("each medicine needs a name");
    const days = Number.isInteger(x.days) && x.days > 0 && x.days <= 365 ? x.days : null;
    const qty = Number.isInteger(x.quantity) && x.quantity > 0 && x.quantity <= 1000 ? x.quantity : null;
    return {
      id: `m-${crypto.randomUUID().slice(0, 8)}`,
      name, dose, times,
      purpose: String(x.purpose || "").slice(0, 80),
      instructions: String(x.instructions || "").slice(0, 160),
      asNeeded: times.length === 0,
      days,
      endsAt: days ? new Date(Date.now() + days * DAY).toISOString() : null,
      left: qty ?? (days ? days * Math.max(1, times.length) : 30),
      source: "prescription",
      addedAt: new Date().toISOString(),
    };
  });
  m.meds.push(...added);
  m.scheduleVersion += 1;
  m.lastAdded = { at: new Date().toISOString(), meds: added.map(({ name, dose, times }) => ({ name, dose, times })) };
  addEvent(m.id, { type: "rx", detail: added.map((x) => `${x.name} ${x.dose}`).join(", "), by });
  return added;
}

export function removeMed(memberId, id) {
  const m = getMember(memberId);
  const before = m.meds.length;
  m.meds = m.meds.filter((x) => x.id !== id || x.source !== "prescription");
  if (m.meds.length !== before) m.scheduleVersion += 1;
  return before !== m.meds.length;
}

export function setSharing(memberId, patch) {
  const m = getMember(memberId);
  for (const k of SHARE_KEYS) if (typeof patch?.[k] === "boolean") m.sharing[k] = patch[k];
  return m.sharing;
}

/** Simulated invite: someone joins with the family code. No real accounts in this prototype. */
export function join({ name, relation, avatar, code, timeZone }) {
  const s = S();
  if (String(code || "").trim().toUpperCase() !== s.family.code) throw new Error("That family code doesn't match.");
  const clean = String(name || "").trim().slice(0, 40);
  if (!clean) throw new Error("Name is required.");
  if (s.order.length >= 12) throw new Error("That's the most members this demo can hold.");
  let id = clean.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "member";
  while (s.members[id]) id += "-2";
  const m = makeMember({
    id, name: clean, short: clean.split(" ")[0], relation: String(relation || "Family").slice(0, 40), age: null,
    avatar: String(avatar || "🙂").slice(0, 8), place: "", meds: [], timeZone,
    sharing: { meds: true, vitals: false, checkins: true, alerts: true },
  });
  s.members[id] = m;
  s.order.push(id);
  return m;
}

export function doTask(memberId, taskId, delta) {
  const m = getMember(memberId);
  if (unwellToday(m)) throw new Error("Pahinga muna ngayon. Babalik ang mga gawain bukas.");
  const t = tasksFor(m, S().members).find((x) => x.id === taskId);
  if (!t || t.auto) throw new Error("Wala ang gawaing ito sa listahan mo ngayon.");
  const { day } = local(Date.now(), m.timeZone);
  if (m.tasks?.day !== day) m.tasks = { day, counts: {} };
  m.tasks.counts[taskId] = Math.max(0, Math.min(t.goal, t.count + delta));
  recordDay(S(), m);
  if (award(m, S().members)) { addFlower(S(), m); addEvent(m.id, { type: "tasks", source: "app", byId: m.id }); }
  return routine(m, S().members);
}

export function setTaskOff(memberId, taskId, off) {
  const m = getMember(memberId);
  const list = new Set(m.tasksOff ?? []);
  if (off && tasksFor(m, S().members).length <= 1) throw new Error("Mag-iwan ng kahit isang gawain.");
  if (off) list.add(String(taskId).slice(0, 20)); else list.clear();
  m.tasksOff = [...list].slice(0, 10);
  return routine(m, S().members);
}

/** The member sets their whole list. Someone else may only add or remove themselves. */
export function setHelpers(memberId, viewerId, list) {
  const m = getMember(memberId);
  getMember(viewerId);
  if (!Array.isArray(list)) throw new Error("helpers must be a list of member ids");
  const next = [...new Set(list.map(String))].filter((id) => id !== m.id && S().members[id]);
  if (viewerId !== m.id) {
    const others = (ids) => ids.filter((id) => id !== viewerId).join();
    if (others(next) !== others(m.helpers)) throw Object.assign(new Error(`Only ${m.short} can choose other helpers. You can add or remove yourself.`), { status: 403 });
  }
  m.helpers = next;
  return next;
}

/** Demo only: act as if the member's latest dose was due just now and nobody logged it. */
export function simulateMiss(memberId) {
  const m = getMember(memberId);
  const slots = getSchedule(m).map((x) => x.time);
  if (!slots.length) throw new Error(`${m.short} has no scheduled medicines.`);
  if (!m.sharing.meds) throw new Error(`${m.short} keeps their medicines private, so nobody is asked.`);
  const now = local(Date.now(), m.timeZone).hm;
  const time = slots.filter((t) => t <= now).at(-1) ?? slots[0];
  const undone = m.events.filter((e) => e.type === "dose" && isTodayIn(e.date, m.timeZone) && slotForEvent(e, getSchedule(m), m.timeZone) === time);
  if (undone.length) for (const x of m.meds) if (x.times.includes(time)) x.left += 1;
  m.events = m.events.filter((e) => !undone.includes(e));
  m.demoMiss = { time, at: new Date().toISOString() };
  return { time };
}

/** The daily demo reseed, keeping what the family grew: the tree's history, flowers and stickers. */
export function reseed(old) {
  const next = seed();
  if (!old?.garden) return next;
  next.garden = {
    days: { ...next.garden.days, ...old.garden.days },
    flowers: [...(old.garden.flowers ?? next.garden.flowers)].slice(-60),
  };
  for (const [id, m] of Object.entries(next.members)) {
    const was = old.members?.[id];
    if (was && (was.album ?? 0) > (m.album ?? 0)) { m.album = was.album; m.albumDay = was.albumDay; }
  }
  return next;
}

export function reset() {
  holder().state = seed();
}

/**
 * Replace a member's last-7-days vitals with readings from their own phone (Apple Health).
 * Each list: [{ date: ISO, ... }] oldest first. Values are range-checked; bad rows are dropped.
 */
export function setVitals(memberId, v = {}) {
  const m = getMember(memberId);
  const ok = (x, lo, hi) => Number.isFinite(x) && x >= lo && x <= hi;
  const iso = (d) => (Number.isNaN(new Date(d).getTime()) ? null : new Date(d).toISOString());
  const clean = (list, f) => (Array.isArray(list) ? list.slice(-7).map(f).filter(Boolean) : null);
  const bp = clean(v.bp, (x) => (ok(x?.sys, 60, 260) && ok(x?.dia, 30, 160) && iso(x.date) ? { date: iso(x.date), sys: Math.round(x.sys), dia: Math.round(x.dia) } : null));
  const one = (lo, hi, round) => (x) => (ok(x?.value, lo, hi) && iso(x.date) ? { date: iso(x.date), value: round(x.value) } : null);
  const hr = clean(v.hr, one(25, 250, Math.round));
  const sleep = clean(v.sleep, one(0, 24, (n) => Math.round(n * 10) / 10));
  const steps = clean(v.steps, one(0, 100000, Math.round));
  if (bp?.length) m.bp = bp;
  if (hr?.length) m.hr = hr;
  if (sleep?.length) m.sleep = sleep;
  if (steps?.length) m.steps = steps;
  m.vitalsSource = "healthkit";
  return { bp: m.bp.length, hr: m.hr.length, sleep: m.sleep.length, steps: m.steps.length };
}
