// Each character's four ability slots, ported from scripts/combat/abilities.gd
// and powers.gd. The roster overrides damage and cooldown where it lists them;
// everything else (energy, speed, area, effect) comes from the tables below.
import type { Actor } from '../actors/actor';
import type { Loop } from '../core/loop';
import type { Attack, CharacterDef } from '../core/roster';
import type { CollisionWorld } from '../world/collision';
import type { V3 } from '../world/layout';
import { applyDamage, areaDamage, meleeHit } from './combat';
import type { Projectiles } from './projectiles';

export type Slot = 'primary' | 'secondary' | 'special' | 'utility';
export const SLOTS: Slot[] = ['primary', 'secondary', 'special', 'utility'];

export interface KitContext {
  world: CollisionWorld;
  actors: Actor[];
  projectiles: Projectiles;
  /** Unit aim direction from the actor's chest (the camera's look, or toward the AI's target). */
  aim: V3;
  /** Needed by time_slow. */
  loop?: Loop;
  /** Render hook: called with each effect a use produces (see fx.ts). */
  fx?: (kind: FxKind, at: V3, extra?: { to?: V3; color?: string; radius?: number }) => void;
}

export type FxKind = 'spark' | 'trail' | 'shockwave' | 'flash' | 'smoke' | 'lightning' | 'ring';

interface KindDef { damage: number; cooldown: number; energy: number }

/** ATTACK_DEFAULTS and the power table from the Godot game. */
const KINDS: Record<string, KindDef> = {
  melee: { damage: 12, cooldown: 0.34, energy: 0 },
  arrow: { damage: 22, cooldown: 0.5, energy: 0 },
  explosive_arrow: { damage: 32, cooldown: 1.2, energy: 18 },
  bolt: { damage: 16, cooldown: 0.3, energy: 7 },
  sonic: { damage: 10, cooldown: 0.9, energy: 16 },
  gun: { damage: 7, cooldown: 0.16, energy: 0 },
  time_slow: { damage: 0, cooldown: 14, energy: 50 },
  smoke_bomb: { damage: 0, cooldown: 10, energy: 30 },
  sonic_scream: { damage: 22, cooldown: 9, energy: 40 },
  rage: { damage: 0, cooldown: 16, energy: 40 },
  invisibility: { damage: 0, cooldown: 15, energy: 40 },
  arrow_storm: { damage: 16, cooldown: 9, energy: 35 },
  frag_grenade: { damage: 40, cooldown: 6, energy: 25 },
  blitz: { damage: 20, cooldown: 6, energy: 30 },
  grapple: { damage: 0, cooldown: 0.3, energy: 0 },
  none: { damage: 0, cooldown: 1, energy: 0 },
};

const ENERGY_REGEN = 10;
const MELEE_RANGE = 2.4;
const GRAPPLE_RANGE = 60;
const TIME_SLOW = 0.35;

interface SlotState { atk: Attack; base: KindDef; damage: number; cd: number; cdLeft: number }

const norm = (v: V3): V3 => {
  const l = Math.hypot(v.x, v.y, v.z) || 1;
  return { x: v.x / l, y: v.y / l, z: v.z / l };
};
const rotY = (v: V3, a: number): V3 => ({ x: v.x * Math.cos(a) + v.z * Math.sin(a), y: v.y, z: -v.x * Math.sin(a) + v.z * Math.cos(a) });

export class Kit {
  private slots = new Map<Slot, SlotState>();
  /** Timed effects on the owner: flag name → seconds left (real seconds for time_slow). */
  private timers = new Map<string, number>();
  private trick = 0;
  private loop?: Loop;
  private basePower: number;

  constructor(readonly actor: Actor, def: CharacterDef) {
    this.basePower = actor.power;
    for (const slot of SLOTS) {
      const atk = def[slot];
      if (!atk) continue;
      const base = KINDS[atk.kind];
      if (!base) throw new Error(`${def.id}: no port for ability kind '${atk.kind}' (${slot})`);
      const cd = atk.cooldown ?? base.cooldown;
      this.slots.set(slot, { atk, base, damage: atk.damage ?? base.damage, cd, cdLeft: 0 });
    }
  }

  has(slot: Slot): boolean { return this.slots.has(slot); }
  attack(slot: Slot): Attack | undefined { return this.slots.get(slot)?.atk; }
  cooldown(slot: Slot): number { return this.slots.get(slot)?.cd ?? 0; }
  /** Seconds until the slot can be used again. */
  remaining(slot: Slot): number { return this.slots.get(slot)?.cdLeft ?? 0; }
  ready(slot: Slot): boolean {
    const s = this.slots.get(slot);
    return !!s && s.cdLeft <= 1e-9 && this.actor.energy >= s.base.energy;
  }
  active(effect: string): boolean { return this.timers.has(effect); }

