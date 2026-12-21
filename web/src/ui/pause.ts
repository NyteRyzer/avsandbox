// The pause menu, ported from scripts/ui/pause_menu.gd: Resume, Restart Mission,
// Controls and Quit to Title. Opens on Esc and on the automatic pauses.
import { button, showControls } from './menus';

export interface PauseActions { resume(): void; restart(): void; quit(): void; storyOn: () => boolean }

export class PauseMenu {
  private box: HTMLElement | null = null;

  constructor(private readonly root: HTMLElement, private readonly act: PauseActions) {}

  get open(): boolean { return !!this.box; }

  show(): void {
    if (this.box) return;
    const box = document.createElement('div');
    box.className = 'cc-menu cc-pause';
    box.innerHTML = '<h2>PAUSED</h2>';
    const sub = document.createElement('div');
    sub.className = 'sub';
    box.appendChild(sub);
    button(sub, 'Resume', () => this.act.resume());
    if (this.act.storyOn()) button(sub, 'Restart Mission', () => { this.act.restart(); this.act.resume(); });
    button(sub, 'Controls', () => { box.style.display = 'none'; showControls(this.root, () => { box.style.display = ''; }); });
    button(sub, 'Quit to Title', () => this.act.quit());
    this.root.appendChild(box);
    this.box = box;
  }

  hide(): void {
    this.box?.remove();
    this.box = null;
  }
}
