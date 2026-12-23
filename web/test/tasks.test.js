import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";
import { addEvent, doTask, getFamily, getMember, reset, setTaskOff } from "../lib/store.js";
import { ALBUM, DECOR, garden as g2, routine } from "../lib/tasks.js";
import { reseed } from "../lib/store.js";
const garden = (s) => g2(s, "ana");
import { viewMember } from "../lib/view.js";

beforeEach(reset);
const mine = (id) => routine(getMember(id), getFamily().members);
const ids = (id) => mine(id).list.map((t) => t.id);
const finish = (id) => { addEvent(id, { type: "mood", detail: "😊 Mabuti", byId: id }); for (const t of mine(id).list) while (!t.auto && !mine(id).list.find((x) => x.id === t.id).done) doTask(id, t.id, 1); };

test("tasks suit the person", () => {
  assert.ok(ids("lola").includes("bp") && ids("lola").includes("paa"));
  assert.ok(ids("lolo").includes("unat") && !ids("lolo").includes("bp"));
  assert.ok(ids("tita").includes("pahinga"));
  assert.ok(ids("ana").includes("tawag") && !ids("ana").includes("paa"));
  for (const id of ["lola", "lolo", "tita", "ana"]) assert.ok(ids(id).length >= 3 && ids(id).length <= 5);
});

test("medicines never earn anything", () => {
  const before = garden(getFamily()).total;
  addEvent("lola", { type: "dose", detail: "08:00", byId: "lola" });
  assert.equal(garden(getFamily()).total, before);
});

test("doing a task waters the tree, undoing takes back today's mango, and extra taps don't count", () => {
  const before = garden(getFamily());
  doTask("lola", "bp", 1); doTask("lola", "bp", 1);
  assert.equal(garden(getFamily()).total, before.total + 1);
  assert.equal(garden(getFamily()).today, before.today + 1);
  doTask("lola", "bp", -1);
  assert.equal(garden(getFamily()).today, before.today);
  assert.equal(garden(getFamily()).total, before.total + 1); // never shrinks
});

test("finishing everything gives one sticker a day, even after undo and redo", () => {
  const n = mine("lola").stickers.length;
  finish("lola");
  assert.equal(mine("lola").stickers.length, n + 1);
  doTask("lola", "bp", -1); doTask("lola", "bp", 1);
  assert.equal(mine("lola").stickers.length, n + 1);
  assert.equal(getMember("lola").events.filter((e) => e.type === "tasks").length, 1);
  assert.ok(!ALBUM.includes("hindi-maganda"));
});

test("feeling unwell means rest: no tasks, no prize", () => {
  addEvent("lola", { type: "unwell", byId: "lola" });
  assert.equal(mine("lola").resting, true);
  assert.throws(() => doTask("lola", "bp", 1), /Pahinga/);
});

test("others see the count, never the tasks, and nothing when check-ins are private", () => {
  const seen = viewMember(getMember("lola"), "ana").routine;
  assert.equal(seen.list, undefined); assert.equal(typeof seen.done, "number");
  getMember("lola").sharing.checkins = false;
  assert.equal(viewMember(getMember("lola"), "ana").routine, null);
  assert.ok(viewMember(getMember("lola"), "lola").routine.list.length);
});

test("a task that doesn't fit is swapped for another", () => {
  setTaskOff("lola", "paa", true);
  assert.ok(!ids("lola").includes("paa")); assert.equal(ids("lola").length, 5);
  setTaskOff("lola", null, false);
  assert.ok(ids("lola").includes("paa"));
});

test("the tree keeps growing across days, and a new day doesn't shrink it", () => {
  const start = garden(getFamily());
  assert.ok(start.total >= 60 && start.total < 100, `seeded total ${start.total}`);
  finish("lola");
  const after = garden(getFamily());
  const tomorrow = Date.now() + 24 * 3600e3;
  const next = g2(getFamily(), "ana", tomorrow);
  assert.equal(next.today, 0);
  assert.ok(next.total >= after.total - 0 && next.total === after.total, `${next.total} vs ${after.total}`);
});

test("the daily reseed keeps the tree, flowers and stickers", () => {
  finish("lola");
  const before = garden(getFamily());
  const old = structuredClone(getFamily());
  const next = reseed(old); // runs the morning after
  const tomorrow = Date.now() + 24 * 3600e3;
  assert.equal(g2(next, "ana", tomorrow).total, g2(old, "ana", tomorrow).total);
  assert.equal(g2(old, "ana", tomorrow).total, before.total);
  assert.equal(g2(next, "ana").flowers.length, before.flowers.length);
  assert.equal(next.members.lola.album, old.members.lola.album);
});

test("finishing the day plants one flower; decorations unlock and stay", () => {
  const n = garden(getFamily()).flowers.length;
  finish("lola");
  const g = garden(getFamily());
  assert.equal(g.flowers.length, Math.min(21, n + 1));
  assert.equal(g.flowers.at(-1).member, "lola");
  assert.deepEqual(g.decor.map((d) => d.id), DECOR.filter(([, , at]) => g.total >= at).map(([id]) => id));
  assert.ok(g.nextDecor === null || g.nextDecor.at > g.total);
});

test("flowers don't name someone whose check-ins are private", () => {
  finish("lola");
  getMember("lola").sharing.checkins = false;
  assert.equal(garden(getFamily()).flowers.at(-1).member, null);
  assert.equal(g2(getFamily(), "lola").flowers.at(-1).member, "lola");
});

test("the season follows the calendar", async () => {
  const { season } = await import("../lib/tasks.js");
  assert.equal(season(Date.parse("2026-12-24T04:00:00Z")).id, "pasko");
  assert.equal(season(Date.parse("2027-04-10T04:00:00Z")).id, "tag-init");
  assert.equal(season(Date.parse("2027-08-10T04:00:00Z")).id, "tag-ulan");
  assert.equal(season(Date.parse("2027-02-10T04:00:00Z")).id, "amihan");
});

test("undo takes back today's mango but never a stage or decoration", () => {
  const start = garden(getFamily());
  addEvent("ana", { type: "mood", detail: "😊 Mabuti", byId: "ana" });
  doTask("ana", "tawag", 1);
  const up = garden(getFamily());
  assert.ok(up.decor.length > start.decor.length, "the birds unlock at 80");
  doTask("ana", "tawag", -1);
  const back = garden(getFamily());
  assert.equal(back.today, up.today - 1);
  assert.equal(back.total, up.total);
  assert.deepEqual(back.decor, up.decor);
});
