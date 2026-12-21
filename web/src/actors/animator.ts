// Layered animation for one body: a locomotion blend (idle, walk, run) from the
// shared Mixamo clips, then code poses on top. Poses are written as target
// directions for bones in character space (+Z forward, +Y up, +X the
// character's left), so they work on every rig whatever its bone axes.
// Ported from scripts/actors/motion.gd and the anim styles in character_model.gd.
import * as pc from 'playcanvas';
import type { Look } from '../core/roster';
import { applyPose, type BodyInstance, type LocoClip } from './body';
import { sampleClip, type Clip, type Pose } from './skeleton';

export type PoseName = 'punch' | 'kick' | 'staff' | 'bow_draw' | 'bow_release' | 'aim_gun' | 'throw' | 'cast' | 'scream' | 'heavy'
  | 'flurry' | 'uppercut' | 'dodge' | 'slide' | 'mantle' | 'stagger' | 'hit' | 'ko' | 'lie_down' | 'bow_ready' | 'fists' | 'relaxed'
  | 'regal' | 'hunched';

type Dir = [number, number, number];
/** [bone, child, direction] in character space. */
type Target = [string, string, Dir];

const mirror = (t: Target[]): Target[] => t.map(([b, c, [x, y, z]]) => [b.replace(/^Left/, 'Right'), c.replace(/^Left/, 'Right'), [-x, y, z]]);
const both = (t: Target[]): Target[] => [...t, ...mirror(t)];
const armL = (up: Dir, fore: Dir): Target[] => [['LeftArm', 'LeftForeArm', up], ['LeftForeArm', 'LeftHand', fore]];
const armR = (up: Dir, fore: Dir): Target[] => mirror(armL([-up[0], up[1], up[2]], [-fore[0], fore[1], fore[2]]));
const legR = (up: Dir, low: Dir): Target[] => [['RightUpLeg', 'RightLeg', up], ['RightLeg', 'RightFoot', low]];

const POSES: Record<PoseName | 'air', Target[]> = {
  punch: armR([-0.15, 0.05, 1], [-0.1, 0.05, 1]),
  uppercut: armR([-0.2, 0.2, 0.9], [-0.05, 1, 0.35]),
  flurry: [...armR([-0.12, 0.05, 1], [-0.05, 0.05, 1]), ...armL([0.25, -0.3, 0.6], [0.05, 0.6, 0.8])],
  kick: legR([-0.1, 0.25, 1], [-0.1, 0.15, 1]),
  staff: [...armR([-0.25, -0.1, 1], [0.6, 0.1, 0.8]), ...armL([0.25, -0.1, 1], [-0.3, 0.1, 0.9])],
  bow_draw: [...armL([0.12, 0.05, 1], [0.08, 0.05, 1]), ...armR([0.2, 0.05, 1], [0.35, 0.05, -1])],
  bow_release: [...armL([0.12, 0.05, 1], [0.08, 0.05, 1]), ...armR([-0.3, 0.05, 0.6], [-0.7, 0.1, -0.7])],
  bow_ready: [...armL([0.3, -0.8, 0.5], [0.08, -0.15, 1]), ...armR([-0.2, -1, 0.05], [-0.1, -1, 0.2])],
  aim_gun: armR([-0.08, 0.05, 1], [-0.03, 0.05, 1]),
  throw: armR([-0.3, 0.6, 0.7], [0, 0.5, 1]),
  cast: both(armL([0.25, 0.1, 1], [0.12, 0.12, 1])),
  scream: [['Neck', 'Head', [0, 1, -0.35]], ...both(armL([1, -0.45, 0.25], [1, -0.3, 0.3]))],
  heavy: both(armL([0.3, 1, 0.3], [0.15, 1, 0.4])),
  dodge: [['Spine', 'Spine1', [0, 0.75, 0.6]], ...both([['LeftUpLeg', 'LeftLeg', [0.25, -0.3, 1]], ['LeftLeg', 'LeftFoot', [0.05, -1, -0.2]]])],
  slide: [['Spine', 'Spine1', [0, 0.65, -0.75]], ...legR([-0.1, 0.05, 1], [-0.1, 0, 1]),
    ['LeftUpLeg', 'LeftLeg', [0.2, -0.45, 0.85]], ['LeftLeg', 'LeftFoot', [0.1, -1, -0.25]], ...both(armL([0.6, -0.3, -0.6], [0.5, -0.4, -0.5]))],
  mantle: both(armL([0.25, 0.8, 0.6], [0.1, 0.35, 1])),
  stagger: [['Spine', 'Spine1', [0, 0.9, -0.45]], ...both(armL([0.9, -0.2, 0.3], [0.8, 0.2, 0.4]))],
  hit: [['Spine', 'Spine1', [0, 0.95, -0.3]], ['Neck', 'Head', [0, 0.9, -0.45]]],
  ko: both(armL([0.6, -0.8, 0], [0.5, -0.8, 0])),
  lie_down: both(armL([0.4, -0.9, 0], [0.3, -0.9, 0])),
  fists: both(armL([0.35, -0.8, 0.45], [0.05, 0.7, 0.72])),
  relaxed: both(armL([0.3, -1, 0], [0.2, -1, 0.15])),
  regal: both(armL([0.25, -1, -0.35], [-0.65, 0.1, -0.6])),
  hunched: [['Spine1', 'Spine2', [0, 0.8, 0.6]], ['Neck', 'Head', [0, 0.65, 0.75]], ...both(armL([0.25, -1, 0.4], [0.15, -1, 0.5]))],
  air: both([['LeftUpLeg', 'LeftLeg', [0.1, -0.55, 0.8]], ['LeftLeg', 'LeftFoot', [0.02, -1, -0.35]]]),
};
void armR;

