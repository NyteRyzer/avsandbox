// An actor's game state: who it is, its health and power, and its body's
// controller. Ported from the state half of scripts/actors/actor.gd.
import type { CharacterDef } from '../core/roster';
import type { CollisionWorld } from '../world/collision';
import type { V3 } from '../world/layout';
import { Controller, type Movement } from './controller';

export type Side = 'hero' | 'villain' | 'civilian';

const MOVEMENTS: Movement[] = ['run', 'speed', 'grapple'];

export class Actor {
  hp: number;
  maxHp: number;
  /** Damage multiplier (roster `power`; story foes carry the difficulty ramp here). */
  power: number;
  /** Special-move meter, 0..100. */
  energy = 100;
  dead = false;
  boss = false;
  stunT = 0;
  blocking = false;
  /** Damage taken since the last stagger. */
  staggerAcc = 0;
  readonly flags = new Set<string>();
  /** Shown name (bosses get " (BOSS)"). */
  name: string;
  readonly ctrl: Controller;

  constructor(readonly id: string, readonly def: CharacterDef, world: CollisionWorld, public side: Side = def.side, parkour = true) {
    this.name = def.name;
    this.maxHp = def.health;
    this.hp = def.health;
    this.power = def.power ?? 1;
    const movement = (MOVEMENTS as string[]).includes(def.movement) ? (def.movement as Movement) : 'run';
    this.ctrl = new Controller(world, movement, def.speed || 1, parkour && side !== 'civilian');
  }

  get pos(): V3 { return this.ctrl.pos; }

  get invulnerable(): boolean { return this.ctrl.invulnT > 0 || this.flags.has('invuln'); }

  isHostileTo(o: Actor): boolean {
    if (o === this || this.side === 'civilian' || o.side === 'civilian') return false;
    return this.side !== o.side;
  }

  /** A boss has `mult` times the health. */
  makeBoss(mult: number): void {
    this.boss = true;
    this.maxHp = Math.round(this.def.health * mult);
    this.hp = this.maxHp;
  }

  forward(): V3 { return { ...this.ctrl.facing }; }

  chest(): V3 { return { x: this.pos.x, y: this.pos.y + 1.3, z: this.pos.z }; }
}
