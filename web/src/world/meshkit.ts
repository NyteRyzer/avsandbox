// Accumulates boxes, quads, cylinders and spheres into one mesh (one draw
// call), with vertex colours for tinting and UVs in metres-based modes.
import * as pc from 'playcanvas';

export type RGBA = [number, number, number, number];

export function rgba(hex: string, a = 1): RGBA {
  return [parseInt(hex.slice(1, 3), 16) / 255, parseInt(hex.slice(3, 5), 16) / 255, parseInt(hex.slice(5, 7), 16) / 255, a];
}

interface P { x: number; y: number; z: number }

export class MeshBuilder {
  pos: number[] = [];
  nor: number[] = [];
  uv: number[] = [];
  col: number[] = [];
  idx: number[] = [];

  get empty(): boolean { return this.idx.length === 0; }
  get triangles(): number { return this.idx.length / 3; }

  /** A quad from four corners (counter-clockwise seen from the front). */
  quad(a: P, b: P, c: P, d: P, n: P, uvs: [number, number][], color: RGBA): void {
    const base = this.pos.length / 3;
    for (const [k, p] of [a, b, c, d].entries()) {
      this.pos.push(p.x, p.y, p.z);
      this.nor.push(n.x, n.y, n.z);
      this.uv.push(uvs[k][0], uvs[k][1]);
      this.col.push(...color);
    }
    this.idx.push(base, base + 1, base + 2, base, base + 2, base + 3);
  }

  /**
   * An axis-aligned box. Side UVs: `facade` maps whole window columns across
   * each face (`tileW` metres per texture repeat, `winW` per window) and floors
   * up the height; `world` maps metres / `tile`. Top/bottom use world UVs.
   */
  box(min: P, max: P, color: RGBA, opts: {
    sides?: boolean; top?: boolean; bottom?: boolean; uv?: 'facade' | 'world'; tile?: number;
    tileW?: number; tileH?: number; winW?: number; uOffset?: number; vFrom?: number; topColor?: RGBA;
  } = {}): void {
    const { sides = true, top = true, bottom = false, uv = 'world', tile = 4, tileW = 25.6, tileH = 21.6, winW = 3.2, uOffset = 0, vFrom = 0 } = opts;
    const x0 = min.x, y0 = min.y, z0 = min.z, x1 = max.x, y1 = max.y, z1 = max.z;
    const sideUv = (len: number, ya: number, yb: number): [number, number][] => {
      if (uv === 'facade') {
        const nWin = Math.max(1, Math.round(len / winW));
        const u1 = uOffset + (nWin * winW) / tileW;
        const va = (ya - vFrom) / tileH, vb = (yb - vFrom) / tileH;
        return [[uOffset, va], [u1, va], [u1, vb], [uOffset, vb]];
      }
      return [[0, ya / tile], [len / tile, ya / tile], [len / tile, yb / tile], [0, yb / tile]];
    };
    if (sides) {
      // -Z face (front, south), +X, +Z, -X; each seen from outside, CCW.
      this.quad({ x: x1, y: y0, z: z0 }, { x: x0, y: y0, z: z0 }, { x: x0, y: y1, z: z0 }, { x: x1, y: y1, z: z0 }, { x: 0, y: 0, z: -1 }, sideUv(x1 - x0, y0, y1), color);
      this.quad({ x: x1, y: y0, z: z1 }, { x: x1, y: y0, z: z0 }, { x: x1, y: y1, z: z0 }, { x: x1, y: y1, z: z1 }, { x: 1, y: 0, z: 0 }, sideUv(z1 - z0, y0, y1), color);
      this.quad({ x: x0, y: y0, z: z1 }, { x: x1, y: y0, z: z1 }, { x: x1, y: y1, z: z1 }, { x: x0, y: y1, z: z1 }, { x: 0, y: 0, z: 1 }, sideUv(x1 - x0, y0, y1), color);
      this.quad({ x: x0, y: y0, z: z0 }, { x: x0, y: y0, z: z1 }, { x: x0, y: y1, z: z1 }, { x: x0, y: y1, z: z0 }, { x: -1, y: 0, z: 0 }, sideUv(z1 - z0, y0, y1), color);
    }
    const t = opts.uv === 'facade' ? 8 : tile;
    if (top) {
      this.quad({ x: x0, y: y1, z: z0 }, { x: x0, y: y1, z: z1 }, { x: x1, y: y1, z: z1 }, { x: x1, y: y1, z: z0 }, { x: 0, y: 1, z: 0 },
        [[x0 / t, z0 / t], [x0 / t, z1 / t], [x1 / t, z1 / t], [x1 / t, z0 / t]], opts.topColor ?? color);
    }
    if (bottom) {
      this.quad({ x: x0, y: y0, z: z1 }, { x: x0, y: y0, z: z0 }, { x: x1, y: y0, z: z0 }, { x: x1, y: y0, z: z1 }, { x: 0, y: -1, z: 0 },
        [[0, 0], [0, 1], [1, 1], [1, 0]], color);
    }
  }

