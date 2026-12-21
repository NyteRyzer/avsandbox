// Builds Star City's meshes from the layout: buildings merged per 320 m chunk
// and per material (facades tinted by vertex colour), rooftop clutter,
// shopfronts, cornices, streets, sidewalks, parks, props, parked cars,
// streetlights, the shore and the sea. Chunks beyond the view distance are
// switched off each frame.
import * as pc from 'playcanvas';
import { mulberry32 } from '../core/rng';
import { CELL, HALF, LAND, ROAD, STAR_CENTER, STYLE, type Building, type CityLayout, type Rect } from './layout';
import { MeshBuilder, rgba, type RGBA } from './meshkit';
import * as T from './textures';

const CHUNK = 320;
const VIEW_DIST = 900;
const PROP_DIST = 150;
const CAR_DIST = 250;

type MatKey = 'office' | 'brick' | 'glass' | 'roof' | 'store' | 'objects' | 'neon' | 'lamp';

export interface CityView {
  root: pc.Entity;
  update(camPos: pc.Vec3): void;
  stats(): { drawCalls: number; tris: number };
  /** Lit-window and lamp glow, 0 (day) .. 1 (night). */
  setNight(f: number): void;
}

/** A texture from a canvas (sRGB for colour, linear for normal and gloss maps). */
export function canvasTexture(app: pc.Application, c: HTMLCanvasElement, srgb = true, repeat = true): pc.Texture {
  const t = new pc.Texture(app.graphicsDevice, {
    width: c.width, height: c.height, format: srgb ? pc.PIXELFORMAT_SRGBA8 : pc.PIXELFORMAT_RGBA8, mipmaps: true,
    addressU: repeat ? pc.ADDRESS_REPEAT : pc.ADDRESS_CLAMP_TO_EDGE, addressV: repeat ? pc.ADDRESS_REPEAT : pc.ADDRESS_CLAMP_TO_EDGE,
    minFilter: pc.FILTER_LINEAR_MIPMAP_LINEAR, magFilter: pc.FILTER_LINEAR, anisotropy: 8,
  });
  t.setSource(c);
  return t;
}

function mat(app: pc.Application, set: T.TexSet | null, o: { vc?: boolean; gloss?: number; metal?: number; emissive?: number; diffuse?: string; bump?: number } = {}): pc.StandardMaterial {
  const m = new pc.StandardMaterial();
  if (set) {
    m.diffuseMap = canvasTexture(app, set.albedo);
    if (set.normal) { m.normalMap = canvasTexture(app, set.normal, false); m.bumpiness = o.bump ?? 1; }
    if (set.emissive) { m.emissiveMap = canvasTexture(app, set.emissive); m.emissive = new pc.Color(1, 1, 1); m.emissiveIntensity = o.emissive ?? 0; }
    if (set.gloss) { m.glossMap = canvasTexture(app, set.gloss, false); }
  }
  if (o.diffuse) m.diffuse = new pc.Color().fromString(o.diffuse);
  if (o.vc) { m.diffuseVertexColor = true; m.diffuseVertexColorChannel = 'rgb'; }
  m.gloss = o.gloss ?? 0.3;
  m.metalness = o.metal ?? 0;
  m.useMetalness = true;
  m.update();
  return m;
}

