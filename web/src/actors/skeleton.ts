// Rest skeletons, clip sampling and world-space retargeting between Mixamo rigs
// whose bones share names but not local axes.
import { Mat4, Quat, Vec3 } from 'playcanvas';
import type { Gltf } from './gltf';

export interface BonePose { r: Quat; p?: Vec3 }
export type Pose = Map<string, BonePose>;

interface SNode { name: string; parent: number; t: Vec3; r: Quat; s: Vec3 }

export const HIPS = 'mixamorig:Hips';

/** The node tree of a glb with rest transforms, parents before children. */
export class Skeleton {
  readonly nodes: SNode[] = [];
  readonly index = new Map<string, number>();
  readonly bones = new Set<string>();
  readonly restWorldRot: Quat[] = [];
  readonly restWorld: Mat4[] = [];

  constructor(g: Gltf) {
    const json = g.json;
    const parentOf = new Map<number, number>();
    json.nodes.forEach((n, i) => n.children?.forEach((c) => parentOf.set(c, i)));
    const roots = json.scenes?.[json.scene ?? 0]?.nodes ?? json.nodes.map((_, i) => i).filter((i) => !parentOf.has(i));
    const order: number[] = [];
    const visit = (i: number) => { order.push(i); json.nodes[i].children?.forEach(visit); };
    roots.forEach(visit);
    const remap = new Map<number, number>();
    for (const gi of order) {
      const n = json.nodes[gi];
      const k = this.nodes.length;
      remap.set(gi, k);
      const name = n.name ?? `node${gi}`;
      this.nodes.push({
        name, parent: parentOf.has(gi) ? remap.get(parentOf.get(gi)!)! : -1,
        t: new Vec3(...((n.translation ?? [0, 0, 0]) as [number, number, number])),
        r: new Quat(...((n.rotation ?? [0, 0, 0, 1]) as [number, number, number, number])),
        s: new Vec3(...((n.scale ?? [1, 1, 1]) as [number, number, number])),
      });
      if (!this.index.has(name)) this.index.set(name, k);
    }
    json.skins?.[0]?.joints.forEach((j) => this.bones.add(json.nodes[j].name ?? ''));
    const pose = this.world(new Map());
    this.restWorldRot = pose.rot;
    this.restWorld = pose.mat;
  }

  has(bone: string): boolean { return this.bones.has(bone); }

  /** World rotations and matrices for a local pose (missing bones stay at rest). */
  world(local: Pose): { rot: Quat[]; mat: Mat4[] } {
    const rot: Quat[] = [];
    const mat: Mat4[] = [];
    this.nodes.forEach((n, k) => {
      const lp = local.get(n.name);
      const r = lp?.r ?? n.r;
      const t = lp?.p ?? n.t;
      const m = new Mat4().setTRS(t, r, n.s);
      if (n.parent >= 0) {
        mat.push(new Mat4().mul2(mat[n.parent], m));
        rot.push(new Quat().mul2(rot[n.parent], r));
      } else {
        mat.push(m);
        rot.push(r.clone());
      }
      void k;
    });
    return { rot, mat };
  }

  /** World positions of every named node for a local pose. */
  worldPositions(local: Pose): Map<string, Vec3> {
    const { mat } = this.world(local);
    const out = new Map<string, Vec3>();
    this.nodes.forEach((n, k) => { if (!out.has(n.name)) out.set(n.name, mat[k].getTranslation()); });
    return out;
  }
}

export interface Track { rt?: Float32Array; r?: Float32Array; pt?: Float32Array; p?: Float32Array }
export interface Clip { name: string; duration: number; tracks: Map<string, Track> }

/** Reads one animation (by name) out of a glb. */
export function clipFrom(g: Gltf, name: string): Clip {
  const anim = g.json.animations?.find((a) => a.name === name);
  if (!anim) throw new Error(`no clip ${name}`);
  const tracks = new Map<string, Track>();
  let duration = 0;
  for (const ch of anim.channels) {
    const bone = g.json.nodes[ch.target.node].name ?? '';
    const s = anim.samplers[ch.sampler];
    const times = g.accessor(s.input).data;
    const vals = g.accessor(s.output).data;
    duration = Math.max(duration, times[times.length - 1]);
    const tr = tracks.get(bone) ?? {};
    if (ch.target.path === 'rotation') { tr.rt = times; tr.r = vals; }
    if (ch.target.path === 'translation') { tr.pt = times; tr.p = vals; }
    tracks.set(bone, tr);
  }
  return { name, duration, tracks };
}

function keyAt(times: Float32Array, t: number): [number, number, number] {
  if (t <= times[0]) return [0, 0, 0];
  const last = times.length - 1;
  if (t >= times[last]) return [last, last, 0];
  let lo = 0, hi = last;
  while (hi - lo > 1) { const mid = (lo + hi) >> 1; if (times[mid] <= t) lo = mid; else hi = mid; }
  return [lo, hi, (t - times[lo]) / (times[hi] - times[lo])];
}

