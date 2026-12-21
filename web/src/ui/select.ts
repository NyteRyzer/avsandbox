// Character select, ported from scripts/ui/character_select.gd for the slice's
// five heroes. Portraits are rendered once from the real character bodies.
import * as pc from 'playcanvas';
import { getCharacter } from '../core/roster';
import type { Save, SaveData } from '../core/save';
import { Actor } from '../actors/actor';
import { ActorView } from '../actors/actorView';
import type { CollisionWorld } from '../world/collision';

export const SLICE_ROSTER = ['green_arrow', 'spartan', 'black_canary', 'speedy', 'flash'];

/** Who can be picked: unlocked slice heroes in Story, all five in Sandbox. */
export function selectable(save: Save, mode: SaveData['mode']): string[] {
  if (mode === 'sandbox') return [...SLICE_ROSTER];
  return SLICE_ROSTER.filter((id) => save.data.unlocked.includes(id));
}

/**
 * Renders a head-and-shoulders portrait of each hero: one body at a time in a
 * lit corner of the sky, one frame each, read back from the canvas.
 */
export async function renderPortraits(app: pc.Application, world: CollisionWorld, ids: string[]): Promise<Map<string, string>> {
  const out = new Map<string, string>();
  const canvas = app.graphicsDevice.canvas as HTMLCanvasElement;
  const studio = { x: 0, y: 900, z: 0 };
  const cam = new pc.Entity('portrait-cam');
  cam.addComponent('camera', { clearColor: new pc.Color(0.07, 0.09, 0.12), fov: 26, nearClip: 0.05, farClip: 50 });
  app.root.addChild(cam);
  const key = new pc.Entity('portrait-key');
  key.addComponent('light', { type: 'directional', intensity: 1.6, castShadows: false });
  key.setEulerAngles(35, 25, 0);
  app.root.addChild(key);
  // Every other camera off while the portraits render.
  const others = app.root.findComponents('camera').filter((c) => c.entity !== cam) as pc.CameraComponent[];
  const was = others.map((c) => c.enabled);
  others.forEach((c) => { c.enabled = false; });
  try {
    for (const id of ids) {
      const actor = new Actor(id, getCharacter(id), world, 'hero');
      actor.ctrl.pos = { ...studio };
      actor.ctrl.facing = { x: 0, y: 0, z: 1 };
      const view = new ActorView(app, actor);
      await view.ready;
      view.update(1 / 60);
      const h = 1.55 * (getCharacter(id).look.scale ?? 1);
      cam.setPosition(studio.x + 0.5, studio.y + h, studio.z + 3.2);
      cam.lookAt(studio.x, studio.y + h - 0.12, studio.z);
      app.render();
      // Square crop from the middle of the frame.
      const s = Math.min(canvas.width, canvas.height);
      const c2 = document.createElement('canvas');
      c2.width = c2.height = 256;
      c2.getContext('2d')!.drawImage(canvas, (canvas.width - s) / 2, (canvas.height - s) / 2, s, s, 0, 0, 256, 256);
      out.set(id, c2.toDataURL('image/jpeg', 0.85));
      view.destroy();
    }
  } finally {
    others.forEach((c, i) => { c.enabled = was[i]; });
    cam.destroy();
    key.destroy();
  }
  return out;
}

/** The select screen: portrait cards with name, alias, show and bio. Resolves with the pick. */
export function showSelect(root: HTMLElement, save: Save, mode: SaveData['mode'], portraits: Map<string, string>): Promise<string | null> {
  return new Promise((resolve) => {
    const can = new Set(selectable(save, mode));
    const box = document.createElement('div');
    box.className = 'cc-menu cc-select';
    box.innerHTML = `<h2>CHOOSE YOUR HERO</h2><div class="cards"></div><div class="row"><button class="back">Back</button></div>`;
    const cards = box.querySelector('.cards') as HTMLElement;
    for (const id of SLICE_ROSTER) {
      const c = getCharacter(id);
      const ok = can.has(id);
      const card = document.createElement('button');
      card.className = 'card' + (ok ? '' : ' locked');
      card.disabled = !ok;
      const img = portraits.get(id);
      card.innerHTML = `<div class="pic" style="${img ? `background-image:url(${img})` : ''}"></div>`
        + `<div class="alias"></div><div class="name"></div><div class="show"></div><div class="bio"></div>`;
      (card.querySelector('.alias') as HTMLElement).textContent = ok ? c.alias.toUpperCase() : `${c.alias.toUpperCase()}\nLOCKED`;
      (card.querySelector('.name') as HTMLElement).textContent = c.name;
      (card.querySelector('.show') as HTMLElement).textContent = c.show.toUpperCase();
      (card.querySelector('.bio') as HTMLElement).textContent = c.bio;
      card.addEventListener('click', () => { if (ok) { box.remove(); resolve(id); } });
      cards.appendChild(card);
    }
    (box.querySelector('.back') as HTMLElement).addEventListener('click', () => { box.remove(); resolve(null); });
    root.appendChild(box);
  });
}