const IDLE_STYLES = new Set<PoseName>(['bow_ready', 'fists', 'relaxed', 'regal', 'hunched']);
const BLEND = 0.08;

export class Animator {
  private t = 0;
  private phase = 0;
  private speed = 0;
  private grounded = true;
  private air = 0;
  private active: { pose: PoseName; t: number; dur: number } | null = null;
  private flip = { t: -1, sign: 1 };
  private lieT = 0;
  private readonly idleStyle: PoseName | null;
  private readonly lean: number;
  private readonly armsK: number;
  private readonly cadence: number;
  private readonly q = new pc.Quat();
  private readonly qa = new pc.Quat();
  private readonly v0 = new pc.Vec3();
  private readonly v1 = new pc.Vec3();

  constructor(private readonly body: BodyInstance, private readonly clips: Map<LocoClip, Clip>, look: Look) {
    const anim = look.anim ?? {};
    this.idleStyle = IDLE_STYLES.has(anim.idle as PoseName) ? (anim.idle as PoseName) : null;
    this.lean = anim.lean ?? 0;
    this.armsK = anim.arms ?? 1;
    this.cadence = anim.cadence ?? 1;
  }

  setLocomotion(speed: number, grounded: boolean): void {
    this.speed = speed;
    this.grounded = grounded;
  }

  play(pose: PoseName, dur: number): void {
    this.active = { pose, t: 0, dur };
  }

  /** A flip in the air: degrees per… a full turn, forward for positive. */
  tumble(deg: number): void {
    this.flip = { t: 0, sign: Math.sign(deg) || 1 };
  }

  get current(): PoseName | null { return this.active?.pose ?? null; }

  update(dt: number): void {
    this.t += dt;
    const sp = this.speed;
    const walkW = clamp01((sp - 0.2) / 1.6);
    const runW = clamp01((sp - 2.4) / 2.6);
    const cps = this.cadence * lerp(Math.max(sp, 0.8) / 1.55, clamp(sp / 4.6, 0.8, sp > 20 ? 2.8 : 2.1), runW);
    this.phase = (this.phase + dt * cps) % 1;
    const idle = this.sample('idle', this.t);
    const walk = this.sample('walk', this.phase * this.clips.get('walk')!.duration);
    const run = this.sample('run', this.phase * this.clips.get('run')!.duration);
    const loco = blendPose(blendPose(idle, walk, walkW), run, runW);
    applyPose(this.body, loco);

    // Character lean with speed.
    if (this.lean !== 0 || runW > 0) this.towards('Spine', 'Spine1', [0, 1, this.lean * 2 + 0.12 * runW], clamp01(sp / 6) * 0.6);
    // Calmer arms for styles that hold them in.
    if (this.armsK < 1 && walkW > 0) {
      const idleArms = 1 - this.armsK;
      for (const b of ['LeftArm', 'RightArm', 'LeftForeArm', 'RightForeArm']) this.blendBoneTo(b, idle, idleArms * walkW);
    }

    this.air = approach(this.air, this.grounded ? 0 : 1, dt / BLEND);
    if (this.air > 0) this.applyTargets(POSES.air, this.air * 0.8);

    if (this.idleStyle) this.applyTargets(POSES[this.idleStyle], (1 - walkW) * (1 - this.air));

    if (this.active) {
      const a = this.active;
      a.t += dt;
      const w = Math.min(1, a.t / BLEND, (a.dur - a.t) / BLEND + 1);
      if (a.t >= a.dur + BLEND) this.active = null;
      else this.applyTargets(POSES[a.pose], clamp01(a.t >= a.dur ? 1 - (a.t - a.dur) / BLEND : w));
    }

    // Whole-body moves: flips, lying down.
    const lie = this.active && (this.active.pose === 'ko' || this.active.pose === 'lie_down') && this.active.t < this.active.dur;
    this.lieT = approach(this.lieT, lie ? 1 : 0, dt / 0.25);
    let pitch = -90 * this.lieT;
    if (this.flip.t >= 0) {
      this.flip.t += dt;
      const k = clamp01(this.flip.t / 0.45);
      pitch += this.flip.sign * 360 * (k * k * (3 - 2 * k));
      if (k >= 1) this.flip.t = -1;
    }
    const e = this.body.entity;
    const c = 0.95 * (this.body.height / 1.85);
    this.q.setFromEulerAngles(pitch, 0, 0);
    this.v0.set(0, c, 0);
    this.q.transformVector(this.v0, this.v1);
    e.setLocalRotation(this.q);
    e.setLocalPosition(0, c - this.v1.y - (this.lieT * (c - 0.15)), -this.v1.z);
  }

