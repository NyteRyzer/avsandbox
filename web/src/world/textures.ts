// Procedural textures painted into canvases at load time (no texture packs:
// they aren't reachable and would blow the size budget). Each generator returns
// albedo plus a normal map built from a height field, and optionally emissive.

export interface TexSet { albedo: HTMLCanvasElement; normal?: HTMLCanvasElement; emissive?: HTMLCanvasElement; gloss?: HTMLCanvasElement }

let factory = (w: number, h: number): HTMLCanvasElement => {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  return c;
};

/** Swaps how canvases are made (Node tests use @napi-rs/canvas). */
export function setCanvasFactory(f: (w: number, h: number) => HTMLCanvasElement): void { factory = f; }

export function makeCanvas(w: number, h: number): HTMLCanvasElement {
  return factory(w, h);
}

// --- noise ------------------------------------------------------------------

export function hash(x: number, y: number, seed: number): number {
  let h = (x * 374761393 + y * 668265263 + seed * 982451653) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}

/** Tileable value noise in [0,1] with `period` cells across. */
function vnoise(u: number, v: number, period: number, seed: number): number {
  const x = u * period, y = v * period;
  const xi = Math.floor(x), yi = Math.floor(y);
  const fx = x - xi, fy = y - yi;
  const sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy);
  const p = (a: number) => ((a % period) + period) % period;
  const a = hash(p(xi), p(yi), seed), b = hash(p(xi + 1), p(yi), seed);
  const c = hash(p(xi), p(yi + 1), seed), d = hash(p(xi + 1), p(yi + 1), seed);
  return a + (b - a) * sx + (c - a) * sy + (a - b - c + d) * sx * sy;
}

export function fbm(u: number, v: number, base: number, seed: number, oct = 4): number {
  let s = 0, amp = 0.5, tot = 0, per = base;
  for (let o = 0; o < oct; o++) { s += vnoise(u, v, per, seed + o) * amp; tot += amp; amp *= 0.5; per *= 2; }
  return s / tot;
}

type RGB = [number, number, number];
const hex = (h: string): RGB => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];

/** Normal map (tangent space, OpenGL convention) from a height field. */
export function normalFrom(height: Float32Array, w: number, h: number, strength: number): HTMLCanvasElement {
  const c = makeCanvas(w, h);
  const g = c.getContext('2d')!;
  const img = g.createImageData(w, h);
  const at = (x: number, y: number) => height[((y + h) % h) * w + ((x + w) % w)];
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const dx = (at(x + 1, y) - at(x - 1, y)) * strength;
    const dy = (at(x, y + 1) - at(x, y - 1)) * strength;
    const len = Math.hypot(dx, dy, 1);
    const i = (y * w + x) * 4;
    img.data[i] = ((-dx / len) * 0.5 + 0.5) * 255;
    img.data[i + 1] = ((dy / len) * 0.5 + 0.5) * 255;
    img.data[i + 2] = ((1 / len) * 0.5 + 0.5) * 255;
    img.data[i + 3] = 255;
  }
  g.putImageData(img, 0, 0);
  return c;
}

function paint(w: number, h: number, f: (x: number, y: number, u: number, v: number) => RGB, height?: Float32Array): HTMLCanvasElement {
  const c = makeCanvas(w, h);
  const g = c.getContext('2d')!;
  const img = g.createImageData(w, h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const [r, gg, b] = f(x, y, x / w, y / h);
    const i = (y * w + x) * 4;
    img.data[i] = r; img.data[i + 1] = gg; img.data[i + 2] = b; img.data[i + 3] = 255;
  }
  g.putImageData(img, 0, 0);
  void height;
  return c;
}

const mix = (a: RGB, b: RGB, t: number): RGB => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
const shade = (a: RGB, k: number): RGB => [a[0] * k, a[1] * k, a[2] * k];

// --- facades ------------------------------------------------------------------

/** Window module sizes, in metres, shared with the mesh UVs. */
export const FACADE = { cols: 8, rows: 6, winW: 3.2, floorH: 3.6 };
export const FACADE_TILE = { w: FACADE.cols * FACADE.winW, h: FACADE.rows * FACADE.floorH };

/**
 * A neutral (light grey) facade: wall, recessed windows with frames, sills and
 * floor bands. Building colour comes from vertex colours multiplied over it.
 * Windows stay dark glass, so they read whatever the wall colour is.
 */
