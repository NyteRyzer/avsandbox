import { expect, it } from 'vitest';
import { Actor } from '../src/actors/actor';
import { EnemyBrain, PedestrianBrain, brainKitFor } from '../src/actors/ai';
import { getCharacter, type CharacterDef } from '../src/core/roster';
import { civilianDef } from '../src/core/npcs';
import { mulberry32 } from '../src/core/rng';
import { CollisionWorld } from '../src/world/collision';

const world = () => new CollisionWorld([], { x0: -500, z0: -500, x1: 500, z1: 500 });
const brawler = (): CharacterDef => ({
  ...getCharacter('malcolm_merlyn'), id: 'brawler', side: 'villain', movement: 'run',
  primary: { kind: 'melee', damage: 8 }, secondary: { kind: 'melee', damage: 10 },
});

it('an EnemyBrain 20 m away closes the distance and attacks within 4 s', () => {
  const w = world();
  const player = new Actor('ga', getCharacter('green_arrow'), w, 'hero');
  player.ctrl.pos = { x: 0, y: 0, z: 0 };
  const foe = new Actor('b', brawler(), w, 'villain');
  foe.ctrl.pos = { x: 0, y: 0, z: -20 };
  const brain = new EnemyBrain(foe, brainKitFor(foe.def), mulberry32(3));
  let attackedAt = -1, distAtAttack = Infinity;
  for (let i = 0; i < 240 && attackedAt < 0; i++) {
    const inp = brain.step(1 / 60, { target: player, actors: [player, foe] });
    foe.ctrl.step(1 / 60, inp);
    player.ctrl.step(1 / 60, { move: { x: 0, y: 0, z: 0 }, jump: false, jumpHeld: false, sprint: false, descend: false, dodge: false });
    if (inp.attack || inp.secondary) {
      attackedAt = i / 60;
      distAtAttack = Math.hypot(foe.pos.x - player.pos.x, foe.pos.z - player.pos.z);
    }
  }
  expect(attackedAt).toBeGreaterThan(0);
  expect(attackedAt).toBeLessThan(4);
  expect(distAtAttack).toBeLessThan(3.5);
});

it('a ranged foe keeps its distance and shoots', () => {
  const w = world();
  const player = new Actor('ga', getCharacter('green_arrow'), w, 'hero');
  const foe = new Actor('m', getCharacter('malcolm_merlyn'), w, 'villain');
  foe.ctrl.pos = { x: 0, y: 0, z: -16 };
  const brain = new EnemyBrain(foe, brainKitFor(foe.def), mulberry32(4));
  let shots = 0;
  for (let i = 0; i < 300; i++) {
    const inp = brain.step(1 / 60, { target: player, actors: [player, foe] });
    foe.ctrl.step(1 / 60, inp);
    if (inp.attack || inp.secondary) shots++;
  }
  expect(shots).toBeGreaterThan(1);
  expect(Math.hypot(foe.pos.x, foe.pos.z)).toBeGreaterThan(6);
});

it('a pedestrian flees from a death within 25 m', () => {
  const w = world();
  const civ = new Actor('c', civilianDef(mulberry32(1)), w, 'civilian');
  civ.ctrl.pos = { x: 0, y: 0, z: 0 };
  const brain = new PedestrianBrain(civ, mulberry32(2));
  brain.alarm({ x: 10, y: 0, z: 0 });
  for (let i = 0; i < 120; i++) civ.ctrl.step(1 / 60, brain.step(1 / 60));
  expect(civ.pos.x).toBeLessThan(-4);
  // An alarm 40 m away is ignored.
  const calm = new PedestrianBrain(civ, mulberry32(2));
  calm.alarm({ x: 40, y: 0, z: 0 });
  expect(calm.fleeing).toBe(false);
});

it('asking for a special leaves the energy for the kit to spend', () => {
  const w = world();
  const foe = new Actor('m', getCharacter('malcolm_merlyn'), w, 'villain');
  const hero = new Actor('h', getCharacter('green_arrow'), w, 'hero');
  hero.ctrl.pos = { x: 0, y: 0, z: -8 };
  const brain = new EnemyBrain(foe, brainKitFor(foe.def), () => 0);
  const out = brain.step(1 / 60, { target: hero, actors: [foe, hero] });
  expect(out.special).toBe(true);
  expect(foe.energy).toBe(100);
});
