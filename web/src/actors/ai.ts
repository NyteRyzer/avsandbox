// Enemy and pedestrian brains, ported from scripts/actors/ai_brain.gd: close to
// a preferred range, strafe when ranged, attack on a cadence; passers-by wander
// near home and flee from trouble.
import type { CharacterDef, Attack } from '../core/roster';
import type { V3 } from '../world/layout';
import type { Actor } from './actor';
import type { MoveInput } from './controller';

export interface BrainKit { primaryRange: number; secondaryRange: number; meleeCadence: number; rangedCadence: number }
export type BrainOutput = MoveInput & { attack?: boolean; secondary?: boolean; special?: boolean };
export interface BrainContext { target: Actor | null; actors: Actor[] }

/** Attack reach by kind (ai_brain.gd _range_for). */
export function rangeFor(a: Attack): number {
  switch (a.kind) {
    case 'melee': return 2.4 * 0.85;
    case 'sonic': return 9;
    case 'dash': return 8;
    case 'beam': return 22;
    case 'lightning': return 20;
    case 'flame': case 'breath': return 8;
    default: return 24;
  }
}

export function brainKitFor(def: CharacterDef): BrainKit {
  return { primaryRange: rangeFor(def.primary), secondaryRange: rangeFor(def.secondary), meleeCadence: 0.7, rangedCadence: 1.3 };
}

const still = (): BrainOutput => ({ move: { x: 0, y: 0, z: 0 }, jump: false, jumpHeld: false, sprint: false, descend: false, dodge: false });

export class EnemyBrain {
  private strafe = 1;
  private strafeT = 0;
  private cool = 0.4;
  private useSecondary = false;

  constructor(readonly actor: Actor, readonly kit: BrainKit, private readonly rnd: () => number = Math.random) {}

  step(dt: number, ctx: BrainContext): BrainOutput {
    const out = still();
    const a = this.actor, t = ctx.target;
    if (a.dead || !t || t.dead) return out;
    this.cool -= dt;
    if (a.stunT > 0) { a.stunT = Math.max(0, a.stunT - dt); return out; }
    const dx = t.pos.x - a.pos.x, dz = t.pos.z - a.pos.z;
    const dist = Math.hypot(dx, dz);
    const dir = dist > 0.01 ? { x: dx / dist, y: 0, z: dz / dist } : a.ctrl.facing;
    const pr = this.kit.primaryRange, sr = this.kit.secondaryRange;
    const pref = dist < Math.max(pr, sr) * 0.6 ? Math.min(pr, sr) : Math.max(pr, sr);

    this.strafeT -= dt;
    if (this.strafeT <= 0) { this.strafeT = 1 + this.rnd() * 1.5; this.strafe = this.rnd() < 0.5 ? -1 : 1; }
    let move = { x: 0, y: 0, z: 0 };
    const slack = pref < 5 ? 0 : 1; // melee closes right in
    if (dist > pref + slack) { move = dir; out.sprint = dist > 25; }
    else if (dist < pref * 0.5 && pref > 5) move = { x: -dir.x, y: 0, z: -dir.z };
    else if (pref > 5) move = { x: -dir.z * this.strafe * 0.6, y: 0, z: dir.x * this.strafe * 0.6 };
    out.move = move;
    // Face the target while fighting.
    if (dist < pref + 3) a.ctrl.facing = { x: dir.x, y: 0, z: dir.z };

    if (this.rnd() < dt * 0.5) this.useSecondary = !this.useSecondary;
    let slot: 'attack' | 'secondary' = this.useSecondary ? 'secondary' : 'attack';
    let range = slot === 'secondary' ? sr : pr;
    if (dist > range * 1.3) { slot = slot === 'attack' ? 'secondary' : 'attack'; range = slot === 'secondary' ? sr : pr; }
    const inRange = range < 5 ? dist < range + 0.8 : dist < range * 1.3 + 1;
    if (inRange && this.cool <= 0) {
      out[slot] = true;
      const melee = range < 5;
      this.cool = (melee ? this.kit.meleeCadence : this.kit.rangedCadence) * (0.8 + this.rnd() * 0.4);
    }
    // The kit spends the energy when the special actually fires.
    if (dist < 14 && a.energy >= 100 && this.rnd() < dt * 0.12) out.special = true;
    return out;
  }
}

export class PedestrianBrain {
  fleeing = false;
  private fleeT = 0;
  private from: V3 = { x: 0, y: 0, z: 0 };
  private wanderT = 0;
  private dir = { x: 0, y: 0, z: 0 };
  readonly home: V3;

  constructor(readonly actor: Actor, private readonly rnd: () => number = Math.random) {
    this.home = { ...actor.pos };
  }

  /** Something bad happened at `at`: run if it's within 25 m. */
  alarm(at: V3): void {
    const d = Math.hypot(at.x - this.actor.pos.x, at.z - this.actor.pos.z);
    if (d > 25) return;
    this.fleeing = true;
    this.fleeT = 6;
    this.from = { ...at };
  }

  step(dt: number): MoveInput {
    const a = this.actor;
    const out = still();
    if (a.dead) return out;
    if (this.fleeing) {
      this.fleeT -= dt;
      if (this.fleeT <= 0) this.fleeing = false;
      const dx = a.pos.x - this.from.x, dz = a.pos.z - this.from.z, l = Math.hypot(dx, dz) || 1;
      out.move = { x: dx / l, y: 0, z: dz / l };
      out.sprint = true;
      return out;
    }
    this.wanderT -= dt;
    if (this.wanderT <= 0) {
      this.wanderT = 3 + this.rnd() * 3;
      const hx = this.home.x - a.pos.x, hz = this.home.z - a.pos.z;
      if (Math.hypot(hx, hz) > 12) { const l = Math.hypot(hx, hz); this.dir = { x: hx / l, y: 0, z: hz / l }; }
      else if (this.rnd() < 0.3) this.dir = { x: 0, y: 0, z: 0 };
      else { const ang = this.rnd() * Math.PI * 2; this.dir = { x: Math.cos(ang), y: 0, z: Math.sin(ang) }; }
    }
    out.move = { x: this.dir.x * 0.3, y: 0, z: this.dir.z * 0.3 };
    return out;
  }
}
