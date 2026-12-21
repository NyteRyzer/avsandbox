// The static collision world: axis-aligned boxes in a uniform grid, the island
// as a ground plane at y = 0, and the sea around it. Characters are vertical
// cylinders (the capsule's radius and height) resolved against the boxes.
import { LAND, STAR_CENTER, type V3 } from './layout';

export interface AABB { min: V3; max: V3 }
export interface RayHit { point: V3; normal: V3; dist: number; box: AABB | null }
export interface SweepResult { pos: V3; hitNormal: V3 | null; grounded: boolean; ceiling: boolean }

const CELL = 32;
const STEP_UP = 0.35;
export const SEA_FLOOR = -3;

export class CollisionWorld {
  private readonly cells = new Map<string, number[]>();
  readonly land: { x0: number; z0: number; x1: number; z1: number };

  constructor(readonly boxes: AABB[], land?: { x0: number; z0: number; x1: number; z1: number }) {
    this.land = land ?? { x0: STAR_CENTER.x - LAND, z0: STAR_CENTER.z - LAND, x1: STAR_CENTER.x + LAND, z1: STAR_CENTER.z + LAND };
    boxes.forEach((b, i) => {
      for (let ix = Math.floor(b.min.x / CELL); ix <= Math.floor(b.max.x / CELL); ix++) {
        for (let iz = Math.floor(b.min.z / CELL); iz <= Math.floor(b.max.z / CELL); iz++) {
          const k = `${ix},${iz}`;
          let list = this.cells.get(k);
          if (!list) { list = []; this.cells.set(k, list); }
          list.push(i);
        }
      }
    });
  }

  /** Box indices near a point (within `r` horizontally). */
  near(x: number, z: number, r: number): number[] {
    const out = new Set<number>();
    for (let ix = Math.floor((x - r) / CELL); ix <= Math.floor((x + r) / CELL); ix++) {
      for (let iz = Math.floor((z - r) / CELL); iz <= Math.floor((z + r) / CELL); iz++) {
        for (const i of this.cells.get(`${ix},${iz}`) ?? []) out.add(i);
      }
    }
    return [...out];
  }

  isWater(x: number, z: number): boolean {
    const l = this.land;
    return x < l.x0 || x > l.x1 || z < l.z0 || z > l.z1;
  }

  groundHeight(x: number, z: number): number {
    let h = this.isWater(x, z) ? SEA_FLOOR : 0;
    for (const i of this.near(x, z, 0)) {
      const b = this.boxes[i];
      if (x >= b.min.x && x <= b.max.x && z >= b.min.z && z <= b.max.z) h = Math.max(h, b.max.y);
    }
    return h;
  }

  /** The box a character's middle (0.9 m above `pos`) is buried in, if any. */
  insideBox(pos: V3): AABB | null {
    const y = pos.y + 0.9;
    for (const i of this.near(pos.x, pos.z, 0)) {
      const b = this.boxes[i];
      if (pos.x > b.min.x + 0.05 && pos.x < b.max.x - 0.05 && pos.z > b.min.z + 0.05 && pos.z < b.max.z - 0.05
        && y > b.min.y + 0.05 && y < b.max.y - 0.05) return b;
    }
    return null;
  }

  raycast(from: V3, dir: V3, maxDist: number): RayHit | null {
    let best: RayHit | null = null;
    const seen = new Set<number>();
    const stepLen = CELL * 0.5;
    const n = Math.ceil(maxDist / stepLen);
    for (let s = 0; s <= n; s++) {
      const t = Math.min(s * stepLen, maxDist);
      for (const i of this.near(from.x + dir.x * t, from.z + dir.z * t, stepLen)) {
        if (seen.has(i)) continue;
        seen.add(i);
        const h = rayBox(from, dir, this.boxes[i], maxDist);
        if (h && (!best || h.dist < best.dist)) best = h;
      }
      if (best && best.dist < t - stepLen) break;
    }
    // The street.
    if (dir.y < 0 && from.y > 0) {
      const t = -from.y / dir.y;
      if (t <= maxDist && (!best || t < best.dist)) {
        const px = from.x + dir.x * t, pz = from.z + dir.z * t;
        if (!this.isWater(px, pz)) best = { point: { x: px, y: 0, z: pz }, normal: { x: 0, y: 1, z: 0 }, dist: t, box: null };
      }
    }
    return best;
  }

  /** Moves a standing cylinder by `move`, sliding along walls and stepping up kerbs. */
  sweepCapsule(pos: V3, radius: number, height: number, move: V3): SweepResult {
    const len = Math.hypot(move.x, move.y, move.z);
    const steps = Math.max(1, Math.ceil(len / (radius * 0.8)));
    const p = { ...pos };
    const res: SweepResult = { pos: p, hitNormal: null, grounded: false, ceiling: false };
    for (let s = 0; s < steps; s++) {
      p.x += move.x / steps;
      p.y += move.y / steps;
      p.z += move.z / steps;
      this.resolve(p, radius, height, move.y, res);
    }
    return res;
  }

