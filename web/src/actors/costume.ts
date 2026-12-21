// Paints a character's costume into the body's projection atlas (front view in
// the left half, back view in the right). Ported from the colour rules in
// scripts/actors/character_model.gd and costumes.gd, and the emblem shapes in
// emblems.gd. Every atlas pixel is classified to its nearest body part (from
// bone landmarks), then coloured by the look: suit, pants, boots up to
// boot_height, gloves up to glove_length, belt, trim, skin, hair, face, emblem.
import type { Look } from '../core/roster';
import type { UvLayout } from './uvlayout';
import { fbm, makeCanvas, normalFrom } from '../world/textures';

type RGB = [number, number, number];
type Pt = [number, number];
type Part = 'head' | 'torso' | 'upperarm' | 'forearm' | 'hand' | 'thigh' | 'shin' | 'foot';

const hex = (h: string): RGB => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
const mix = (a: RGB, b: RGB, t: number): RGB => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
const shade = (a: RGB, k: number): RGB => [Math.min(255, a[0] * k), Math.min(255, a[1] * k), Math.min(255, a[2] * k)];
const css = (c: RGB) => `rgb(${c.map((x) => Math.round(x)).join(',')})`;

export interface CostumeMaps { albedo: HTMLCanvasElement; normal: HTMLCanvasElement; gloss: HTMLCanvasElement }

const M = 'mixamorig:';

/** Landmark of a bone on one side, in atlas 0..1 coordinates. */
export function lm(layout: UvLayout, bone: string, front: boolean): Pt {
  const l = layout.landmarks[M + bone];
  if (!l) throw new Error(`no landmark ${bone}`);
  return front ? l.front : l.back;
}

/** The top of the head: HeadTop_End where the rig has it, else extrapolated from the neck. */
function headTop(layout: UvLayout, front: boolean): Pt {
  if (layout.landmarks[M + 'HeadTop_End']) return lm(layout, 'HeadTop_End', front);
  const h = lm(layout, 'Head', front), n = lm(layout, 'Neck', front);
  return [h[0] + (h[0] - n[0]) * 1.6, h[1] + (h[1] - n[1]) * 1.6];
}

/** Metres to atlas v units. */
const mv = (layout: UvLayout, m: number) => m / layout.metresPerV;
/** Metres to atlas u units (a half covers about the same metres as the height). */
const mu = (layout: UvLayout, m: number) => (m / layout.metresPerV) * (layout.height / layout.width);

/** Eye height on the front of the head. */
export function eyeV(layout: UvLayout): number {
  const h = lm(layout, 'Head', true), t = headTop(layout, true);
  return h[1] + (t[1] - h[1]) * 0.42;
}

/** A point on the torso, between the waist and the chest (for tests). */
export function torsoPoint(layout: UvLayout): Pt {
  const s = lm(layout, 'Spine1', true), s0 = lm(layout, 'Spine', true);
  return [(s[0] + s0[0]) / 2, (s[1] + s0[1]) / 2];
}

/** The emblem centre on the chest. */
export function chestPoint(layout: UvLayout): Pt {
  const s = lm(layout, 'Spine2', true);
  return [s[0], s[1] - mv(layout, 0.02)];
}

/** Points across the eye band: centre and both eyes. */
export function eyeBand(layout: UvLayout): Pt[] {
  const h = lm(layout, 'Head', true), v = eyeV(layout), dx = mu(layout, 0.032);
  return [[h[0], v], [h[0] - dx, v], [h[0] + dx, v]];
}

interface Seg { part: Part; a: Pt; b: Pt; r: number; side: 'L' | 'R' | '' }

function segments(layout: UvLayout, front: boolean): Seg[] {
  const g = (b: string) => lm(layout, b, front);
  const ext = (a: Pt, b: Pt, k: number): Pt => [b[0] + (b[0] - a[0]) * k, b[1] + (b[1] - a[1]) * k];
  const out: Seg[] = [
    { part: 'head', a: g('Neck'), b: headTop(layout, front), r: 0.1, side: '' },
    { part: 'torso', a: g('Hips'), b: g('Neck'), r: 0.17, side: '' },
  ];
  for (const s of ['Left', 'Right'] as const) {
    const side = s === 'Left' ? 'L' : 'R';
    out.push({ part: 'torso', a: g(s + 'Shoulder'), b: g(s + 'Arm'), r: 0.07, side });
    out.push({ part: 'upperarm', a: g(s + 'Arm'), b: g(s + 'ForeArm'), r: 0.055, side });
    out.push({ part: 'forearm', a: g(s + 'ForeArm'), b: g(s + 'Hand'), r: 0.048, side });
    out.push({ part: 'hand', a: g(s + 'Hand'), b: ext(g(s + 'ForeArm'), g(s + 'Hand'), 0.7), r: 0.045, side });
    out.push({ part: 'thigh', a: g(s + 'UpLeg'), b: g(s + 'Leg'), r: 0.085, side });
    out.push({ part: 'shin', a: g(s + 'Leg'), b: g(s + 'Foot'), r: 0.06, side });
    const toe = layout.landmarks[M + s + 'ToeBase'] ? g(s + 'ToeBase') : ext(g(s + 'Leg'), g(s + 'Foot'), 0.3);
    out.push({ part: 'foot', a: g(s + 'Foot'), b: toe, r: 0.055, side });
  }
  return out;
}

