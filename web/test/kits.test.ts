import { describe, expect, it } from 'vitest';
import { Actor } from '../src/actors/actor';
import { Kit, type KitContext } from '../src/combat/kits';
import { Projectiles } from '../src/combat/projectiles';
import { getCharacter, type CharacterDef } from '../src/core/roster';
import { shadowDemonDef } from '../src/core/npcs';
import { Loop } from '../src/core/loop';
import { CollisionWorld, type AABB } from '../src/world/collision';

const DT = 1 / 60;
const world = (boxes: AABB[] = []) => new CollisionWorld(boxes, { x0: -500, z0: -500, x1: 500, z1: 500 });
const foeDef = (): CharacterDef => ({ ...getCharacter('malcolm_merlyn'), id: 'foe', health: 200, side: 'villain' });

function setup(id: string | CharacterDef, boxes: AABB[] = []) {
  const w = world(boxes);
  const def = typeof id === 'string' ? getCharacter(id) : id;
  const a = new Actor(def.id, def, w, def.side);
  a.ctrl.pos = { x: 0, y: 0, z: 0 };
  a.ctrl.facing = { x: 0, y: 0, z: -1 };
  const projectiles = new Projectiles();
  const actors = [a];
  const ctx: KitContext = { world: w, actors, projectiles, aim: { x: 0, y: 0, z: -1 } };
  return { w, a, kit: new Kit(a, def), ctx, projectiles, actors };
}

describe('kits', () => {
  it('each slice character constructs', () => {
    for (const id of ['green_arrow', 'speedy', 'spartan', 'black_canary', 'flash', 'malcolm_merlyn']) expect(() => new Kit(setup(id).a, getCharacter(id))).not.toThrow();
    expect(() => setup(shadowDemonDef())).not.toThrow();
  });

  it('a kind without a port throws', () => {
    const def = { ...getCharacter('green_arrow'), special: { kind: 'nonexistent_power' } };
    expect(() => setup(def)).toThrow(/nonexistent_power/);
  });

  it("Green Arrow's trick arrow can't be used again for 0.8 s", () => {
    const { kit, ctx } = setup('green_arrow');
    expect(kit.use('secondary', ctx)).toBe(true);
    expect(kit.use('secondary', ctx)).toBe(false);
    for (let i = 0; i < 45; i++) kit.step(DT);
    expect(kit.ready('secondary')).toBe(false);
    for (let i = 0; i < 4; i++) kit.step(DT);
    expect(kit.ready('secondary')).toBe(true);
  });

  it("the Flash's flurry cooldown is 0.12", () => {
    expect(setup('flash').kit.cooldown('primary')).toBeCloseTo(0.12, 5);
  });

  it("Speedy's primary spawns 3 projectiles", () => {
    const { kit, ctx, projectiles } = setup('speedy');
    kit.use('primary', ctx);
    expect(projectiles.live.length).toBe(3);
  });

  it('time_slow slows the loop for its duration, then restores it', () => {
    const { kit, ctx } = setup('flash');
    const loop = new Loop((dt) => kit.step(dt), () => {});
    ctx.loop = loop;
    expect(kit.use('special', ctx)).toBe(true);
    loop.advance(2);
    expect(loop.timeScale).toBeLessThan(1);
    loop.advance(4);
    expect(loop.timeScale).toBe(1);
  });

  it('grapple aimed at a building edge pulls the player onto the roof', () => {
    const roof: AABB = { min: { x: 10, y: 0, z: -10 }, max: { x: 20, y: 12, z: 10 } };
    const { a, kit, ctx } = setup('green_arrow', [roof]);
    const from = a.chest();
    const to = { x: 10, y: 11.4, z: 0 };
    const l = Math.hypot(to.x - from.x, to.y - from.y, to.z - from.z);
    ctx.aim = { x: (to.x - from.x) / l, y: (to.y - from.y) / l, z: (to.z - from.z) / l };
    expect(kit.use('utility', ctx)).toBe(true);
    const still = { move: { x: 0, y: 0, z: 0 }, jump: false, jumpHeld: false, sprint: false, descend: false, dodge: false };
    for (let i = 0; i < 150; i++) { kit.step(DT); a.ctrl.step(DT, still); }
    expect(a.pos.y).toBeCloseTo(12, 0);
    expect(a.pos.x).toBeGreaterThan(10);
    expect(a.ctrl.grounded).toBe(true);
  });

  it('frag_grenade damages actors inside its radius, not outside', () => {
    const { a, kit, ctx, actors, projectiles, w } = setup('spartan');
    const near = new Actor('near', foeDef(), w, 'villain');
    const far = new Actor('far', foeDef(), w, 'villain');
    actors.push(near, far);
    // Throw straight down a lane; find where it lands, then stand the foes around that point.
    kit.use('special', ctx);
    const g = projectiles.live[0];
    expect(g.kind).toBe('grenade');
    let landed: { x: number; y: number; z: number } | null = null;
    near.ctrl.pos = { x: 1000, y: 0, z: 1000 };
    far.ctrl.pos = { x: 1000, y: 0, z: 1000 };
    const probe = new Projectiles();
    probe.spawn({ ...g, onHit: (_p, point) => { landed = point; } });
    for (let i = 0; i < 240 && !landed; i++) probe.step(DT, w, []);
    expect(landed).not.toBeNull();
    const L = landed!;
    near.ctrl.pos = { x: L.x + 3, y: 0, z: L.z };
    far.ctrl.pos = { x: L.x + 12, y: 0, z: L.z };
    for (let i = 0; i < 240 && projectiles.live.length; i++) projectiles.step(DT, w, [a, near, far]);
    expect(near.hp).toBeLessThan(200);
    expect(far.hp).toBe(200);
  });
});
