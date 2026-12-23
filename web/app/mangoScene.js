import {
  BoxGeometry,
  CanvasTexture,
  MeshBasicMaterial,
  PlaneGeometry,
  SRGBColorSpace,
  Vector3,
  Color,
  DirectionalLight,
  Group,
  HemisphereLight,
  InstancedMesh,
  Matrix4,
  Mesh,
  MeshLambertMaterial,
  Object3D,
  OrthographicCamera,
  PCFShadowMap,
  Scene,
  SphereGeometry,
  WebGLRenderer,
} from "three";
import model from "./mango.json";

const stages = ["seed", "sprout", "sapling", "tree", "tree"];
const heights = [3.72, 4.15, 4.68, 5.18, 5.53];
const centers = [0.32, 0.64, 0.88, 1.13, 1.3];
const clamp = (t) => Math.max(0, Math.min(1, t));
const pulse = (t) => Math.sin(clamp(t) * Math.PI);
const pop = (t) => 1 + 2.7 * (t - 1) ** 3 + 1.7 * (t - 1) ** 2;

function shape(kind) {
  if (kind === 4 || kind === 7) {
    const box = new BoxGeometry(2, 2, 2);
    const p = box.attributes.position;
    if (kind === 7) {
      for (let i = 0; i < p.count; i++) if (p.getY(i) > 0) p.setX(i, 0);
      box.computeVertexNormals();
    }
    return box;
  }
  const geometry = new SphereGeometry(1, kind === 2 ? 24 : 12, kind === 2 ? 14 : 8);
  const pos = geometry.attributes.position;
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i),
      y = pos.getY(i),
      z = pos.getZ(i);
    if (kind === 1) pos.setXYZ(i, x * (1 - 0.67 * y * y), y, z + 0.7 * y * y);
    if (kind === 3) pos.setXYZ(i, x * (1 + 0.21 * y) + 0.32 * y * y, y, z * (1 + 0.21 * y));
  }
  if (kind === 1 || kind === 3) geometry.computeVertexNormals();
  return geometry;
}

