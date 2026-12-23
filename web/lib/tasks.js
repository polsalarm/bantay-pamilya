// "Punong Mangga": small daily tasks that suit each person, and one tree the whole family grows.
// FIXED RULES pick the tasks from age, conditions and role. General habits only, no treatment.
//
// On purpose:
// - Medicines earn nothing. Points for a dose could tempt someone to log it falsely or take it twice.
// - The tree never shrinks and nobody is ranked. Missing a day costs nothing.
// - Someone who felt unwell today is told to rest and gets no tasks.
// - Others see only "3 of 5", because the tasks themselves can reveal a condition.
// - The tree keeps every task ever finished (state.garden.days), so it grows week after week.
//   Milestones add decorations that stay forever. Seasons follow the calendar, never anyone's health.

import { isTodayIn, local } from "./time.js";

const has = (m, re) => m.conditions.some((c) => re.test(c));
const senior = (m) => (m.age ?? 0) >= 60;

const CATALOG = [
  { id: "kumusta", icon: "smile", title: "Mag-check in: kumusta ka?", auto: true, when: () => true },
  { id: "tubig", icon: "water", title: "Uminom ng tubig", goal: 4, note: "Kung may limit ka sa tubig, sundin ang sabi ng doktor.", when: () => true },
  { id: "bp", icon: "pulse", title: "Kunin ang BP", note: "Maupo at magpahinga muna ng 5 minuto.", when: (m) => has(m, /hypertension/i) },
  { id: "paa", icon: "foot", title: "Silipin ang mga paa", note: "May sugat o pamumula? Ipaalam sa doktor.", when: (m) => has(m, /diabetes/i) },
  { id: "unat", icon: "stretch", title: "Dahan-dahang mag-unat, 3 minuto", note: "Tumigil kung sumasakit.", when: (m) => has(m, /arthritis/i) },
  { id: "gulay", icon: "leaf", title: "Gulay sa isang kainan", when: (m) => has(m, /diabetes|cholesterol/i) },
  { id: "pahinga", icon: "rest", title: "10 minutong pahinga para sa'yo", note: "Nag-aalaga ka. Alagaan mo rin ang sarili mo.", when: (m) => /caregiver/i.test(m.relation) },
  { id: "tawag", icon: "phone", title: (m, helped) => `Kumustahin si ${helped[0].short}`, when: (m, helped) => !senior(m) && helped.length > 0 },
  { id: "lakad", icon: "walk", title: (m) => (senior(m) ? "Maikling lakad, 5 minuto" : "Maglakad ng 10 minuto"), note: "Sa kaya mo lang.", when: () => true },
  { id: "kwento", icon: "chat", title: "Magkwento ng isang alaala sa pamilya", when: () => true },
];
const MAX = 5;

const DAY = 24 * 60 * 60 * 1000;
export const STAGES = [["Binhi", 0], ["Usbong", 10], ["Halaman", 30], ["Puno", 60], ["Namumungang puno", 100]];
/** Unlocked for good at these totals, in this order. */
export const DECOR = [["parol", "Parol", 20], ["bangko", "Bangko", 45], ["ibon", "Mga ibon", 80], ["bahay-kubo", "Bahay kubo", 130], ["karatula", "Karatula ng pamilya", 200]];
const MAX_FLOWERS = 21;

/** Philippine seasons from the date in Manila. */
export function season(now = Date.now()) {
  const [, mm, dd] = local(now).day.split("-").map(Number);
  if ((mm === 11 && dd >= 15) || mm === 12 || (mm === 1 && dd <= 6)) return { id: "pasko", name: "Pasko" };
  if (mm >= 3 && mm <= 5) return { id: "tag-init", name: "Tag-init, panahon ng mangga" };
  if (mm >= 6 && mm <= 10) return { id: "tag-ulan", name: "Tag-ulan" };
  return { id: "amihan", name: "Amihan" };
}
/** Album order. Only cheerful stickers: "hindi-maganda" is not a prize. */
export const ALBUM = ["mabuti", "pamilya", "salamat", "pahinga", "tatawag-ako", "ako-ang-titingin", "wala-pang-balita", "okay-lang", "tapos-ngayon", "nainom-na", "pitong-araw"];

export function unwellToday(m, now = Date.now()) {
  return m.events.some((e) => e.type === "unwell" && isTodayIn(e.date, m.timeZone, now));
}