export function buildCity(app: pc.Application, city: CityLayout): CityView {
  const device = app.graphicsDevice;
  const root = new pc.Entity('city');
  app.root.addChild(root);

  const mats: Record<MatKey, pc.StandardMaterial> = {
    office: mat(app, T.facade(11, 'office'), { vc: true, gloss: 0.45, emissive: 1.2 }),
    brick: mat(app, T.facade(23, 'brick'), { vc: true, gloss: 0.35, emissive: 1.2 }),
    glass: mat(app, T.glassCurtain(5), { vc: true, gloss: 0.88, metal: 0.55, emissive: 0.9 }),
    roof: mat(app, T.concrete(3), { vc: true, gloss: 0.15 }),
    store: mat(app, T.storefront(9), { gloss: 0.6, emissive: 1.4 }),
    objects: mat(app, null, { vc: true, gloss: 0.35, diffuse: '#ffffff' }),
    neon: mat(app, null, { diffuse: '#000000' }),
    lamp: mat(app, null, { diffuse: '#000000' }),
  };
  mats.neon.emissive = new pc.Color().fromString('#3aff6a');
  mats.neon.emissiveIntensity = 4;
  mats.neon.update();
  mats.lamp.emissive = new pc.Color().fromString('#ffd9a0');
  mats.lamp.emissiveIntensity = 3;
  mats.lamp.update();

  // --- chunked builders --------------------------------------------------------
  const chunks = new Map<string, { cx: number; cz: number; b: Partial<Record<MatKey, MeshBuilder>>; props: MeshBuilder; cars: MeshBuilder }>();
  const chunkOf = (x: number, z: number) => {
    const ix = Math.floor(x / CHUNK), iz = Math.floor(z / CHUNK);
    const k = `${ix},${iz}`;
    let c = chunks.get(k);
    if (!c) { c = { cx: (ix + 0.5) * CHUNK, cz: (iz + 0.5) * CHUNK, b: {}, props: new MeshBuilder(), cars: new MeshBuilder() }; chunks.set(k, c); }
    return c;
  };
  const builder = (x: number, z: number, m: MatKey) => {
    const c = chunkOf(x, z);
    return (c.b[m] ??= new MeshBuilder());
  };

  const tint: Record<string, RGBA> = {
    facade0: rgba(STYLE.facades[0]), facade1: rgba(STYLE.facades[1]), facade2: rgba(STYLE.facades[2]),
    glades: rgba('#6a4a3c'), dark: rgba('#26262b'), glass: rgba('#9fb4c8'),
  };
  // Facade tints are dark; the neutral facade texture needs them lifted to read.
  const lift = (c: RGBA, k: number): RGBA => [Math.min(1, c[0] * k), Math.min(1, c[1] * k), Math.min(1, c[2] * k), 1];

  city.buildings.forEach((b, i) => addBuilding(b, i));

  function addBuilding(b: Building, i: number): void {
    const rnd = mulberry32(city.seed * 31 + i);
    const cx = (b.x0 + b.x1) / 2, cz = (b.z0 + b.z1) / 2;
    const top = b.y0 + b.h;
    const isGlass = b.mat === 'glass';
    const brick = b.mat === 'glades' || b.kind === 'warehouse' || (b.mat === 'facade1' && rnd() < 0.45);
    const key: MatKey = isGlass ? 'glass' : brick ? 'brick' : 'office';
    const color = lift(tint[b.mat] ?? tint.facade0, isGlass ? 1 : 2.2 + rnd() * 0.4);
    const roofCol = rgba('#7c7c78');
    const uOffset = Math.floor(rnd() * 8) / 8;
    builder(cx, cz, key).box({ x: b.x0, y: b.y0, z: b.z0 }, { x: b.x1, y: top, z: b.z1 }, color, {
      uv: 'facade', top: false, uOffset, tileW: isGlass ? 25.6 : T.FACADE_TILE.w, tileH: isGlass ? 28.8 : T.FACADE_TILE.h,
      winW: isGlass ? 3.2 : T.FACADE.winW,
    });
    const roof = builder(cx, cz, 'roof');
    roof.box({ x: b.x0, y: top - 0.01, z: b.z0 }, { x: b.x1, y: top, z: b.z1 }, roofCol, { sides: false, tile: 8 });
    // Cornice: a lip around the roof edge.
    const lip = isGlass ? 0.15 : 0.45;
    roof.box({ x: b.x0 - lip, y: top - 0.5, z: b.z0 - lip }, { x: b.x1 + lip, y: top + 0.45, z: b.z1 + lip }, lift(color, isGlass ? 0.7 : 0.8), { top: false, bottom: true, tile: 3 });
    roof.box({ x: b.x0 - lip, y: top + 0.45, z: b.z0 - lip }, { x: b.x1 + lip, y: top + 0.46, z: b.z0 + 0.3 }, rgba('#5a5a58'), { tile: 3 });
    roof.box({ x: b.x0 - lip, y: top + 0.45, z: b.z1 - 0.3 }, { x: b.x1 + lip, y: top + 0.46, z: b.z1 + lip }, rgba('#5a5a58'), { tile: 3 });
    if (b.y0 === 0 && b.h > 8 && b.kind !== 'warehouse' && !isGlass) {
      // Shopfronts on the ground floor, a ledge above them.
      const o = 0.06;
      builder(cx, cz, 'store').box({ x: b.x0 - o, y: 0, z: b.z0 - o }, { x: b.x1 + o, y: 4.5, z: b.z1 + o }, rgba('#ffffff'), {
        uv: 'facade', top: false, tileW: 25.6, tileH: 4.5, winW: 6.4, uOffset: Math.floor(rnd() * 4) / 4,
      });
      roof.box({ x: b.x0 - 0.35, y: 4.5, z: b.z0 - 0.35 }, { x: b.x1 + 0.35, y: 4.85, z: b.z1 + 0.35 }, lift(color, 0.7), { bottom: true, tile: 3 });
    }
    if (!isGlass && b.h > 30) {
      // Ledges every few floors.
      for (let y = b.y0 + 3.6 * 4; y < top - 6; y += 3.6 * (4 + Math.floor(rnd() * 3))) {
        roof.box({ x: b.x0 - 0.2, y: y - 0.25, z: b.z0 - 0.2 }, { x: b.x1 + 0.2, y, z: b.z1 + 0.2 }, lift(color, 0.85), { tile: 3 });
      }
    }
    if (b.kind === 'podium') return; // its tower stands on it
    // Rooftop clutter.
    const w = b.x1 - b.x0, d = b.z1 - b.z0;
    const obj = builder(cx, cz, 'roof');
    const ac = Math.floor(rnd() * 4);
    for (let k = 0; k < ac; k++) {
      const x = b.x0 + 2 + rnd() * Math.max(1, w - 4), z = b.z0 + 2 + rnd() * Math.max(1, d - 4);
      obj.box({ x: x - 1, y: top, z: z - 0.7 }, { x: x + 1, y: top + 1.2, z: z + 0.7 }, rgba('#9a9c9e'), { tile: 2 });
      obj.box({ x: x - 0.6, y: top + 1.2, z: z - 0.4 }, { x: x + 0.6, y: top + 1.3, z: z + 0.4 }, rgba('#3a3a3c'), { tile: 2 });
    }
    if (top < 90 && rnd() < 0.3 && w > 10) {
      const x = b.x0 + 4 + rnd() * (w - 8), z = b.z0 + 4 + rnd() * (d - 8);
      const o = builder(cx, cz, 'objects');
      for (const [lx, lz] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) o.box({ x: x + lx * 1.1 - 0.1, y: top, z: z + lz * 1.1 - 0.1 }, { x: x + lx * 1.1 + 0.1, y: top + 2, z: z + lz * 1.1 + 0.1 }, rgba('#3a3028'));
      o.cylinder({ x, y: top + 2, z }, 1.7, 3.2, rgba('#7a5a3e'), 10);
      o.cylinder({ x, y: top + 5.2, z }, 1.8, 0.5, rgba('#4a3a2a'), 10);
    }
    if (top > 100 && rnd() < 0.7) {
      const o = builder(cx, cz, 'objects');
      o.box({ x: cx - 0.2, y: top, z: cz - 0.2 }, { x: cx + 0.2, y: top + 8 + rnd() * 14, z: cz + 0.2 }, rgba('#3a3a3c'));
    }
    if (b.landmark === 'queen') {
      // Queen Consolidated's green crown.
      const n = builder(cx, cz, 'neon');
      n.box({ x: b.x0 - 0.5, y: top - 3, z: b.z0 - 0.5 }, { x: b.x1 + 0.5, y: top - 2.4, z: b.z1 + 0.5 }, rgba('#ffffff'), { top: false });
      n.box({ x: b.x0 - 0.5, y: top - 12, z: b.z0 - 0.5 }, { x: b.x1 + 0.5, y: top - 11.6, z: b.z1 + 0.5 }, rgba('#ffffff'), { top: false });
    }
    if (b.landmark === 'verdant') {
      builder(cx, cz, 'neon').box({ x: cx - 6, y: 4, z: b.z0 - 0.4 }, { x: cx + 6, y: 5, z: b.z0 - 0.2 }, rgba('#ffffff'));
    }
  }

  // --- blocks: sidewalks, parks, lots -----------------------------------------
  const ground = new MeshBuilder();   // sidewalks (paving texture)
  const lawn = new MeshBuilder();     // grass
  for (const blk of city.blocks) {
    const r = blk.rect;
    const cx = (r.x0 + r.x1) / 2, cz = (r.z0 + r.z1) / 2;
    const park = blk.kind === 'park';
    ground.box({ x: r.x0, y: 0, z: r.z0 }, { x: r.x1, y: 0.16, z: r.z1 }, rgba('#ffffff'), { tile: 6, top: !park });
    const rnd = mulberry32(blk.i * 97 + blk.j * 13 + city.seed);
    if (park) {
      lawn.box({ x: r.x0 + 1.5, y: 0.16, z: r.z0 + 1.5 }, { x: r.x1 - 1.5, y: 0.2, z: r.z1 - 1.5 }, rgba('#ffffff'), { tile: 8 });
      ground.box({ x: r.x0, y: 0.16, z: r.z0 }, { x: r.x1, y: 0.17, z: r.z0 + 1.5 }, rgba('#ffffff'), { tile: 6 });
      ground.box({ x: r.x0, y: 0.16, z: r.z1 - 1.5 }, { x: r.x1, y: 0.17, z: r.z1 }, rgba('#ffffff'), { tile: 6 });
      ground.box({ x: cx - 1.5, y: 0.16, z: r.z0 }, { x: cx + 1.5, y: 0.21, z: r.z1 }, rgba('#ffffff'), { tile: 6 });
      const o = builder(cx, cz, 'objects');
      for (let k = 0; k < 14; k++) {
        const x = r.x0 + 4 + rnd() * (r.x1 - r.x0 - 8), z = r.z0 + 4 + rnd() * (r.z1 - r.z0 - 8);
        if (Math.abs(x - cx) < 3) continue;
        const h = 3 + rnd() * 2;
        o.cylinder({ x, y: 0.2, z }, 0.22, h, rgba('#4a3524'), 6, false);
        const g = rgba(rnd() < 0.5 ? '#2f5a2a' : '#3e6a30');
        o.sphere({ x, y: h + 1.2, z }, 2.4 + rnd(), g, 0.85);
        o.sphere({ x: x + 0.8, y: h + 2.3, z: z - 0.5 }, 1.6, g, 0.9);
      }
      for (let k = 0; k < 4; k++) addProp('bench', cx + (k < 2 ? -3 : 3), r.z0 + 12 + k * 10, k < 2 ? Math.PI / 2 : -Math.PI / 2);
    } else if (blk.kind === 'plaza') {
      const o = builder(cx, cz, 'objects');
      o.cylinder({ x: cx, y: 0.16, z: cz }, 5, 0.7, rgba('#8a8680'), 16);
      o.cylinder({ x: cx, y: 0.86, z: cz }, 4.4, 0.05, rgba('#3a6a8a'), 16);
      o.cylinder({ x: cx, y: 0.16, z: cz }, 0.6, 3.5, rgba('#8a8680'), 8);
    } else if (blk.kind === 'parking') {
      const o = builder(cx, cz, 'objects');
      for (let k = 0; k < 10; k++) o.box({ x: r.x0 + 4 + k * 6, y: 0.16, z: r.z0 + 8 }, { x: r.x0 + 4.15 + k * 6, y: 0.18, z: r.z0 + 14 }, rgba('#e8e8e0'));
    } else if (blk.kind === 'construction') {
      const o = builder(cx, cz, 'objects');
      const h = 18 + rnd() * 20;
      for (let gx = 0; gx <= 3; gx++) for (let gz = 0; gz <= 3; gz++) {
        const x = r.x0 + 8 + gx * 16, z = r.z0 + 8 + gz * 16;
        o.box({ x: x - 0.3, y: 0, z: z - 0.3 }, { x: x + 0.3, y: h, z: z + 0.3 }, rgba('#a8522a'));
      }
      for (let y = 4; y < h; y += 4) o.box({ x: r.x0 + 7.7, y: y - 0.3, z: r.z0 + 7.7 }, { x: r.x1 - 7.7, y, z: r.z1 - 7.7 }, rgba('#8a8a86'), { sides: true });
      o.box({ x: r.x0 + 2, y: 0, z: r.z0 + 1.5 }, { x: r.x1 - 2, y: 2.4, z: r.z0 + 1.6 }, rgba('#c8a040'));
    } else if (blk.kind === 'hoops') {
      const o = builder(cx, cz, 'objects');
      o.box({ x: cx - 14, y: 0.16, z: cz - 8 }, { x: cx + 14, y: 0.19, z: cz + 8 }, rgba('#a8503a'));
      for (const s of [-1, 1]) {
        o.box({ x: cx + s * 13 - 0.1, y: 0.2, z: cz - 0.1 }, { x: cx + s * 13 + 0.1, y: 3.6, z: cz + 0.1 }, rgba('#3a3a3c'));
        o.box({ x: cx + s * 12.6 - 0.05, y: 3, z: cz - 0.9 }, { x: cx + s * 12.6 + 0.05, y: 4.1, z: cz + 0.9 }, rgba('#e8e8e8'));
      }
    } else if (blk.kind === 'gas') {
      const o = builder(cx, cz, 'objects');
      o.box({ x: cx - 12, y: 5, z: cz - 8 }, { x: cx + 12, y: 5.8, z: cz + 8 }, rgba('#d8d8d8'), { bottom: true });
      for (const [px, pz] of [[-8, -4], [8, -4], [-8, 4], [8, 4]]) {
        o.box({ x: cx + px - 0.3, y: 0.16, z: cz + pz - 0.3 }, { x: cx + px + 0.3, y: 5, z: cz + pz + 0.3 }, rgba('#c83a3a'));
        o.box({ x: cx + px - 0.5, y: 0.16, z: cz + pz + 1 }, { x: cx + px + 0.5, y: 1.8, z: cz + pz + 1.7 }, rgba('#e8e8e8'));
      }
      builder(cx, cz, 'roof').box({ x: cx + 14, y: 0.16, z: cz - 6 }, { x: cx + 28, y: 5, z: cz + 8 }, rgba('#b8b4a8'), { tile: 4 });
    }
  }

  // --- props and cars -----------------------------------------------------------
  function addProp(kind: string, x: number, z: number, rotY: number): void {
    const o = chunkOf(x, z).props;
    const start = o.pos.length;
    const at = { x: 0, y: 0.16, z: 0 };
    switch (kind) {
      case 'bench':
        o.boxRot({ x: 0, y: 0.6, z: 0 }, { x: 1.8, y: 0.08, z: 0.5 }, 0, rgba('#6a4a2a'));
        o.boxRot({ x: 0, y: 0.95, z: -0.22 }, { x: 1.8, y: 0.5, z: 0.06 }, 0, rgba('#6a4a2a'));
        o.boxRot({ x: -0.8, y: 0.3, z: 0 }, { x: 0.08, y: 0.6, z: 0.5 }, 0, rgba('#222224'));
        o.boxRot({ x: 0.8, y: 0.3, z: 0 }, { x: 0.08, y: 0.6, z: 0.5 }, 0, rgba('#222224'));
        break;
      case 'hydrant':
        o.cylinder({ x: 0, y: 0, z: 0 }, 0.16, 0.7, rgba('#c82a2a'), 8);
        o.boxRot({ x: 0, y: 0.45, z: 0 }, { x: 0.5, y: 0.1, z: 0.1 }, 0, rgba('#c82a2a'));
        break;
      case 'mailbox':
        o.boxRot({ x: 0, y: 0.6, z: 0 }, { x: 0.5, y: 1.0, z: 0.5 }, 0, rgba('#2a4a9a'));
        break;
      case 'dumpster':
        o.boxRot({ x: 0, y: 0.65, z: 0 }, { x: 2.0, y: 1.3, z: 1.1 }, 0, rgba('#2e5a34'));
        break;
      case 'newsbox':
        o.boxRot({ x: 0, y: 0.55, z: 0 }, { x: 0.5, y: 1.0, z: 0.45 }, 0, rgba('#c8a030'));
        break;
      case 'crate':
        o.boxRot({ x: 0, y: 0.6, z: 0 }, { x: 1.2, y: 1.2, z: 1.2 }, 0, rgba('#8a6a40'));
        break;
      case 'food_cart':
        o.boxRot({ x: 0, y: 0.8, z: 0 }, { x: 2.2, y: 1.2, z: 1.1 }, 0, rgba('#d8d8d0'));
        o.boxRot({ x: 0, y: 2.3, z: 0 }, { x: 2.6, y: 0.08, z: 1.6 }, 0, rgba('#c83a3a'));
        break;
      case 'atm':
      case 'vending':
        o.boxRot({ x: 0, y: 0.95, z: 0 }, { x: 0.9, y: 1.9, z: 0.7 }, 0, rgba(kind === 'atm' ? '#3a4a5a' : '#b82a2a'));
        break;
      case 'phone_booth':
        o.boxRot({ x: 0, y: 1.2, z: 0 }, { x: 0.9, y: 2.4, z: 0.9 }, 0, rgba('#3a5a8a'));
        break;
      case 'subway':
        o.boxRot({ x: 0, y: 0.55, z: 0 }, { x: 3.6, y: 0.9, z: 0.08 }, 0, rgba('#2a5a3a'));
        o.boxRot({ x: 0, y: 2.2, z: 0 }, { x: 0.15, y: 2.4, z: 0.15 }, 0, rgba('#2a5a3a'));
        o.sphere({ x: 0, y: 3.5, z: 0 }, 0.3, rgba('#e8f0e0'));
        break;
      default:
        o.boxRot({ x: 0, y: 0.5, z: 0 }, { x: 0.6, y: 1, z: 0.6 }, 0, rgba('#7a7a7a'));
    }
    o.transformFrom(start, { x, y: at.y, z }, rotY);
  }
  for (const p of city.props) addProp(p.kind, p.x, p.z, p.rotY);

  for (const c of city.parkedCars) {
    const o = chunkOf(c.x, c.z).cars;
    const start = o.pos.length;
    const body = rgba(c.color);
    // Built along +Z (length), turned by rotY + 90° (layout's rotY 0 runs along X in Godot).
    if (c.kind === 'car') {
      o.boxRot({ x: 0, y: 0.72, z: 0 }, { x: 1.8, y: 0.7, z: 4.3 }, 0, body);
      o.boxRot({ x: 0, y: 1.32, z: -0.2 }, { x: 1.6, y: 0.55, z: 2.2 }, 0, rgba('#20262c'));
      o.boxRot({ x: 0, y: 1.6, z: -0.2 }, { x: 1.55, y: 0.04, z: 2.0 }, 0, body);
      for (const [wx, wz] of [[-0.85, 1.35], [0.85, 1.35], [-0.85, -1.35], [0.85, -1.35]]) {
        o.boxRot({ x: wx, y: 0.36, z: wz }, { x: 0.28, y: 0.72, z: 0.72 }, 0, rgba('#141414'));
      }
      o.boxRot({ x: 0, y: 0.8, z: 2.16 }, { x: 1.5, y: 0.14, z: 0.03 }, 0, rgba('#f0f0e0'));
      o.boxRot({ x: 0, y: 0.8, z: -2.16 }, { x: 1.5, y: 0.12, z: 0.03 }, 0, rgba('#a01818'));
    } else {
      o.boxRot({ x: 0, y: 0.6, z: 0 }, { x: 0.4, y: 0.5, z: 1.9 }, 0, body);
      o.boxRot({ x: 0, y: 0.35, z: 0.75 }, { x: 0.15, y: 0.7, z: 0.7 }, 0, rgba('#141414'));
      o.boxRot({ x: 0, y: 0.35, z: -0.75 }, { x: 0.15, y: 0.7, z: 0.7 }, 0, rgba('#141414'));
    }
    o.transformFrom(start, { x: c.x, y: 0, z: c.z }, c.rotY + Math.PI / 2);
  }

  // --- streetlights ----------------------------------------------------------------
  const poles = new MeshBuilder();
  const lamps = new MeshBuilder();
  for (const s of city.streetlights) {
    poles.cylinder({ x: s.x, y: 0.16, z: s.z }, 0.12, 7, rgba('#2a2c30'), 6, false);
    const start = poles.pos.length;
    poles.boxRot({ x: 0, y: 7, z: -0.9 }, { x: 0.12, y: 0.12, z: 1.9 }, 0, rgba('#2a2c30'));
    poles.transformFrom(start, { x: s.x, y: 0, z: s.z }, Math.PI * 0.75);
    const ls = lamps.pos.length;
    lamps.boxRot({ x: 0, y: 6.88, z: -1.75 }, { x: 0.5, y: 0.12, z: 0.7 }, 0, rgba('#ffffff'));
    lamps.transformFrom(ls, { x: s.x, y: 0, z: s.z }, Math.PI * 0.75);
  }

  // --- streets, land, shore, sea -------------------------------------------------
  const c0 = STAR_CENTER;
  const streets = new MeshBuilder();
  const g = { x0: c0.x - HALF - ROAD / 2, z0: c0.z - HALF - ROAD / 2, x1: c0.x + HALF + ROAD / 2, z1: c0.z + HALF + ROAD / 2 };
  streets.quad({ x: g.x0, y: 0.02, z: g.z0 }, { x: g.x0, y: 0.02, z: g.z1 }, { x: g.x1, y: 0.02, z: g.z1 }, { x: g.x1, y: 0.02, z: g.z0 }, { x: 0, y: 1, z: 0 },
    [[g.x0 / CELL, g.z0 / CELL], [g.x0 / CELL, g.z1 / CELL], [g.x1 / CELL, g.z1 / CELL], [g.x1 / CELL, g.z0 / CELL]], rgba('#ffffff'));
  const land: Rect = { x0: c0.x - LAND, z0: c0.z - LAND, x1: c0.x + LAND, z1: c0.z + LAND };
  lawn.box({ x: land.x0, y: -3.2, z: land.z0 }, { x: land.x1, y: 0, z: land.z1 }, rgba('#ffffff'), { tile: 8 });
  const shore = new MeshBuilder();
  for (const [a, b] of [[{ x: land.x0, z: land.z0 - 1 }, { x: land.x1, z: land.z0 }], [{ x: land.x0, z: land.z1 }, { x: land.x1, z: land.z1 + 1 }],
    [{ x: land.x0 - 1, z: land.z0 }, { x: land.x0, z: land.z1 }], [{ x: land.x1, z: land.z0 }, { x: land.x1 + 1, z: land.z1 }]]) {
    shore.box({ x: a.x, y: -3, z: a.z }, { x: b.x, y: 1.2, z: b.z }, rgba('#8a8a86'), { tile: 3 });
  }
  for (let k = 0; k < 4; k++) {
    const x = c0.x - 200 + k * 130;
    shore.box({ x: x - 7, y: -1, z: land.z1 }, { x: x + 7, y: 0.3, z: land.z1 + 70 }, rgba('#6a5a48'), { tile: 3, bottom: false });
  }

  const sea = new pc.StandardMaterial();
  const ws = T.water(17);
  sea.diffuse = new pc.Color(0.08, 0.13, 0.17);
  sea.normalMap = canvasTexture(app, ws.normal!, false);
  sea.bumpiness = 0.6;
  sea.gloss = 0.86;
  sea.metalness = 0.2;
  sea.useMetalness = true;
  sea.update();
  const seaB = new MeshBuilder();
  const S = 9000;
  seaB.quad({ x: c0.x - S, y: -0.8, z: c0.z - S }, { x: c0.x - S, y: -0.8, z: c0.z + S }, { x: c0.x + S, y: -0.8, z: c0.z + S }, { x: c0.x + S, y: -0.8, z: c0.z - S }, { x: 0, y: 1, z: 0 },
    [[0, 0], [0, 600], [600, 600], [600, 0]], rgba('#ffffff'));

  // --- materials for the island-wide meshes ------------------------------------
  const asphalt = mat(app, T.asphaltCell(2), { gloss: 0.35, bump: 0.6 });
  const paving = mat(app, T.sidewalk(4), { gloss: 0.2 });
  const grassM = mat(app, T.grass(6), { gloss: 0.1 });
  const shoreM = mat(app, T.concrete(8, '#8a8a86'), { vc: true, gloss: 0.15 });

  // --- entities ---------------------------------------------------------------------
  const allMis: pc.MeshInstance[] = [];
  const add = (name: string, parts: [MeshBuilder, pc.Material, boolean][], parent = root): pc.Entity => {
    const e = new pc.Entity(name);
    const mis = parts.filter(([b]) => !b.empty).map(([b, m, tan]) => new pc.MeshInstance(b.toMesh(device, tan), m));
    if (mis.length) e.addComponent('render', { meshInstances: mis, castShadows: true, receiveShadows: true });
    allMis.push(...mis);
    parent.addChild(e);
    return e;
  };
  add('streets', [[streets, asphalt, true]]).render!.castShadows = false;
  add('ground', [[ground, paving, true], [lawn, grassM, true], [shore, shoreM, true]]);
  add('sea', [[seaB, sea, true]]).render!.castShadows = false;
  add('streetlights', [[poles, mats.objects, false], [lamps, mats.lamp, false]]);

  const chunkEnts: { e: pc.Entity; props: pc.Entity; cars: pc.Entity; x: number; z: number }[] = [];
  for (const c of chunks.values()) {
    const parts = (Object.keys(c.b) as MatKey[]).map((k) => [c.b[k]!, mats[k], ['office', 'brick', 'glass', 'roof', 'store'].includes(k)] as [MeshBuilder, pc.Material, boolean]);
    const e = add(`chunk ${c.cx},${c.cz}`, parts);
    const props = add('props', [[c.props, mats.objects, false]], e);
    const cars = add('cars', [[c.cars, mats.objects, false]], e);
    if (props.render) props.render.castShadows = false;
    chunkEnts.push({ e, props, cars, x: c.cx, z: c.cz });
  }

  // --- labels ------------------------------------------------------------------------
  const labels: pc.Entity[] = [];
  for (const l of city.labels) {
    const m = new pc.StandardMaterial();
    const t = canvasTexture(app, T.labelCanvas(l.text, l.color.slice(0, 7)), true, false);
    m.emissiveMap = t;
    m.emissive = new pc.Color(1, 1, 1);
    m.opacityMap = t;
    m.opacityMapChannel = 'a';
    m.blendType = pc.BLEND_NORMAL;
    m.depthWrite = false;
    m.useLighting = false;
    m.diffuse = new pc.Color(0, 0, 0);
    m.cull = pc.CULLFACE_NONE;
    m.update();
    const e = new pc.Entity('label ' + l.text);
    e.addComponent('render', { type: 'plane', material: m, castShadows: false });
    const wdt = l.size * l.text.length * 0.6;
    e.setLocalScale(wdt, 1, wdt * 160 / 1024);
    e.setPosition(l.pos.x, l.pos.y, l.pos.z);
    root.addChild(e);
    labels.push(e);
  }

  let night = 0;
  const view: CityView = {
    root,
    update(cam: pc.Vec3) {
      for (const c of chunkEnts) {
        const d = Math.hypot(c.x - cam.x, c.z - cam.z);
        c.e.enabled = d < VIEW_DIST + CHUNK * 0.71;
        c.props.enabled = d < PROP_DIST + CHUNK * 0.71;
        c.cars.enabled = d < CAR_DIST + CHUNK * 0.71;
      }
      for (const l of labels) {
        // Billboard: a plane faces +Y, so stand it up and turn it to the camera.
        const p = l.getPosition();
        const yaw = Math.atan2(cam.x - p.x, cam.z - p.z) * 180 / Math.PI;
        l.setEulerAngles(90, yaw, 0);
      }
    },
    stats() {
      const s = app.stats as unknown as { drawCalls: { total: number } };
      // The engine's primitive counter is debug-build only, so sum the enabled city geometry.
      let tris = 0;
      const walk = (e: pc.Entity) => {
        if (!e.enabled) return;
        for (const mi of e.render?.meshInstances ?? []) {
          const prim = mi.mesh?.primitive[0];
          if (prim) tris += Math.floor(prim.count / 3);
        }
        for (const c of e.children) walk(c as pc.Entity);
      };
      walk(root);
      return { drawCalls: s.drawCalls.total, tris };
    },
    setNight(f: number) {
      night = f;
      for (const k of ['office', 'brick'] as MatKey[]) { mats[k].emissiveIntensity = 0.1 + night * STYLE.lights; mats[k].update(); }
      mats.glass.emissiveIntensity = 0.05 + night * 0.6; mats.glass.update();
      mats.store.emissiveIntensity = 0.2 + night * 0.9; mats.store.update();
      mats.lamp.emissiveIntensity = 0.6 + night * 4; mats.lamp.update();
    },
  };
  void allMis;
  return view;
}
