// A 200 px round minimap at 1 px = 2 m that turns with the camera (what's ahead
// is up): blocks, roads and buildings, the player arrow, the objective and foes.
import type { Actor } from '../actors/actor';
import type { CityLayout, V3 } from '../world/layout';
import { el, hudRoot } from './dom';

const SIZE = 200;
const PX_PER_M = 0.5;
const CSS = `
.cc-mini { position: absolute; right: 22px; top: 20px; width: ${SIZE}px; height: ${SIZE}px; border-radius: 50%; overflow: hidden;
  border: 2px solid #ffffff60; box-shadow: 0 2px 10px #0008; }
`;

export class Minimap {
  private ctx: CanvasRenderingContext2D;
  private base: HTMLCanvasElement;
  private x0: number;
  private z0: number;

  constructor(layout: CityLayout) {
    const style = document.createElement('style');
    style.textContent = CSS;
    document.head.appendChild(style);
    const c = el('canvas', 'cc-mini hide-shot', hudRoot()) as HTMLCanvasElement;
    c.width = c.height = SIZE;
    this.ctx = c.getContext('2d')!;
    // The city, drawn once.
    const L = layout.land;
    this.x0 = L.x0;
    this.z0 = L.z0;
    this.base = document.createElement('canvas');
    this.base.width = Math.ceil((L.x1 - L.x0) * PX_PER_M);
    this.base.height = Math.ceil((L.z1 - L.z0) * PX_PER_M);
    const g = this.base.getContext('2d')!;
    const r = (x0: number, z0: number, x1: number, z1: number) =>
      g.fillRect((x0 - this.x0) * PX_PER_M, (z0 - this.z0) * PX_PER_M, (x1 - x0) * PX_PER_M, (z1 - z0) * PX_PER_M);
    g.fillStyle = '#3a3f46';
    r(L.x0, L.z0, L.x1, L.z1);
    g.fillStyle = '#23272d';
    const G = layout.grid;
    r(G.x0, G.z0, G.x1, G.z1);
    for (const b of layout.blocks) {
      g.fillStyle = b.kind === 'park' ? '#2c4a30' : '#4a5058';
      r(b.rect.x0, b.rect.z0, b.rect.x1, b.rect.z1);
    }
    g.fillStyle = '#9aa3ae';
    for (const b of layout.buildings) r(b.x0, b.z0, b.x1, b.z1);
  }

  update(o: { player: Actor; yawDeg: number; target: V3 | null; foes: Actor[] }): void {
    const c = this.ctx, p = o.player.pos;
    c.fillStyle = '#123048';
    c.fillRect(0, 0, SIZE, SIZE);
    c.save();
    c.translate(SIZE / 2, SIZE / 2);
    c.rotate((o.yawDeg * Math.PI) / 180);
    // 1 px = 2 m: the base is at 0.5 px/m already.
    c.drawImage(this.base, (this.x0 - p.x) * PX_PER_M, (this.z0 - p.z) * PX_PER_M);
    const dot = (q: V3, color: string, r: number, clamp: boolean) => {
      let dx = (q.x - p.x) * PX_PER_M, dz = (q.z - p.z) * PX_PER_M;
      const d = Math.hypot(dx, dz), max = SIZE / 2 - 8;
      if (d > max) { if (!clamp) return; dx *= max / d; dz *= max / d; }
      c.fillStyle = color;
      c.beginPath();
      c.arc(dx, dz, r, 0, Math.PI * 2);
      c.fill();
    };
    for (const f of o.foes) if (!f.dead) dot(f.pos, '#ff3a3a', 3, false);
    if (o.target) { dot(o.target, '#ffffff', 6, true); dot(o.target, '#ff6a4a', 4.5, true); }
    c.restore();
    // The player: an arrow pointing up (the camera's way).
    // Facing on the map, turned with it.
    const f = o.player.ctrl.facing;
    c.save();
    c.translate(SIZE / 2, SIZE / 2);
    c.rotate(Math.atan2(f.x, -f.z) + (o.yawDeg * Math.PI) / 180);
    c.fillStyle = '#5aff6a';
    c.beginPath();
    c.moveTo(0, -8); c.lineTo(6, 6); c.lineTo(0, 3); c.lineTo(-6, 6);
    c.closePath();
    c.fill();
    c.restore();
  }
}
