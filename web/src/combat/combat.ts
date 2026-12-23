// Damage, blocking, staggers, melee arcs and lock-on, ported from
// take_damage in scripts/actors/actor.gd and the melee in abilities.gd.
import { Bus } from '../core/events';
import type { Actor } from '../actors/actor';
import type { V3 } from '../world/layout';

export interface DamageResult { dealt: number; blocked: boolean; killed: boolean; staggered: boolean }

export type CombatEvents = {
  actor_died: { actor: Actor; source: Actor | null };
  damaged: { actor: Actor; source: Actor | null; amount: number; blocked: boolean };
  staggered: { actor: Actor };
};

/** Combat happenings (deaths for missions, damage for HUD and pedestrians). */
export const combatEvents = new Bus<CombatEvents>();

const BLOCK_COS = Math.cos((70 * Math.PI) / 180);
const STAGGER_FRACTION = 0.25;

export function applyDamage(target: Actor, amount: number, source: Actor | null, knock: V3): DamageResult {
  const res: DamageResult = { dealt: 0, blocked: false, killed: false, staggered: false };
  if (target.dead) return res;
  if (target.invulnerable) return res;
  let dmg = amount * (source ? source.power : 1);
  let k = { ...knock };
  if (target.blocking && source) {
    const dx = source.pos.x - target.pos.x, dz = source.pos.z - target.pos.z;
    const l = Math.hypot(dx, dz);
    const f = target.ctrl.facing;
    if (l < 0.2 || (dx * f.x + dz * f.z) / l > BLOCK_COS) {
      dmg *= 0.3;
      k = { x: k.x * 0.15, y: k.y * 0.15, z: k.z * 0.15 };
      res.blocked = true;
    }
  }
  res.dealt = dmg;
  target.ctrl.vel = { x: target.ctrl.vel.x + k.x, y: target.ctrl.vel.y + k.y, z: target.ctrl.vel.z + k.z };
  // An 'unkillable' actor (a boss scripted to escape) bottoms out at 1 hp.
  target.hp = Math.max(target.flags.has('unkillable') ? Math.min(1, target.hp) : 0, target.hp - dmg);
  combatEvents.emit('damaged', { actor: target, source, amount: dmg, blocked: res.blocked });
  if (target.hp <= 0) {
    target.dead = true;
    res.killed = true;
    combatEvents.emit('actor_died', { actor: target, source });
    return res;
  }
  if (target.side !== 'civilian' && target.stunT <= 0) {
    target.staggerAcc += dmg;
    if (target.staggerAcc > target.maxHp * STAGGER_FRACTION) {
      target.staggerAcc = 0;
      target.stunT = target.boss ? 1.6 : 2.6;
      res.staggered = true;
      combatEvents.emit('staggered', { actor: target });
    }
  }
  return res;
}

/** Hits every hostile actor within `range` and `arcDeg` in front of the attacker. */
export function meleeHit(attacker: Actor, range: number, arcDeg: number, damage: number, actors: Actor[]): Actor[] {
  const f = attacker.ctrl.facing;
  const cosHalf = Math.cos(((arcDeg / 2) * Math.PI) / 180);
  const hit: Actor[] = [];
  for (const o of actors) {
    if (o === attacker || o.dead || !attacker.isHostileTo(o)) continue;
    const dx = o.pos.x - attacker.pos.x, dz = o.pos.z - attacker.pos.z, dy = o.pos.y - attacker.pos.y;
    const d = Math.hypot(dx, dz);
    if (d > range + 0.4 || Math.abs(dy) > 2) continue;
    if (d > 0.3 && (dx * f.x + dz * f.z) / d < cosHalf) continue;
    const n = d > 1e-3 ? { x: dx / d, z: dz / d } : { x: f.x, z: f.z };
    applyDamage(o, damage, attacker, { x: n.x * 4, y: 1.5, z: n.z * 4 });
    hit.push(o);
  }
  return hit;
}

/** The hostile actor to lock on to: close and near the middle of the view cone. */
export function nearestTarget(player: Actor, actors: Actor[], maxDist = 30, coneDeg = 60, forward: V3 = player.ctrl.facing): Actor | null {
  const cosHalf = Math.cos(((coneDeg / 2) * Math.PI) / 180);
  let best: Actor | null = null, bestScore = Infinity;
  for (const o of actors) {
    if (o === player || o.dead || !player.isHostileTo(o)) continue;
    const dx = o.pos.x - player.pos.x, dz = o.pos.z - player.pos.z;
    const d = Math.hypot(dx, dz);
    if (d > maxDist || d < 1e-3) continue;
    const c = (dx * forward.x + dz * forward.z) / d;
    if (c < cosHalf) continue;
    const score = d * (1 + (1 - c) * 3);
    if (score < bestScore) { bestScore = score; best = o; }
  }
  return best;
}

/** Damages every hostile actor within `radius` of `center`, falling off to 40% at the edge. */
export function areaDamage(owner: Actor, center: V3, radius: number, damage: number, actors: Actor[], knock = 10, cone?: { dir: V3; cos: number }): Actor[] {
  const hit: Actor[] = [];
  for (const o of actors) {
    if (o === owner || o.dead || !owner.isHostileTo(o)) continue;
    const dx = o.pos.x - center.x, dy = o.pos.y + 0.9 - center.y, dz = o.pos.z - center.z;
    const d = Math.hypot(dx, dy, dz);
    if (d > radius) continue;
    if (cone && d > 0.5 && (dx * cone.dir.x + dy * cone.dir.y + dz * cone.dir.z) / d < cone.cos) continue;
    const k = 1 - 0.6 * (d / radius);
    const h = Math.hypot(dx, dz) || 1;
    applyDamage(o, damage * k, owner, { x: (dx / h) * knock * k, y: knock * 0.35 * k, z: (dz / h) * knock * k });
    hit.push(o);
  }
  return hit;
}
