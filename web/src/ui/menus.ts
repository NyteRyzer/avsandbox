// Shared bits for the menus.
export const CONTROLS: [string, string][] = [
  ['Move', 'WASD or arrow keys'], ['Jump', 'Space'], ['Sprint', 'Shift'], ['Descend / slide', 'Ctrl or C'],
  ['Attack', 'LMB'], ['Secondary', 'RMB'], ['Special', 'Q'], ['Ability', 'E'], ['Dodge', 'V'], ['Interact', 'G'],
  ['Block', 'B'], ['Lock-on', 'Z or MMB'], ['Map', 'M'], ['Pause', 'Esc'], ['Toggle HUD', 'F1'],
];

export function button(parent: HTMLElement, text: string, onClick: () => void, cls = ''): HTMLButtonElement {
  const b = document.createElement('button');
  b.textContent = text;
  if (cls) b.className = cls;
  b.addEventListener('click', onClick);
  parent.appendChild(b);
  return b;
}

/** The full key table, with a Back button. */
export function showControls(root: HTMLElement, onBack: () => void): void {
  const box = document.createElement('div');
  box.className = 'cc-menu cc-pause';
  const h = document.createElement('h2');
  h.textContent = 'CONTROLS';
  box.appendChild(h);
  const t = document.createElement('table');
  t.className = 'cc-keys';
  for (const [a, k] of CONTROLS) {
    const tr = t.insertRow();
    tr.insertCell().textContent = a;
    tr.insertCell().textContent = k;
  }
  box.appendChild(t);
  button(box, 'Back', () => { box.remove(); onBack(); });
  root.appendChild(box);
}