/** Distance from p to segment ab (pixels) and the parameter t along it. */
function segDist(p: Pt, a: Pt, b: Pt): [number, number] {
  const dx = b[0] - a[0], dy = b[1] - a[1];
  const l2 = dx * dx + dy * dy || 1e-9;
  const t = Math.max(0, Math.min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2));
  return [Math.hypot(p[0] - a[0] - dx * t, p[1] - a[1] - dy * t), t];
}

export function paintCostume(look: Look, layout: UvLayout): HTMLCanvasElement {
  return paintCostumeMaps(look, layout).albedo;
}

export function paintCostumeMaps(look: Look, layout: UvLayout, seed = 7): CostumeMaps {
  const W = layout.width, H = layout.height;
  const extras = new Set(look.extras ?? []);
  const suit = hex(look.suit);
  const accent = hex(look.accent);
  const skin = hex(look.skin);
  const hair = hex(look.hair);
  const pants = hex(look.pants ?? look.legs ?? look.suit);
  const boots = hex(look.boots ?? look.accent);
  const gloves = hex(look.gloves ?? look.accent);
  const belt = hex(look.belt ?? look.accent);
  const trim = look.trim ? hex(look.trim) : null;
  const gloveLen = look.glove_length ?? 0.3;
  const bootH = look.boot_height ?? 0.35;
  const sleeve = look.sleeve ?? 2;
  const pattern = extras.has('leather') ? 'leather' : look.tex === 'tactical' ? 'tactical' : 'fabric';

  const pxPerV = H; // atlas v unit in pixels
  const halves = [true, false].map((front) => {
    const segs = segments(layout, front).map((s) => ({ ...s, a: [s.a[0] * W, s.a[1] * H] as Pt, b: [s.b[0] * W, s.b[1] * H] as Pt, rp: mv(layout, s.r) * pxPerV }));
    return { front, segs, x0: front ? 0 : W / 2, x1: front ? W / 2 : W };
  });

  const hipsV = (front: boolean) => lm(layout, 'Hips', front)[1] * H;
  const neckV = (front: boolean) => lm(layout, 'Neck', front)[1] * H;
  const beltTop = (front: boolean) => hipsV(front) - mv(layout, 0.07) * H;
  const beltBot = (front: boolean) => hipsV(front) - mv(layout, 0.025) * H;
  const eV = eyeV(layout) * H;
  const headU = lm(layout, 'Head', true)[0] * W;
  const m2px = (m: number) => mv(layout, m) * H;

  const albedo = makeCanvas(W, H);
  const ctx = albedo.getContext('2d')!;
  const img = ctx.createImageData(W, H);
  const height = new Float32Array(W * H);
  const gloss = new Float32Array(W * H);
  const glossOf: Record<string, number> = { leather: 0.45, tactical: 0.3, fabric: 0.18 };

  for (const half of halves) {
    for (let y = 0; y < H; y++) for (let x = half.x0; x < half.x1; x++) {
      const p: Pt = [x + 0.5, y + 0.5];
      let best = half.segs[0], bd = Infinity, bt = 0;
      for (const s of half.segs) {
        const [d, t] = segDist(p, s.a, s.b);
        const k = d / s.rp;
        if (k < bd) { bd = k; best = s; bt = t; }
      }
      let c: RGB = suit;
      let g = glossOf[pattern];
      let surface = pattern;
      switch (best.part) {
        case 'head': {
          c = skin; g = 0.25; surface = 'skin';
          const up = eV - p[1]; // metres-ish above the eyes, in pixels
          if (half.front) {
            const dx = Math.abs(p[0] - headU);
            const mouthV = eV + m2px(0.075), chinV = eV + m2px(0.105);
            if (look.hair_style !== 'bald' && up > m2px(0.045 + (look.hair_style === 'buzz' ? 0.01 : 0))) c = look.hair_style === 'buzz' ? mix(skin, hair, 0.6) : hair;
            else if (look.hair_style === 'long' && dx > m2px(0.062) && p[1] < mouthV) c = hair;
            if (look.facial && p[1] > eV + m2px(0.045)) {
              const jaw = p[1] > mouthV - m2px(0.012);
              if (look.facial === 'beard' && (jaw || dx > m2px(0.04))) c = mix(skin, hair, 0.85);
              else if (look.facial === 'goatee' && jaw && dx < m2px(0.025)) c = mix(skin, hair, 0.85);
              else if (look.facial === 'stubble' && (jaw || dx > m2px(0.035))) c = mix(skin, hair, 0.35);
            }
            if (Math.abs(p[1] - mouthV) < m2px(0.004) && dx < m2px(0.02)) c = shade(skin, 0.55);
            if (p[1] > chinV + m2px(0.02)) c = skin;
            // Eyes.
            if (Math.abs(p[1] - eV) < m2px(0.008) && Math.abs(dx - m2px(0.032)) < m2px(0.012)) c = [230, 230, 225];
            if (Math.abs(p[1] - eV) < m2px(0.006) && Math.abs(dx - m2px(0.032)) < m2px(0.005)) c = [40, 32, 28];
            if (extras.has('cowl') && p[1] < mouthV - m2px(0.015)) {
              c = suit; surface = pattern; g = glossOf[pattern];
              if (Math.abs(p[1] - eV) < m2px(0.01) && Math.abs(dx - m2px(0.032)) < m2px(0.014)) c = [235, 235, 228];
            }
            if (extras.has('hood')) {
              const ox = dx / m2px(0.058), oy = (p[1] - (eV + m2px(0.03))) / m2px(0.085);
              if (ox * ox + oy * oy > 1 && p[1] < chinV + m2px(0.02)) c = hex(look.coat_color ?? look.suit);
            }
            if (extras.has('mask_dark') && Math.abs(p[1] - eV) < m2px(0.022) && dx < m2px(0.07)) c = [12, 12, 14];
            if (extras.has('goggles') && Math.abs(p[1] - eV) < m2px(0.02) && dx < m2px(0.075)) c = Math.abs(dx - m2px(0.032)) < m2px(0.018) ? [40, 120, 160] : [30, 30, 30];
          } else {
            const hairline = look.hair_style === 'bald' ? -1 : look.hair_style === 'long' ? 1 : 0.35;
            const neckToTop = neckV(false) - headTop(layout, false)[1] * H;
            if ((neckV(false) - p[1]) / neckToTop > 1 - hairline - 0.4) c = look.hair_style === 'buzz' ? mix(skin, hair, 0.6) : hair;
            if (extras.has('cowl')) c = suit;
            if (extras.has('hood')) c = hex(look.coat_color ?? look.suit);
          }
          break;
        }
        case 'torso': {
          if (p[1] > beltBot(half.front)) c = pants;
          if (!look.no_belt && p[1] >= beltTop(half.front) && p[1] <= beltBot(half.front)) { c = belt; g = 0.35; }
          if (trim && (Math.abs(p[1] - beltTop(half.front)) < 2 || Math.abs(p[1] - beltBot(half.front)) < 2)) c = trim;
          // Long hair falls over the upper back.
          if (!half.front && look.hair_style === 'long' && p[1] < neckV(false) + m2px(0.16) && Math.abs(p[0] - lm(layout, 'Neck', false)[0] * W) < m2px(0.09)) c = hair;
          break;
        }
        case 'upperarm':
        case 'forearm': {
          const along = (best.part === 'upperarm' ? 0 : 1) + bt;
          if (along > sleeve) { c = skin; surface = 'skin'; g = 0.25; }
          if (best.part === 'forearm' && bt >= 1 - gloveLen) { c = gloves; g = 0.35; }
          if (trim && best.part === 'forearm' && Math.abs(bt - (1 - gloveLen)) < 0.03 && gloveLen > 0) c = trim;
          break;
        }
        case 'hand':
          c = look.glove_length === 0 && !look.gloves ? skin : gloves;
          g = 0.35;
          break;
        case 'thigh':
          c = pants;
          if (bootH > 1 && bt >= 2 - bootH) c = boots;
          break;
        case 'shin':
          c = pants;
          if (bt >= 1 - Math.min(1, bootH)) { c = boots; g = 0.5; }
          if (trim && Math.abs(bt - (1 - Math.min(1, bootH))) < 0.03) c = trim;
          break;
        case 'foot':
          c = boots; g = 0.5;
          break;
      }
      // Surface relief and a little colour variation.
      const u = x / W, v = y / H;
      let h = 0.5;
      if (surface === 'leather') h = fbm(u * 2, v, 48, seed, 3) * 0.6 + fbm(u * 2, v, 160, seed + 9, 2) * 0.4;
      else if (surface === 'tactical') {
        const gx = (x % 48) < 1.5 || (y % 64) < 1.5 ? 0 : 1;
        h = gx * 0.8 + fbm(u, v, 90, seed, 2) * 0.2;
      } else if (surface === 'fabric') h = 0.5 + 0.25 * Math.sin(x * 1.7) * Math.sin(y * 1.7);
      else h = 0.5 + fbm(u, v, 200, seed, 2) * 0.1;
      const tone = 0.94 + (h - 0.5) * 0.12;
      const i = (y * W + x) * 4;
      img.data[i] = Math.min(255, c[0] * tone); img.data[i + 1] = Math.min(255, c[1] * tone); img.data[i + 2] = Math.min(255, c[2] * tone); img.data[i + 3] = 255;
      height[y * W + x] = h;
      gloss[y * W + x] = g;
    }
  }
  ctx.putImageData(img, 0, 0);

  // Chest emblem (front), drawn as vector shapes.
  if (look.emblem) {
    const e = look.emblem;
    const [cu, cv] = chestPoint(layout);
    const size = m2px(e.size ?? 0.14);
    drawEmblem(ctx, e.kind, cu * W, cv * H, size, hex(e.c1 ?? '#ffffff'), hex(e.c2 ?? e.c1 ?? '#ffffff'));
  }

  const glossCanvas = makeCanvas(W, H);
  const gctx = glossCanvas.getContext('2d')!;
  const gimg = gctx.createImageData(W, H);
  for (let k = 0; k < W * H; k++) {
    const v = Math.round(gloss[k] * 255);
    gimg.data[k * 4] = v; gimg.data[k * 4 + 1] = v; gimg.data[k * 4 + 2] = v; gimg.data[k * 4 + 3] = 255;
  }
  gctx.putImageData(gimg, 0, 0);
  return { albedo, normal: normalFrom(height, W, H, 2.5), gloss: glossCanvas };
}

