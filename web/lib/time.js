// Clock helpers in a member's own time zone, so "8:00 AM" and "today" mean the same thing
// no matter where the server or the viewer is.

export const DEFAULT_TZ = "Asia/Manila";

export function validZone(tz) {
  try { new Intl.DateTimeFormat("en", { timeZone: tz }); return Boolean(tz); } catch { return false; }
}

const cache = new Map();
function fmt(tz) {
  if (!cache.has(tz)) {
    cache.set(tz, new Intl.DateTimeFormat("en-CA", {
      timeZone: tz, hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit",
    }));
  }
  return cache.get(tz);
}

/** { day: "2026-12-24", hm: "08:05" } on that zone's wall clock. */
export function local(date, tz = DEFAULT_TZ) {
  const p = Object.fromEntries(fmt(tz).formatToParts(new Date(date)).map((x) => [x.type, x.value]));
  return { day: `${p.year}-${p.month}-${p.day}`, hm: `${p.hour}:${p.minute}`, sec: Number(p.second) };
}

/** The moment that zone's wall clock shows `day` `hm`, in ms. */
export function zoned(day, hm, tz = DEFAULT_TZ) {
  const want = Date.parse(`${day}T${hm}:00Z`);
  let t = want;
  for (let i = 0; i < 2; i++) { // second pass settles daylight-saving changes
    const l = local(t, tz);
    t += want - (Date.parse(`${l.day}T${l.hm}:00Z`) + l.sec * 1000);
  }
  return t;
}

export const isTodayIn = (date, tz, now = Date.now()) => local(date, tz).day === local(now, tz).day;
