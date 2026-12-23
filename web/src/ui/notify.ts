// The notification line: messages queue and show one at a time for 4 s, wait
// while a cutscene runs, and one-time tips are remembered in the save.
import type { Save } from '../core/save';

export interface Note { text: string; color: string }
const SHOW = 4;

export class Notifier {
  current: Note | null = null;
  private queue: Note[] = [];
  private left = 0;

  constructor(private readonly save: Save) {}

  /** Everything pushed, newest last (the last 40; bots read it). */
  readonly log: string[] = [];

  push(text: string, color = '#ffffff'): void {
    this.queue.push({ text, color });
    this.log.push(text);
    if (this.log.length > 40) this.log.shift();
  }

  /** Queues a tip the first time `id` is seen (ever, for this save). Returns whether it was new. */
  tip(id: string, text: string, color = '#9fd8ff'): boolean {
    const flag = 'tip:' + id;
    if (this.save.data.flags.includes(flag)) return false;
    this.save.data.flags.push(flag);
    this.save.write();
    this.push(text, color);
    return true;
  }

  /** Advances the queue; nothing shows while `cinematic`. */
  step(dt: number, cinematic: boolean): void {
    if (cinematic) {
      // Hold it: whatever was showing comes back afterwards in full.
      if (this.current) this.queue.unshift(this.current);
      this.current = null;
      return;
    }
    if (this.current) {
      this.left -= dt;
      if (this.left > 1e-9) return;
      this.current = null;
    }
    const n = this.queue.shift();
    if (n) { this.current = n; this.left = SHOW; }
  }

  clear(): void { this.queue = []; this.current = null; }
}