  use(slot: Slot, ctx: KitContext): boolean {
    const s = this.slots.get(slot);
    const a = this.actor;
    if (!s || a.dead || a.stunT > 0 || !this.ready(slot) || s.atk.kind === 'none') return false;
    if (!this.fire(s, ctx)) return false;
    a.energy -= s.base.energy;
    s.cdLeft = s.cd;
    // Attacking gives the position away.
    if (s.atk.kind !== 'invisibility' && s.atk.kind !== 'smoke_bomb') this.end('invisible');
    return true;
  }

  step(dt: number): void {
    const a = this.actor;
    for (const s of this.slots.values()) s.cdLeft = Math.max(0, s.cdLeft - dt);
    a.energy = Math.min(100, a.energy + ENERGY_REGEN * dt);
    for (const [k, t] of this.timers) {
      // time_slow runs on real time: logic dt is scaled down while it's active.
      const left = t - (k === 'time_slow' ? dt / (this.loop?.timeScale || 1) : dt);
      if (left <= 0) this.end(k);
      else this.timers.set(k, left);
    }
  }

  private start(effect: string, seconds: number): void {
    this.timers.set(effect, seconds);
    const a = this.actor;
    if (effect === 'invisible') a.flags.add('invisible');
    if (effect === 'rage') { a.flags.add('rage'); a.power = this.basePower * 1.5; }
    if (effect === 'time_slow') this.loop?.setScale('time_slow', TIME_SLOW);
  }

  private end(effect: string): void {
    if (!this.timers.delete(effect)) return;
    const a = this.actor;
    if (effect === 'invisible') a.flags.delete('invisible');
    if (effect === 'rage') { a.flags.delete('rage'); a.power = this.basePower; }
    if (effect === 'time_slow') this.loop?.setScale('time_slow', 1);
  }

  /** Cancels every running effect (death, mission reset). */
  clear(): void { for (const k of [...this.timers.keys()]) this.end(k); }

  private foes(ctx: KitContext, radius: number): Actor[] {
    const a = this.actor;
    return ctx.actors
      .filter((o) => o !== a && !o.dead && a.isHostileTo(o) && Math.hypot(o.pos.x - a.pos.x, o.pos.z - a.pos.z) <= radius)
      .sort((p, q) => Math.hypot(p.pos.x - a.pos.x, p.pos.z - a.pos.z) - Math.hypot(q.pos.x - a.pos.x, q.pos.z - a.pos.z));
  }

  private shoot(ctx: KitContext, kind: 'arrow' | 'bolt' | 'bullet' | 'sonic' | 'grenade', dir: V3, speed: number, damage: number,
    extra: { blast?: { radius: number; damage: number }; stun?: number; fuse?: number; range?: number } = {}): void {
    const from = this.actor.chest();
    ctx.projectiles.spawn({ owner: this.actor, kind, pos: from, dir, speed, damage, ...extra });
    ctx.fx?.('trail', from, { to: { x: from.x + dir.x * 3, y: from.y + dir.y * 3, z: from.z + dir.z * 3 } });
  }

