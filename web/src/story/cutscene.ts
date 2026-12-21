// Cutscenes, ported from scripts/world/cutscene.gd: shots are camera moves
// (from → to, looking at a point or an actor) with a speaker and a line, or
// black cards and titles. The Director plays them in order on real time and
// hands the camera pose to the renderer; the view draws the letterbox.
import type { Actor } from '../actors/actor';
import type { V3 } from '../world/layout';

export interface Shot {
  from?: V3; to?: V3; look?: V3 | Actor;
  dur: number; speaker?: string; line?: string; color?: string;
  black?: boolean; title?: string; sub?: string;
  /** A pose for an actor to play when the shot starts. */
  action?: [Actor, string];
}

/** Mission shots: 1.8 s plus 45 ms a character, 2.4–7 s. */
export const missionDur = (line: string): number => Math.min(7, Math.max(2.4, 1.8 + line.length * 0.045));
/** Boss lines: 1.6 s plus 45 ms a character, 2–6 s. */
export const bossDur = (line: string): number => Math.min(6, Math.max(2, 1.6 + line.length * 0.045));

const add = (a: V3, b: V3, k = 1): V3 => ({ x: a.x + b.x * k, y: a.y + b.y * k, z: a.z + b.z * k });
const head = (a: Actor): V3 => ({ x: a.pos.x, y: a.pos.y + 1.65, z: a.pos.z });
/** Unit right-hand side of a horizontal forward (forward × up). */
const sideOf = (f: V3): V3 => {
  const l = Math.hypot(f.x, f.z) || 1;
  return { x: -f.z / l, y: 0, z: f.x / l };
};
const flatDir = (from: V3, to: V3, fallback: V3): V3 => {
  const dx = to.x - from.x, dz = to.z - from.z, l = Math.hypot(dx, dz);
  return l > 0.1 ? { x: dx / l, y: 0, z: dz / l } : fallback;
};
const nameOf = (a: Actor): string => a.name.replace(' (BOSS)', '');

export function black(speaker: string, line: string, color: string, dur = missionDur(line)): Shot {
  return { black: true, speaker, line, color, dur };
}

export function title(text: string, sub: string, dur = 4.5): Shot {
  return { black: true, title: text, sub, dur };
}

/** A push-in on someone's face from in front of them. */
export function closeUp(who: Actor, dur: number, line: string, color = '#ffd27a', action = ''): Shot {
  const fwd = who.ctrl.facing;
  const h = head(who);
  const side = sideOf(fwd);
  const s: Shot = {
    from: add(add(add(h, fwd, 4.2), side, 1.2), { x: 0, y: 0.3, z: 0 }),
    to: add(add(add(h, fwd, 2.4), side, 0.6), { x: 0, y: 0.1, z: 0 }),
    look: who, dur, speaker: nameOf(who), line, color,
  };
  if (action) s.action = [who, action];
  return s;
}

/** A slow aerial sweep around `center`. `rnd` picks the angle. */
export function aerial(center: V3, dur: number, speaker: string, line: string, color = '#ffd27a', rnd: () => number = Math.random): Shot {
  const a = rnd() * Math.PI * 2;
  return {
    from: add(center, { x: Math.cos(a) * 60, y: 40, z: Math.sin(a) * 60 }),
    to: add(center, { x: Math.cos(a + 0.7) * 45, y: 25, z: Math.sin(a + 0.7) * 45 }),
    look: add(center, { x: 0, y: 2, z: 0 }), dur, speaker, line, color,
  };
}

/** Looking up at the sky from beside the player. */
export function sky(player: Actor, dur: number, speaker: string, line: string, color = '#ffd27a'): Shot {
  const f = player.ctrl.facing;
  const eye = add(add(player.pos, { x: 0, y: 2, z: 0 }), f, -4);
  return { from: eye, to: add(eye, { x: 0, y: 1.5, z: 0 }), look: add(add(player.pos, { x: 0, y: 120, z: 0 }), f, 160), dur, speaker, line, color };
}

