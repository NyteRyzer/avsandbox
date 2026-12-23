// Gear and costume pieces on a body, ported from scripts/actors/gear.gd and the
// extras in character_model.gd. Two kinds:
// - shells: copies of the body's own triangles, pushed out along their normals
//   and skinned to the same bones (jacket, hood, helmet, armour plates), so
//   they bend exactly with the body and hide the base model's mannequin joints;
// - rigid pieces: small meshes parented to a bone (quiver, hair, eyes, wings),
//   or tracking a hand but kept upright (bow, pistol).
import * as pc from 'playcanvas';
import type { Look } from '../core/roster';
import { MeshBuilder, rgba, type RGBA } from '../world/meshkit';
import { makeCanvas } from '../world/textures';
import type { BodyInstance, BodyMeshInstance } from './body';
import type { BodyPrimitive } from './uvlayout';
import { eyeV, lm } from './costume';

type V = { x: number; y: number; z: number };
const M = 'mixamorig:';

export interface GearSet {
  /** Upright items that follow a hand; call after the pose is applied. */
  update(): void;
  entities: pc.Entity[];
}

// --- skeleton facts in mesh space -----------------------------------------------

interface BindInfo { jointNames: string[]; bind: Map<string, pc.Vec3>; unitsPerM: number }
const bindCache = new WeakMap<object, BindInfo>();

function bindInfo(view: BodyInstance): BindInfo {
  const tpl = view.template;
  let info = bindCache.get(tpl);
  if (info) return info;
  const json = tpl.gltf.json;
  const skin = json.skins![0];
  const ibm = tpl.gltf.accessor(skin.inverseBindMatrices!).data;
  const jointNames = skin.joints.map((j) => json.nodes[j].name ?? '');
  const bind = new Map<string, pc.Vec3>();
  jointNames.forEach((n, k) => {
    const m = new pc.Mat4();
    m.data.set(ibm.subarray(k * 16, k * 16 + 16));
    bind.set(n, m.invert().getTranslation());
  });
  let lo = [Infinity, Infinity, Infinity], hi = [-Infinity, -Infinity, -Infinity];
  for (const p of tpl.layout.primitives) {
    for (let i = 0; i < p.positions.length; i += 3) for (let a = 0; a < 3; a++) {
      lo[a] = Math.min(lo[a], p.positions[i + a]); hi[a] = Math.max(hi[a], p.positions[i + a]);
    }
  }
  const extent = Math.max(hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]);
  info = { jointNames, bind, unitsPerM: extent / 1.8 };
  bindCache.set(tpl, info);
  return info;
}

/** The dominant joint (name) and per-joint weight lookup for a vertex. */
function vertexJoints(p: BodyPrimitive, v: number, names: string[]): { top: string; w: (n: string) => number } {
  let best = 0, bw = -1;
  for (let k = 0; k < 4; k++) if (p.weights[v * 4 + k] > bw) { bw = p.weights[v * 4 + k]; best = k; }
  return {
    top: names[p.joints[v * 4 + best]] ?? '',
    w: (n: string) => { let s = 0; for (let k = 0; k < 4; k++) if (names[p.joints[v * 4 + k]] === n) s += p.weights[v * 4 + k]; return s; },
  };
}

// --- shells -------------------------------------------------------------------

type TriPred = (t: { tops: string[]; w: (n: string) => number; front: boolean; uv: [number, number] }) => boolean;

