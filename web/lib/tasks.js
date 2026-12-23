// "Punong Mangga": small daily tasks that suit each person, and one tree the whole family grows.
// FIXED RULES pick the tasks from age, conditions and role. General habits only, no treatment.
//
// On purpose:
// - Medicines earn nothing. Points for a dose could tempt someone to log it falsely or take it twice.
// - The tree never shrinks and nobody is ranked. Missing a day costs nothing.
// - Someone who felt unwell today is told to rest and gets no tasks.
// - Others see only "3 of 5", because the tasks themselves can reveal a condition.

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

export const STAGES = [["Binhi", 0], ["Usbong", 5], ["Halaman", 12], ["Puno", 22], ["Namumungang puno", 35]];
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

/** The shared tree: earlier days plus everything done today. */
export function garden(state, now = Date.now()) {
  const today = Object.values(state.members).reduce((n, m) => n + tasksFor(m, state.members, now).filter((t) => t.done).length, 0);
  const total = (state.garden?.base ?? 16) + today;
  const stage = STAGES.findLastIndex(([, min]) => total >= min);
  const next = STAGES[stage + 1] ?? null;
  return { today, total, stage, name: STAGES[stage][0], from: STAGES[stage][1], next: next && { name: next[0], at: next[1] } };
}
