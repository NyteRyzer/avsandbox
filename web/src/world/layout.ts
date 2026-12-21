// Star City's layout, generated from the Godot game's city rules (city.gd:
// _build_island, _build_block, _build_island_landmarks, _park_car,
// snap_to_road). Pure data: the view builds meshes from it, the collision
// world builds boxes from it.
import { mulberry32 } from '../core/rng';

export interface V3 { x: number; y: number; z: number }
export interface Rect { x0: number; z0: number; x1: number; z1: number }

export const CELL = 80;
export const ROAD = 16;
export const BLOCK = CELL - ROAD;
export const N = 14;
export const LM_OFF = 3;
export const HALF = N * CELL * 0.5;
export const SHORE = 50;
export const LAND = HALF + SHORE;
export const STAR_CENTER = { x: -1440, z: -560 };
export const SEED = 1987;

/** Star City's style (STYLES[0] in city.gd). */
export const STYLE = {
  facades: ['#363d45', '#262d33', '#454842'], glass: '#2a3c48', minH: 14, maxH: 200, towers: 0.55, lights: 0.75,
};

/** Landmark blocks for island 0, keyed "i,j" before the LM_OFF offset. */
export const LANDMARK_BLOCKS: Record<string, 'queen' | 'verdant' | 'park' | 'scpd'> = {
  '3,3': 'queen', '5,6': 'verdant', '4,4': 'park', '1,2': 'scpd',
};

export type Mat = 'facade0' | 'facade1' | 'facade2' | 'glass' | 'glades' | 'dark';
export type BlockKind = 'normal' | 'park' | 'plaza' | 'parking' | 'construction' | 'hoops' | 'gas' | 'docks' | 'landmark';

export interface Building extends Rect {
  y0: number;
  h: number;
  mat: Mat;
  kind: 'block' | 'podium' | 'tower' | 'warehouse' | 'landmark';
  landmark?: string;
}
export interface Landmark { name: string; pos: V3; district: string }
export interface Prop { kind: string; x: number; z: number; rotY: number }
export interface Car { kind: 'car' | 'bike'; x: number; z: number; rotY: number; color: string }
export interface Label { text: string; pos: V3; size: number; color: string }

export interface CityLayout {
  seed: number;
  land: Rect;
  grid: Rect;
  blocks: { rect: Rect; kind: BlockKind; glades: boolean; i: number; j: number }[];
  buildings: Building[];
  landmarks: Landmark[];
  props: Prop[];
  parkedCars: Car[];
  streetlights: { x: number; z: number }[];
  labels: Label[];
}

const CAR_COLORS = ['#8a1c1c', '#1c3a6a', '#d8d8d8', '#1a1a1a', '#6a6a70', '#2a5a3a', '#c8a040', '#3a3a44'];

const grow = (r: Rect, d: number): Rect => ({ x0: r.x0 - d, z0: r.z0 - d, x1: r.x1 + d, z1: r.z1 + d });
const w = (r: Rect) => r.x1 - r.x0;
const dd = (r: Rect) => r.z1 - r.z0;
const centre = (r: Rect) => ({ x: (r.x0 + r.x1) / 2, z: (r.z0 + r.z1) / 2 });
const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
const clamp = (v: number, a: number, b: number) => Math.max(a, Math.min(b, v));

export function blockRect(i: number, j: number): Rect {
  const x0 = STAR_CENTER.x - HALF + i * CELL + ROAD * 0.5;
  const z0 = STAR_CENTER.z - HALF + j * CELL + ROAD * 0.5;
  return { x0, z0, x1: x0 + BLOCK, z1: z0 + BLOCK };
}