/** Copies the body triangles `pred` selects, inflated by `inflateM` metres, as a skinned layer. */
function shell(app: pc.Application, view: BodyInstance, pred: TriPred, inflateM: number, material: pc.Material, name: string): pc.Entity | null {
  const info = bindInfo(view);
  const inflate = inflateM * info.unitsPerM;
  let made: pc.Entity | null = null;
  for (const mi of view.meshInstances as BodyMeshInstance[]) {
    const p = mi.prim;
    if (!p || !mi.renderEntity) continue;
    const keep: number[] = [];
    for (let t = 0; t < p.indices.length; t += 3) {
      const vs = [p.indices[t], p.indices[t + 1], p.indices[t + 2]];
      const js = vs.map((v) => vertexJoints(p, v, info.jointNames));
      const uv: [number, number] = [(p.uv1[vs[0] * 2] + p.uv1[vs[1] * 2] + p.uv1[vs[2] * 2]) / 3, (p.uv1[vs[0] * 2 + 1] + p.uv1[vs[1] * 2 + 1] + p.uv1[vs[2] * 2 + 1]) / 3];
      const w = (n: string) => Math.max(...js.map((j) => j.w(n)));
      if (pred({ tops: js.map((j) => j.top), w, front: uv[0] < 0.5, uv })) keep.push(...vs);
    }
    if (keep.length === 0) continue;
    const pos = new Float32Array(p.positions.length);
    for (let i = 0; i < p.positions.length; i++) pos[i] = p.positions[i] + p.normals[i] * inflate;
    const mesh = new pc.Mesh(app.graphicsDevice);
    mesh.setPositions(pos);
    mesh.setNormals(p.normals);
    mesh.setUvs(0, p.uv1);
    mesh.setUvs(1, p.uv1);
    mesh.setVertexStream(pc.SEMANTIC_BLENDINDICES, Uint8Array.from(p.joints), 4, undefined, pc.TYPE_UINT8, false, false);
    mesh.setVertexStream(pc.SEMANTIC_BLENDWEIGHT, p.weights, 4);
    mesh.setIndices(Uint32Array.from(keep));
    mesh.update(pc.PRIMITIVE_TRIANGLES);
    mesh.skin = mi.mesh?.skin ?? null;
    const e = new pc.Entity(name);
    const smi = new pc.MeshInstance(mesh, material);
    smi.skinInstance = mi.skinInstance;
    e.addComponent('render', { meshInstances: [smi], castShadows: false });
    mi.renderEntity.addChild(e);
    made = e;
  }
  return made;
}

/** Removes stray head geometry far from the skull (Michelle's hair buns). */
export function trimHair(view: BodyInstance): number {
  const info = bindInfo(view);
  const head = info.bind.get(M + 'Head'), top = info.bind.get(M + 'HeadTop_End');
  if (!head || !top) return 0;
  const c = new pc.Vec3().lerp(head, top, 0.5);
  const r = head.distance(top) * 0.62;
  let removed = 0;
  for (const mi of view.meshInstances as BodyMeshInstance[]) {
    const p = mi.prim;
    if (!p || !mi.mesh) continue;
    const keep: number[] = [];
    for (let t = 0; t < p.indices.length; t += 3) {
      let far = 0;
      for (let k = 0; k < 3; k++) {
        const v = p.indices[t + k];
        const top3 = vertexJoints(p, v, info.jointNames).top;
        const d = Math.hypot(p.positions[v * 3] - c.x, p.positions[v * 3 + 1] - c.y, p.positions[v * 3 + 2] - c.z);
        if ((top3 === M + 'Head' || top3 === M + 'HeadTop_End') && d > r) far++;
      }
      if (far === 3) removed++;
      else keep.push(p.indices[t], p.indices[t + 1], p.indices[t + 2]);
    }
    if (keep.length !== p.indices.length) {
      mi.mesh.setIndices(Uint32Array.from(keep));
      mi.mesh.update(pc.PRIMITIVE_TRIANGLES);
    }
  }
  return removed;
}

// --- materials ------------------------------------------------------------------

function solid(hex: string, o: { gloss?: number; metal?: number; emissive?: string; normal?: pc.Texture | null; normalUv?: number; map?: pc.Texture; cull?: boolean } = {}): pc.StandardMaterial {
  const m = new pc.StandardMaterial();
  const c = rgba(hex);
  m.diffuse = new pc.Color(c[0], c[1], c[2]);
  m.gloss = o.gloss ?? 0.35;
  m.useMetalness = true;
  m.metalness = o.metal ?? 0;
  if (o.map) { m.diffuseMap = o.map; m.diffuseMapUv = 1; m.diffuse = new pc.Color(1, 1, 1); }
  if (o.normal) { m.normalMap = o.normal; m.normalMapUv = o.normalUv ?? 1; m.bumpiness = 0.6; }
  if (o.emissive) { const e = rgba(o.emissive); m.emissive = new pc.Color(e[0], e[1], e[2]); m.emissiveIntensity = 2.5; }
  if (o.cull === false) m.cull = pc.CULLFACE_NONE;
  m.update();
  return m;
}

function canvasTex(app: pc.Application, c: HTMLCanvasElement): pc.Texture {
  const t = new pc.Texture(app.graphicsDevice, { width: c.width, height: c.height, format: pc.PIXELFORMAT_SRGBA8, mipmaps: true, anisotropy: 4 });
  t.setSource(c);
  return t;
}

// --- rigid and tracked pieces -----------------------------------------------------

const V3 = (x: number, y: number, z: number) => new pc.Vec3(x, y, z);