/** Emblem shapes from emblems.gd, in a box of `size` pixels centred on (x, y). */
function drawEmblem(g: CanvasRenderingContext2D, kind: string, x: number, y: number, size: number, c1: RGB, c2: RGB): void {
  const s = size;
  const P = (pts: Pt[], col: RGB) => {
    g.fillStyle = css(col);
    g.beginPath();
    pts.forEach(([px, py], k) => (k ? g.lineTo(x + (px - 0.5) * s, y + (py - 0.5) * s) : g.moveTo(x + (px - 0.5) * s, y + (py - 0.5) * s)));
    g.closePath();
    g.fill();
  };
  const circle = (r: number, col: RGB) => { g.fillStyle = css(col); g.beginPath(); g.arc(x, y, r * s, 0, Math.PI * 2); g.fill(); };
  const bolt: Pt[] = [[0.62, 0.05], [0.3, 0.52], [0.5, 0.52], [0.36, 0.95], [0.72, 0.42], [0.52, 0.42], [0.66, 0.05]];
  const star = (r: number, ri: number): Pt[] => Array.from({ length: 10 }, (_, k) => {
    const a = -Math.PI / 2 + (k * Math.PI) / 5, rr = k % 2 ? ri : r;
    return [0.5 + Math.cos(a) * rr, 0.52 + Math.sin(a) * rr] as Pt;
  });
  switch (kind) {
    case 'bolt':
      circle(0.47, shade(c2, 0.75));
      circle(0.42, c1);
      P(bolt, c2);
      break;
    case 'bolt_plain':
      P(bolt, c2);
      break;
    case 's_shield': {
      const shield: Pt[] = [[0.5, 0.97], [0.02, 0.36], [0.22, 0.06], [0.78, 0.06], [0.98, 0.36]];
      P(shield, c1);
      P(shield.map(([px, py]) => [0.5 + (px - 0.5) * 0.84, 0.45 + (py - 0.45) * 0.84] as Pt), c2);
      break;
    }
    case 'bat':
      P([[0.02, 0.4], [0.2, 0.3], [0.35, 0.42], [0.44, 0.25], [0.5, 0.35], [0.56, 0.25], [0.65, 0.42], [0.8, 0.3], [0.98, 0.4], [0.8, 0.55], [0.65, 0.5], [0.5, 0.72], [0.35, 0.5], [0.2, 0.55]], c1);
      break;
    case 'star':
      P(star(0.48, 0.2), c1);
      break;
    case 'star_ring':
      circle(0.48, c2);
      P(star(0.4, 0.16), c1);
      break;
    case 'diamond':
      P([[0.5, 0.02], [0.98, 0.5], [0.5, 0.98], [0.02, 0.5]], c1);
      break;
    default:
      circle(0.48, c1);
      circle(0.3, c2);
  }
}
