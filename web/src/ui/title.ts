// The title screen, ported from scripts/ui/title_screen.gd: Story Mode
// (Continue / New Story), Sandbox and Controls over a slow aerial of the city.
import type { Save } from '../core/save';
import { button, showControls } from './menus';

export const DISCLAIMER = 'Fan-made and non-commercial. Not affiliated with or endorsed by DC, Warner Bros. or The CW.';

export type TitleChoice = { mode: 'story'; fresh: boolean } | { mode: 'sandbox' };

export function showTitle(root: HTMLElement, save: Save): Promise<TitleChoice> {
  return new Promise((resolve) => {
    const box = document.createElement('div');
    box.className = 'cc-menu cc-title';
    box.innerHTML = '<h1>CRISIS CITY</h1><div class="tag">EVERY EARTH. EVERY LEGEND. EVERY ENEMY.</div><div class="sub"></div>';
    const sub = box.querySelector('.sub') as HTMLElement;
    const done = (c: TitleChoice) => { box.remove(); resolve(c); };
    const main = () => {
      sub.innerHTML = '';
      button(sub, 'Story Mode', story);
      button(sub, 'Sandbox', () => done({ mode: 'sandbox' }));
      button(sub, 'Controls', () => { box.style.display = 'none'; showControls(root, () => { box.style.display = ''; }); });
    };
    const story = () => {
      const st = save.data.story;
      sub.innerHTML = '';
      if (st.mission > 0 || st.step > 0) button(sub, 'Continue', () => done({ mode: 'story', fresh: false }));
      button(sub, 'New Story', () => done({ mode: 'story', fresh: true }));
      button(sub, 'Back', main, 'small');
    };
    main();
    if (!save.ok) {
      const w = document.createElement('div');
      w.className = 'warn';
      w.textContent = "Progress won't be saved in this browser";
      box.appendChild(w);
    }
    const d = document.createElement('div');
    d.className = 'disclaimer';
    d.textContent = DISCLAIMER;
    box.appendChild(d);
    root.appendChild(box);
  });
}
