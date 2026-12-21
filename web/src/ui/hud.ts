// The play HUD: health and energy, the ability bar with cooldown sweeps and key
// labels, the story tracker, the notification line, and the KO overlay.
import type { Actor } from '../actors/actor';
import type { Kit, Slot } from '../combat/kits';
import { el, hudRoot } from './dom';
import type { Notifier } from './notify';

const CSS = `
.cc-hp { position: absolute; left: 24px; bottom: 26px; width: 300px; }
.cc-hp .name { font-size: 18px; font-weight: 700; letter-spacing: 0.12em; margin-bottom: 4px; }
.cc-hp .track { height: 12px; background: #000a; border: 2px solid #ffffff50; border-radius: 3px; overflow: hidden; }
.cc-hp .fill { height: 100%; background: linear-gradient(#7aff8a, #2a9a3a); transition: width 0.15s; }
.cc-hp .energy { height: 5px; margin-top: 4px; background: #000a; border-radius: 2px; overflow: hidden; }
.cc-hp .energy div { height: 100%; background: #ffd23a; }
.cc-abil { position: absolute; left: 50%; bottom: 22px; transform: translateX(-50%); display: flex; gap: 10px; }
.cc-abil .slot { position: relative; width: 62px; height: 62px; border-radius: 10px; background: #0b0f14cc; border: 2px solid #ffffff40;
  display: flex; align-items: center; justify-content: center; text-align: center; font-size: 10px; line-height: 1.1; padding: 4px; box-sizing: border-box;
  font-family: system-ui, sans-serif; letter-spacing: 0.02em; overflow: hidden; }
.cc-abil .slot .sweep { position: absolute; inset: 0; border-radius: 8px; }
.cc-abil .slot .key { position: absolute; left: 50%; top: -11px; transform: translateX(-50%); background: #ffd23a; color: #111; font-weight: 700;
  font-size: 10px; padding: 1px 5px; border-radius: 4px; font-family: system-ui, sans-serif; }
.cc-abil .slot .label { position: relative; }
.cc-abil .slot.low { opacity: 0.5; }
.cc-track { position: absolute; left: 22px; top: 20px; max-width: min(460px, calc(100vw - 260px)); }
.cc-track .act { font-size: 13px; letter-spacing: 0.22em; color: #ff9a6a; font-weight: 700; }
.cc-track .step { font-size: 19px; margin-top: 3px; font-family: system-ui, sans-serif; }
.cc-note { position: absolute; left: 50%; bottom: 112px; transform: translateX(-50%); max-width: min(760px, calc(100vw - 32px)); text-align: center;
  font-size: 18px; font-family: system-ui, sans-serif; background: #0b0f14b0; padding: 8px 14px; border-radius: 6px; display: none; }
.cc-ko { position: absolute; inset: 0; background: radial-gradient(transparent 30%, #5a0008b0); display: none; align-items: center; justify-content: center;
  flex-direction: column; }
.cc-ko.on { display: flex; }
.cc-ko .big { font-size: 58px; font-weight: 700; letter-spacing: 0.12em; color: #ff6a6a; }
.cc-ko .by { font-size: 20px; letter-spacing: 0.1em; margin-top: 6px; }
.cc-warn { position: absolute; right: 16px; bottom: 16px; font-size: 12px; color: #ffb070; font-family: system-ui, sans-serif; }
#hud.off > *:not(.cc-banner):not(.cc-qte):not(.cc-boss):not(.cc-ko) { display: none !important; }
`;

const SLOTS: [Slot, string][] = [['primary', 'LMB'], ['secondary', 'RMB'], ['special', 'Q'], ['utility', 'E']];

export class Hud {
  readonly root: HTMLElement;
  private hpName: HTMLElement;
  private hpFill: HTMLElement;
  private energy: HTMLElement;
  private slots: { slot: Slot; box: HTMLElement; sweep: HTMLElement; label: HTMLElement }[] = [];
  private act: HTMLElement;
  private stepEl: HTMLElement;
  private note: HTMLElement;
  private ko: HTMLElement;
  private koBy: HTMLElement;
  private warn: HTMLElement;
  private kitFor: Kit | null = null;
  /** F1 hides everything but prompts. */
  hidden = false;

  constructor() {
    const style = document.createElement('style');
    style.textContent = CSS;
    document.head.appendChild(style);
    this.root = hudRoot();
    const hp = el('div', 'cc-hp', this.root);
    this.hpName = el('div', 'name', hp);
    this.hpFill = el('div', 'fill', el('div', 'track', hp));
    this.energy = el('div', '', el('div', 'energy', hp));
    const bar = el('div', 'cc-abil', this.root);
    for (const [slot, key] of SLOTS) {
      const box = el('div', 'slot', bar);
      const sweep = el('div', 'sweep', box);
      el('div', 'key', box, key);
      const label = el('div', 'label', box);
      this.slots.push({ slot, box, sweep, label });
    }
    const tr = el('div', 'cc-track', this.root);
    this.act = el('div', 'act', tr);
    this.stepEl = el('div', 'step', tr);
    this.note = el('div', 'cc-note', this.root);
    this.ko = el('div', 'cc-ko', this.root);
    el('div', 'big', this.ko, 'KNOCKED OUT');
    this.koBy = el('div', 'by', this.ko);
    this.warn = el('div', 'cc-warn hide-shot', this.root);
  }

  knockout(on: boolean, by: string): void {
    this.ko.classList.toggle('on', on);
    this.koBy.textContent = by ? `by ${by}` : '';
  }

  setSaveWarning(on: boolean): void { this.warn.textContent = on ? "Progress won't be saved" : ''; }

  update(o: { player: Actor; kit: Kit | undefined; tracker: string; notifier: Notifier; cinematic: boolean }): void {
    this.root.style.visibility = o.cinematic ? 'hidden' : 'visible';
    this.root.classList.toggle('off', this.hidden);
    const p = o.player;
    this.hpName.textContent = p.def.alias.toUpperCase();
    this.hpFill.style.width = `${Math.max(0, (p.hp / p.maxHp) * 100).toFixed(1)}%`;
    (this.energy as HTMLElement).style.width = `${p.energy.toFixed(0)}%`;
    const kit = o.kit ?? null;
    for (const s of this.slots) {
      const atk = kit?.attack(s.slot);
      s.box.style.display = atk && atk.kind !== 'none' ? 'flex' : 'none';
      if (!atk || !kit) continue;
      if (this.kitFor !== kit) s.label.textContent = atk.name ?? atk.kind.replace(/_/g, ' ');
      const cd = kit.cooldown(s.slot), left = kit.remaining(s.slot);
      const k = cd > 0 ? left / cd : 0;
      s.sweep.style.background = k > 0 ? `conic-gradient(#000000b0 ${(k * 360).toFixed(0)}deg, transparent 0)` : 'none';
      s.box.classList.toggle('low', !kit.ready(s.slot) && left <= 0);
    }
    this.kitFor = kit;
    const [act, step] = o.tracker.split('\n');
    this.act.textContent = act ?? '';
    this.stepEl.textContent = step ?? '';
    const n = o.notifier.current;
    this.note.style.display = n ? 'block' : 'none';
    if (n) { this.note.textContent = n.text; this.note.style.color = n.color; }
  }
}