export function createGarden(canvas) {
  const context = canvas.getContext("webgl2", { antialias: true, alpha: true });
  if (!context) return null;
  const renderer = new WebGLRenderer({ canvas, context, antialias: true, alpha: true });
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = PCFShadowMap;
  const scene = new Scene(),
    camera = new OrthographicCamera(-3, 3, 3, -3, 0.1, 30);
  const sunlight = new DirectionalLight(0xfff3dc, 2.18);
  sunlight.position.set(-4, 7, 4);
  sunlight.castShadow = true;
  Object.assign(sunlight.shadow.camera, { left: -3, right: 3, top: 4, bottom: -3, near: 1, far: 16 });
  sunlight.shadow.normalBias = 0.025;
  sunlight.shadow.radius = 3;
  const rim = new DirectionalLight(0xfff6cf, 1.65);
  rim.position.set(3, 4, -4);
  const island = new Group(),
    plant = new Group();
  scene.add(new HemisphereLight(0xffffff, 0xffdfef, 1.65), sunlight, rim, island);
  island.add(plant);

  const shapes = [0, 1, 2, 3, 4, 5, 6, 7].map(shape);
  const bulb = new MeshBasicMaterial();
  const halo = new MeshBasicMaterial({ transparent: true, opacity: 0.22, depthWrite: false });
  const clay = new MeshLambertMaterial();
  const transform = new Object3D(),
    color = new Color();
  // Batch identical shapes, including all the mangoes, into one draw per shape.
  function batch(parent, parts, count = 1) {
    return shapes.flatMap((geometry, kind) => {
      const subset = parts.filter((p) => p[0] === kind);
      if (!subset.length) return [];
      const mesh = new InstancedMesh(geometry, kind === 5 ? bulb : kind === 6 ? halo : clay, subset.length * count);
      mesh.castShadow = mesh.receiveShadow = kind !== 5 && kind !== 6;
      mesh.frustumCulled = false;
      parent.add(mesh);
      const local = subset.map(([, c, x, y, z, w, h, d, roll, yaw], j) => {
        transform.position.set(x, y, z);
        transform.scale.set(w, h, d);
        transform.rotation.set(0, yaw, roll, "YXZ");
        transform.updateMatrix();
        for (let i = 0; i < count; i++) mesh.setColorAt(i * subset.length + j, color.setHex(c));
        mesh.setMatrixAt(j, transform.matrix);
        return transform.matrix.clone();
      });
      return [{ mesh, local }];
    });
  }
  const sky = new Group();
  scene.add(sky);
  for (const { mesh } of batch(sky, model.clouds)) mesh.castShadow = mesh.receiveShadow = false;
  batch(island, model.island);
  const mangoes = batch(plant, model.mango, 12);
  const matrix = new Matrix4();
  const particles = Array.from({ length: 30 }, (_, i) => {
    const material = new MeshLambertMaterial({
      color: i < 10 ? 0x28baff : [0x8cd738, 0xffbc09, 0x29b575, 0xffe577][i % 4],
    });
    const p = new Mesh(shapes[i < 10 ? 3 : 1], material);
    if (i >= 10 && i % 2) {
      const cross = new Mesh(shapes[1], material);
      cross.rotation.z = Math.PI / 2;
      cross.scale.set(0.23, 3.4, 1);
      p.add(cross);
    }
    scene.add(p);
    return p;
  });
  // Rebuild the small, variable layer only when the garden changes.
  const extras = new Group(),
    branches = new Group();
  island.add(extras);
  plant.add(branches);
  let sign,
    season,
    snapshot,
    flowers = [],
    growing = [],
    birds = [];
  function nameplate(parent, name) {
    const label = document.createElement("canvas");
    label.width = 768;
    label.height = 144;
    const ctx = label.getContext("2d");
    ctx.fillStyle = "#ffe4a3";
    ctx.fillRect(0, 0, 768, 144);
    ctx.fillStyle = "#532d20";
    ctx.font = "bold 94px sans-serif";
    ctx.textAlign = "center";
    ctx.fillText(name, 384, 105, 720);
    const map = new CanvasTexture(label);
    map.colorSpace = SRGBColorSpace;
    sign = new Mesh(new PlaneGeometry(1.71, 0.34), new MeshBasicMaterial({ map }));
    sign.position.set(0, 0.08, 0.067);
    parent.add(sign);
  }
  function clearExtras() {
    for (const group of [extras, branches]) {
      group.traverse((node) => {
        if (node.isInstancedMesh) node.dispose();
      });
      group.clear();
    }
    if (sign) {
      sign.material.map.dispose();
      sign.material.dispose();
      sign.geometry.dispose();
      sign = null;
    }
    birds = [];
    growing = [];
    flowers = [];
  }
  function populate(g, name, animate) {
    clearExtras();
    season = g.season?.id;
    for (const { id } of g.decor ?? []) {
      const reveal = animate && snapshot.decor && !snapshot.decor.some((d) => d.id === id);
      for (const key of id === "ibon" ? ["perch", "maya", "ibon"] : [id]) {
        const spec = model.decor[key];
        if (!spec) continue;
        const group = new Group();
        (spec.parent === "plant" ? branches : extras).add(group);
        group.position.set(...spec.pos);
        batch(group, spec.parts);
        if (key === "bangko") group.rotation.y = -0.36;
        if (key === "bahay-kubo") group.rotation.y = 0.32;
        if (key === "karatula") nameplate(group, name);
        if (key === "parol") {
          if (season === "pasko") batch(group, model.glow);
          if (stage < 3) group.position.set(-0.61, 1.04, 0.26);
          if (stage === 1) group.position.set(-0.37, 0.78, 0.14);
          if (stage < 3) group.scale.setScalar(0.68);
        }
        if (key === "maya" || key === "ibon") birds.push(group);
        if (reveal && key !== "perch") growing.push([group, group.scale.x]);
      }
    }
    if (season === "pasko" || season === "tag-init") {
      const garland = new Group();
      branches.add(garland);
      const s = [0.27, 0.46, 0.7, 1, 1.08][stage];
      garland.scale.setScalar(s);
      garland.position.y = [0.24, 0.26, 0.2, 0, 0][stage];
      batch(garland, season === "pasko" ? model.lights : model.summer);
    }
    const bed = [];
    const old = snapshot?.flowers;
    const entries = g.flowers ?? [];
    // The API's rolling window can stay at 21 when a new flower arrives.
    const shifted =
      old?.length === 21 &&
      entries.length === 21 &&
      entries.some((f, i) => f.day !== old[i].day || f.member !== old[i].member) &&
      old.slice(1).every((f, i) => f.day === entries[i].day && f.member === entries[i].member);
    entries.forEach(({ member, short, day }, i) => {
      const [x, y, z, s] = model.spots[i];
      let hash = 0;
      for (const byte of new TextEncoder().encode(member ?? "")) hash = (hash * 31 + byte) >>> 0;
      const rgb = model.palette[member == null ? 5 : (model.members[member] ?? hash % 5)];
      const fresh = animate && old && (i >= old.length || (shifted && i === 20));
      const parts = fresh ? [] : bed;
      for (const [kind, c, u, v, w, a, b, d, r, h] of model.flower) {
        parts.push([
          kind,
          c < 0 ? rgb : c,
          (fresh ? 0 : x) + u * s,
          (fresh ? 0 : y) + v * s,
          (fresh ? 0 : z) + w * s,
          a * s,
          b * s,
          d * s,
          r,
          h,
        ]);
      }
      if (fresh) {
        const bud = new Group();
        bud.position.set(x, y, z);
        extras.add(bud);
        batch(bud, parts);
        growing.push([bud, 1]);
      }
      flowers.push({
        point: new Vector3(x, y + 0.35 * s, z),
        label: (member == null ? "Kapamilya" : short) + " · " + day,
      });
    });
    batch(extras, bed);
  }
  const rain = new InstancedMesh(
    shapes[0],
    new MeshBasicMaterial({ color: 0x689fc7, transparent: true, opacity: 0.54 }),
    38,
  );
  rain.frustumCulled = false;
  scene.add(rain);
  function weather(time, t) {
    for (const [group, s] of growing) group.scale.setScalar(s * pop(clamp((t - 0.12) / 0.78)));
    if (t >= 1) growing.length = 0;
    birds.forEach((node, i) => {
      const hop = reduced ? 0 : pulse(((time + i * 2.4) % 5.1) / 0.46);
      node.position.y = 1.96 + hop * 0.18;
      node.rotation.z = hop * (i ? -0.12 : 0.12);
    });
    const shower = season === "tag-ulan" && !reduced ? clamp(0.85 + Math.sin(time * 0.6)) : 0;
    if (shower || rain.visible) canvas.parentElement.style.setProperty("--shower", String(shower * 0.27));
    rain.visible = shower > 0;
    if (!rain.visible) return;
    for (let i = 0; i < rain.count; i++) {
      const f = (i * 0.618 + time * 0.59) % 1;
      const s = shower * pulse(f);
      transform.position.set(3.65 * Math.sin(i * 17) - f * 0.6, centers[stage] + 3.4 - 6.5 * f, i % 5 ? -1.5 : 1.9);
      transform.rotation.set(0, 0, -0.13);
      transform.scale.set(0.019 * s, 0.102 * s, 0.019 * s);
      transform.updateMatrix();
      rain.setMatrixAt(i, transform.matrix);
    }
    rain.instanceMatrix.needsUpdate = true;
  }
  let foliage = [],
    stage,
    today,
    start,
    previous,
    level,
    reduced,
    visible = false;
  let frame,
    timer,
    drag,
    angle = 0,
    width,
    height,
    dirty = true;
  function resize() {
    width = canvas.clientWidth;
    height = canvas.clientHeight;
    if (width && height) renderer.setSize(width, height, false);
    request();
  }
  function request() {
    clearTimeout(timer);
    if (visible && frame == null) frame = requestAnimationFrame(draw);
  }
  function draw(now) {
    frame = null;
    if (!visible || !width || !height || stage == null) return;
    const t = (now - start) / 1000;
    const active = t < 1.35;
    const rise = level ? pop(clamp((t - 0.22) / 0.83)) : 1;
    const size = stage === 3 ? 0.87 : 1;
    const bounce = !watering ? 1 : 1 - 0.055 * pulse((t - 0.2) / 0.16) + 0.065 * pulse((t - 0.36) / 0.32);
    const scale = size * (0.68 + 0.32 * rise);
    plant.scale.set(scale / bounce, scale * bounce, scale / bounce);
    plant.rotation.z = reduced ? 0 : 0.021 * Math.sin(now * 0.00155);
    foliage.forEach(({ mesh }) => {
      mesh.rotation.z = !reduced && season === "amihan" ? 0.042 * Math.sin(now * 0.0024) : 0;
    });
    weather(now / 1000, t);
    island.rotation.y = angle;
    const half = Math.max(heights[stage] / 2, (2.26 * height) / width);
    const cloudScale = heights[stage] / 5;
    sky.scale.setScalar(cloudScale);
    sky.position.y = centers[stage] - 0.76 * cloudScale;
    camera.top = half;
    camera.bottom = -half;
    camera.right = (half * width) / height;
    camera.left = -camera.right;
    camera.position.set(0, centers[stage] + 3.45, 9.39);
    camera.lookAt(0, centers[stage], 0);
    camera.updateProjectionMatrix();
    if (dirty || active) updateEffects(t);
    dirty = active;
    renderer.render(scene, camera);
    if (active) request();
    else if (!reduced) timer = setTimeout(request, 65);
  }
  function updateEffects(t) {
    const points = model.fruit[stage];
    for (const { mesh, local } of mangoes) {
      mesh.count = Math.min(today, 12) * local.length;
      for (let i = 0; i < mesh.count / local.length; i++) {
        const s = (i >= previous ? pop(clamp((t - 0.36) / 0.5)) : 1) * (stage < 3 ? 0.87 : 1);
        matrix.makeScale(s, s, s).setPosition(...points[i]);
        local.forEach((m, j) => mesh.setMatrixAt(i * local.length + j, transform.matrix.multiplyMatrices(matrix, m)));
      }
      mesh.instanceMatrix.needsUpdate = true;
    }
    particles.forEach((p, i) => {
      const drop = i < 10;
      const u = drop ? (t - i * 0.035) / 0.48 : (t - 0.22 - (i % 5) * 0.032) / 0.94;
      p.visible = watering && u > 0 && u < 1 && (drop || level);
      if (!p.visible) return;
      const a = i * 2.4;
      const s = pulse(u);
      if (drop) {
        p.position.set(1.28 * Math.sin(a), centers[stage] + 2.32 - 3.42 * u * u, 1.52);
        p.scale.set(0.068 * s, -0.135 * s, 0.068 * s);
        p.rotation.z = 0.13 * Math.sin(a);
      } else {
        p.position.set(
          Math.cos(a) * 3.15 * u,
          centers[stage] + 0.78 + Math.sin(a) * 1.85 * u + 2 * u - 2.5 * u * u,
          1.56,
        );
        p.rotation.set(0, i % 2 ? 0 : 5 * u, i % 2 ? u * 0.6 : a + u * 4);
        p.scale.set(s * (i % 2 ? 0.046 : 0.087), s * 0.19, s * 0.057);
      }
    });
  }
  function update(g, name, quiet) {
    const { stage: nextStage, today: nextToday } = g;
    const key = JSON.stringify([nextStage, nextToday, g.decor, g.flowers, g.season, name, quiet]);
    if (key === snapshot?.key) return;
    canvas.title = "";
    dirty = true;
    const animate = visible && !quiet && today != null;
    const water = animate && (nextToday > today || nextStage > stage);
    start = water ? performance.now() : -Infinity;
    level = animate && nextStage > stage;
    previous = today ?? nextToday;
    today = nextToday;
    reduced = quiet;
    if (stage !== nextStage) {
      stage = nextStage;
      for (const { mesh } of foliage) {
        mesh.removeFromParent();
        mesh.dispose();
      }
      foliage = batch(plant, stage === 4 ? model.tree.concat(model.crown) : model[stages[stage]]);
    }
    populate(g, name, animate);
    snapshot = { key, decor: g.decor, flowers: g.flowers };
    if (growing.length && !water) start = performance.now();
    watering = water;
    request();
  }
  let watering = false;
  const events = new AbortController();
  const listen = (event, fn) => canvas.addEventListener(event, fn, { signal: events.signal });
  function identify(e) {
    const rect = canvas.getBoundingClientRect();
    let nearest = 14;
    canvas.title = "";
    for (const { point, label } of flowers) {
      const v = point.clone().applyMatrix4(island.matrixWorld).project(camera);
      const distance = Math.hypot(
        ((1 + v.x) * width) / 2 + rect.left - e.clientX,
        ((1 - v.y) * height) / 2 + rect.top - e.clientY,
      );
      if (distance < nearest) {
        nearest = distance;
        canvas.title = label;
      }
    }
  }
  listen("click", (e) => {
    identify(e);
    canvas.dispatchEvent(new CustomEvent("flower", { detail: canvas.title }));
  });
  listen("pointerdown", (e) => {
    if (reduced || !e.isPrimary) return;
    drag = { x: e.clientX, angle };
    canvas.setPointerCapture(e.pointerId);
  });
  listen("pointermove", (e) => {
    if (!drag) return identify(e);
    if (!e.isPrimary || reduced) return;
    angle = drag.angle + (e.clientX - drag.x) * 0.016;
    request();
  });
  listen("lostpointercapture", () => {
    drag = null;
  });
  const observer = new ResizeObserver(resize);
  observer.observe(canvas);
  return {
    update,
    show(on) {
      visible = on;
      if (on) request();
      else {
        clearTimeout(timer);
        cancelAnimationFrame(frame);
        frame = null;
        start = -Infinity;
      }
    },
    dispose() {
      this.show(false);
      events.abort();
      observer.disconnect();
      clearExtras();
      rain.material.dispose();
      halo.dispose();
      bulb.dispose();
      scene.traverse((o) => {
        if (o.isInstancedMesh) o.dispose();
      });
      for (const g of shapes) g.dispose();
      particles.forEach((p) => p.material.dispose());
      clay.dispose();
      sunlight.shadow.dispose();
      renderer.dispose();
    },
  };
}