export function facade(seed: number, style: 'office' | 'brick' = 'office'): TexSet {
  const W = 1024, H = 864;
  const cw = W / FACADE.cols, rh = H / FACADE.rows;
  const height = new Float32Array(W * H);
  const lit = new Map<string, RGB | null>();
  for (let cx = 0; cx < FACADE.cols; cx++) for (let ry = 0; ry < FACADE.rows; ry++) {
    const r = hash(cx, ry, seed + 7);
    lit.set(`${cx},${ry}`, r < 0.18 ? hex('#ffd9a0') : r < 0.26 ? hex('#cfe4ff') : null);
  }
  const wall = (u: number, v: number) => {
    const n = fbm(u, v, 8, seed, 4);
    if (style === 'brick') {
      const by = Math.floor(v * H / 7), bx = Math.floor((u * W + (by % 2) * 9) / 18);
      const mortar = (v * H) % 7 < 1.2 || (u * W + (by % 2) * 9) % 18 < 1.2;
      const tone = 0.82 + hash(bx, by, seed) * 0.18;
      return { c: mortar ? 0.62 : tone * (0.9 + n * 0.15), h: mortar ? 0.92 : 1 };
    }
    return { c: 0.86 + n * 0.16, h: 1 };
  };
  const albedo = paint(W, H, (x, y, u, v) => {
    const col = Math.floor(x / cw), row = Math.floor(y / rh);
    const lx = (x % cw) / cw, ly = (y % rh) / rh;
    const wv = wall(u, v);
    let h = wv.h;
    let out: RGB = [wv.c * 230, wv.c * 230, wv.c * 232];
    // Floor band (slab edge) across the top of each floor.
    if (ly < 0.08) { out = shade(out, 0.8); h = 1.05; }
    const inWin = lx > 0.14 && lx < 0.86 && ly > 0.24 && ly < 0.9;
    const inFrame = lx > 0.11 && lx < 0.89 && ly > 0.21 && ly < 0.93;
    if (inFrame && !inWin) { out = [70, 74, 80]; h = 0.85; }
    if (ly > 0.9 && ly < 0.96 && lx > 0.09 && lx < 0.91) { out = shade(out, 1.08); h = 1.08; } // sill
    if (inWin) {
      const L = lit.get(`${col},${row}`);
      const refl = 0.25 + (1 - ly) * 0.35 + fbm(u, v, 3, seed + 3, 2) * 0.15;
      out = L ? mix(L, [255, 255, 255], 0.2) : [40 + refl * 70, 52 + refl * 80, 66 + refl * 95];
      // Mullion
      if (Math.abs(lx - 0.5) < 0.012) { out = [60, 64, 70]; h = 0.7; } else h = 0.45;
    }
    height[y * W + x] = h;
    return out;
  });
  const emissive = paint(W, H, (x, y) => {
    const col = Math.floor(x / cw), row = Math.floor(y / rh);
    const lx = (x % cw) / cw, ly = (y % rh) / rh;
    const L = lit.get(`${col},${row}`);
    if (L && lx > 0.14 && lx < 0.86 && ly > 0.24 && ly < 0.9 && Math.abs(lx - 0.5) >= 0.012) return shade(L, 0.9);
    return [0, 0, 0];
  });
  const gloss = paint(W, H, (x, y) => {
    const lx = (x % cw) / cw, ly = (y % rh) / rh;
    const g = lx > 0.14 && lx < 0.86 && ly > 0.24 && ly < 0.9 ? 230 : 70;
    return [g, g, g];
  });
  return { albedo, normal: normalFrom(height, W, H, 6), emissive, gloss };
}

/** Glass curtain wall with mullions and slightly varied panes. */
export function glassCurtain(seed: number): TexSet {
  const W = 512, H = 512;
  const cols = 8, rows = 8;
  const height = new Float32Array(W * H);
  const albedo = paint(W, H, (x, y, u, v) => {
    const lx = (x % (W / cols)) / (W / cols), ly = (y % (H / rows)) / (H / rows);
    const pane = hash(Math.floor(x / (W / cols)), Math.floor(y / (H / rows)), seed);
    const mull = lx < 0.05 || ly < 0.06;
    height[y * W + x] = mull ? 1 : 0.6;
    if (mull) return [150, 158, 168];
    const t = 0.35 + pane * 0.25 + (1 - ly) * 0.15 + fbm(u, v, 4, seed, 2) * 0.1;
    return [70 * t + 40, 95 * t + 50, 120 * t + 60];
  });
  const emissive = paint(W, H, (x, y) => {
    const pane = hash(Math.floor(x / (W / cols)), Math.floor(y / (H / rows)), seed + 11);
    const lx = (x % (W / cols)) / (W / cols), ly = (y % (H / rows)) / (H / rows);
    if (lx < 0.05 || ly < 0.06 || pane > 0.12) return [0, 0, 0];
    return [150, 170, 200];
  });
  return { albedo, normal: normalFrom(height, W, H, 4), emissive };
}