/** Parents `e` to `bone`, keeping the world transform `e` has now. */
function parentKeepWorld(e: pc.Entity, bone: pc.GraphNode): void {
  const inv = bone.getWorldTransform().clone().invert();
  const lp = inv.transformPoint(e.getPosition());
  const lr = bone.getRotation().clone().invert().mul(e.getRotation());
  const s = bone.getWorldTransform().getScale();
  bone.addChild(e);
  e.setLocalPosition(lp);
  e.setLocalRotation(lr);
  e.setLocalScale(1 / s.x, 1 / s.y, 1 / s.z);
}

function meshEntity(app: pc.Application, mb: MeshBuilder, mat: pc.StandardMaterial, name: string): pc.Entity {
  mat.diffuseVertexColor = true;
  mat.update();
  const e = new pc.Entity(name);
  const mi = new pc.MeshInstance(mb.toMesh(app.graphicsDevice), mat);
  e.addComponent('render', { meshInstances: [mi], castShadows: false });
  return e;
}

function bowMesh(color: RGBA): MeshBuilder {
  const mb = new MeshBuilder();
  const pts: V[] = [];
  const steps = 16;
  for (let i = 0; i <= steps; i++) {
    const t = -1 + (2 * i) / steps;
    pts.push({ x: 0, y: t * 0.62, z: 0.16 * (1 - t * t) - 0.16 + 0.05 * Math.abs(t) ** 6 });
  }
  for (let i = 0; i < steps; i++) {
    const r = Math.abs(i / steps - 0.5) < 0.12 ? 0.016 : 0.011;
    mb.tube(pts[i], pts[i + 1], r, r, color, 6);
  }
  mb.tube({ x: 0, y: -0.07, z: 0 }, { x: 0, y: 0.07, z: 0 }, 0.024, 0.024, rgba('#121212'), 8, true);
  mb.tube(pts[0], pts[steps], 0.003, 0.003, rgba('#e8e0d0'), 4);
  return mb;
}

function pistolMesh(): MeshBuilder {
  const mb = new MeshBuilder();
  const dark = rgba('#26282c');
  mb.box({ x: -0.016, y: -0.01, z: -0.03 }, { x: 0.016, y: 0.035, z: 0.17 }, dark, {});       // slide, barrel along +Z
  mb.box({ x: -0.015, y: -0.11, z: -0.03 }, { x: 0.015, y: -0.005, z: 0.03 }, rgba('#1a1a1c'), {}); // grip
  return mb;
}

function quiverMesh(): MeshBuilder {
  const mb = new MeshBuilder();
  mb.tube({ x: 0, y: -0.3, z: 0 }, { x: 0, y: 0.3, z: 0 }, 0.05, 0.06, rgba('#3a2a1c'), 10, true);
  for (let k = 0; k < 6; k++) {
    const a = (k / 6) * Math.PI * 2;
    const x = Math.cos(a) * 0.028, z = Math.sin(a) * 0.028;
    mb.tube({ x, y: 0.28, z }, { x: x * 1.3, y: 0.42, z: z * 1.3 }, 0.004, 0.004, rgba('#2a2420'), 4);
    mb.box({ x: x * 1.3 - 0.003, y: 0.38, z: z * 1.3 - 0.016 }, { x: x * 1.3 + 0.003, y: 0.45, z: z * 1.3 + 0.016 }, rgba('#e8e2d6'), {});
  }
  return mb;
}

function boltMesh(): MeshBuilder {
  const mb = new MeshBuilder();
  const pts: [number, number][] = [[0, 0], [0.03, 0.05], [0.015, 0.05], [0.05, 0.11], [0.01, 0.06], [0.025, 0.06]];
  const c = rgba('#ffcc22');
  for (let i = 1; i < pts.length - 1; i++) {
    const tri = [pts[0], pts[i], pts[i + 1]];
    const base = mb.pos.length / 3;
    for (const [z, y] of tri) { mb.pos.push(0, y, -z); mb.nor.push(1, 0, 0); mb.uv.push(0, 0); mb.col.push(...c); }
    mb.idx.push(base, base + 1, base + 2);
  }
  return mb;
}

