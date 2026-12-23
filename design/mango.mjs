// Run node design/mango.mjs to regenerate the shared SceneKit / Three.js model.
// Each part is [shape, sRGB, center xyz, radii xyz, roll, yaw]. Y is up.
import { writeFileSync } from "node:fs";
const { sin, cos, PI } = Math;
const clouds = [],
  glint = [],
  island = [],
  seed = [],
  sprout = [],
  sapling = [],
  tree = [],
  crown = [],
  mango = [];
let parts = island;
function oval(color, x, y, z, w, h, d, roll = 0, yaw = 0, shape = 0) {
  parts.push([shape, color, x, y, z, w, h, d, roll, yaw]);
}
function leaf(color, x, y, z, length, width, roll, yaw = 0) {
  oval(color, x, y, z, width, length, width * 0.39, roll, yaw, 1);
}
function twig(color, x, y, z, dx, dy, dz, r) {
  oval(
    color,
    x + dx / 2,
    y + dy / 2,
    z + dz / 2,
    r,
    Math.hypot(dx, dy, dz) * 0.58,
    r,
    -Math.atan2(Math.hypot(dx, dz), dy),
    Math.atan2(-dz, dx),
  );
}
function pair(x, y, z, s, yaw = 0) {
  leaf(0x67c743, x - 0.23 * s * cos(yaw), y + 0.13 * s, z + 0.23 * s * sin(yaw), 0.32 * s, 0.14 * s, 1.06, yaw);
  leaf(0xa6df46, x + 0.17 * s * cos(yaw), y + 0.21 * s, z - 0.17 * s * sin(yaw), 0.3 * s, 0.125 * s, -0.68, yaw);
}
// Cloud banks sit behind the tree and stay still while the island turns.
parts = clouds;
for (const [x, y, s] of [
  [-2.62, 1.08, 0.81],
  [2.7, 0.83, 0.66],
]) {
  oval(0xecf7ff, x, y, -2.5, 0.89 * s, 0.163 * s, 0.269 * s);
  oval(0xecf7ff, x - 0.14 * s, y + 0.16 * s, -2.55, 0.37 * s, 0.34 * s, 0.36 * s);
  oval(0xecf7ff, x + 0.32 * s, y + 0.09 * s, -2.5, 0.29 * s, 0.24 * s, 0.26 * s);
  oval(0xecf7ff, x - 0.52 * s, y + 0.07 * s, -2.47, 0.22 * s, 0.18 * s, 0.16 * s);
}
parts = glint;
leaf(0xffcf40, 0, 0, 0, 1, 0.24, 0);
leaf(0xffcf40, 0, 0, 0, 0.8, 0.24, PI / 2);
parts = island;
// A floating slice of earth with a mossy lip and a little flower garden.
oval(0x97533d, 0, -0.42, 0, 1.51, 0.5, 1.51, 0, 0, 2);
oval(0xd18250, 0, -0.3, 0, 1.65, 0.4, 1.65, 0, 0, 2);
oval(0x378d50, 0, -0.17, 0, 1.76, 0.32, 1.76, 0, 0, 2);
oval(0x95ce49, 0, -0.075, 0, 1.77, 0.285, 1.77, 0, 0, 2);
oval(0x699b3c, 0.06, 0.185, 0.03, 1.04, 0.046, 0.86, 0, 0, 2);
oval(0x83482f, 0, 0.2, 0, 0.69, 0.072, 0.59, 0, 0, 2);
for (let i = 0; i < 26; i++) {
  const a = (i * 2 * PI) / 26;
  oval(
    i % 3 ? 0x83c845 : 0x9ad44b,
    1.55 * sin(a),
    -0.04 + 0.045 * cos(i * 5),
    1.55 * cos(a),
    0.25,
    0.15 + 0.05 * sin(i * 4),
    0.235,
    0,
    a,
  );
  if (i % 3 === 1) oval(0xefaa6a, 1.45 * sin(a), -0.53, 1.45 * cos(a), 0.08, 0.045, 0.075, 0.4, a);
}
for (const [x, z, s] of [
  [-1.36, 0.4, 0.48],
  [1.37, 0.28, 0.6],
  [-0.53, -1.14, 0.86],
  [1.22, -0.54, 0.9],
  [-1.38, -0.45, 0.65],
]) {
  pair(x, 0.12, z, s);
  leaf(0x188651, x, 0.15 + 0.25 * s, z - 0.075, 0.35 * s, 0.14 * s, 0.13, 0.4);
}
function daisy(x, y, z, s, c) {
  twig(0x348940, x, 0.12, z, 0, y - 0.12, 0, 0.024);
  for (let i = 0; i < 5; i++) {
    const a = (i * 2 * PI) / 5;
    oval(c, x - 0.074 * s * sin(a), y + 0.074 * s * cos(a), z, 0.053 * s, 0.079 * s, 0.046 * s, a);
  }
  oval(0xffb116, x, y, z + 0.045 * s, 0.066 * s, 0.066 * s, 0.056 * s);
}
for (const [x, z, s] of [
  [-0.65, 1.32, 0.14],
  [0.5, 1.39, 0.1],
  [0.28, 1.46, 0.067],
  [-1.45, 0.09, 0.16],
  [1.52, -0.3, 0.13],
  [-0.7, -1.29, 0.14],
]) {
  oval(0xfbe7bb, x, 0.138, z, s, s * 0.77, s * 0.87);
}
parts = seed;
oval(0xbb5930, 0, 0.49, 0, 0.49, 0.31, 0.33, -0.37);
oval(0xf59e4a, 0, 0.54, 0.01, 0.48, 0.29, 0.33, -0.37);
oval(0xffd48c, -0.13, 0.75, 0.16, 0.19, 0.04, 0.084, -0.37);
twig(0x4b9938, -0.2, 0.75, 0, -0.08, 0.33, 0, 0.052);
pair(-0.28, 1.03, 0, 0.78);
parts = sprout;
twig(0x408536, 0, 0.17, 0, 0.09, 0.83, 0, 0.092);
twig(0x65a938, 0.08, 0.91, 0, -0.16, 0.72, 0, 0.071);
pair(0.05, 0.93, 0, 1.44, 0.36);
pair(-0.08, 1.5, 0, 1.95, -0.21);
parts = sapling;
twig(0x93532a, 0, 0.1, 0, -0.09, 1.28, 0, 0.14);
twig(0x946435, -0.09, 1.12, 0, 0.18, 0.96, 0, 0.094);
for (const [x, y, z, dx, dy, dz] of [
  [0, 0.69, 0, -0.73, 0.56, 0.05],
  [-0.05, 1, 0, 0.78, 0.39, -0.05],
  [0, 1.35, 0, -0.4, 0.41, -0.47],
]) {
  twig(0x92612e, x, y, z, dx, dy, dz, 0.067);
  pair(x + dx, y + dy, z + dz, 1.22, dx);
}
pair(0.07, 2, 0, 1.12);
function tuft(x, y, z, s, color, bright) {
  oval(color, x, y, z, s, 0.84 * s, 0.92 * s, 0, 0, 2);
  oval(color, x - 0.55 * s, y - 0.18 * s, z + 0.19 * s, 0.62 * s, 0.52 * s, 0.57 * s);
  oval(color, x + 0.56 * s, y - 0.24 * s, z + 0.2 * s, 0.58 * s, 0.55 * s, 0.53 * s);
  oval(bright, x + 0.26 * s, y + 0.4 * s, z + 0.18 * s, 0.65 * s, 0.59 * s, 0.65 * s);
  leaf(bright, x - 0.46 * s, y + 0.35 * s, z + 0.74 * s, 0.39 * s, 0.18 * s, -0.8, -0.4);
  leaf(bright, x - 0.08 * s, y + 0.51 * s, z + 0.77 * s, 0.34 * s, 0.16 * s, 0.49);
}
tuft(-0.72, 1.49, 0, 0.46, 0x188950, 0x54ba44);
tuft(0.71, 1.64, -0.05, 0.49, 0x218c48, 0x76c841);
tuft(-0.07, 2.14, 0, 0.59, 0x36aa4d, 0x8bd640);
parts = tree;
twig(0x89432a, 0, 0.07, 0, -0.11, 1.59, 0, 0.238);
twig(0xaa5a31, -0.12, 1.04, 0, 0.34, 1.53, -0.08, 0.166);
for (let i = 0; i < 5; i++) twig(0x9c512a, 0, 0.61, 0, 0.42 * sin(i * 1.257), -0.4, 0.42 * cos(i * 1.257), 0.109);
for (const side of [-1, 1]) {
  twig(0x964824, -0.06, 0.82, 0, side * 0.84, 0.74, 0.04, 0.132);
  twig(0xb76836, side * 0.68, 1.4, 0.04, side * 0.19, 0.77, 0.02, 0.104);
}
tuft(0, 2.02, -0.51, 0.86, 0x126645, 0x268b48);
tuft(-0.86, 1.99, 0, 0.71, 0x147d4c, 0x4abb51);
tuft(0.86, 2.11, -0.06, 0.74, 0x17864b, 0x60c441);
tuft(-0.14, 2.54, 0.15, 0.83, 0x249c50, 0x76c943);
tuft(0.28, 1.98, 0.58, 0.52, 0x168449, 0x47af3f);
pair(-0.12, 3.21, 0, 0.72);
parts = crown;
tuft(-1.29, 2.36, -0.17, 0.54, 0x238e48, 0x6bbf40);
tuft(1.32, 1.95, 0.02, 0.57, 0x197a46, 0x53aa3a);
tuft(0.74, 2.78, -0.02, 0.66, 0x269e4b, 0x88d642);
tuft(-0.53, 2.85, -0.12, 0.71, 0x37a647, 0x91d944);
tuft(-0.69, 1.99, 0.64, 0.53, 0x18884b, 0x49b944);
pair(-0.56, 3.41, 0, 0.78);
parts = mango;
oval(0xffae08, 0, 0, 0, 0.167, 0.225, 0.154, -0.29, 0, 3);
oval(0xfff5ad, -0.066, 0.089, 0.124, 0.032, 0.059, 0.019, -0.33);
twig(0x704321, -0.036, 0.17, 0, -0.05, 0.17, 0, 0.022);
leaf(0xb8df32, 0.041, 0.211, 0.058, 0.131, 0.059, 1.12);
const hanging = [
  [
    [-0.78, 1.39, 0.51],
    [0.79, 1.56, 0.49],
    [0.03, 2.12, 0.6],
    [-0.42, 1.87, 0.54],
    [0.38, 1.39, 0.44],
    [-0.43, 1.16, 0.34],
    [0.49, 2.23, 0.35],
  ],
  [
    [-1.04, 1.81, 0.76],
    [0.93, 1.87, 0.73],
    [0.16, 1.82, 1.13],
    [-0.39, 2.42, 0.97],
    [0.54, 2.49, 0.82],
    [-1.33, 2.11, 0.49],
    [1.37, 2.21, 0.48],
    [-0.04, 2.96, 0.83],
    [-0.39, 1.59, 0.77],
    [0.74, 1.46, 0.82],
    [-0.92, 2.49, 0.58],
    [1, 2.69, 0.53],
  ],
];
// Young trees carry a few fruit. The rest sit in a crescent on the grass.
const fruit = [[], [], ...hanging, [...hanging[1].map((p) => [...p])]];
for (const i of [0, 3, 8, 10]) fruit[4][i][2] += 0.4;
for (const i of [4, 11]) fruit[4][i][2] += 0.18;
for (const points of fruit) {
  for (const i of [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, 6]) {
    if (points.length === 12) break;
    points.push([1.13 * sin(i * 0.48), 0.41, 1.13 * cos(i * 0.48)]);
  }
}
// Local origins double as pivots for the short unlock animation. Shape 4 is
// sawn wood, 5 is lit glass, 6 is its translucent bloom, 7 a triangular prism. Units are radii.
const decor = {},
  flower = [],
  lights = [],
  summer = [],
  glow = [];