/** Ground-floor shopfronts: display glass, signs, frames, a kick plate. */
export function storefront(seed: number): TexSet {
  const W = 1024, H = 256; // 4 shops across 25.6 m, 4.5 m tall; canvas row 0 maps to v = 0 (ground)
  const shops = 4;
  const signs: RGB[] = ['#c83a3a', '#2a7ac8', '#e8b030', '#3aa860', '#a048c0', '#e0e0e0'].map(hex);
  const height = new Float32Array(W * H);
  const albedo = paint(W, H, (x, y, u, v) => {
    const s = Math.floor(x / (W / shops));
    const lx = (x % (W / shops)) / (W / shops);
    const sign = signs[Math.floor(hash(s, 1, seed) * signs.length)];
    let h = 1;
    let out: RGB;
    if (v > 0.8) out = shade(sign, 0.85 + fbm(u, v, 6, seed, 2) * 0.2);
    else if (v < 0.1) { out = [60, 60, 64]; h = 1.02; }
    else if (lx < 0.04 || lx > 0.96) { out = [50, 52, 56]; h = 1.03; }
    else {
      const door = lx > 0.4 && lx < 0.6;
      out = door ? [70, 60, 52] : [38, 50, 58];
      const inside = fbm(u * 3, v, 4, seed + s, 3);
      out = mix(out, [230, 200, 160], 0.12 + inside * 0.3);
      h = 0.5;
    }
    height[y * W + x] = h;
    return out;
  });
  const emissive = paint(W, H, (x, y, _u, v) => {
    const s = Math.floor(x / (W / shops));
    const lx = (x % (W / shops)) / (W / shops);
    if (v > 0.8) return shade(signs[Math.floor(hash(s, 1, seed) * signs.length)], 0.8);
    if (v >= 0.1 && lx > 0.04 && lx < 0.96) return [90, 76, 56];
    return [0, 0, 0];
  });
  return { albedo, normal: normalFrom(height, W, H, 3), emissive };
}

/** Concrete for roofs, kerbs and cornices. */
export function concrete(seed: number, base = '#9a9a96'): TexSet {
  const W = 256, H = 256;
  const b = hex(base);
  const height = new Float32Array(W * H);
  const albedo = paint(W, H, (x, y, u, v) => {
    const n = fbm(u, v, 6, seed, 5);
    const stain = fbm(u, v, 2, seed + 9, 3);
    height[y * W + x] = n;
    return shade(b, 0.78 + n * 0.3 - stain * 0.12);
  });
  return { albedo, normal: normalFrom(height, W, H, 2) };
}

/** Sidewalk paving: 1.5 m slabs, 64 m block → texture covers 6 m. */
export function sidewalk(seed: number): TexSet {
  const W = 256, H = 256, slabs = 4;
  const height = new Float32Array(W * H);
  const albedo = paint(W, H, (x, y, u, v) => {
    const lx = (x % (W / slabs)) / (W / slabs), ly = (y % (H / slabs)) / (H / slabs);
    const joint = lx < 0.03 || ly < 0.03;
    const tone = 0.85 + hash(Math.floor(x / (W / slabs)), Math.floor(y / (H / slabs)), seed) * 0.12;
    const n = fbm(u, v, 8, seed, 3);
    height[y * W + x] = joint ? 0.6 : 1;
    return joint ? [90, 90, 92] : shade([170, 168, 162], tone * (0.9 + n * 0.15));
  });
  return { albedo, normal: normalFrom(height, W, H, 3) };
}

/**
 * One 80 m road cell: asphalt with the two half-roads on its edges (road
 * centre lines run along multiples of 80 m), yellow centre lines, white lane
 * dashes, stop lines and zebra crossings at the intersection corner.
 */
