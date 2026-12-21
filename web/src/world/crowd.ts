// Passers-by: up to 24 pedestrians within 150 m of the player, in everyday
// clothes or a roster character's civilian look, wandering with a
// PedestrianBrain. They are recycled out of sight rather than despawned, and
// keep clear of a story fight (within 60 m of it).
import type { Actor } from '../actors/actor';
import { PedestrianBrain } from '../actors/ai';
import { mulberry32 } from '../core/rng';
import { all, type CharacterDef } from '../core/roster';
import { civilianDef } from '../core/npcs';
import { combatEvents } from '../combat/combat';
import { snapToRoad, type V3 } from './layout';

export interface CrowdHost {
  player: Actor;
  spawnActor(def: CharacterDef, pos: V3, side?: Actor['side']): Actor;
  despawn(a: Actor): void;
  brains: Map<Actor, unknown>;
  /** Whether a point is in front of the camera and near enough to see. */
  inView(p: V3): boolean;
}

const MAX = 24;
const NEAR = 150;
const FAR = 175;
const FIGHT_CLEAR = 60;

export class Crowd {
  readonly people: Actor[] = [];
  private brains = new Map<Actor, PedestrianBrain>();
  private rnd = mulberry32(4242);
  private spawnT = 0;
  private n = 0;
  enabled = true;

  constructor(private readonly host: CrowdHost) {
    // Trouble nearby sends people running.
    combatEvents.on('damaged', ({ actor }) => { for (const b of this.brains.values()) b.alarm(actor.pos); });
  }

  private defFor(): CharacterDef {
    const base = civilianDef(this.rnd, this.n++);
    // A third wear a roster character's civvies.
    if (this.rnd() < 0.33) {
      const withLook = all().filter((c) => c.civilian);
      const c = withLook[Math.floor(this.rnd() * withLook.length)];
      if (c?.civilian) return { ...base, look: c.civilian.look };
    }
    return base;
  }

  /** A road point 40–150 m away, out of view if possible. */
  private spot(): V3 | null {
    const p = this.host.player.pos;
    for (let i = 0; i < 12; i++) {
      const a = this.rnd() * Math.PI * 2, d = 40 + this.rnd() * (NEAR - 40);
      const q = snapToRoad({ x: p.x + Math.cos(a) * d, y: 0, z: p.z + Math.sin(a) * d }, (this.rnd() < 0.5 ? -1 : 1) * 6.5);
      if (!this.host.inView(q) || i === 11) return { x: q.x, y: 0.5, z: q.z };
    }
    return null;
  }

  private place(a: Actor, at: V3): void {
    a.ctrl.pos = { ...at };
    a.ctrl.vel = { x: 0, y: 0, z: 0 };
    a.dead = false;
    a.hp = a.maxHp;
    const b = new PedestrianBrain(a, this.rnd);
    this.brains.set(a, b);
    this.host.brains.set(a, b);
  }

  /** `fight`: the centre of a story fight to keep clear of. */
  step(dt: number, fight: V3 | null): void {
    const p = this.host.player.pos;
    if (!this.enabled) return;
    this.spawnT -= dt;
    if (this.people.length < MAX && this.spawnT <= 0) {
      this.spawnT = 0.4;
      const at = this.spot();
      if (at && !(fight && Math.hypot(at.x - fight.x, at.z - fight.z) < FIGHT_CLEAR)) {
        const a = this.host.spawnActor(this.defFor(), at, 'civilian');
        this.people.push(a);
        this.place(a, at);
      }
    }
    for (const a of this.people) {
      const d = Math.hypot(a.pos.x - p.x, a.pos.z - p.z);
      const nearFight = fight && Math.hypot(a.pos.x - fight.x, a.pos.z - fight.z) < FIGHT_CLEAR;
      if (nearFight) this.brains.get(a)?.alarm({ x: fight!.x, y: 0, z: fight!.z });
      if ((d > FAR || nearFight || a.dead) && !this.host.inView(a.pos)) {
        const at = this.spot();
        if (at && !(fight && Math.hypot(at.x - fight.x, at.z - fight.z) < FIGHT_CLEAR)) this.place(a, at);
      }
    }
  }

  clear(): void {
    for (const a of this.people) this.host.despawn(a);
    this.people.length = 0;
    this.brains.clear();
  }
}