  private fire(s: SlotState, ctx: KitContext): boolean {
    const a = this.actor;
    const atk = s.atk;
    const aim = norm(ctx.aim);
    // Face where we're shooting.
    const h = Math.hypot(aim.x, aim.z);
    if (h > 1e-6) a.ctrl.facing = { x: aim.x / h, y: 0, z: aim.z / h };
    switch (atk.kind) {
      case 'melee': {
        const hit = meleeHit(a, MELEE_RANGE, 120, s.damage, ctx.actors);
        for (const o of hit) ctx.fx?.('spark', o.chest());
        return true;
      }
      case 'arrow': {
        if (atk.effect === 'cycle') {
          // Trick arrow: alternates an explosive head and a stun head.
          const explosive = this.trick++ % 2 === 0;
          this.shoot(ctx, 'arrow', aim, 85, s.damage, explosive ? { blast: { radius: 3.5, damage: s.damage } } : { stun: 2.5 });
          return true;
        }
        const n = Math.max(1, atk.spread ?? 1);
        for (let i = 0; i < n; i++) {
          const off = ((i - (n - 1) / 2) * 6 * Math.PI) / 180;
          this.shoot(ctx, 'arrow', rotY(aim, off), atk.speed ?? 95, s.damage);
        }
        return true;
      }
      case 'explosive_arrow':
        this.shoot(ctx, 'arrow', aim, 75, 0, { blast: { radius: 5.5, damage: s.damage } });
        return true;
      case 'bolt':
        this.shoot(ctx, 'bolt', aim, atk.speed ?? 55, s.damage, atk.element === 'shock' ? { stun: 0.6 } : {});
        return true;
      case 'sonic':
        this.shoot(ctx, 'sonic', aim, 40, s.damage, { range: 15 });
        ctx.fx?.('shockwave', a.chest(), { radius: 2 });
        return true;
      case 'gun':
        this.shoot(ctx, 'bullet', aim, 160, s.damage);
        ctx.fx?.('flash', a.chest());
        return true;
      case 'frag_grenade': {
        const dir = norm({ x: aim.x, y: aim.y + 0.35, z: aim.z });
        this.shoot(ctx, 'grenade', dir, 24, 0, { fuse: 1.3, blast: { radius: 6.5, damage: s.damage } });
        return true;
      }
      case 'sonic_scream':
        areaDamage(a, a.chest(), 28, s.damage, ctx.actors, 38, { dir: aim, cos: 0.55 });
        ctx.fx?.('shockwave', a.chest(), { radius: 28 });
        return true;
      case 'arrow_storm': {
        const targets = this.foes(ctx, 35).slice(0, 8);
        const from = a.chest();
        for (let i = 0; i < 8; i++) {
          const t = targets[i % Math.max(1, targets.length)];
          const dir = t ? norm({ x: t.pos.x - from.x, y: t.pos.y + 1 - from.y, z: t.pos.z - from.z }) : rotY(aim, ((i - 3.5) * 5 * Math.PI) / 180);
          this.shoot(ctx, 'arrow', dir, 90, s.damage);
        }
        return true;
      }
      case 'smoke_bomb':
        for (const o of this.foes(ctx, 9)) o.stunT = Math.max(o.stunT, 2.5);
        this.start('invisible', 3.5);
        ctx.fx?.('smoke', a.pos, { radius: 9 });
        return true;
      case 'invisibility':
        this.start('invisible', 8);
        ctx.fx?.('smoke', a.pos, { radius: 2 });
        return true;
      case 'rage':
        this.start('rage', 8);
        ctx.fx?.('ring', a.pos, { color: '#ff2a3a', radius: 3 });
        return true;
      case 'time_slow':
        if (!ctx.loop) return false;
        this.loop = ctx.loop;
        this.start('time_slow', 5);
        ctx.fx?.('ring', a.chest(), { color: '#ffd23a', radius: 6 });
        return true;
      case 'blitz': {
        const targets = this.foes(ctx, 38).slice(0, 7);
        if (!targets.length) return false;
        a.ctrl.invulnT = Math.max(a.ctrl.invulnT, 0.8);
        let prev = a.chest();
        for (const o of targets) {
          applyDamage(o, s.damage, a, { x: 0, y: 4, z: 0 });
          ctx.fx?.('lightning', prev, { to: o.chest(), color: '#ffd23a' });
          prev = o.chest();
        }
        // Finish beside the last one hit.
        const last = targets[targets.length - 1];
        const back = norm({ x: a.pos.x - last.pos.x, y: 0, z: a.pos.z - last.pos.z });
        a.ctrl.pos = { x: last.pos.x + back.x * 1.5, y: last.pos.y, z: last.pos.z + back.z * 1.5 };
        a.ctrl.vel = { x: 0, y: 0, z: 0 };
        return true;
      }
      case 'grapple':
        return this.grapple(ctx, aim);
      default:
        return false;
    }
  }

  /** Fires a line along `aim`; a hit near a roof edge pulls the actor up and over it. */
  private grapple(ctx: KitContext, aim: V3): boolean {
    const a = this.actor;
    const from = a.chest();
    const hit = ctx.world.raycast(from, aim, GRAPPLE_RANGE);
    if (!hit || hit.dist < 2) return false;
    const box = hit.box;
    let target: V3;
    let ledge = false;
    if (box && Math.abs(hit.normal.y) < 0.5 && box.max.y - hit.point.y <= 3) {
      // A wall within 3 m of its top: land half a metre in from the edge.
      target = { x: hit.point.x - hit.normal.x * 0.5, y: box.max.y, z: hit.point.z - hit.normal.z * 0.5 };
      ledge = true;
    } else {
      target = { x: hit.point.x + hit.normal.x * 0.6, y: hit.point.y + hit.normal.y * 0.6 - 0.9, z: hit.point.z + hit.normal.z * 0.6 };
    }
    a.ctrl.pullTo = target;
    a.ctrl.pullLedge = ledge;
    ctx.fx?.('trail', from, { to: hit.point, color: '#cfd6dc' });
    return true;
  }
}