export function generateStarCity(seed = SEED): CityLayout {
  const rnd = mulberry32(seed);
  const range = (a: number, b: number) => a + (b - a) * rnd();
  const randi = (a: number, b: number) => a + Math.floor(rnd() * (b - a + 1));
  const c = STAR_CENTER;
  const out: CityLayout = {
    seed,
    land: { x0: c.x - LAND, z0: c.z - LAND, x1: c.x + LAND, z1: c.z + LAND },
    grid: { x0: c.x - HALF, z0: c.z - HALF, x1: c.x + HALF, z1: c.z + HALF },
    blocks: [], buildings: [], landmarks: [], props: [], parkedCars: [], streetlights: [], labels: [],
  };
  const add = (r: Rect, h: number, mat: Mat, kind: Building['kind'], y0 = 0, landmark?: string) => {
    const b: Building = { ...r, y0, h, mat, kind };
    if (landmark) b.landmark = landmark;
    out.buildings.push(b);
  };

  for (let i = 0; i < N; i++) {
    for (let j = 0; j < N; j++) {
      const rect = blockRect(i, j);
      const bc = centre(rect);
      const key = `${i - LM_OFF},${j - LM_OFF}`;
      const glades = i >= 5 && j >= 5;
      const edge = i === 0 || j === 0 || i === N - 1 || j === N - 1;
      const block = { rect, kind: 'normal' as BlockKind, glades, i, j };
      out.blocks.push(block);
      const reserved = LANDMARK_BLOCKS[key];
      if (reserved) {
        block.kind = reserved === 'park' ? 'park' : 'landmark';
        continue;
      }
      if (!edge && rnd() < 0.05) { block.kind = 'park'; continue; }
      const roll = rnd();
      if (roll < 0.035 && !edge) { block.kind = 'plaza'; continue; }
      if (roll < 0.06) { block.kind = 'parking'; continue; }
      if (roll < 0.08) { block.kind = 'construction'; continue; }
      if (roll < 0.095) { block.kind = 'hoops'; continue; }
      if (roll < 0.11 && edge) { block.kind = 'gas'; continue; }
      // Street props: one of subway / food cart / ATM / phone booth / vending.
      const r = rnd();
      if (r < 0.035) out.props.push({ kind: 'subway', x: rect.x0 + 3, z: rect.z0 + 1.2, rotY: 0 });
      else if (r < 0.08) out.props.push({ kind: 'food_cart', x: rect.x0 + range(8, BLOCK - 8), z: rect.z0 - 1, rotY: 0 });
      else if (r < 0.13) out.props.push({ kind: 'atm', x: rect.x0 + range(6, BLOCK - 6), z: rect.z1 + 0.4, rotY: Math.PI });
      else if (r < 0.17) out.props.push({ kind: 'phone_booth', x: rect.x1 + 0.8, z: rect.z0 + range(6, BLOCK - 6), rotY: -Math.PI / 2 });
      else if (r < 0.21) out.props.push({ kind: 'vending', x: rect.x0 - 0.8, z: rect.z0 + range(6, BLOCK - 6), rotY: Math.PI / 2 });

      const inner = grow(rect, -3);
      const downtown = clamp(1 - Math.hypot(bc.x - c.x, bc.z - c.z) / (HALF * 1.1), 0, 1);
      const maxH = glades ? 22 : STYLE.maxH;
      let base = lerp(STYLE.minH, maxH, Math.pow(downtown, 1.5));
      if (edge) base = Math.min(base, 18);
      const facade = (): Mat => (glades ? 'glades' : (`facade${randi(0, 2)}` as Mat));

      if (edge && j === N - 1) {
        // The south docks: warehouses and crates.
        block.kind = 'docks';
        const n = randi(1, 2);
        for (let k = 0; k < n; k++) {
          const x0 = inner.x0 + (k * w(inner)) / n + 2;
          const r2 = { x0, z0: inner.z0 + 4, x1: x0 + w(inner) / n - 4, z1: inner.z1 - 4 };
          add(r2, range(8, 14), 'facade2', 'warehouse');
        }
        for (let k = 0; k < 6; k++) out.props.push({ kind: 'crate', x: range(inner.x0, inner.x1), z: inner.z1 - range(0.5, 3.5), rotY: rnd() * Math.PI * 2 });
        continue;
      }

      let lots = 1;
      if (base < 30) lots = rnd() < 0.7 ? 4 : 2;
      else if (base < 80) lots = rnd() < 0.6 ? 2 : 1;
      const rects: Rect[] = [];
      if (lots === 1) {
        rects.push(grow(inner, -range(1, 6)));
      } else if (lots === 2) {
        const half = w(inner) * 0.5;
        rects.push({ x0: inner.x0, z0: inner.z0, x1: inner.x0 + half - 2, z1: inner.z1 });
        rects.push({ x0: inner.x0 + half + 2, z0: inner.z0, x1: inner.x1, z1: inner.z1 });
      } else {
        const hx = w(inner) * 0.5, hz = dd(inner) * 0.5;
        for (let qx = 0; qx < 2; qx++) for (let qz = 0; qz < 2; qz++) {
          const x0 = inner.x0 + qx * hx + 1.5, z0 = inner.z0 + qz * hz + 1.5;
          rects.push({ x0, z0, x1: x0 + hx - 3, z1: z0 + hz - 3 });
        }
      }
      for (const r2 of rects) {
        const h = Math.max(6, base * range(0.55, 1.35));
        let mat = facade();
        if (h > 70 && rnd() < STYLE.towers) mat = 'glass';
        const fr = grow(r2, -range(0, 3));
        if (h > 70 && rnd() < 0.6) {
          const podium = h * range(0.25, 0.45);
          add(fr, podium, mat, 'podium');
          const tower = grow(fr, -w(fr) * 0.18);
          add(tower, h - podium, mat, 'tower', podium);
        } else {
          add(fr, h, mat, 'block');
        }
      }
      for (let side = 0; side < 4; side++) if (rnd() < 0.45) out.parkedCars.push(parkCar(rect, side, rnd));
      if (rnd() < 0.55) {
        const kinds = ['bench', 'hydrant', 'mailbox', 'dumpster', 'newsbox', 'hydrant', 'bench'];
        const k = kinds[Math.floor(rnd() * kinds.length)];
        out.props.push({ kind: k, x: range(rect.x0 + 6, rect.x1 - 6), z: rect.z0 + 1.6, rotY: k === 'bench' ? Math.PI : 0 });
      }
    }
  }

  // Streetlights at alternate road intersections.
  for (let i = 0; i <= N; i++) for (let j = 0; j <= N; j++) {
    if ((i + j) % 2 === 1) continue;
    out.streetlights.push({ x: c.x - HALF + i * CELL + ROAD * 0.5 + 1, z: c.z - HALF + j * CELL + ROAD * 0.5 + 1 });
  }

  // Landmarks.
  for (const [key, what] of Object.entries(LANDMARK_BLOCKS)) {
    const [ki, kj] = key.split(',').map(Number);
    const rect = blockRect(ki + LM_OFF, kj + LM_OFF);
    const bc = centre(rect);
    const front = { x: bc.x, y: 0.5, z: rect.z0 - 4 };
    switch (what) {
      case 'queen':
        add(grow(rect, -14), 210, 'glass', 'landmark', 0, 'queen');
        out.labels.push({ text: 'QUEEN CONSOLIDATED', pos: { x: bc.x, y: 32, z: bc.z }, size: 4, color: '#d8ffe0' });
        out.landmarks.push({ name: 'Queen Consolidated', pos: front, district: 'Star City' });
        break;
      case 'verdant':
        add(grow(rect, -12), 10, 'dark', 'landmark', 0, 'verdant');
        out.labels.push({ text: 'VERDANT', pos: { x: bc.x, y: 13, z: bc.z }, size: 3, color: '#3aff6a' });
        out.landmarks.push({ name: 'Verdant', pos: front, district: 'The Glades' });
        out.parkedCars.push({ kind: 'bike', x: front.x + 9, z: front.z + 1, rotY: Math.PI / 2, color: '#1a1a1a' });
        break;
      case 'scpd':
        add(grow(rect, -8), 26, 'facade2', 'landmark', 0, 'scpd');
        out.labels.push({ text: 'SCPD', pos: { x: bc.x, y: 30, z: bc.z }, size: 3.5, color: '#bcd4ff' });
        out.landmarks.push({ name: 'SCPD', pos: front, district: 'Star City' });
        break;
      case 'park':
        break;
    }
  }
  const dt = snapToRoad({ x: c.x, y: 0, z: c.z });
  out.landmarks.push({ name: 'Star City Downtown', pos: { x: dt.x, y: dt.y + 0.5, z: dt.z }, district: 'Star City' });
  out.labels.push({ text: 'STAR CITY', pos: { x: c.x, y: 14, z: c.z - LAND - 8 }, size: 9, color: '#ffffffd9' });
  return out;
}