  private sample(name: LocoClip, t: number): Pose {
    return this.body.template.retarget.apply(sampleClip(this.clips.get(name)!, t));
  }

  private blendBoneTo(bone: string, pose: Pose, w: number): void {
    const n = this.body.bones.get('mixamorig:' + bone), p = pose.get('mixamorig:' + bone);
    if (!n || !p) return;
    this.qa.slerp(n.getLocalRotation(), p.r, w);
    n.setLocalRotation(this.qa);
  }

  private applyTargets(targets: Target[], w: number): void {
    if (w <= 1e-3) return;
    for (const [b, c, d] of targets) this.towards(b, c, d, w);
  }

  /** Turns `bone` so its direction to `child` approaches `dir` (character space) by weight `w`. */
  private towards(bone: string, child: string, dir: Dir, w: number): void {
    const n = this.body.bones.get('mixamorig:' + bone), ch = this.body.bones.get('mixamorig:' + child);
    if (!n || !ch || !n.parent) return;
    const cur = this.v0.sub2(ch.getPosition(), n.getPosition()).normalize();
    const want = this.v1.set(dir[0], dir[1], dir[2]).normalize();
    this.body.entity.parent!.getRotation().transformVector(want, want);
    const rot = fromTo(cur, want);
    this.qa.slerp(pc.Quat.IDENTITY, rot, w);
    const world = this.qa.mul(n.getRotation());
    const local = n.parent.getRotation().clone().invert().mul(world);
    n.setLocalRotation(local);
  }
}

function fromTo(a: pc.Vec3, b: pc.Vec3): pc.Quat {
  const d = a.dot(b);
  if (d > 0.99999) return new pc.Quat();
  if (d < -0.99999) {
    const axis = new pc.Vec3(1, 0, 0).cross(new pc.Vec3(1, 0, 0), a);
    if (axis.lengthSq() < 1e-6) axis.cross(new pc.Vec3(0, 1, 0), a);
    return new pc.Quat().setFromAxisAngle(axis.normalize(), 180);
  }
  const axis = new pc.Vec3().cross(a, b);
  const q = new pc.Quat(axis.x, axis.y, axis.z, 1 + d);
  return q.normalize();
}

function blendPose(a: Pose, b: Pose, w: number): Pose {
  if (w <= 0) return a;
  if (w >= 1) return b;
  const out: Pose = new Map();
  for (const [k, pa] of a) {
    const pb = b.get(k);
    if (!pb) { out.set(k, pa); continue; }
    const r = new pc.Quat().slerp(pa.r, pb.r, w);
    const p = pa.p && pb.p ? new pc.Vec3().lerp(pa.p, pb.p, w) : pa.p;
    out.set(k, { r, p });
  }
  return out;
}

const clamp = (v: number, a: number, b: number) => Math.max(a, Math.min(b, v));
const clamp01 = (v: number) => clamp(v, 0, 1);
const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
const approach = (v: number, target: number, step: number) => (v < target ? Math.min(target, v + step) : Math.max(target, v - step));