function piece(key, pos, parent = "island") {
  parts = [];
  decor[key] = { pos, parent, parts };
}
function plank(c, x, y, z, w, h, d, roll = 0, yaw = 0) {
  oval(c, x, y, z, w, h, d, roll, yaw, 4);
}
const wood = 0x81412b,
  bamboo = 0xe99643,
  straw = 0xffc763;
piece("bangko", [0.91, 0.14, 0.51]);
for (const x of [-0.32, 0.32]) {
  plank(wood, x, 0.24, -0.12, 0.037, 0.29, 0.036);
  plank(wood, x, 0.09, 0.12, 0.037, 0.13, 0.036);
}
for (let i = 0; i < 3; i++) plank(i % 2 ? bamboo : straw, 0, 0.22, i * 0.12 - 0.1, 0.45, 0.035, 0.052);
for (const y of [0.36, 0.5]) plank(bamboo, 0, y, -0.075, 0.46, 0.056, 0.026);

piece("bahay-kubo", [-1.23, 0.1, 0.22]);
for (const x of [-0.3, 0.3]) for (const z of [-0.23, 0.23]) plank(wood, x, 0.12, z, 0.035, 0.15, 0.035);
plank(wood, 0, 0.23, 0, 0.4, 0.036, 0.34);
plank(straw, 0, 0.46, 0, 0.35, 0.2, 0.26);
plank(wood, 0.12, 0.44, 0.265, 0.095, 0.18, 0.01);
plank(0x61332a, -0.15, 0.47, 0.265, 0.105, 0.087, 0.012);
for (const x of [-0.19, -0.11]) plank(bamboo, x, 0.47, 0.28, 0.012, 0.095, 0.01);
for (let i = 0; i < 3; i++) plank(bamboo, 0.12, 0.19 - i * 0.07, 0.36 + i * 0.07, 0.134, 0.028, 0.05);
for (const side of [-1, 1]) {
  plank(0xbb612b, side * 0.24, 0.81, 0, 0.336, 0.058, 0.4, -side * 0.68);
  for (let i = 0; i < 8; i++) {
    oval(i % 2 ? 0xe89832 : 0xf5b442, side * 0.247, 0.846, i * 0.103 - 0.36, 0.37, 0.067, 0.073, -side * 0.68);
  }
}
plank(wood, 0, 1.04, 0, 0.055, 0.045, 0.45);