function parkCar(rect: Rect, side: number, rnd: () => number): Car {
  const t = 0.15 + rnd() * 0.7;
  const kerb = ROAD * 0.5 - 2.2;
  const off = ROAD * 0.5 - kerb;
  const kind: Car['kind'] = rnd() < 0.15 ? 'bike' : 'car';
  const color = CAR_COLORS[Math.floor(rnd() * CAR_COLORS.length)];
  switch (side) {
    case 0: return { kind, color, x: rect.x0 + w(rect) * t, z: rect.z0 - off, rotY: Math.PI / 2 };
    case 1: return { kind, color, x: rect.x0 + w(rect) * t, z: rect.z1 + off, rotY: -Math.PI / 2 };
    case 2: return { kind, color, x: rect.x0 - off, z: rect.z0 + dd(rect) * t, rotY: 0 };
    default: return { kind, color, x: rect.x1 + off, z: rect.z0 + dd(rect) * t, rotY: Math.PI };
  }
}

/** Snaps a point onto the nearest street (roads run along every multiple of CELL). */
export function snapToRoad(p: V3, laneOffset = 0): V3 {
  const g = { x0: STAR_CENTER.x - HALF, z0: STAR_CENTER.z - HALF, x1: STAR_CENTER.x + HALF, z1: STAR_CENTER.z + HALF };
  const out = { x: clamp(p.x, g.x0, g.x1), y: 0.2, z: clamp(p.z, g.z0, g.z1) };
  const gx = Math.round(out.x / CELL) * CELL;
  const gz = Math.round(out.z / CELL) * CELL;
  if (Math.abs(out.x - gx) < Math.abs(out.z - gz)) out.x = gx + laneOffset;
  else out.z = gz + laneOffset;
  return out;
}

export function nearestRoadPoint(p: V3): V3 {
  const s = snapToRoad(p);
  return { x: s.x, y: s.y + 0.5, z: s.z };
}

/** The top of a building close to `p` (for starting on the rooftops). */
export function rooftopNear(city: CityLayout, p: V3, minH = 14, maxH = 70, maxD = 400): V3 | null {
  let best: V3 | null = null;
  let bestD = maxD;
  for (const b of city.buildings) {
    const top = b.y0 + b.h;
    if (top < minH || top > maxH) continue;
    const cx = (b.x0 + b.x1) / 2, cz = (b.z0 + b.z1) / 2;
    const d = Math.hypot(cx - p.x, cz - p.z);
    if (d < bestD) { bestD = d; best = { x: cx, y: top + 1, z: cz }; }
  }
  return best;
}

export function landmark(city: CityLayout, name: string): Landmark | undefined {
  return city.landmarks.find((l) => l.name === name);
}
