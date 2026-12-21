import { expect, test } from 'vitest';
import { CollisionWorld, boxesFromLayout } from '../src/world/collision';
import { STAR_CENTER, generateStarCity } from '../src/world/layout';

const O = { x: STAR_CENTER.x, z: STAR_CENTER.z };
const world = new CollisionWorld([
  { min: { x: O.x + 10, y: 0, z: O.z - 10 }, max: { x: O.x + 20, y: 10, z: O.z + 10 } }, // 10 m block
  { min: { x: O.x - 30, y: 0, z: O.z - 5 }, max: { x: O.x - 20, y: 2, z: O.z + 5 } },   // 2 m wall
]);

test('ray down onto a 10 m box hits its top', () => {
  const h = world.raycast({ x: O.x + 15, y: 50, z: O.z }, { x: 0, y: -1, z: 0 }, 100)!;
  expect(h.point.y).toBeCloseTo(10);
  expect(h.normal.y).toBeCloseTo(1);
});

test('ray down on open ground hits the street at 0', () => {
  const h = world.raycast({ x: O.x, y: 50, z: O.z }, { x: 0, y: -1, z: 0 }, 100)!;
  expect(h.point.y).toBeCloseTo(0);
});

test('capsule walking into a wall stops at its radius', () => {
  let pos = { x: O.x, y: 0, z: O.z };
  for (let i = 0; i < 40; i++) pos = world.sweepCapsule(pos, 0.38, 1.85, { x: 0.5, y: 0, z: 0 }).pos;
  expect(pos.x).toBeCloseTo(O.x + 10 - 0.38, 2);
});

test('capsule slides along the wall', () => {
  const r = world.sweepCapsule({ x: O.x + 9.5, y: 0, z: O.z }, 0.38, 1.85, { x: 1, y: 0, z: 1 });
  expect(r.pos.z).toBeCloseTo(O.z + 1, 3);
  expect(r.hitNormal!.x).toBeCloseTo(-1);
});

test('capsule standing on a box top is grounded', () => {
  const r = world.sweepCapsule({ x: O.x + 15, y: 10.05, z: O.z }, 0.38, 1.85, { x: 0, y: -0.2, z: 0 });
  expect(r.grounded).toBe(true);
  expect(r.pos.y).toBeCloseTo(10);
});

test('street is ground on land', () => {
  const r = world.sweepCapsule({ x: O.x, y: 0.05, z: O.z }, 0.38, 1.85, { x: 0, y: -0.2, z: 0 });
  expect(r.grounded).toBe(true);
  expect(r.pos.y).toBeCloseTo(0);
});

test('insideBox finds a point inside a building', () => {
  expect(world.insideBox({ x: O.x + 15, y: 3, z: O.z })).not.toBeNull();
  expect(world.insideBox({ x: O.x, y: 3, z: O.z })).toBeNull();
});

test('the sea is water', () => {
  expect(world.isWater(O.x + 700, O.z)).toBe(true);
  expect(world.isWater(O.x, O.z)).toBe(false);
});

test('groundHeight is the highest top under a point', () => {
  expect(world.groundHeight(O.x + 15, O.z)).toBeCloseTo(10);
  expect(world.groundHeight(O.x, O.z)).toBeCloseTo(0);
  expect(world.groundHeight(O.x + 700, O.z)).toBeCloseTo(-3);
});

test('sidewalk slabs are kerbs you step onto', () => {
  const city = generateStarCity();
  const world = new CollisionWorld(boxesFromLayout(city));
  const blk = city.blocks.find((b) => b.kind !== 'park')!;
  const r = blk.rect;
  // From the road, 1 m out from the block's west edge, walk east onto the sidewalk.
  const z = (r.z0 + r.z1) / 2;
  const pick = city.buildings.some((b) => z > b.z0 - 1 && z < b.z1 + 1 && b.x0 < r.x0 + 3) ? r.z0 + 0.8 : z;
  const res = world.sweepCapsule({ x: r.x0 - 1, y: 0, z: pick }, 0.4, 1.8, { x: 1.6, y: -0.02, z: 0 });
  expect(res.pos.y).toBeCloseTo(0.16, 2);
  expect(res.pos.x).toBeGreaterThan(r.x0);
});
