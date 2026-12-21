// Arrows, bolts, bullets, grenades and sonic waves, ported from
// scripts/combat/projectile.gd. Each step sweeps the segment travelled against
// the world and the actors' bodies (vertical capsules); the first thing hit wins.
import type { Actor } from '../actors/actor';
import type { CollisionWorld } from '../world/collision';
import type { V3 } from '../world/layout';
import { applyDamage, areaDamage } from './combat';

export type ProjectileKind = 'arrow' | 'bolt' | 'bullet' | 'grenade' | 'sonic';

export interface ProjectileSpec {
  owner: Actor; kind: ProjectileKind; pos: V3; dir: V3; speed: number; damage: number;
  gravity?: number; radius?: number; range?: number;
  /** Explodes after this many seconds if it hasn't hit anything (grenades). */
  fuse?: number;
  /** Area damage where it lands or explodes. */
  blast?: { radius: number; damage: number };
  /** Status on a direct hit: stun seconds. */
  stun?: number;
  onHit?: (p: Projectile, point: V3, actor: Actor | null) => void;
}

export interface Projectile extends ProjectileSpec { vel: V3; travelled: number; age: number; id: number }
export interface Impact { p: Projectile; point: V3; actor: Actor | null }

const BODY_R = 0.42;
const BODY_H = 1.85;
let nextId = 1;

export class Projectiles {
  live: Projectile[] = [];

  spawn(s: ProjectileSpec): Projectile {
    const l = Math.hypot(s.dir.x, s.dir.y, s.dir.z) || 1;
    const p: Projectile = {
      ...s, pos: { ...s.pos }, travelled: 0, age: 0, id: nextId++,
      vel: { x: (s.dir.x / l) * s.speed, y: (s.dir.y / l) * s.speed, z: (s.dir.z / l) * s.speed },
      gravity: s.gravity ?? (s.kind === 'grenade' ? 18 : s.kind === 'arrow' ? 2 : 0),
      radius: s.radius ?? (s.kind === 'sonic' ? 1.1 : s.kind === 'grenade' ? 0.12 : 0.05),
      range: s.range ?? (s.kind === 'sonic' ? 10 : 120),
    };
    this.live.push(p);
    return p;
  }

  private explode(p: Projectile, point: V3, who: Actor | null, actors: Actor[], out: Impact[]): void {
    if (who && !p.blast) {
      const l = Math.hypot(p.vel.x, p.vel.z) || 1;
      applyDamage(who, p.damage, p.owner, { x: (p.vel.x / l) * 3, y: 1, z: (p.vel.z / l) * 3 });
      if (p.stun && !who.dead) who.stunT = Math.max(who.stunT, p.stun);
    }
    if (p.blast) areaDamage(p.owner, point, p.blast.radius, p.blast.damage, actors, 14);
    p.onHit?.(p, point, who);
    out.push({ p, point, actor: who });
  }

  step(dt: number, world: CollisionWorld, actors: Actor[]): Impact[] {
    const out: Impact[] = [];
    this.live = this.live.filter((p) => {
      p.age += dt;
      if (p.fuse !== undefined && p.age >= p.fuse) {
        this.explode(p, p.pos, null, actors, out);
        return false;
      }
      p.vel.y -= p.gravity! * dt;
      const a = p.pos;
      const d = { x: p.vel.x * dt, y: p.vel.y * dt, z: p.vel.z * dt };
      const len = Math.hypot(d.x, d.y, d.z);
      if (len < 1e-9) return p.age < 5;
      const dir = { x: d.x / len, y: d.y / len, z: d.z / len };
      const wall = world.raycast(a, dir, len);
      let bestT = wall ? wall.dist / len : Infinity;
      let who: Actor | null = null;
      for (const o of actors) {
        if (o === p.owner || o.dead || !p.owner.isHostileTo(o)) continue;
        const t = hitBody(a, d, o.pos, BODY_R + p.radius!);
        if (t !== null && t < bestT) { bestT = t; who = o; }
      }
      if (bestT <= 1) {
        const point = { x: a.x + d.x * bestT, y: a.y + d.y * bestT, z: a.z + d.z * bestT };
        if (p.fuse !== undefined && !who) {
          // Grenades stop where they land and wait for the fuse.
          p.pos = { x: point.x - dir.x * 0.1, y: point.y + 0.1, z: point.z - dir.z * 0.1 };
          p.vel = { x: 0, y: 0, z: 0 };
          p.gravity = 0;
          return true;
        }
        this.explode(p, point, who, actors, out);
        return false;
      }
      p.pos = { x: a.x + d.x, y: a.y + d.y, z: a.z + d.z };
      p.travelled += len;
      return p.travelled < p.range! && p.age < 6 && p.pos.y > -5;
    });
    return out;
  }
}

/** Fraction along segment a→a+d where it first comes within r of the body at `feet`, if it does. */
function hitBody(a: V3, d: V3, feet: V3, r: number): number | null {
  const hx = d.x, hz = d.z;
  const h2 = hx * hx + hz * hz;
  const cx = feet.x - a.x, cz = feet.z - a.z;
  let t0 = 0, t1 = 1;
  if (h2 > 1e-12) {
    // Solve |a + d t − c|² = r² in the ground plane.
    const b = -(cx * hx + cz * hz);
    const c = cx * cx + cz * cz - r * r;
    const disc = b * b - h2 * c;
    if (disc < 0) return null;
    const s = Math.sqrt(disc);
    t0 = (-b - s) / h2; t1 = (-b + s) / h2;
    if (t1 < 0 || t0 > 1) return null;
    t0 = Math.max(0, t0);
  } else if (cx * cx + cz * cz > r * r) return null;
  // Height check at the entry (or anywhere inside the overlap).
  for (const t of [t0, (t0 + Math.min(1, t1)) / 2, Math.min(1, t1)]) {
    const y = a.y + d.y * t;
    if (y >= feet.y && y <= feet.y + BODY_H) return t;
  }
  return null;
}
