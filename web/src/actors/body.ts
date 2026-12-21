// Base bodies: which rigged model a character uses and how its bones are scaled,
// plus loading them in the browser with the costume UV set added.
import * as pc from 'playcanvas';
import { parseGlb, type Gltf } from './gltf';
import { Skeleton, Retargeter, clipFrom, sampleClip, HIPS, type Clip, type Pose } from './skeleton';
import { projectionLayout, type BodyPrimitive, type UvLayout } from './uvlayout';

export type BodyKind = 'male' | 'female' | 'soldier';
export type BoneScales = Record<string, number>;

export const BODY_FILES: Record<BodyKind, string> = {
  male: 'models/bodies/Xbot.glb',
  female: 'models/bodies/Michelle.glb',
  soldier: 'models/bodies/Soldier.glb',
};

const M = 'mixamorig:';
const both = (part: string, v: number): BoneScales => ({ [M + 'Left' + part]: v, [M + 'Right' + part]: v });

/** The body and bone scaling for a roster look's `build` (and `scale`). */
export function buildFor(look: { build?: string; scale?: number }): { body: BodyKind; scales: BoneScales; scale: number } {
  const scale = look.scale ?? 1;
  switch (look.build) {
    case 'female':
      // The base body, slimmer: Michelle's cartoon head and hair buns don't dress well.
      return { body: 'male', scales: { ...both('Shoulder', 0.9), [M + 'Neck']: 0.93 }, scale: scale * 0.95 };
    case 'bulky':
      return { body: 'male', scales: { ...both('Shoulder', 1.15), [M + 'Spine1']: 1.15, [M + 'Spine2']: 1.15 }, scale };
    case 'armored':
      return { body: 'soldier', scales: both('Shoulder', 1.08), scale };
    case 'gorilla':
      return {
        body: 'male',
        scales: { ...both('Shoulder', 1.35), ...both('Arm', 1.35), [M + 'Spine1']: 1.2, [M + 'Spine2']: 1.2, ...both('UpLeg', 0.85) },
        scale,
      };
    default:
      return { body: 'male', scales: {}, scale };
  }
}

// --- Runtime (browser) ------------------------------------------------------


export type LocoClip = 'idle' | 'walk' | 'run';

export interface BodyTemplate {
  kind: BodyKind;
  asset: pc.Asset;
  gltf: Gltf;
  skeleton: Skeleton;
  layout: UvLayout;
  retarget: Retargeter;
  /** Original model texture per material name, used as a detail layer. */
  detail: Map<string, pc.Texture | null>;
  restHeight: number;
  /** Degrees about +Y that turn this rig to face +Z. */
  facingYaw: number;
}

/** A body mesh instance, tagged with the layout primitive it was built from. */
export type BodyMeshInstance = pc.MeshInstance & { primMaterial?: string; prim?: BodyPrimitive; renderEntity?: pc.Entity };

export interface BodyInstance {
  entity: pc.Entity;
  model: pc.Entity;
  bones: Map<string, pc.GraphNode>;
  meshInstances: pc.MeshInstance[];
  template: BodyTemplate;
  height: number;
}

let sourceClips: Promise<{ skeleton: Skeleton; clips: Map<LocoClip, Clip> }> | null = null;
const templates = new Map<string, Promise<BodyTemplate>>();

async function fetchGlb(url: string): Promise<Gltf> {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`${url}: HTTP ${res.status}`);
  return parseGlb(await res.arrayBuffer());
}

/** The Xbot locomotion clips every body shares (through retargeting). */
export function locomotionClips(): Promise<{ skeleton: Skeleton; clips: Map<LocoClip, Clip> }> {
  sourceClips ??= fetchGlb(BODY_FILES.male).then((g) => ({
    skeleton: new Skeleton(g),
    clips: new Map<LocoClip, Clip>((['idle', 'walk', 'run'] as const).map((n) => [n, clipFrom(g, n)])),
  }));
  return sourceClips;
}

function loadContainer(app: pc.Application, url: string): Promise<pc.Asset> {
  return new Promise((resolve, reject) => {
    app.assets.loadFromUrl(url, 'container', (err, asset) => (err || !asset ? reject(err ?? new Error(url)) : resolve(asset)));
  });
}

export function loadBody(app: pc.Application, kind: BodyKind): Promise<BodyTemplate> {
  return loadBodyUrl(app, BODY_FILES[kind], kind);
}

