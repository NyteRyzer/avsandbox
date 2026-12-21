import { expect, test } from 'vitest';
import { CELL, ROAD, STAR_CENTER, HALF, generateStarCity, nearestRoadPoint, rooftopNear, snapToRoad, type Building } from '../src/world/layout';

const city = generateStarCity(1987);

test('same seed, same city', () => {
  expect(generateStarCity(1987)).toEqual(city);
});

test('landmarks exist', () => {
  const names = city.landmarks.map((l) => l.name);
  for (const n of ['Star City Downtown', 'Queen Consolidated', 'SCPD', 'Verdant']) expect(names).toContain(n);
});

test('Queen Consolidated is 210 m', () => {
  const q = city.buildings.find((b) => b.landmark === 'queen')!;
  expect(q.y0 + q.h).toBe(210);
  const scpd = city.buildings.find((b) => b.landmark === 'scpd')!;
  expect(scpd.h).toBe(26);
});

test('building count is city-sized', () => {
  expect(city.buildings.length).toBeGreaterThan(300);
  expect(city.buildings.length).toBeLessThan(900);
});

const overlap3 = (a: Building, b: Building) =>
  a.x0 < b.x1 - 0.01 && b.x0 < a.x1 - 0.01 && a.z0 < b.z1 - 0.01 && b.z0 < a.z1 - 0.01
  && a.y0 < b.y0 + b.h - 0.01 && b.y0 < a.y0 + a.h - 0.01;

test('no two buildings overlap', () => {
  const bs = city.buildings;
  for (let i = 0; i < bs.length; i++) for (let j = i + 1; j < bs.length; j++) {
    if (overlap3(bs[i], bs[j])) throw new Error(`overlap ${i} ${j} ${JSON.stringify(bs[i])} ${JSON.stringify(bs[j])}`);
  }
});

test('no building sits on a road strip', () => {
  const x0 = STAR_CENTER.x - HALF, z0 = STAR_CENTER.z - HALF;
  for (const b of city.buildings) {
    for (let k = 0; k <= 14; k++) {
      const rx = x0 + k * CELL, rz = z0 + k * CELL;
      expect(b.x1 <= rx - ROAD / 2 || b.x0 >= rx + ROAD / 2, `x road ${k}`).toBe(true);
      expect(b.z1 <= rz - ROAD / 2 || b.z0 >= rz + ROAD / 2, `z road ${k}`).toBe(true);
    }
  }
});

test('nearestRoadPoint lands on a road line', () => {
  const p = nearestRoadPoint({ x: STAR_CENTER.x + 3, y: 0, z: STAR_CENTER.z + 25 });
  const offX = Math.abs(p.x / CELL - Math.round(p.x / CELL)) * CELL;
  const offZ = Math.abs(p.z / CELL - Math.round(p.z / CELL)) * CELL;
  expect(Math.min(offX, offZ)).toBeLessThan(0.01);
  expect(p.y).toBeCloseTo(0.7);
});

test('snapToRoad clamps points off the island onto the grid', () => {
  const p = snapToRoad({ x: STAR_CENTER.x + 2000, y: 5, z: STAR_CENTER.z });
  expect(p.x).toBeLessThanOrEqual(STAR_CENTER.x + HALF);
});

test('rooftopNear downtown is a real roof', () => {
  const r = rooftopNear(city, city.landmarks.find((l) => l.name === 'Star City Downtown')!.pos)!;
  expect(r.y).toBeGreaterThanOrEqual(15);
  expect(r.y).toBeLessThanOrEqual(71);
});

test('parked cars sit in the kerb lane, not in buildings', () => {
  expect(city.parkedCars.length).toBeGreaterThan(50);
  for (const c of city.parkedCars.slice(0, 50)) {
    for (const b of city.buildings) expect(c.x > b.x0 && c.x < b.x1 && c.z > b.z0 && c.z < b.z1).toBe(false);
  }
});
