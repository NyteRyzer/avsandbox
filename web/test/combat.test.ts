import { describe, expect, it } from 'vitest';
import { Actor } from '../src/actors/actor';
import { getCharacter, type CharacterDef } from '../src/core/roster';
import { CollisionWorld, type AABB } from '../src/world/collision';
import { applyDamage, combatEvents, meleeHit, nearestTarget } from '../src/combat/combat';
import { Projectiles } from '../src/combat/projectiles';

const world = (boxes: AABB[] = []) => new CollisionWorld(boxes, { x0: -500, z0: -500, x1: 500, z1: 500 });
const dummy = (hp = 100, side: 'hero' | 'villain' = 'villain'): CharacterDef => ({
  ...getCharacter('malcolm_merlyn'), id: 'dummy', health: hp, side,
});
function at(a: Actor, x: number, z: number, face = { x: 0, y: 0, z: -1 }): Actor {
  a.ctrl.pos = { x, y: 0, z };
  a.ctrl.facing = face;
  a.ctrl.grounded = true;
  return a;
}
const none = { x: 0, y: 0, z: 0 };

describe('damage', () => {
  it('a 24-damage arrow from Green Arrow takes a 100-hp target to 76', () => {
    const w = world();
    const ga = at(new Actor('green_arrow', getCharacter('green_arrow'), w, 'hero'), 0, 0);
    const t = at(new Actor('t', dummy(), w), 0, -10, { x: 0, y: 0, z: 1 });
    const r = applyDamage(t, 24, ga, none);
    expect(t.hp).toBe(76);
    expect(r.dealt).toBe(24);
  });

  it('with power 0.55, 20 damage becomes 11', () => {
    const w = world();
    const src = at(new Actor('s', dummy(100, 'villain'), w), 0, 0);
    src.power = 0.55;
    const t = at(new Actor('t', dummy(100, 'hero'), w, 'hero'), 0, -3);
    expect(applyDamage(t, 20, src, none).dealt).toBeCloseTo(11, 5);
  });

  it('a frontal block deals 30%, a block from behind full damage', () => {
    const w = world();
    const src = at(new Actor('s', dummy(), w), 0, -5);
    const front = at(new Actor('t', dummy(200, 'hero'), w, 'hero'), 0, 0, { x: 0, y: 0, z: -1 }); // facing the source
    front.blocking = true;
    expect(applyDamage(front, 20, src, none)).toMatchObject({ dealt: 6, blocked: true });
    const back = at(new Actor('t2', dummy(200, 'hero'), w, 'hero'), 0, 0, { x: 0, y: 0, z: 1 }); // back to the source
    back.blocking = true;
    expect(applyDamage(back, 20, src, none)).toMatchObject({ dealt: 20, blocked: false });
  });

  it('dodge invulnerability deals 0', () => {
    const w = world();
    const src = at(new Actor('s', dummy(), w), 0, -5);
    const t = at(new Actor('t', dummy(100, 'hero'), w, 'hero'), 0, 0);
    t.ctrl.invulnT = 0.2;
    expect(applyDamage(t, 30, src, none).dealt).toBe(0);
    expect(t.hp).toBe(100);
  });

  it('staggers once accumulated damage passes 25% of max hp', () => {
    const w = world();
    const src = at(new Actor('s', dummy(100, 'hero'), w, 'hero'), 0, -5);
    const t = at(new Actor('t', dummy(100), w), 0, 0);
    expect(applyDamage(t, 20, src, none).staggered).toBe(false);
    expect(applyDamage(t, 10, src, none).staggered).toBe(true);
    expect(t.stunT).toBeGreaterThan(0);
  });

  it('reaching 0 hp sets dead and emits actor_died exactly once', () => {
    const w = world();
    const src = at(new Actor('s', dummy(100, 'hero'), w, 'hero'), 0, -5);
    const t = at(new Actor('t', dummy(30), w), 0, 0);
    let died = 0;
    const fn = () => { died++; };
    combatEvents.on('actor_died', fn);
    expect(applyDamage(t, 50, src, none).killed).toBe(true);
    applyDamage(t, 50, src, none);
    combatEvents.off('actor_died', fn);
    expect(t.dead).toBe(true);
    expect(died).toBe(1);
  });
});

describe('melee and targeting', () => {
  it('a melee arc of 90° misses a target behind the attacker', () => {
    const w = world();
    const a = at(new Actor('a', dummy(100, 'hero'), w, 'hero'), 0, 0, { x: 0, y: 0, z: -1 });
    const ahead = at(new Actor('f', dummy(), w), 0, -1.5);
    const behind = at(new Actor('b', dummy(), w), 0, 1.5);
    const hit = meleeHit(a, 2.4, 90, 10, [a, ahead, behind]);
    expect(hit).toEqual([ahead]);
    expect(behind.hp).toBe(100);
  });

  it('lock-on picks the nearest foe in the cone', () => {
    const w = world();
    const p = at(new Actor('p', dummy(100, 'hero'), w, 'hero'), 0, 0, { x: 0, y: 0, z: -1 });
    const far = at(new Actor('far', dummy(), w), 0, -20);
    const near = at(new Actor('near', dummy(), w), 1, -6);
    const side = at(new Actor('side', dummy(), w), 4, 0);
    expect(nearestTarget(p, [p, far, near, side])).toBe(near);
  });
});

describe('projectiles', () => {
  it('an arrow at 60 m/s stops at a wall and does not hit the actor behind it', () => {
    const w = world([{ min: { x: -5, y: 0, z: -11 }, max: { x: 5, y: 6, z: -10 } }]);
    const ga = at(new Actor('ga', getCharacter('green_arrow'), w, 'hero'), 0, 0);
    const t = at(new Actor('t', dummy(), w), 0, -15);
    const pr = new Projectiles();
    pr.spawn({ owner: ga, kind: 'arrow', pos: { x: 0, y: 1.3, z: -0.5 }, dir: { x: 0, y: 0, z: -1 }, speed: 60, damage: 24 });
    const impacts = [];
    for (let i = 0; i < 60; i++) impacts.push(...pr.step(1 / 60, w, [ga, t]));
    expect(t.hp).toBe(100);
    expect(pr.live.length).toBe(0);
    expect(impacts[0].point.z).toBeCloseTo(-10, 1);
  });

  it('an arrow hits an actor in the open', () => {
    const w = world();
    const ga = at(new Actor('ga', getCharacter('green_arrow'), w, 'hero'), 0, 0);
    const t = at(new Actor('t', dummy(), w), 0, -15);
    const pr = new Projectiles();
    pr.spawn({ owner: ga, kind: 'arrow', pos: { x: 0, y: 1.3, z: -0.5 }, dir: { x: 0, y: 0, z: -1 }, speed: 60, damage: 24 });
    for (let i = 0; i < 60; i++) pr.step(1 / 60, w, [ga, t]);
    expect(t.hp).toBe(76);
  });
});
