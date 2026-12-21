// Render-only combat effects: sparks, trails, shockwaves, muzzle flashes, smoke,
// lightning and rings, plus the in-flight projectiles. Entities are pooled per
// shape and returned to the pool when their lifetime ends.
import * as pc from 'playcanvas';
import type { V3 } from '../world/layout';
import type { Projectile } from './projectiles';
import type { FxKind } from './kits';

type Shape = 'sphere' | 'box' | 'cylinder' | 'torus';
interface Live { e: pc.Entity; shape: Shape; t: number; life: number; kind: FxKind | 'proj'; s0: number; s1: number; mat: pc.StandardMaterial }

const LIFE: Record<FxKind, number> = { spark: 0.18, trail: 0.14, shockwave: 0.45, flash: 0.06, smoke: 2.2, lightning: 0.16, ring: 0.6 };
const COLOR: Record<FxKind, string> = { spark: '#ffe2a0', trail: '#dfe8f0', shockwave: '#bfe4ff', flash: '#fff1b0', smoke: '#5a5f66', lightning: '#ffd23a', ring: '#ffffff' };
const PROJ_COLOR: Record<string, string> = { arrow: '#d8dde2', bolt: '#ffd23a', bullet: '#ffe8a0', grenade: '#3a4a30', sonic: '#bfe4ff' };

export class Fx {
  private root: pc.Entity;
  private pool: Record<Shape, Live[]> = { sphere: [], box: [], cylinder: [], torus: [] };
  private live: Live[] = [];
  private proj = new Map<number, Live>();

  constructor(private readonly app: pc.Application) {
    this.root = new pc.Entity('fx');
    app.root.addChild(this.root);
  }

  private take(shape: Shape, color: string, opacity: number): Live {
    let l = this.pool[shape].pop();
    if (!l) {
      const e = new pc.Entity('fx-' + shape);
      const mat = new pc.StandardMaterial();
      mat.useLighting = false;
      mat.blendType = pc.BLEND_ADDITIVEALPHA;
      mat.depthWrite = false;
      e.addComponent('render', { type: shape, castShadows: false, receiveShadows: false, material: mat });
      this.root.addChild(e);
      l = { e, shape, t: 0, life: 1, kind: 'spark', s0: 1, s1: 1, mat };
    }
    const c = new pc.Color().fromString(color);
    l.mat.emissive = c;
    l.mat.diffuse = c;
    l.mat.opacity = opacity;
    l.mat.blendType = opacity < 1 || l.shape === 'sphere' ? pc.BLEND_ADDITIVEALPHA : pc.BLEND_NONE;
    l.mat.update();
    l.e.enabled = true;
    l.t = 0;
    return l;
  }

  private give(l: Live): void {
    l.e.enabled = false;
    this.pool[l.shape].push(l);
  }

  spawn(kind: FxKind, at: V3, extra: { to?: V3; color?: string; radius?: number } = {}): void {
    const color = extra.color ?? COLOR[kind];
    const r = extra.radius ?? 1;
    const line = kind === 'trail' || kind === 'lightning';
    const shape: Shape = line ? 'box' : kind === 'ring' || kind === 'shockwave' ? 'torus' : 'sphere';
    const l = this.take(shape, color, kind === 'smoke' ? 0.55 : 0.9);
    l.kind = kind;
    l.life = LIFE[kind];
    if (line && extra.to) {
      const a = new pc.Vec3(at.x, at.y, at.z), b = new pc.Vec3(extra.to.x, extra.to.y, extra.to.z);
      const mid = a.clone().add(b).mulScalar(0.5);
      const len = a.distance(b);
      l.e.setPosition(mid);
      l.e.lookAt(b);
      const w = kind === 'lightning' ? 0.09 : 0.025;
      l.e.setLocalScale(w, w, len);
      l.s0 = l.s1 = 1;
    } else {
      l.e.setPosition(at.x, at.y, at.z);
      l.e.setEulerAngles(0, 0, 0);
      const [s0, s1] = kind === 'spark' ? [0.15, 0.5] : kind === 'flash' ? [0.35, 0.2] : kind === 'smoke' ? [r * 0.4, r * 1.6]
        : kind === 'shockwave' ? [0.4, r * 2] : [r * 0.3, r * 2];
      l.s0 = s0; l.s1 = s1;
      l.e.setLocalScale(s0, kind === 'ring' || kind === 'shockwave' ? s0 * 0.3 : s0, s0);
    }
    this.live.push(l);
  }

  /** Mirrors the projectiles in flight. */
  syncProjectiles(list: Projectile[]): void {
    const seen = new Set<number>();
    for (const p of list) {
      seen.add(p.id);
      let l = this.proj.get(p.id);
      if (!l) {
        const shape: Shape = p.kind === 'grenade' || p.kind === 'sonic' || p.kind === 'bolt' ? 'sphere' : 'box';
        l = this.take(shape, PROJ_COLOR[p.kind] ?? '#ffffff', p.kind === 'sonic' ? 0.35 : 1);
        l.kind = 'proj';
        this.proj.set(p.id, l);
        const s = p.kind === 'sonic' ? 1.6 : p.kind === 'bolt' ? 0.28 : p.kind === 'grenade' ? 0.22 : 0;
        if (s) l.e.setLocalScale(s, s, s);
        else l.e.setLocalScale(0.035, 0.035, p.kind === 'bullet' ? 0.6 : 0.85);
      }
      l.e.setPosition(p.pos.x, p.pos.y, p.pos.z);
      const v = Math.hypot(p.vel.x, p.vel.y, p.vel.z);
      if (v > 0.1) l.e.lookAt(p.pos.x + p.vel.x, p.pos.y + p.vel.y, p.pos.z + p.vel.z);
    }
    for (const [id, l] of this.proj) if (!seen.has(id)) { this.proj.delete(id); this.give(l); }
  }

  update(dt: number): void {
    this.live = this.live.filter((l) => {
      l.t += dt;
      const k = Math.min(1, l.t / l.life);
      if (l.kind !== 'trail' && l.kind !== 'lightning') {
        const s = l.s0 + (l.s1 - l.s0) * k;
        l.e.setLocalScale(s, l.kind === 'ring' || l.kind === 'shockwave' ? s * 0.3 : s, s);
        if (l.kind === 'smoke') l.e.translate(0, dt * 0.6, 0);
      }
      l.mat.opacity = (l.kind === 'smoke' ? 0.55 : 0.9) * (1 - k);
      l.mat.update();
      if (k >= 1) { this.give(l); return false; }
      return true;
    });
  }

  /** Visible effect entities (budget checks). */
  get count(): number { return this.live.length + this.proj.size; }
}