/** Both in frame, side on. */
export function twoShot(a: Actor, b: Actor, dur: number, speaker = '', line = '', color = '#ffd27a'): Shot {
  const ca = a.chest(), cb = b.chest();
  const mid = { x: (ca.x + cb.x) / 2, y: (ca.y + cb.y) / 2, z: (ca.z + cb.z) / 2 };
  const d = Math.hypot(b.pos.x - a.pos.x, b.pos.z - a.pos.z);
  const side = d > 0.1 ? sideOf(flatDir(a.pos, b.pos, a.ctrl.facing)) : { x: 1, y: 0, z: 0 };
  const dist = Math.min(30, Math.max(7, d * 0.9 + 5));
  return { from: add(add(mid, side, dist), { x: 0, y: 2, z: 0 }), to: add(add(mid, side, dist * 0.8), { x: 0, y: 1.2, z: 0 }), look: mid, dur, speaker, line, color };
}

/** Over `a`'s shoulder, looking at `b`. */
export function overShoulder(a: Actor, b: Actor, dur: number, line: string, color = '#9fd8ff'): Shot {
  const dir = flatDir(a.pos, b.pos, a.ctrl.facing);
  const side = sideOf(dir);
  const eye = add(add(add(head(a), dir, -2.6), side, 0.9), { x: 0, y: 0.35, z: 0 });
  return { from: eye, to: add(eye, dir, 0.8), look: b, dur, speaker: nameOf(a), line, color };
}

export interface CameraPose { pos: V3; look: V3 }

/** Plays shots on real time. The game skips it on Space, Esc or G. */
export class Director {
  active = false;
  shots: Shot[] = [];
  index = -1;
  /** Seconds into the current shot. */
  t = 0;
  /** Characters of the line typed so far. */
  chars = 0;
  private age = 0;
  private done?: (skipped: boolean) => void;
  /** Where the camera parks for black cards. */
  anchor: () => V3 = () => ({ x: 0, y: 0, z: 0 });
  onShot?: (s: Shot) => void;

  get shot(): Shot | null { return this.active ? this.shots[this.index] ?? null : null; }

  play(shots: Shot[], done?: (skipped: boolean) => void): void {
    if (this.active) this.end(true);
    if (!shots.length) { done?.(true); return; }
    this.shots = shots;
    this.done = done;
    this.active = true;
    this.index = -1;
    this.age = 0;
    this.next();
  }

  /** Skips the rest, after a short grace so the key that started it doesn't. */
  skip(force = false): boolean {
    if (!this.active || (!force && this.age < 0.35)) return false;
    this.end(true);
    return true;
  }

  update(realDt: number): void {
    if (!this.active) return;
    this.age += realDt;
    this.t += realDt;
    this.chars += realDt * 45;
    if (this.t >= (this.shot?.dur ?? 3)) this.next();
  }

  /** The camera for this moment of the current shot (smoothstep between from and to). */
  pose(): CameraPose | null {
    const s = this.shot;
    if (!s) return null;
    const k = Math.min(1, Math.max(0, this.t / s.dur));
    const e = k * k * (3 - 2 * k);
    const from = s.from ?? this.anchor();
    const to = s.to ?? from;
    const pos = { x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * e, z: from.z + (to.z - from.z) * e };
    const l = s.look;
    const look = !l ? add(from, { x: 0, y: 30, z: -60 }) : 'ctrl' in l ? add(head(l), { x: 0, y: -0.15, z: 0 }) : l;
    return { pos, look };
  }

  private next(): void {
    this.index++;
    this.t = 0;
    this.chars = 0;
    if (this.index >= this.shots.length) { this.end(false); return; }
    const s = this.shots[this.index];
    if (!s.from) {
      // Black cards and titles: park the camera looking at the sky.
      const a = this.anchor();
      s.from = add(a, { x: 0, y: 30, z: 20 });
      s.look = add(a, { x: 0, y: 60, z: -40 });
    }
    this.onShot?.(s);
  }

  private end(skipped: boolean): void {
    this.active = false;
    const cb = this.done;
    this.done = undefined;
    cb?.(skipped);
  }
}
