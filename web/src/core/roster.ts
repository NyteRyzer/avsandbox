// Typed access to the shared roster (data/roster.json, owned by the Godot game).
import raw from '../../../data/roster.json';
import type { Save } from './save';

export interface Attack {
  kind: string; name?: string; damage?: number; cooldown?: number; style?: string; spread?: number; speed?: number;
  color?: string; element?: string; effect?: string; origin?: string;
}

export interface Look {
  suit: string; accent: string; skin: string; hair: string; extras?: string[];
  build?: string; scale?: number; hair_style?: string; facial?: string; coat_color?: string; pants?: string; legs?: string;
  boots?: string; gloves?: string; belt?: string; trim?: string; collar?: string; cape?: string;
  emblem?: { kind: string; c1?: string; c2?: string; size?: number };
  gear?: { left?: string; right?: string }; back?: string;
  glove_length?: number; boot_height?: number; no_belt?: boolean; sleeve?: number; eye_glow?: string; trail?: string;
  tex?: string; coat_tex?: string;
  anim?: { idle?: string; run?: string; sprint?: string; fly?: string; lean?: number; arms?: number; stride?: number; cadence?: number; bounce?: number };
}

export interface CharacterDef {
  id: string; name: string; alias: string; side: 'hero' | 'villain'; show: string; home: string; bio: string;
  health: number; speed: number; power: number; movement: string; strength?: boolean;
  primary: Attack; secondary: Attack; special: Attack; utility?: Attack;
  look: Look;
  civilian?: { look: Look; name: string };
  transform?: { style: string; color: string; text: string };
}

const chars = (raw as unknown as { characters: CharacterDef[] }).characters;
const byId = new Map(chars.map((c) => [c.id, c]));

export function getCharacter(id: string): CharacterDef {
  const c = byId.get(id);
  if (!c) throw new Error(`unknown character ${id}`);
  return c;
}

export function all(): CharacterDef[] {
  return chars;
}

export function isUnlocked(save: Save, id: string): boolean {
  return save.data.mode !== 'story' || save.data.unlocked.includes(id);
}
