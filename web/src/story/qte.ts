// Quick-time events, ported from scripts/ui/qte.gd. Time slows while one runs;
// its timer runs on real time and stops when the game is paused.
//   press    - hit one key before the ring runs out
//   mash     - hammer a key to fill the bar before time runs out (it drains)
//   sequence - hit a run of keys in order, each in its own window
import type { Action } from '../core/input';
import type { Loop } from '../core/loop';

export type QteKind = 'press' | 'mash' | 'sequence';
export interface QteOpts { action?: Action; actions?: Action[]; time?: number; presses?: number; title?: string; slow?: number }

/** Keys that fail a press or sequence when they're not the one asked for. */
export const WRONG_KEYS: Action[] = ['interact', 'attack', 'jump', 'dodge', 'ability', 'special', 'block'];
const DRAIN = 0.12;

export class QTE {
  active = false;
  kind: QteKind = 'press';
  actions: Action[] = [];
  title = '';
  presses = 12;
  window = 1.6;
  /** Seconds into the current window (real time). */
  t = 0;
  /** Mash bar, 0..1. */
  fill = 0;
  /** Index of the key wanted next in a sequence. */
  step = 0;
  /** Bumps on every good press (for the view's pulse). */
  hits = 0;
  private done?: (ok: boolean) => void;

  constructor(private readonly loop: Loop, private readonly bus?: { emit(name: 'qte_end', ok: boolean): void }) {
    const prev = loop.realStep;
    loop.realStep = (dt) => { prev?.(dt); this.realStep(dt); };
  }

  get want(): Action { return this.actions[Math.min(this.step, this.actions.length - 1)]; }

  start(kind: QteKind, opts: QteOpts, done?: (ok: boolean) => void): void {
    if (this.active) this.finish(false);
    this.kind = kind;
    this.done = done;
    this.step = 0;
    this.t = 0;
    this.fill = 0;
    this.window = opts.time ?? (kind === 'mash' ? 3.5 : 1.6);
    this.presses = opts.presses ?? 12;
    this.actions = kind === 'sequence' ? [...(opts.actions ?? ['dodge', 'jump', 'attack'])] : [opts.action ?? 'interact'];
    this.title = opts.title ?? '';
    this.active = true;
    this.loop.setScale('qte', opts.slow ?? 0.25);
  }

  /** Feeds one press in (the game routes fresh key presses here while active). */
  press(action: Action): void {
    if (!this.active) return;
    const want = this.want;
    if (this.kind === 'mash') {
      if (action !== want) return;
      this.fill += 1 / this.presses;
      this.hits++;
      if (this.fill >= 0.999) this.finish(true);
    } else if (action === want) {
      this.hits++;
      if (this.kind === 'press') { this.finish(true); return; }
      this.step++;
      this.t = 0;
      if (this.step >= this.actions.length) this.finish(true);
    } else if (WRONG_KEYS.includes(action)) {
      this.finish(false);
    }
  }

  realStep(dt: number): void {
    if (!this.active) return;
    this.t += dt;
    if (this.kind === 'mash') this.fill = Math.max(0, this.fill - dt * DRAIN);
    if (this.t >= this.window) this.finish(false);
  }

  /** Ends it silently: no callback, no banner (death, mission reset). */
  cancel(): void {
    if (!this.active) return;
    this.active = false;
    this.done = undefined;
    this.loop.setScale('qte', 1);
  }

  private finish(ok: boolean): void {
    if (!this.active) return;
    this.active = false;
    this.loop.setScale('qte', 1);
    const cb = this.done;
    this.done = undefined;
    this.bus?.emit('qte_end', ok);
    cb?.(ok);
  }
}
