// Boss fight phases, ported from scripts/world/boss_fight.gd:
//   phase 1 - a straight fight
//   phase 2 - below 66%: a clash; mash attack to overpower them
//   phase 3 - below 33%: the boss unleashes a combo; hit the keys in order to counter
//   escape  - a boss that gets away (Malcolm in Mission 01) goes at 6%
import type { Actor } from '../actors/actor';
import type { Action } from '../core/input';
import { applyDamage } from '../combat/combat';
import type { QTE } from './qte';

export const COMBO_POOL: Action[] = ['dodge', 'jump', 'attack', 'block', 'dodge', 'ability'];
const ESCAPE_WAIT = 6;
const RANGE = 30;

/** [speaker id, line] pairs for scripted exchanges. */
export type Lines = [string, string][];

export interface BossHooks {
  banner?: (text: string, color: string) => void;
  /** Plays scripted lines; calls `done` when they finish (it may never). */
  cutscene?: (lines: Lines, boss: Actor, done: () => void) => void;
  /** A boss line shown in the notification feed. */
  bark?: (who: Actor, line: string) => void;
  /** Removes the escaped boss from the world. */
  vanish?: (boss: Actor) => void;
  rnd?: () => number;
}

/** Per-boss barks; the slice's only boss (Malcolm) uses the defaults, as in Godot. */
const LINES: Record<string, { clash: string; rage: string }> = {};
const DEFAULT_LINES = { clash: "Is that all you've got?", rage: 'Enough games!' };

export class BossFight {
  boss: Actor | null = null;
  phase: 1 | 2 | 3 = 1;
  escaping = false;
  onDone?: (bossId: string, escaped: boolean) => void;
  private escape = false;
  private outro: Lines = [];
  private clashDone = false;
  private comboDone = false;
  private escapeWait = 0;
  private escaped: Actor | null = null;
  private player: Actor | null = null;

  constructor(private readonly qte: QTE, private readonly hooks: BossHooks = {}) {}

  active(): boolean { return !!this.boss && !this.boss.dead; }

  begin(boss: Actor, opts: { introLines?: Lines; outroLines?: Lines; escape?: boolean } = {}): void {
    this.boss = boss;
    this.phase = 1;
    this.escape = !!opts.escape;
    if (this.escape) boss.flags.add('unkillable');
    this.outro = opts.outroLines ?? [];
    this.clashDone = this.comboDone = this.escaping = false;
    this.escapeWait = 0;
    this.hooks.banner?.(`${boss.def.name.toUpperCase()}  ·  ${boss.def.show.toUpperCase()}`, '#ff5a4a');
    if (opts.introLines?.length) this.hooks.cutscene?.([['two', ''], ...opts.introLines], boss, () => {});
  }

  /** Call every real-time step. */
  step(dt: number, player: Actor): void {
    this.player = player;
    if (this.escaping) {
      // A getaway whose cutscene never finished must not hold the story up.
      this.escapeWait += dt;
      if (this.escapeWait > ESCAPE_WAIT) this.vanish();
      return;
    }
    const b = this.boss;
    if (!b) return;
    if (b.dead) {
      this.boss = null;
      this.hooks.banner?.(`${b.def.name.toUpperCase()} DEFEATED`, '#ffd23a');
      this.onDone?.(b.id, false);
      return;
    }
    if (this.qte.active || player.dead) return;
    const dist = Math.hypot(b.pos.x - player.pos.x, b.pos.z - player.pos.z);
    const r = b.hp / b.maxHp;
    if (this.escape && r < 0.06) this.startEscape(b);
    else if (!this.clashDone && r < 0.66 && dist < RANGE) this.clash(b, player);
    else if (!this.comboDone && r < 0.33 && dist < RANGE) this.combo(b, player);
  }

  cancel(): void {
    this.qte.cancel();
  }

  /** Drops the fight entirely (mission restart). */
  reset(): void {
    this.qte.cancel();
    this.boss = null;
    this.escaping = false;
    this.escaped = null;
    this.phase = 1;
  }

  private lines(b: Actor) { return LINES[b.id] ?? DEFAULT_LINES; }

  private clash(b: Actor, p: Actor): void {
    this.clashDone = true;
    this.phase = 2;
    // Lock up face to face.
    const dx = b.pos.x - p.pos.x, dz = b.pos.z - p.pos.z;
    const l = Math.hypot(dx, dz) || 1;
    const d = { x: dx / l, y: 0, z: dz / l };
    const gap = Math.min(l, 2.4);
    b.ctrl.pos = { x: p.pos.x + d.x * gap, y: b.pos.y, z: p.pos.z + d.z * gap };
    p.ctrl.facing = { ...d };
    b.ctrl.facing = { x: -d.x, y: 0, z: -d.z };
    p.ctrl.vel = { x: 0, y: 0, z: 0 };
    b.ctrl.vel = { x: 0, y: 0, z: 0 };
    this.hooks.bark?.(b, this.lines(b).clash);
    this.qte.start('mash', { action: 'attack', presses: 12, time: 3.6, title: `CLASH!  Overpower ${b.def.name}` }, (ok) => {
      if (!this.active()) return;
      if (ok) {
        applyDamage(b, b.maxHp * 0.1, null, { x: d.x * 18, y: 8, z: d.z * 18 });
        b.stunT = Math.max(b.stunT, b.boss ? 1.6 : 2.6);
      } else {
        applyDamage(p, p.maxHp * 0.18, null, { x: -d.x * 16, y: 7, z: -d.z * 16 });
      }
    });
  }

  private combo(b: Actor, p: Actor): void {
    this.comboDone = true;
    this.phase = 3;
    const rnd = this.hooks.rnd ?? Math.random;
    const keys = Array.from({ length: 4 }, () => COMBO_POOL[Math.floor(rnd() * COMBO_POOL.length) % COMBO_POOL.length]);
    this.hooks.bark?.(b, this.lines(b).rage);
    this.qte.start('sequence', { actions: keys, time: 1.3, title: `${b.def.name.toUpperCase()} UNLEASHES A COMBO!  Counter it` }, (ok) => {
      if (!this.active()) return;
      if (ok) {
        applyDamage(b, b.maxHp * 0.1, null, { x: 0, y: 12, z: 0 });
        b.stunT = Math.max(b.stunT, 2);
      } else {
        const f = p.ctrl.facing;
        applyDamage(p, p.maxHp * 0.22, null, { x: -f.x * 14, y: 6, z: -f.z * 14 });
      }
    });
  }

  private startEscape(b: Actor): void {
    this.boss = null;
    this.escaping = true;
    this.escapeWait = 0;
    this.escaped = b;
    this.qte.cancel();
    b.flags.add('invuln');
    b.stunT = 99;
    if (this.outro.length && this.hooks.cutscene) this.hooks.cutscene(this.outro, b, () => this.vanish());
    else this.vanish();
  }

  private vanish(): void {
    const b = this.escaped;
    if (!this.escaping || !b) return;
    this.escaping = false;
    this.escaped = null;
    this.hooks.vanish?.(b);
    this.hooks.banner?.(`${b.def.name.toUpperCase()} ESCAPED`, '#9aff9a');
    this.onDone?.(b.id, true);
  }
}
