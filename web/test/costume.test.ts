import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { createCanvas } from '@napi-rs/canvas';
import { parseGlb } from '../src/actors/gltf';
import { projectionLayout, type UvLayout } from '../src/actors/uvlayout';
import { paintCostume, chestPoint, torsoPoint, eyeBand } from '../src/actors/costume';
import { setCanvasFactory } from '../src/world/textures';
import type { Look } from '../src/core/roster';
import roster from '../../data/roster.json';

setCanvasFactory((w, h) => createCanvas(w, h) as unknown as HTMLCanvasElement);

const look = (id: string) => (roster.characters.find((c) => c.id === id)!.look as unknown as Look);
const layoutOf = (n: string): UvLayout => {
  const b = readFileSync(new URL(`../public/models/bodies/${n}.glb`, import.meta.url));
  return projectionLayout(parseGlb(b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength)));
};
const xbot = layoutOf('Xbot');

function pixel(c: HTMLCanvasElement, uv: [number, number]): [number, number, number] {
  const d = c.getContext('2d')!.getImageData(Math.round(uv[0] * c.width), Math.round(uv[1] * c.height), 1, 1).data;
  return [d[0], d[1], d[2]];
}

// CIE76 ΔE in Lab.
function lab([r, g, b]: number[]): number[] {
  const lin = (c: number) => { c /= 255; return c > 0.04045 ? ((c + 0.055) / 1.055) ** 2.4 : c / 12.92; };
  const [R, G, B] = [lin(r), lin(g), lin(b)];
  const X = (0.4124 * R + 0.3576 * G + 0.1805 * B) / 0.95047, Y = 0.2126 * R + 0.7152 * G + 0.0722 * B, Z = (0.0193 * R + 0.1192 * G + 0.9505 * B) / 1.08883;
  const f = (t: number) => (t > 0.008856 ? Math.cbrt(t) : 7.787 * t + 16 / 116);
  return [116 * f(Y) - 16, 500 * (f(X) - f(Y)), 200 * (f(Y) - f(Z))];
}
const dE = (a: number[], b: number[]) => { const A = lab(a), B = lab(b); return Math.hypot(A[0] - B[0], A[1] - B[1], A[2] - B[2]); };
const hex = (h: string) => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];

test('green arrow: torso is the suit green', () => {
  const c = paintCostume(look('green_arrow'), xbot);
  expect(c.width).toBe(xbot.width);
  expect(dE(pixel(c, torsoPoint(xbot)), hex('#1f3626'))).toBeLessThan(10);
});

test('green arrow: the eye band is dark (mask_dark)', () => {
  const c = paintCostume(look('green_arrow'), xbot);
  const band = eyeBand(xbot);
  for (const uv of band) {
    const [r, g, b] = pixel(c, uv);
    expect(0.2126 * r + 0.7152 * g + 0.0722 * b).toBeLessThan(40);
  }
});

test('flash: the chest centre is the bolt emblem', () => {
  const c = paintCostume(look('flash'), xbot);
  const [r, g, b] = pixel(c, chestPoint(xbot));
  // Yellow or cream: bright, red and green high, blue lower.
  expect(r).toBeGreaterThan(180);
  expect(g).toBeGreaterThan(140);
  expect(b).toBeLessThan(r);
});

test('every body paints without throwing', () => {
  for (const n of ['Michelle', 'Soldier']) {
    const l = layoutOf(n);
    const c = paintCostume(look('black_canary'), l);
    expect(dE(pixel(c, torsoPoint(l)), hex('#141416'))).toBeLessThan(10);
  }
});