/** Local pose of a clip at time t (looped). */
export function sampleClip(clip: Clip, t: number, out: Pose = new Map()): Pose {
  const tt = clip.duration > 0 ? ((t % clip.duration) + clip.duration) % clip.duration : 0;
  const qa = new Quat(), qb = new Quat();
  for (const [bone, tr] of clip.tracks) {
    const bp: BonePose = out.get(bone) ?? { r: new Quat() };
    if (tr.rt && tr.r) {
      const [a, b, f] = keyAt(tr.rt, tt);
      qa.set(tr.r[a * 4], tr.r[a * 4 + 1], tr.r[a * 4 + 2], tr.r[a * 4 + 3]);
      qb.set(tr.r[b * 4], tr.r[b * 4 + 1], tr.r[b * 4 + 2], tr.r[b * 4 + 3]);
      bp.r.slerp(qa, qb, f);
    }
    if (tr.pt && tr.p) {
      const [a, b, f] = keyAt(tr.pt, tt);
      bp.p = (bp.p ?? new Vec3()).set(
        tr.p[a * 3] + (tr.p[b * 3] - tr.p[a * 3]) * f,
        tr.p[a * 3 + 1] + (tr.p[b * 3 + 1] - tr.p[a * 3 + 1]) * f,
        tr.p[a * 3 + 2] + (tr.p[b * 3 + 2] - tr.p[a * 3 + 2]) * f);
    }
    out.set(bone, bp);
  }
  return out;
}

/**
 * Moves a pose from one rig to another through world space: each target bone
 * gets the source bone's world rotation change from rest. Both rigs must share
 * a rest stance (all three bodies bind in a T-pose). Hips travel is scaled by
 * the ratio of hip heights.
 */
export class Retargeter {
  private readonly delta: Quat[] = [];
  private readonly hipScale: number;
  /** Turns the source rig's facing into the target's (rigs may face opposite ways). */
  private readonly face: Quat;
  private readonly faceInv: Quat;

  constructor(private readonly src: Skeleton, private readonly tgt: Skeleton) {
    const yaw = (s: Skeleton) => {
      const w = s.worldPositions(new Map());
      const l = w.get('mixamorig:LeftArm')!, r = w.get('mixamorig:RightArm')!;
      return Math.atan2(l.z - r.z, l.x - r.x);
    };
    // Rotation about +Y that carries the source's left-pointing axis onto the target's.
    this.face = new Quat().setFromAxisAngle(Vec3.UP, ((yaw(src) - yaw(tgt)) * 180) / Math.PI);
    this.faceInv = this.face.clone().invert();
    // Precompute inv(srcRestWorld) * inv(face) * tgtRestWorld per target node, so that
    // target world = face * srcAnimWorld * inv(srcRestWorld) * inv(face) * tgtRestWorld.
    tgt.nodes.forEach((n, k) => {
      const si = src.index.get(n.name);
      if (si === undefined || !tgt.has(n.name)) { this.delta.push(new Quat()); return; }
      const inv = src.restWorldRot[si].clone().invert();
      this.delta.push(new Quat().mul2(inv, this.faceInv).mul(tgt.restWorldRot[k]));
    });
    const sh = src.restWorld[src.index.get(HIPS)!].getTranslation().y;
    const th = tgt.restWorld[tgt.index.get(HIPS)!].getTranslation().y;
    this.hipScale = th / sh;
  }

  apply(srcLocal: Pose): Pose {
    const sw = this.src.world(srcLocal);
    const out: Pose = new Map();
    const rot: Quat[] = [];
    const mat: Mat4[] = [];
    this.tgt.nodes.forEach((n, k) => {
      const si = this.src.index.get(n.name);
      const parentRot = n.parent >= 0 ? rot[n.parent] : new Quat();
      let local = n.r;
      let pos = n.t;
      if (si !== undefined && this.tgt.has(n.name) && srcLocal.has(n.name)) {
        const want = new Quat().mul2(this.face, sw.rot[si]).mul(this.delta[k]);
        local = new Quat().mul2(parentRot.clone().invert(), want);
        const bp: BonePose = { r: local };
        if (n.name === HIPS) {
          const s0 = this.src.restWorld[si].getTranslation();
          const s1 = sw.mat[si].getTranslation();
          const d = this.face.transformVector(s1.sub(s0)).mulScalar(this.hipScale);
          const w = this.tgt.restWorld[k].getTranslation().add(d);
          const pm = n.parent >= 0 ? mat[n.parent].clone().invert() : new Mat4();
          pos = pm.transformPoint(w);
          bp.p = pos;
        }
        out.set(n.name, bp);
      }
      const m = new Mat4().setTRS(pos, local, n.s);
      mat.push(n.parent >= 0 ? new Mat4().mul2(mat[n.parent], m) : m);
      rot.push(n.parent >= 0 ? new Quat().mul2(parentRot, local) : local.clone());
    });
    return out;
  }
}
