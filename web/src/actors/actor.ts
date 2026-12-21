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
  power = 100;
  dead = false;
  boss = false;
  stunT = 0;
  readonly flags = new Set<string>();
  readonly ctrl: Controller;

  constructor(readonly id: string, readonly def: CharacterDef, world: CollisionWorld, public side: Side = def.side, parkour = true) {
    this.maxHp = def.health;
    this.hp = def.health;
    const movement = (MOVEMENTS as string[]).includes(def.movement) ? (def.movement as Movement) : 'run';
    this.ctrl = new Controller(world, movement, def.speed || 1, parkour && side !== 'civilian');
  }

  get pos(): V3 { return this.ctrl.pos; }

  /** A boss has `mult` times the health. */
  makeBoss(mult: number): void {
    this.boss = true;
    this.maxHp = Math.round(this.def.health * mult);
    this.hp = this.maxHp;
  }

  forward(): V3 { return { ...this.ctrl.facing }; }

  chest(): V3 { return { x: this.pos.x, y: this.pos.y + 1.3, z: this.pos.z }; }
}