piece("karatula", [0, -0.18, 1.72]);
for (const x of [-0.53, 0.53]) plank(wood, x, 0.04, -0.08, 0.05, 0.25, 0.05);
plank(wood, 0, 0.08, 0, 0.91, 0.221, 0.052);
plank(0xffdf95, 0, 0.08, 0.052, 0.875, 0.185, 0.012);

// Extend two flowering boughs out of the crown so both little birds
// have clear silhouettes even on the mature tree.
piece("perch", [0, 0, 0], "plant");
for (const side of [-1, 1]) {
  twig(wood, side * 1.12, 1.75, 0, side * 0.8, 0.15, 0.47, 0.06);
  twig(wood, side * 1.82, 1.88, 0.41, side * 0.37, 0.13, 0.08, 0.037);
  pair(side * 2.15, 1.97, 0.47, 0.39);
  piece(side < 0 ? "maya" : "ibon", [side * 1.96, 1.96, 0.46], "plant");
  const feathers = side < 0 ? 0xff6841 : 0x148edc;
  oval(feathers, 0, 0.16, 0, 0.197, 0.164, 0.15);
  oval(0xffedbe, -side * 0.045, 0.131, 0.07, 0.153, 0.126, 0.098);
  oval(feathers, -side * 0.072, 0.302, 0, 0.159, 0.149, 0.146);
  oval(0x241d33, -side * 0.124, 0.326, 0.132, 0.034, 0.04, 0.022);
  leaf(0xffb019, -side * 0.226, 0.28, 0.045, 0.089, 0.051, -side * 1.52);
  oval(side < 0 ? 0xbd3535 : 0x194eac, side * 0.105, 0.173, 0.128, 0.118, 0.079, 0.065, side * 0.51);
  leaf(feathers, side * 0.21, 0.19, -0.025, 0.145, 0.064, -side * 0.99);
  parts = decor.perch.parts;
}

