import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";
import { relayFor } from "../lib/relay.js";
import { addEvent, addMeds, getFamily, getMember, reset, setHelpers, setSharing, simulateMiss, takenToday } from "../lib/store.js";
import { local, zoned } from "../lib/time.js";
import { viewMember } from "../lib/view.js";

const DAY = "2026-12-24";
const MANILA = (hm) => zoned(DAY, hm, "Asia/Manila");
const relay = (id, now) => relayFor(getMember(id), getFamily().members, now);
const log = (id, type, detail, ms, byId) => getMember(id).events.unshift({ id: `${type}${ms}`, type, detail, byId, by: getMember(byId || id).short, date: new Date(ms).toISOString() });
beforeEach(() => { reset(); for (const m of Object.values(getFamily().members)) m.events = []; });

test("time zones: 8 AM is each member's own 8 AM, and days roll over at their midnight", () => {
  assert.equal(new Date(MANILA("08:00")).toISOString(), "2026-12-24T00:00:00.000Z");
  assert.equal(new Date(zoned(DAY, "08:00", "Asia/Dubai")).toISOString(), "2026-12-24T04:00:00.000Z");
  assert.equal(new Date(zoned("2026-07-01", "08:00", "America/New_York")).toISOString(), "2026-07-01T12:00:00.000Z");
  assert.equal(local("2026-12-23T16:00:00Z", "Asia/Manila").day, DAY);
  // On a UTC server, Lola's 7:59 AM and 8:01 AM fall on different UTC dates but the same day for her.
  log("lola", "dose", "08:00", MANILA("07:59"));
  assert.ok(takenToday(getMember("lola"), MANILA("08:01"))["08:00"]);
  assert.deepEqual(takenToday(getMember("lola"), MANILA("08:01") + 24 * 3600e3), {});
});

test("asks the first helper after 30 min, the next 15 min later, then everyone", () => {
  assert.equal(relay("lola", MANILA("08:29")), null);
  let r = relay("lola", MANILA("08:30"));
  assert.deepEqual(r.asked.map((a) => a.id), ["tita"]);
  assert.equal(r.next.id, "ana");
  r = relay("lola", MANILA("08:45"));
  assert.deepEqual(r.asked.map((a) => a.id), ["tita", "ana"]);
  assert.equal(r.everyone, false);
  assert.equal(relay("lola", MANILA("09:00")).everyone, true);
});

test("works for any member, on their own clock; no helpers means the whole family is asked", () => {
  assert.deepEqual(relay("tita", MANILA("08:30")).asked.map((a) => a.id), ["ana"]);
  assert.equal(relay("ana", MANILA("08:30")), null); // 4:30 AM in Dubai
  assert.deepEqual(relay("ana", MANILA("12:30")).asked.map((a) => a.id), ["tita"]);
  setHelpers("lola", "lola", []);
  assert.equal(relay("lola", MANILA("08:30")).everyone, true);
});

test("a logged dose ends it; a claim holds the next ask, then it resumes", () => {
  log("lola", "claim", "08:00", MANILA("08:40"), "tita");
  let r = relay("lola", MANILA("08:50"));
  assert.equal(r.status, "claimed"); assert.equal(r.by.id, "tita");
  assert.deepEqual(r.asked.map((a) => a.id), ["tita"]);
  r = relay("lola", MANILA("08:55"));
  assert.equal(r.status, "asked"); assert.deepEqual(r.asked.map((a) => a.id), ["tita", "ana"]);
  log("lola", "dose", "08:00", MANILA("08:56"));
  assert.equal(relay("lola", MANILA("09:30")), null);
});

test("a check that found it not taken stops the asking but keeps the warning", () => {
  log("lola", "checked", "08:00", MANILA("08:35"), "tita");
  const r = relay("lola", MANILA("12:00"));
  assert.equal(r.status, "checked"); assert.equal(r.next, null); assert.equal(r.everyone, false);
});

test("a late claim, after everyone was asked, still counts", () => {
  log("lola", "claim", "08:00", MANILA("10:00"), "ana");
  assert.equal(relay("lola", MANILA("10:05")).status, "claimed");
  assert.equal(relay("lola", MANILA("11:00")).status, "claimed");
});

test("the evening dose replaces the morning one once it is overdue", () => {
  assert.equal(relay("lola", MANILA("20:29")).time, "08:00");
  assert.equal(relay("lola", MANILA("20:30")).time, "20:00");
});

test("private medicines: nobody is asked or told", () => {
  setSharing("lola", { meds: false });
  assert.equal(relay("lola", MANILA("09:00")), null);
  assert.equal(viewMember(getMember("lola"), "tita").relay, null);
  assert.throws(() => simulateMiss("lola"));
});

test("a medicine added later today isn't counted as missed this morning", () => {
  const ana = getMember("ana"); ana.meds = [];
  addMeds("ana", [{ name: "Test", dose: "1mg", times: ["00:00"] }]);
  assert.equal(relay("ana", Date.now() + 1000), null);
});

test("helpers: the member sets the list, others only add or remove themselves", () => {
  assert.deepEqual(setHelpers("lola", "lola", ["ana", "lolo", "lola", "nobody", "ana"]), ["ana", "lolo"]);
  assert.deepEqual(setHelpers("lola", "tita", ["ana", "lolo", "tita"]), ["ana", "lolo", "tita"]);
  assert.deepEqual(setHelpers("lola", "tita", ["ana", "lolo"]), ["ana", "lolo"]);
  assert.throws(() => setHelpers("lola", "tita", ["ana"]), /Only Lola/);
  assert.throws(() => setHelpers("lola", "tita", ["lolo", "ana"]), /Only Lola/);
});

test("two people logging the same dose count once, including the stock", () => {
  const left = getMember("lola").meds[0].left;
  const a = addEvent("lola", { type: "dose", detail: "08:00", byId: "lola" });
  const b = addEvent("lola", { type: "dose", detail: "08:00", byId: "tita" });
  assert.equal(a.id, b.id);
  assert.equal(getMember("lola").meds[0].left, left - 1);
  simulateMiss("lola"); // the demo reopens a dose and puts the stock back
});