  /** A box of `size` centred on `c`, turned `rotY` radians about +Y (for props). */
  boxRot(c: P, size: P, rotY: number, color: RGBA): void {
    const start = this.pos.length;
    this.box({ x: -size.x / 2, y: -size.y / 2, z: -size.z / 2 }, { x: size.x / 2, y: size.y / 2, z: size.z / 2 }, color, { bottom: false });
    this.transformFrom(start, c, rotY);
  }

  /** A vertical cylinder standing on `c` (n sides). */
  cylinder(c: P, r: number, h: number, color: RGBA, n = 8, cap = true): void {
    for (let k = 0; k < n; k++) {
      const a0 = (k / n) * Math.PI * 2, a1 = ((k + 1) / n) * Math.PI * 2;
      const am = (a0 + a1) / 2;
      const p = (a: number, y: number) => ({ x: c.x + Math.cos(a) * r, y, z: c.z + Math.sin(a) * r });
      this.quad(p(a1, c.y), p(a0, c.y), p(a0, c.y + h), p(a1, c.y + h), { x: Math.cos(am), y: 0, z: Math.sin(am) },
        [[0, 0], [1, 0], [1, 1], [0, 1]], color);
      if (cap) {
        const base = this.pos.length / 3;
        for (const q of [{ x: c.x, y: c.y + h, z: c.z }, p(a1, c.y + h), p(a0, c.y + h)]) {
          this.pos.push(q.x, q.y, q.z); this.nor.push(0, 1, 0); this.uv.push(0, 0); this.col.push(...color);
        }
        this.idx.push(base, base + 1, base + 2);
      }
    }
  }

  /** A low-poly sphere (an octahedron split once): foliage, lamp globes. */
  sphere(c: P, r: number, color: RGBA, sy = 1): void {
    const v: P[] = [{ x: 1, y: 0, z: 0 }, { x: -1, y: 0, z: 0 }, { x: 0, y: 1, z: 0 }, { x: 0, y: -1, z: 0 }, { x: 0, y: 0, z: 1 }, { x: 0, y: 0, z: -1 }];
    const faces = [[0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0], [4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5]];
    const norm = (p: P) => { const l = Math.hypot(p.x, p.y, p.z); return { x: p.x / l, y: p.y / l, z: p.z / l }; };
    const mid = (a: P, b: P) => norm({ x: a.x + b.x, y: a.y + b.y, z: a.z + b.z });
    for (const [i, j, k] of faces) {
      const a = v[i], b = v[j], cc = v[k];
      const ab = mid(a, b), bc = mid(b, cc), ca = mid(cc, a);
      for (const tri of [[a, ab, ca], [ab, b, bc], [ca, bc, cc], [ab, bc, ca]]) {
        const base = this.pos.length / 3;
        for (const p of tri) {
          this.pos.push(c.x + p.x * r, c.y + p.y * r * sy, c.z + p.z * r);
          this.nor.push(p.x, p.y, p.z); this.uv.push(0, 0); this.col.push(...color);
        }
        this.idx.push(base, base + 1, base + 2);
      }
    }
  }

  /** Rotates (about +Y) and moves every vertex added since `start` (a pos index). */
  transformFrom(start: number, t: P, rotY: number): void {
    const cs = Math.cos(rotY), sn = Math.sin(rotY);
    for (let i = start; i < this.pos.length; i += 3) {
      const x = this.pos[i], z = this.pos[i + 2];
      this.pos[i] = t.x + x * cs + z * sn;
      this.pos[i + 1] += t.y;
      this.pos[i + 2] = t.z - x * sn + z * cs;
      const nx = this.nor[i], nz = this.nor[i + 2];
      this.nor[i] = nx * cs + nz * sn;
      this.nor[i + 2] = -nx * sn + nz * cs;
    }
  }

  toMesh(device: pc.GraphicsDevice, tangents = false): pc.Mesh {
    const mesh = new pc.Mesh(device);
    mesh.setPositions(this.pos);
    mesh.setNormals(this.nor);
    mesh.setUvs(0, this.uv);
    mesh.setColors(this.col);
    if (tangents) mesh.setVertexStream(pc.SEMANTIC_TANGENT, pc.calculateTangents(this.pos, this.nor, this.uv, this.idx), 4);
    mesh.setIndices(this.pos.length / 3 > 65535 ? new Uint32Array(this.idx) : new Uint16Array(this.idx));
    mesh.update(pc.PRIMITIVE_TRIANGLES);
    return mesh;
  }
}