/** This member's tasks for today, with how far along each one is. */
export function tasksFor(m, members, now = Date.now()) {
  const today = local(now, m.timeZone).day;
  const counts = m.tasks?.day === today ? m.tasks.counts : {};
  const helped = Object.values(members).filter((x) => x.id !== m.id && x.helpers.includes(m.id));
  const off = m.tasksOff ?? [];
  return CATALOG.filter((t) => !off.includes(t.id) && t.when(m, helped)).slice(0, MAX).map((t) => {
    const goal = t.goal ?? 1;
    const count = t.auto ? Number(m.events.some((e) => e.type === "mood" && isTodayIn(e.date, m.timeZone, now))) : Math.min(goal, counts[t.id] ?? 0);
    return { id: t.id, icon: t.icon, title: typeof t.title === "function" ? t.title(m, helped) : t.title, note: t.note ?? "", goal, count, auto: Boolean(t.auto), done: count >= goal };
  });
}

export function routine(m, members, now = Date.now()) {
  const list = tasksFor(m, members, now);
  const done = list.filter((t) => t.done).length;
  return { list, done, total: list.length, allDone: list.length > 0 && done === list.length, resting: unwellToday(m, now), stickers: ALBUM.slice(0, m.album ?? 0) };
}

/** Give today's sticker once, when everything is done. Call after anything that can finish a task. */
export function award(m, members, now = Date.now()) {
  const today = local(now, m.timeZone).day;
  if (m.albumDay === today || unwellToday(m, now) || !routine(m, members, now).allDone) return false;
  m.albumDay = today;
  m.album = Math.min(ALBUM.length, (m.album ?? 0) + 1);
  return true;
}

/** Remember how many of today's tasks this member has done. Call after anything that changes it. */
export function recordDay(state, m, now = Date.now()) {
  const g = (state.garden ??= {});
  const days = (g.days ??= {});
  const day = local(now, m.timeZone).day;
  const done = tasksFor(m, state.members, now).filter((t) => t.done).length;
  if (done) (days[day] ??= {})[m.id] = done;
  else if (days[day]) delete days[day][m.id];
  for (const d of Object.keys(days).sort().slice(0, -400)) delete days[d]; // keep about a year
  // Undoing a task takes back today's mango, but never a stage or a decoration already reached.
  g.peak = Math.max(g.peak ?? 0, garden(state, m.id, now).count);
}

/** A flower on the island for each day someone finished all their tasks. */
export function addFlower(state, m, now = Date.now()) {
  const g = (state.garden ??= {});
  g.flowers = [...(g.flowers ?? []), { member: m.id, day: local(now, m.timeZone).day }].slice(-60);
}

/** The shared tree, for one viewer. Every task ever finished counts; it never goes down. */
export function garden(state, viewerId, now = Date.now()) {
  const members = state.members;
  const g = state.garden ?? {};
  const doneToday = (m) => tasksFor(m, members, now).filter((t) => t.done).length;
  const today = Object.values(members).reduce((n, m) => n + doneToday(m), 0);
  let earlier = g.base ?? 0, week = today;
  const weekStart = local(now - 6 * DAY).day;
  for (const [day, byMember] of Object.entries(g.days ?? {})) {
    for (const [id, n] of Object.entries(byMember)) {
      if (members[id] && day === local(now, members[id].timeZone).day) continue; // today is counted live
      earlier += n;
      if (day >= weekStart) week += n;
    }
  }
  const count = earlier + today;
  const total = Math.max(count, g.peak ?? 0); // the tree never shrinks
  const stage = STAGES.findLastIndex(([, min]) => total >= min);
  const next = STAGES[stage + 1] ?? null;
  const decor = DECOR.filter(([, , at]) => total >= at).map(([id, name]) => ({ id, name }));
  const nd = DECOR.find(([, , at]) => total < at);
  // A flower says someone finished their day. Only name people who share check-ins with this viewer.
  const flowers = (g.flowers ?? []).filter((f) => members[f.member]).slice(-MAX_FLOWERS).map((f) => {
    const m = members[f.member];
    const named = m.id === viewerId || m.sharing.checkins;
    return { member: named ? m.id : null, short: named ? m.short : "Kapamilya", day: f.day };
  });
  return {
    today, week, total, count, stage, name: STAGES[stage][0], from: STAGES[stage][1], next: next && { name: next[0], at: next[1] },
    decor, nextDecor: nd ? { id: nd[0], name: nd[1], at: nd[2] } : null, flowers, season: season(now),
  };
}
