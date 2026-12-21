// Letterbox bars, the black card, the speaker and the line typing out, and
// title cards, drawn over the canvas while the Director plays.
import type { Director } from '../story/cutscene';
import { el, hudRoot } from './dom';

const CSS = `
.cc-cut { position: fixed; inset: 0; pointer-events: none; display: none; font-family: 'Oswald', 'Arial Narrow', system-ui, sans-serif; }
.cc-cut.on { display: block; }
.cc-cut .bar { position: absolute; left: 0; right: 0; height: 11vh; background: #000; }
.cc-cut .bar.top { top: 0; } .cc-cut .bar.bot { bottom: 0; }
.cc-cut .black { position: absolute; inset: 0; background: #000; display: none; }
.cc-cut .say { position: absolute; left: 50%; bottom: 13vh; transform: translateX(-50%); width: min(900px, calc(100vw - 32px)); text-align: center; }
.cc-cut .who { font-size: 18px; letter-spacing: 0.2em; font-weight: 700; margin-bottom: 6px; }
.cc-cut .line { font-size: 24px; line-height: 1.35; color: #f2f5f8; text-shadow: 0 2px 4px #000; font-family: system-ui, sans-serif; }
.cc-cut .title { position: absolute; left: 50%; top: 42%; transform: translate(-50%, -50%); text-align: center; width: calc(100vw - 32px); }
.cc-cut .title .t { font-size: clamp(40px, 9vw, 96px); font-weight: 700; letter-spacing: 0.12em; color: #fff; }
.cc-cut .title .s { margin-top: 14px; font-size: clamp(14px, 2.2vw, 22px); letter-spacing: 0.25em; color: #ffd27a; white-space: pre-line; }
.cc-cut .skip { position: absolute; right: 24px; bottom: calc(11vh + 12px); font-size: 13px; letter-spacing: 0.15em; opacity: 0.6; color: #fff;
  font-family: system-ui, sans-serif; }
`;

export class CutsceneView {
  private box: HTMLElement;
  private black: HTMLElement;
  private who: HTMLElement;
  private line: HTMLElement;
  private title: HTMLElement;
  private t: HTMLElement;
  private s: HTMLElement;

  constructor(private readonly director: Director) {
    const style = document.createElement('style');
    style.textContent = CSS;
    document.head.appendChild(style);
    this.box = el('div', 'cc-cut');
    document.body.appendChild(this.box);
    this.black = el('div', 'black', this.box);
    el('div', 'bar top', this.box);
    el('div', 'bar bot', this.box);
    const say = el('div', 'say', this.box);
    this.who = el('div', 'who', say);
    this.line = el('div', 'line', say);
    this.title = el('div', 'title', this.box);
    this.t = el('div', 't', this.title);
    this.s = el('div', 's', this.title);
    el('div', 'skip hide-shot', this.box, 'SPACE · SKIP');
    void hudRoot;
  }

  update(): void {
    const d = this.director, sh = d.shot;
    this.box.classList.toggle('on', !!sh);
    if (!sh) return;
    this.black.style.display = sh.black ? 'block' : 'none';
    this.who.textContent = (sh.speaker ?? '').toUpperCase();
    this.who.style.color = sh.color ?? '#ffd27a';
    const text = sh.line ?? '';
    this.line.textContent = text.slice(0, Math.floor(d.chars));
    this.title.style.display = sh.title ? 'block' : 'none';
    this.t.textContent = sh.title ?? '';
    this.s.textContent = sh.sub ?? '';
  }
}
