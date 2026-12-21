// Characters that aren't in the roster: generated in code, ported from
// scripts/world/population.gd (shadow_demon_def, civilian_def).
import type { CharacterDef, Look } from './roster';

export function shadowDemonDef(): CharacterDef {
  return {
    id: 'shadow_demon', name: 'Shadow Demon', alias: 'Shadow Demon', side: 'villain', show: '', home: 'any', bio: '',
    health: 90, speed: 1.2, power: 0.9, movement: 'run',
    primary: { kind: 'melee', damage: 11, style: 'claw' },
    secondary: { kind: 'bolt', damage: 10, color: '#ff2a3a', style: 'antimatter' },
    special: { kind: 'rage' },
    look: {
      suit: '#0a0406', legs: '#0a0406', accent: '#3a0a10', skin: '#140808', hair: '#000000',
      extras: ['wings'], eye_glow: '#ff2a3a', build: 'bulky', scale: 1.1, hair_style: 'bald',
      anim: { idle: 'hunched', run: 'lumber' },
    },
  };
}

const SKINS = ['#f1c9a5', '#e0ac69', '#c68642', '#8d5524', '#5a3724', '#d8a882', '#ffdbac'];
const HAIRS = ['#16110e', '#3a2a1a', '#6a4a2a', '#b08850', '#d9b468', '#8a8a8a', '#7a2a1a'];
const SHOES = ['#f2f2ee', '#1a1a1a', '#5a3a22', '#2a2a3a', '#8a8a8a', '#b02a2a'];
const JEANS = ['#2a3a5a', '#1e2a44', '#3a4a6a', '#22222a', '#5a5a5e', '#6a5a44', '#2e3a2e'];

function hsv(h: number, s: number, v: number): string {
  const f = (n: number) => { const k = (n + h * 6) % 6; return v - v * s * Math.max(0, Math.min(k, 4 - k, 1)); };
  return '#' + [f(5), f(3), f(1)].map((x) => Math.round(x * 255).toString(16).padStart(2, '0')).join('');
}

/** A passer-by in everyday clothes. `rnd` is a seeded [0,1) source. */
export function civilianDef(rnd: () => number, n = 0): CharacterDef {
  const pick = <T>(a: T[]) => a[Math.floor(rnd() * a.length)];
  const female = rnd() < 0.5;
  const shirt = hsv(rnd(), 0.15 + rnd() * 0.55, 0.35 + rnd() * 0.57);
  const skin = pick(SKINS);
  const look: Look = {
    suit: shirt, pants: pick(JEANS), accent: '#2a2a2a', skin, hair: pick(HAIRS), extras: [], build: female ? 'female' : 'male',
    gloves: skin, glove_length: 0, boots: pick(SHOES), boot_height: 0.1, no_belt: rnd() < 0.6, belt: '#3a2a1e', scale: 0.92 + rnd() * 0.13,
    hair_style: female ? pick(['long', 'bob', 'long', 'curly']) : pick(['short', 'buzz', 'slick', 'short', 'bald']),
    anim: { idle: 'relaxed' },
  };
  if (!female && rnd() < 0.4) look.facial = pick(['stubble', 'beard', 'goatee']);
  const k = Math.floor(rnd() * 6);
  if (k <= 1) look.sleeve = 0.45;
  else if (k === 2) { look.extras!.push('jacket'); look.coat_color = hsv(rnd(), 0.1 + rnd() * 0.4, 0.15 + rnd() * 0.35); }
  else if (k === 3) { look.suit = pick(['#1e2430', '#2a2a2e', '#3a3a40', '#4a3a2a']); look.pants = look.suit; look.extras!.push('coat_short'); look.coat_color = look.suit; look.boots = '#1a1a1a'; }
  else if (k === 4) look.sleeve = female ? 0.45 : 1;
  return {
    id: `civilian_${n}`, name: 'Civilian', alias: 'Civilian', side: 'hero', show: '', home: 'any', bio: '',
    health: 40, speed: 0.85, power: 0, movement: 'run',
    primary: { kind: 'melee', damage: 3 }, secondary: { kind: 'melee', damage: 3 }, special: { kind: 'none' },
    look,
  };
}