  private resolve(p: V3, r: number, h: number, vy: number, res: SweepResult): void {
    for (const i of this.near(p.x, p.z, r)) {
      const b = this.boxes[i];
      if (p.y >= b.max.y - 1e-4 || p.y + h <= b.min.y) continue;
      const cx = Math.max(b.min.x, Math.min(p.x, b.max.x));
      const cz = Math.max(b.min.z, Math.min(p.z, b.max.z));
      const dx = p.x - cx, dz = p.z - cz;
      const d2 = dx * dx + dz * dz;
      if (d2 >= r * r) continue;
      const upPen = b.max.y - p.y;
      if (upPen <= STEP_UP && vy <= 0.5) {
        p.y = b.max.y;
        res.grounded = true;
        continue;
      }
      if (vy > 0 && p.y < b.min.y && p.y + h - b.min.y <= 0.5) {
        p.y = b.min.y - h;
        res.ceiling = true;
        continue;
      }
      let nx: number, nz: number, push: number;
      if (d2 > 1e-10) {
        const d = Math.sqrt(d2);
        nx = dx / d; nz = dz / d; push = r - d;
      } else {
        // Centre inside the box: leave by the nearest side.
        const exits: [number, number, number][] = [
          [p.x - b.min.x, -1, 0], [b.max.x - p.x, 1, 0], [p.z - b.min.z, 0, -1], [b.max.z - p.z, 0, 1],
        ];
        exits.sort((a, c) => a[0] - c[0]);
        [push, nx, nz] = [exits[0][0] + r, exits[0][1], exits[0][2]];
      }
      p.x += nx * push;
      p.z += nz * push;
      res.hitNormal = { x: nx, y: 0, z: nz };
    }
    if (!this.isWater(p.x, p.z) && p.y < 0 && p.y > -1.5) {
      p.y = 0;
      res.grounded = true;
    }
  }
}

function rayBox(o: V3, d: V3, b: AABB, maxDist: number): RayHit | null {
  let tmin = 0, tmax = maxDist;
  let axis = -1, sign = 0;
  const comps: ('x' | 'y' | 'z')[] = ['x', 'y', 'z'];
  for (let a = 0; a < 3; a++) {
    const c = comps[a];
    if (Math.abs(d[c]) < 1e-12) {
      if (o[c] < b.min[c] || o[c] > b.max[c]) return null;
      continue;
    }
    let t1 = (b.min[c] - o[c]) / d[c];
    let t2 = (b.max[c] - o[c]) / d[c];
    let s = -1;
    if (t1 > t2) { [t1, t2] = [t2, t1]; s = 1; }
    if (t1 > tmin) { tmin = t1; axis = a; sign = s; }
    tmax = Math.min(tmax, t2);
    if (tmin > tmax) return null;
  }
  if (axis < 0) return null; // started inside
  const normal = { x: 0, y: 0, z: 0 };
  normal[comps[axis]] = sign;
  return { point: { x: o.x + d.x * tmin, y: o.y + d.y * tmin, z: o.z + d.z * tmin }, normal, dist: tmin, box: b };
}

/** Collision boxes for a city layout: buildings, parked cars and the kerbed sidewalk slabs. */
export function boxesFromLayout(city: { buildings: { x0: number; z0: number; x1: number; z1: number; y0: number; h: number }[];
  parkedCars: { kind: string; x: number; z: number; rotY: number }[];
  blocks?: { rect: { x0: number; z0: number; x1: number; z1: number }; kind: string }[] }): AABB[] {
  const out: AABB[] = city.buildings.map((b) => ({ min: { x: b.x0, y: b.y0, z: b.z0 }, max: { x: b.x1, y: b.y0 + b.h, z: b.z1 } }));
  for (const blk of city.blocks ?? []) {
    const r = blk.rect;
    out.push({ min: { x: r.x0, y: 0, z: r.z0 }, max: { x: r.x1, y: blk.kind === 'park' ? 0.2 : 0.16, z: r.z1 } });
  }
  for (const c of city.parkedCars) {
    if (c.kind !== 'car') continue;
    const along = Math.abs(Math.cos(c.rotY)) > 0.5; // rotY 0 / PI: car runs along z
    const hx = along ? 0.95 : 2.2, hz = along ? 2.2 : 0.95;
    out.push({ min: { x: c.x - hx, y: 0, z: c.z - hz }, max: { x: c.x + hx, y: 1.45, z: c.z + hz } });
  }
  return out;
}
