// The objective: a tall beacon in the world, and a screen-edge arrow with the
// distance when it's off-screen.
import * as pc from 'playcanvas';
import type { V3 } from '../world/layout';
import { el, hudRoot } from './dom';

const CSS = `
.cc-mark { position: absolute; transform: translate(-50%, -50%); font-family: system-ui, sans-serif; font-size: 13px; font-weight: 700;
  color: #ffb08a; text-align: center; display: none; }
.cc-mark .arrow { width: 0; height: 0; margin: 0 auto 2px; border-left: 10px solid transparent; border-right: 10px solid transparent;
  border-bottom: 18px solid #ff6a4a; }
`;

export class Marker {
  private beacon: pc.Entity;
  private tag: HTMLElement;
  private arrow: HTMLElement;
  private dist: HTMLElement;
  private v = new pc.Vec3();
  private s = new pc.Vec3();

  constructor(app: pc.Application, private readonly camera: pc.Entity) {
    const style = document.createElement('style');
    style.textContent = CSS;
    document.head.appendChild(style);
    const m = new pc.StandardMaterial();
    m.useLighting = false;
    m.emissive = new pc.Color().fromString('#ff6a4a');
    m.opacity = 0.28;
    m.blendType = pc.BLEND_ADDITIVEALPHA;
    m.depthWrite = false;
    m.cull = pc.CULLFACE_NONE;
    m.update();
    this.beacon = new pc.Entity('beacon');
    this.beacon.addComponent('render', { type: 'cylinder', material: m, castShadows: false, receiveShadows: false });
    this.beacon.setLocalScale(3.5, 300, 3.5);
    this.beacon.enabled = false;
    app.root.addChild(this.beacon);
    this.tag = el('div', 'cc-mark hide-shot', hudRoot());
    this.arrow = el('div', 'arrow', this.tag);
    this.dist = el('div', '', this.tag);
  }

  update(target: V3 | null, from: V3, hidden: boolean): void {
    this.beacon.enabled = !!target && !hidden;
    this.tag.style.display = target && !hidden ? 'block' : 'none';
    if (!target || hidden) return;
    this.beacon.setPosition(target.x, 150, target.z);
    const d = Math.hypot(target.x - from.x, target.z - from.z);
    this.dist.textContent = `${Math.round(d)} m`;
    const cam = this.camera.camera!;
    const w = window.innerWidth, h = window.innerHeight;
    this.v.set(target.x, from.y + 2.5, target.z);
    cam.worldToScreen(this.v, this.s);
    // Behind the camera: worldToScreen mirrors it, so test against the view direction.
    const fwd = this.camera.forward, cp = this.camera.getPosition();
    const ahead = (this.v.x - cp.x) * fwd.x + (this.v.y - cp.y) * fwd.y + (this.v.z - cp.z) * fwd.z > 0;
    const m = 36;
    let x = this.s.x, y = this.s.y, angle = 0;
    const on = ahead && x > m && x < w - m && y > m && y < h - m;
    if (!on) {
      // Pin to the screen edge, pointing the way to turn.
      let dx = x - w / 2, dy = y - h / 2;
      if (!ahead) { dx = -dx; dy = Math.abs(dy) + h; }
      const k = Math.min((w / 2 - m) / Math.max(1e-3, Math.abs(dx)), (h / 2 - m) / Math.max(1e-3, Math.abs(dy)));
      x = w / 2 + dx * k;
      y = h / 2 + dy * k;
      angle = (Math.atan2(dy, dx) * 180) / Math.PI + 90;
    }
    this.tag.style.left = `${x}px`;
    this.tag.style.top = `${y}px`;
    this.arrow.style.transform = `rotate(${on ? 180 : angle}deg)`;
  }
}