// Five pointed lantern, gold capiz panes and twin trailing ribbons.
piece("parol", [-0.56, 1.29, 0.84], "plant");
twig(wood, 0, 0.02, 0, 0, 0.5, -0.35, 0.024);
for (let i = 0; i < 5; i++) {
  const a = (2 * PI * i) / 5;
  for (const [r, w, h, z, c] of [
    [0.148, 0.116, 0.212, 0, 0xef303a],
    [0.138, 0.074, 0.159, 0.057, 0xffcb31],
  ]) {
    oval(c, -r * sin(a), r * cos(a), z, w * 1.65, h, 0.037, a, 0, 7);
  }
}
for (const side of [-1, 1]) {
  leaf(0xf24235, side * 0.19, -0.381, 0, 0.164, 0.069, side * 0.15);
  oval(0xffac11, side * 0.19, -0.279, 0, 0.063, 0.059, 0.052);
}
oval(0xfff2ac, 0, 0, 0.105, 0.132, 0.132, 0.064);
parts = glow;
oval(0xfff79f, 0, 0, 0.115, 0.136, 0.136, 0.072, 0, 0, 5);
for (const r of [0.29, 0.4, 0.52]) oval(0xffb22c, 0, 0, 0.1, r, r, r, 0, 0, 6);

parts = lights;
let last;
for (let i = 0; i <= 28; i++) {
  const a = (i * PI) / 14;
  const x = 1.48 * sin(a),
    y = 2.54 - 0.19 * cos(4 * a) + 0.12 * sin(a) + 0.23 * Math.min(0, cos(a)),
    z = 1.13 * cos(a);
  if (last) twig(0x386035, ...last, x - last[0], y - last[1], z - last[2], 0.016);
  last = [x, y, z];
  if (i === 28) break;
  oval(i % 2 ? 0xfffbd2 : 0xffcb3b, x, y, z, 0.061, 0.071, 0.061, 0, 0, 5);
  oval(0xffc543, x, y, z, 0.137, 0.137, 0.137, 0, 0, 6);
}
parts = summer;
for (const [x, y, z] of [
  [-1.21, 2.62, 0.91],
  [0.76, 2.17, 1.03],
  [0.19, 2.8, 0.99],
  [-0.58, 2.97, 0.82],
  [1.21, 2.57, 0.74],
]) {
  for (const [kind, c, u, v, w, h, l, d, r, a] of mango)
    oval(kind === 3 ? 0xff9000 : c, x + u, y + v, z + w, h * 1.07, l * 1.07, d * 1.07, r, a, kind);
  for (let i = 0; i < 5; i++)
    oval(0xfff9c5, x + 0.19 + 0.087 * sin(1.257 * i), y + 0.23 + 0.087 * cos(1.257 * i), z, 0.049, 0.059, 0.04);
}
parts = flower;
daisy(0, 0.35, 0, 1, -1);
const palette = [0xff5065, 0xaf78ff, 0x55cbff, 0xff91d1, 0xffa32c, 0xfffbe6];
const spots = [0, -3, 3, -1, 1, -2, 2, -4, 4, -5, 5, -6, 6, -8, 8, -10, 10, -7, 7, -9, 9].map((i) => {
  const a = (i * 2 * PI) / 21;
  return [1.54 * sin(a), 0.045 * cos(i * 4), 1.54 * cos(a), 0.93 + 0.09 * sin(i * 5)];
});
const members = { lola: 0, ana: 1, lolo: 2, tita: 3 };
const model = {
  members,
  decor,
  glow,
  lights,
  summer,
  flower,
  palette,
  spots,
  clouds,
  glint,
  island,
  seed,
  sprout,
  sapling,
  tree,
  crown,
  mango,
  fruit,
};
writeFileSync(
  new URL("../web/app/mango.json", import.meta.url),
  JSON.stringify(model, (_, v) => (typeof v === "number" ? +v.toFixed(4) : v)) + "\n",
);
