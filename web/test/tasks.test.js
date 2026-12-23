import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";
import { addEvent, doTask, getFamily, getMember, reset, setTaskOff } from "../lib/store.js";
import { ALBUM, garden, routine } from "../lib/tasks.js";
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

test("doing a task waters the tree, undoing takes it back, and extra taps don't count", () => {
  const before = garden(getFamily()).total;
  doTask("lola", "bp", 1); doTask("lola", "bp", 1);
  assert.equal(garden(getFamily()).total, before + 1);
  doTask("lola", "bp", -1);
  assert.equal(garden(getFamily()).total, before);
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
