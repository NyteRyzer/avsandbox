// Small DOM helpers for the HUD layer that sits over the canvas.
let root: HTMLElement | null = null;
let styled = false;

const CSS = `
#hud { position: fixed; inset: 0; pointer-events: none; font-family: 'Oswald', 'Arial Narrow', system-ui, sans-serif; color: #eef3f8;
  text-shadow: 0 1px 3px #000a; user-select: none; }
body.screenshot #hud .hide-shot { display: none; }
.cc-banner { position: absolute; left: 50%; top: 22%; transform: translate(-50%, -50%); font-size: 46px; font-weight: 700;
  letter-spacing: 0.06em; opacity: 0; transition: opacity 0.25s; white-space: nowrap; }
.cc-banner.on { opacity: 1; }
.cc-qte { position: absolute; left: 50%; top: 52%; transform: translate(-50%, -50%); text-align: center; display: none; }
.cc-qte.on { display: block; }
.cc-qte .title { font-size: 26px; font-weight: 700; letter-spacing: 0.05em; margin-bottom: 10px; color: #ffd23a; }
.cc-qte .ring { position: relative; width: 190px; height: 190px; margin: 0 auto; }
.cc-qte .ring svg { position: absolute; inset: 0; }
.cc-qte .key { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; font-size: 40px; font-weight: 700;
  transition: transform 0.08s; }
.cc-qte .hint { margin-top: 10px; font-size: 22px; letter-spacing: 0.08em; }
.cc-qte .bar { width: 320px; height: 14px; margin: 12px auto 0; background: #0008; border: 2px solid #fff8; border-radius: 8px; overflow: hidden; }
.cc-qte .bar div { height: 100%; width: 0; background: linear-gradient(90deg, #ffb020, #ffe070); }
.cc-boss { position: absolute; left: 50%; top: 18px; transform: translateX(-50%); width: min(640px, calc(100vw - 32px)); display: none; text-align: center; }
.cc-boss.on { display: block; }
.cc-boss .name { font-size: 22px; font-weight: 700; letter-spacing: 0.08em; }
.cc-boss .show { font-size: 12px; letter-spacing: 0.3em; opacity: 0.8; margin-bottom: 4px; }
.cc-boss .track { position: relative; height: 14px; background: #000a; border: 2px solid #ffffff60; border-radius: 3px; }
.cc-boss .fill { position: absolute; left: 0; top: 0; bottom: 0; background: linear-gradient(#ff6a50, #c0201a); transition: width 0.15s; }
.cc-boss .lag { position: absolute; left: 0; top: 0; bottom: 0; background: #ffd23a80; transition: width 0.8s 0.3s; }
.cc-boss .tick { position: absolute; top: -3px; bottom: -3px; width: 2px; background: #fff; opacity: 0.85; }
`;

export function hudRoot(): HTMLElement {
  if (!styled) {
    const s = document.createElement('style');
    s.textContent = CSS;
    document.head.appendChild(s);
    styled = true;
  }
  if (!root) {
    root = document.createElement('div');
    root.id = 'hud';
    document.body.appendChild(root);
  }
  return root;
}

export function el(tag: string, cls: string, parent?: HTMLElement, text?: string): HTMLElement {
  const e = document.createElement(tag);
  e.className = cls;
  if (text !== undefined) e.textContent = text;
  parent?.appendChild(e);
  return e;
}

let bannerEl: HTMLElement | null = null;
let bannerTimer = 0;

/** A big centred line that fades after `seconds`. */
/** Banners shown so far, newest last (the last 20; bots read it). */
export const bannerLog: string[] = [];

export function showBanner(text: string, color = '#ffffff', seconds = 2.2): void {
  bannerLog.push(text);
  if (bannerLog.length > 20) bannerLog.shift();
  bannerEl ??= el('div', 'cc-banner', hudRoot());
  bannerEl.textContent = text;
  bannerEl.style.color = color;
  bannerEl.classList.add('on');
  clearTimeout(bannerTimer);
  bannerTimer = window.setTimeout(() => bannerEl?.classList.remove('on'), seconds * 1000);
}