/** Loads any Mixamo-rigged glb as a body (the base bodies, or a drop-in character model). */
export function loadBodyUrl(app: pc.Application, url: string, kind: BodyKind): Promise<BodyTemplate> {
  let p = templates.get(url);
  if (!p) {
    p = (async () => {
      const [gltf, asset, src] = await Promise.all([fetchGlb(url), loadContainer(app, url), locomotionClips()]);
      const skeleton = new Skeleton(gltf);
      const head = skeleton.restWorld[skeleton.index.get('mixamorig:Head')!].getTranslation().y;
      const detail = new Map<string, pc.Texture | null>();
      const res = asset.resource as pc.ContainerResource;
      for (const m of res.materials as pc.Asset[]) {
        const mat = m.resource as pc.StandardMaterial;
        detail.set(mat.name, mat.diffuseMap ?? null);
      }
      return {
        kind, asset, gltf, skeleton, layout: projectionLayout(gltf), retarget: new Retargeter(src.skeleton, skeleton),
        detail, restHeight: head / 0.885, facingYaw: facingYaw(skeleton),
      };
    })();
    templates.set(url, p);
  }
  return p;
}

/** How far a rig must turn about +Y so its left arm points along +X (facing +Z). */
export function facingYaw(s: Skeleton): number {
  const w = s.worldPositions(new Map());
  const l = w.get('mixamorig:LeftArm')!, r = w.get('mixamorig:RightArm')!;
  return (Math.atan2(l.z - r.z, l.x - r.x) * 180) / Math.PI;
}

const BLEND_SEMANTICS = { joints: pc.SEMANTIC_BLENDINDICES, weights: pc.SEMANTIC_BLENDWEIGHT };

/** A fresh body: the model's meshes rebuilt with the costume UV set in uv1. */
export function instantiate(app: pc.Application, tpl: BodyTemplate, scales: BoneScales, height = 1.85): BodyInstance {
  const res = tpl.asset.resource as pc.ContainerResource;
  const model = res.instantiateRenderEntity();
  const entity = new pc.Entity('body');
  // Some rigs face -Z in their file (Soldier); turn them to face +Z like Xbot.
  const pivot = new pc.Entity('pivot');
  pivot.setLocalEulerAngles(0, tpl.facingYaw, 0);
  entity.addChild(pivot);
  pivot.addChild(model);
  const meshInstances: pc.MeshInstance[] = [];
  const byNode = new Map<string, number>();
  model.findComponents('render').forEach((rc) => {
    const r = rc as pc.RenderComponent;
    const name = r.entity.name;
    r.meshInstances.forEach((mi) => {
      const k = byNode.get(name) ?? 0;
      byNode.set(name, k + 1);
      const prim = tpl.layout.primitives.filter((p) => p.node === name)[k];
      if (!prim) return;
      const mesh = new pc.Mesh(app.graphicsDevice);
      mesh.setPositions(prim.positions);
      mesh.setNormals(prim.normals);
      mesh.setUvs(0, prim.uv0 ?? prim.uv1);
      mesh.setUvs(1, prim.uv1);
      mesh.setVertexStream(BLEND_SEMANTICS.joints, Uint8Array.from(prim.joints), 4, undefined, pc.TYPE_UINT8, false, false);
      mesh.setVertexStream(BLEND_SEMANTICS.weights, prim.weights, 4);
      mesh.setIndices(prim.indices);
      mesh.update(pc.PRIMITIVE_TRIANGLES);
      mesh.skin = mi.mesh?.skin ?? null;
      mi.mesh = mesh;
      mi.node.name = name;
      (mi as pc.MeshInstance & { primMaterial?: string }).primMaterial = prim.material;
      (mi as BodyMeshInstance).prim = prim;
      (mi as BodyMeshInstance).renderEntity = r.entity;
      meshInstances.push(mi);
    });
  });
  const bones = new Map<string, pc.GraphNode>();
  for (const n of tpl.skeleton.nodes) {
    const g = model.findByName(n.name);
    if (g && !bones.has(n.name)) bones.set(n.name, g);
  }
  for (const [bone, s] of Object.entries(scales)) bones.get(bone)?.setLocalScale(s, s, s);
  // Measure the instantiated rig (the engine may not keep the file's root
  // scale), then scale the model so the head bone sits at 0.885 of `height`.
  const headY = bones.get('mixamorig:Head')!.getPosition().y - model.getPosition().y;
  const k = (height * 0.885) / headY;
  model.setLocalScale(model.getLocalScale().clone().mulScalar(k));
  return { entity, model, bones, meshInstances, template: tpl, height };
}

/** Writes a pose (already in this body's rig) onto the bone nodes. */
export function applyPose(body: BodyInstance, pose: Pose): void {
  for (const [bone, bp] of pose) {
    const node = body.bones.get(bone);
    if (!node) continue;
    node.setLocalRotation(bp.r);
    if (bp.p && bone === HIPS) node.setLocalPosition(bp.p);
  }
}

/** Samples a locomotion clip and retargets it onto the body. */
export function poseFromClip(body: BodyInstance, clip: Clip, t: number): Pose {
  return body.template.retarget.apply(sampleClip(clip, t));
}