function wingMesh(side: number): MeshBuilder {
  const mb = new MeshBuilder();
  const c = rgba('#120507');
  const root = { x: 0.08 * side, y: 0.05, z: -0.1 };
  const tips = [{ x: 0.55 * side, y: 0.6, z: -0.4 }, { x: 1.05 * side, y: 0.35, z: -0.5 }, { x: 1.15 * side, y: -0.1, z: -0.45 }, { x: 0.8 * side, y: -0.5, z: -0.35 }, { x: 0.3 * side, y: -0.35, z: -0.2 }];
  for (let i = 0; i < tips.length - 1; i++) {
    const base = mb.pos.length / 3;
    for (const p of [root, tips[i], tips[i + 1]]) { mb.pos.push(p.x, p.y, p.z); mb.nor.push(0, 0, -1); mb.uv.push(0, 0); mb.col.push(...c); }
    mb.idx.push(base, base + 1, base + 2);
  }
  for (const t of tips.slice(0, 4)) mb.tube(root, t, 0.018, 0.006, rgba('#1c0a0c'), 5);
  return mb;
}

/** Dresses `view` for `look`: shells, rigid gear and tracked weapons. */
export function attachGear(app: pc.Application, view: BodyInstance, look: Look, normal: pc.Texture | null): GearSet {
  const extras = new Set(look.extras ?? []);
  const entities: pc.Entity[] = [];
  const tracked: { e: pc.Entity; hand: string; fore: string }[] = [];
  const bones = view.bones;
  const bone = (n: string) => bones.get(M + n);
  const bw = (n: string) => bone(n)!.getPosition().clone();
  const add = (e: pc.Entity | null) => { if (e) entities.push(e); };
  const layout = view.template.layout;
  const leather = extras.has('leather');

  // Jacket: torso, sleeves and a short tail over the hips.
  if (extras.has('jacket') || extras.has('coat') || extras.has('coat_short')) {
    const torso = new Set(['Hips', 'Spine', 'Spine1', 'Spine2', 'LeftShoulder', 'RightShoulder', 'LeftArm', 'RightArm', 'LeftForeArm', 'RightForeArm'].map((b) => M + b));
    const long = extras.has('coat');
    const mat = solid(look.coat_color ?? look.suit, { gloss: leather ? 0.42 : 0.2, normal });
    add(shell(app, view, ({ tops, w }) => tops.every((t) => torso.has(t)
      || ((t === M + 'LeftUpLeg' || t === M + 'RightUpLeg') && (long || w(M + 'Hips') > 0.04))), 0.016, mat, 'jacket'));
  }

  // Hood: the back and sides of the head plus the brow, leaving the face open.
  const headTop = layout.landmarks[M + 'HeadTop_End'] ? lm(layout, 'HeadTop_End', true) : null;
  const headU = lm(layout, 'Head', true)[0];
  const ev = eyeV(layout);
  const brow = ev - (0.05 / layout.metresPerV);
  const faceHalf = (0.07 / layout.metresPerV) * (layout.height / layout.width);
  if (extras.has('hood')) {
    const head = new Set([M + 'Head', M + 'HeadTop_End', M + 'Neck']);
    const mat = solid(look.coat_color ?? look.suit, { gloss: 0.22, normal });
    add(shell(app, view, ({ tops, front, uv }) => tops.every((t) => head.has(t))
      && (!front || uv[1] < brow || Math.abs(uv[0] - headU) > faceHalf), 0.03, mat, 'hood'));
  }
  void headTop;

  if (extras.has('helmet')) {
    const c = makeCanvas(256, 128);
    const g = c.getContext('2d')!;
    g.fillStyle = look.accent; g.fillRect(0, 0, 256, 128);
    const ey = ev * 128, eh = (0.03 / layout.metresPerV) * 128;
    g.fillStyle = '#0c0f14'; g.fillRect(headU * 256 - faceHalf * 256 * 1.1, ey - eh, faceHalf * 256 * 2.2, eh * 2);
    const mat = solid('#ffffff', { gloss: 0.6, metal: 0.5, map: canvasTex(app, c) });
    const head = new Set([M + 'Head', M + 'HeadTop_End']);
    add(shell(app, view, ({ tops }) => tops.every((t) => head.has(t)), 0.018, mat, 'helmet'));
  }

  if (extras.has('armor')) {
    const mat = solid(look.accent, { gloss: 0.55, metal: 0.55 });
    const chest = new Set([M + 'Spine1', M + 'Spine2']);
    add(shell(app, view, ({ tops, front }) => front && tops.every((t) => chest.has(t)), 0.022, mat, 'chestplate'));
    add(shell(app, view, ({ tops, w }) => tops.every((t) => t.endsWith('Shoulder') || (t.endsWith('Arm') && !t.endsWith('ForeArm')))
      && (w(M + 'LeftShoulder') > 0.12 || w(M + 'RightShoulder') > 0.12 || tops.every((t) => t.endsWith('Shoulder'))), 0.026, mat, 'pauldrons'));
    add(shell(app, view, ({ tops, front }) => front && tops.every((t) => t === M + 'LeftLeg' || t === M + 'RightLeg'), 0.018, mat, 'shins'));
  }

  // Rigid pieces are placed in the bind pose (the body is untransformed now).
  const s = view.height / 1.85;
  if (look.back === 'quiver' && bone('Spine2')) {
    const e = meshEntity(app, quiverMesh(), solid('#ffffff', { gloss: 0.3 }), 'quiver');
    const sp = bw('Spine2');
    e.setPosition(sp.x - 0.02 * s, sp.y - 0.02 * s, sp.z - 0.15 * s);
    e.setEulerAngles(0, 0, 22);
    e.setLocalScale(s, s, s);
    parentKeepWorld(e, bone('Spine2')!);
    add(e);
  }

  if (look.hair_style === 'long' && !extras.has('hood') && !extras.has('helmet') && bone('Head')) {
    const mb = new MeshBuilder();
    const hc = rgba(look.hair);
    mb.box({ x: -0.085, y: -0.26, z: -0.03 }, { x: 0.085, y: 0.1, z: 0.025 }, hc, {});
    mb.sphere({ x: 0, y: 0.1, z: 0 }, 0.09, hc, 0.9);
    const e = meshEntity(app, mb, solid('#ffffff', { gloss: 0.3 }), 'hair');
    const h = bw('Head');
    e.setPosition(h.x, h.y + 0.02 * s, h.z - 0.075 * s);
    e.setLocalScale(s, s, s);
    parentKeepWorld(e, bone('Head')!);
    add(e);
  }

  const glow = look.eye_glow ?? (extras.has('glow_eyes') ? '#9ad8ff' : extras.has('glow_eyes_red') ? '#ff2a3a' : null);
  if (glow && bone('Head')) {
    const h = bw('Head');
    for (const side of [-1, 1]) {
      const mb = new MeshBuilder();
      mb.sphere({ x: 0, y: 0, z: 0 }, 0.016, rgba(glow), 0.6);
      const e = meshEntity(app, mb, solid(glow, { emissive: glow }), 'eye');
      e.setPosition(h.x + side * 0.034 * s, h.y + 0.085 * s, h.z + 0.085 * s);
      e.setLocalScale(s, s, s);
      parentKeepWorld(e, bone('Head')!);
      add(e);
    }
  }

  if (extras.has('bolt_wings') && bone('Head')) {
    const h = bw('Head');
    for (const side of [-1, 1]) {
      const e = meshEntity(app, boltMesh(), solid('#ffcc22', { emissive: '#ffcc22', cull: false }), 'bolt_wing');
      e.setPosition(h.x + side * 0.088 * s, h.y + 0.07 * s, h.z - 0.01 * s);
      e.setLocalScale(s, s, s);
      parentKeepWorld(e, bone('Head')!);
      add(e);
    }
  }

  if (extras.has('wings') && bone('Spine2')) {
    const sp = bw('Spine2');
    for (const side of [-1, 1]) {
      const e = meshEntity(app, wingMesh(side), solid('#120507', { gloss: 0.15, cull: false }), 'wing');
      e.setPosition(sp.x, sp.y, sp.z);
      e.setLocalScale(s, s, s);
      parentKeepWorld(e, bone('Spine2')!);
      add(e);
    }
  }

  // Hand-held weapons follow the fist but stay upright.
  for (const [hand, kind] of [['Left', look.gear?.left], ['Right', look.gear?.right]] as const) {
    if (!kind || !bone(hand + 'Hand')) continue;
    let e: pc.Entity | null = null;
    if (kind === 'bow') e = meshEntity(app, bowMesh(rgba('#2b2420')), solid('#ffffff', { gloss: 0.35 }), 'bow');
    else if (kind === 'pistol') e = meshEntity(app, pistolMesh(), solid('#ffffff', { gloss: 0.5, metal: 0.4 }), 'pistol');
    if (!e) continue;
    e.setLocalScale(s, s, s);
    app.root.addChild(e);
    tracked.push({ e, hand: hand + 'Hand', fore: hand + 'ForeArm' });
    add(e);
  }

  const tmp = new pc.Vec3();
  return {
    entities,
    update() {
      const rot = view.entity.getRotation();
      for (const t of tracked) {
        const h = bone(t.hand)!.getPosition(), f = bone(t.fore)!.getPosition();
        tmp.sub2(h, f).normalize().mulScalar(0.075 * s).add(h);
        t.e.setPosition(tmp);
        t.e.setRotation(rot);
      }
    },
  };
}

export { V3 };