export function asphaltCell(seed: number): TexSet {
  const W = 1024, H = 1024;
  const m = W / 80; // px per metre
  const height = new Float32Array(W * H);
  const albedo = paint(W, H, (x, y, u, v) => {
    const n = fbm(u, v, 32, seed, 4);
    const crack = fbm(u, v, 12, seed + 5, 3);
    let out: RGB = shade([62, 64, 68], 0.85 + n * 0.3 - (crack > 0.72 ? 0.25 : 0));
    let h = n * 0.5;
    // distance (m) from road centre lines at x=0 and y=0 (tile edges wrap)
    const dx = Math.min(x, W - x) / m, dz = Math.min(y, H - y) / m;
    const onX = dx < 8, onZ = dz < 8; // within a road
    const inter = onX && onZ;
    const line = (d: number, w: number) => d < w;
    if (!inter) {
      if (onX) {
        if (line(Math.abs(dx - 0.25), 0.12) || line(Math.abs(dx + 0.25 - 0.5), 0.12)) out = [200, 170, 60];
        if (Math.abs(dx - 4) < 0.1 && (y / m) % 6 < 3) out = [215, 215, 210];
        if (dz < 10.5 && dz > 9 && dx < 7.6) out = [220, 220, 215]; // stop line
        if (dz >= 8 && dz < 9 && Math.floor(dx * 2) % 2 === 0) out = [225, 225, 220]; // zebra
      }
      if (onZ) {
        if (line(Math.abs(dz - 0.25), 0.12)) out = [200, 170, 60];
        if (Math.abs(dz - 4) < 0.1 && (x / m) % 6 < 3) out = [215, 215, 210];
        if (dx < 10.5 && dx > 9 && dz < 7.6) out = [220, 220, 215];
        if (dx >= 8 && dx < 9 && Math.floor(dz * 2) % 2 === 0) out = [225, 225, 220];
      }
      if (!onX && !onZ) { out = shade(out, 0.9); h = 0.3; }
    }
    height[y * W + x] = h;
    return out;
  });
  return { albedo, normal: normalFrom(height, W, H, 1.5) };
}

export function grass(seed: number): TexSet {
  const W = 256, H = 256;
  const height = new Float32Array(W * H);
  const albedo = paint(W, H, (x, y, u, v) => {
    const n = fbm(u, v, 16, seed, 5);
    height[y * W + x] = n;
    return mix([52, 78, 40], [86, 110, 58], n);
  });
  return { albedo, normal: normalFrom(height, W, H, 3) };
}

/** Sea surface normal map (gentle chop). */
export function water(seed: number): TexSet {
  const W = 256, H = 256;
  const height = new Float32Array(W * H);
  const albedo = paint(W, H, (x, y, u, v) => {
    const n = fbm(u, v, 8, seed, 4);
    height[y * W + x] = n;
    return mix([24, 40, 52], [40, 62, 74], n);
  });
  return { albedo, normal: normalFrom(height, W, H, 5) };
}

/** Vertical sky gradient for the storm (top to horizon). */
export function stormSky(seed: number): HTMLCanvasElement {
  const W = 512, H = 256;
  return paint(W, H, (_x, _y, u, v) => {
    const base = mix([44, 52, 64], [118, 126, 134], Math.pow(v, 1.4));
    const cloud = fbm(u, v * 0.5, 6, seed, 5);
    return mix(base, shade(base, 0.7), Math.max(0, cloud - 0.45) * 1.6);
  });
}

/** A short soft white streak for rain particles. */
export function rainStreak(): HTMLCanvasElement {
  const c = makeCanvas(8, 64);
  const g = c.getContext('2d')!;
  const grd = g.createLinearGradient(0, 0, 0, 64);
  grd.addColorStop(0, 'rgba(255,255,255,0)');
  grd.addColorStop(0.5, 'rgba(220,230,255,0.9)');
  grd.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = grd;
  g.fillRect(3, 0, 2, 64);
  return c;
}

/** Text for landmark labels. */
export function labelCanvas(text: string, color: string): HTMLCanvasElement {
  const c = makeCanvas(1024, 160);
  const g = c.getContext('2d')!;
  g.font = 'bold 110px system-ui, sans-serif';
  g.textAlign = 'center';
  g.textBaseline = 'middle';
  g.lineWidth = 10;
  g.strokeStyle = 'rgba(0,0,0,0.6)';
  g.strokeText(text, 512, 84);
  g.fillStyle = color;
  g.fillText(text, 512, 84);
  return c;
}
