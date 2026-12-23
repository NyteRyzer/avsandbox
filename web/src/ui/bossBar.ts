// The boss health bar: name, the show as a subtitle, phase ticks at 66%, 33%
// and 10%, and a lagging chunk that shows the last hit.
import type { Actor } from '../actors/actor';
import { el, hudRoot } from './dom';

export class BossBar {
  private box: HTMLElement;
  private name: HTMLElement;
  private show: HTMLElement;
  private fill: HTMLElement;
  private lag: HTMLElement;
  private boss: Actor | null = null;

  constructor() {
    this.box = el('div', 'cc-boss', hudRoot());
    this.name = el('div', 'name', this.box);
    this.show = el('div', 'show', this.box);
    const track = el('div', 'track', this.box);
    this.lag = el('div', 'lag', track);
    this.fill = el('div', 'fill', track);
    for (const f of [0.66, 0.33, 0.1]) el('div', 'tick', track).style.left = `${f * 100}%`;
  }

  set(boss: Actor | null): void {
    if (boss === this.boss) return;
    this.boss = boss;
    if (boss) {
      this.name.textContent = boss.def.name.toUpperCase();
      this.show.textContent = boss.def.show.toUpperCase();
    }
  }

  update(): void {
    const b = this.boss;
    this.box.classList.toggle('on', !!b);
    if (!b) return;
    const w = `${Math.max(0, (b.hp / b.maxHp) * 100).toFixed(1)}%`;
    this.fill.style.width = w;
    this.lag.style.width = w;
  }
}
