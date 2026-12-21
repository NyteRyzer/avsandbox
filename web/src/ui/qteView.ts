// The QTE prompt: the shrinking key ring, the mash bar, and the sequence chips
// (`> G <` for the key wanted now, `✓` for keys done).
import { KEY_NAMES, type Action } from '../core/input';
import type { QTE } from '../story/qte';
import { el, hudRoot } from './dom';

const R = 84;
const C = 2 * Math.PI * R;

export const keyName = (a: Action): string => KEY_NAMES[a] ?? a.toUpperCase();

export class QteView {
  private box: HTMLElement;
  private title: HTMLElement;
  private arc: SVGCircleElement;
  private key: HTMLElement;
  private hint: HTMLElement;
  private bar: HTMLElement;
  private fill: HTMLElement;
  private lastHits = 0;
  private pulse = 0;

  constructor(private readonly qte: QTE) {
    this.box = el('div', 'cc-qte', hudRoot());
    this.title = el('div', 'title', this.box);
    const ring = el('div', 'ring', this.box);
    ring.innerHTML = `<svg viewBox="0 0 190 190"><circle cx="95" cy="95" r="${R}" fill="#0008" stroke="#0009" stroke-width="10"/>`
      + `<circle class="arc" cx="95" cy="95" r="${R}" fill="none" stroke="#ffd23a" stroke-width="8" stroke-linecap="round"`
      + ` transform="rotate(-90 95 95)" stroke-dasharray="${C}" stroke-dashoffset="0"/></svg>`;
    this.arc = ring.querySelector('.arc') as SVGCircleElement;
    this.key = el('div', 'key', ring);
    this.hint = el('div', 'hint', this.box);
    this.bar = el('div', 'bar', this.box);
    this.fill = el('div', '', this.bar);
  }

  update(dt: number): void {
    const q = this.qte;
    this.box.classList.toggle('on', q.active);
    if (!q.active) { this.lastHits = q.hits; return; }
    if (q.hits !== this.lastHits) { this.pulse = 1; this.lastHits = q.hits; }
    this.pulse = Math.max(0, this.pulse - dt * 4);
    const left = Math.max(0, Math.min(1, 1 - q.t / q.window));
    this.arc.setAttribute('stroke-dashoffset', String(C * (1 - left)));
    // Yellow to red as time runs out.
    const k = 1 - left;
    this.arc.setAttribute('stroke', `rgb(255, ${Math.round(210 - 136 * k)}, ${Math.round(58)})`);
    this.title.textContent = q.title;
    this.key.textContent = `[ ${keyName(q.want)} ]`;
    this.key.style.transform = `scale(${1 + this.pulse * 0.15})`;
    if (q.kind === 'sequence') {
      this.hint.textContent = q.actions.map((a, i) => (i === q.step ? `> ${keyName(a)} <` : i < q.step ? '✓' : keyName(a))).join('  ');
    } else this.hint.textContent = q.kind === 'mash' ? 'MASH' : 'PRESS';
    this.bar.style.display = q.kind === 'mash' ? 'block' : 'none';
    this.fill.style.width = `${Math.round(q.fill * 100)}%`;
  }
}
