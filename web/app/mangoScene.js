import {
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

  const shapes = [0, 1, 2, 3].map(shape);
  const clay = new MeshLambertMaterial();
  const transform = new Object3D(),
    color = new Color();
  // Batch identical shapes, including all the mangoes, into one draw per shape.
  function batch(parent, parts, count = 1) {
    return shapes.flatMap((geometry, kind) => {
      const subset = parts.filter((p) => p[0] === kind);
      if (!subset.length) return [];
      const mesh = new InstancedMesh(geometry, clay, subset.length * count);
      mesh.castShadow = mesh.receiveShadow = true;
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
    const bounce = 1 - 0.055 * pulse((t - 0.2) / 0.16) + 0.065 * pulse((t - 0.36) / 0.32);
    const scale = size * (0.68 + 0.32 * rise);
    plant.scale.set(scale / bounce, scale * bounce, scale / bounce);
    plant.rotation.z = reduced ? 0 : 0.021 * Math.sin(now * 0.00155);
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
      p.visible = u > 0 && u < 1 && (drop || level);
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
  function update(nextStage, nextToday, quiet) {
    if (stage === nextStage && today === nextToday && reduced === quiet) return;
    dirty = true;
    const animate = visible && !quiet && today != null && (nextToday > today || nextStage > stage);
    start = animate ? performance.now() : -Infinity;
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
    request();
  }
  const events = new AbortController();
  const listen = (event, fn) => canvas.addEventListener(event, fn, { signal: events.signal });
  listen("pointerdown", (e) => {
    if (reduced || !e.isPrimary) return;
    drag = { x: e.clientX, angle };
    canvas.setPointerCapture(e.pointerId);
  });
  listen("pointermove", (e) => {
    if (!drag || !e.isPrimary || reduced) return;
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
