// The visible side of one Actor: its body (dressed by costume and gear), its
// animation, and its transform, synced from the Actor every frame. A drop-in
// model listed in models/characters/index.json replaces the base body.
import * as pc from 'playcanvas';
import type { V3 } from '../world/layout';
import { canvasTexture } from '../world/cityView';
import type { Actor } from './actor';
import { buildFor, instantiate, loadBody, loadBodyUrl, locomotionClips, type BodyInstance } from './body';
import { paintCostumeMaps } from './costume';
import { attachGear, trimHair, type GearSet } from './gear';
import { Animator, type PoseName } from './animator';
import type { ControllerEvent } from './controller';
import { castsShadow } from './shadowLod';

let dropIns: Promise<Set<string>> | null = null;
function dropInList(): Promise<Set<string>> {
  dropIns ??= fetch('models/characters/index.json')
    .then((r) => (r.ok ? r.json() : []))
    .then((a: unknown) => new Set(Array.isArray(a) ? (a as string[]) : []))
    .catch(() => new Set<string>());
  return dropIns;
}

export class ActorView {
  readonly root = new pc.Entity('actor');
  body: BodyInstance | null = null;
  animator: Animator | null = null;
  gear: GearSet | null = null;
  readonly ready: Promise<void>;
  private yaw = 0;

  constructor(private readonly app: pc.Application, readonly actor: Actor) {
    app.root.addChild(this.root);
    this.ready = this.load();
  }

  private async load(): Promise<void> {
    const look = this.actor.def.look;
    const build = buildFor(look);
    const custom = (await dropInList()).has(this.actor.def.id);
    const tpl = custom
      ? await loadBodyUrl(this.app, `models/characters/${this.actor.def.id}.glb`, build.body)
      : await loadBody(this.app, build.body);
    const body = instantiate(this.app, tpl, build.scales, 1.85 * build.scale);
    if (!custom) {
      if (build.body === 'female') trimHair(body);
      const maps = paintCostumeMaps(look, tpl.layout);
      const albedo = canvasTexture(this.app, maps.albedo, true, false);
      const normal = canvasTexture(this.app, maps.normal, false, false);
      const gloss = canvasTexture(this.app, maps.gloss, false, false);
      const mat = new pc.StandardMaterial();
      mat.diffuseMap = albedo; mat.diffuseMapUv = 1;
      mat.normalMap = normal; mat.normalMapUv = 1; mat.bumpiness = 0.7;
      mat.glossMap = gloss; mat.glossMapUv = 1; mat.gloss = 1;
      mat.useMetalness = true; mat.metalness = 0;
      mat.update();
      for (const mi of body.meshInstances) mi.material = mat;
      this.gear = attachGear(this.app, body, look, normal);
    } else {
      this.gear = attachGear(this.app, body, { ...look, extras: [] }, null);
    }
    for (const mi of body.meshInstances) mi.castShadow = true;
    this.root.addChild(body.entity);
    const { clips } = await locomotionClips();
    this.body = body;
    this.animator = new Animator(body, clips, look);
  }

  private shadows = true;

  /** Body shadows only near the camera (gear never casts). */
  shadowLod(cam: V3): void {
    const on = castsShadow(this.actor.pos, cam);
    if (on === this.shadows || !this.body) return;
    this.shadows = on;
    for (const mi of this.body.meshInstances) mi.castShadow = on;
  }

  play(pose: PoseName, dur: number): void { this.animator?.play(pose, dur); }

  /** Maps controller events to body moves. */
  onEvent(e: ControllerEvent): void {
    if (e === 'double_jump') this.animator?.tumble(14);
    else if (e === 'wall_kick') this.animator?.tumble(-12);
    else if (e === 'mantle') this.play('mantle', 0.35);
    else if (e === 'slide') this.play('slide', 0.75);
    else if (e === 'dodge') this.play('dodge', 0.3);
  }

  /** Places the body at `pos` (interpolated feet) and advances its animation. */
  update(dt: number, pos: V3 = this.actor.pos): void {
    const c = this.actor.ctrl;
    this.root.setPosition(pos.x, pos.y, pos.z);
    // The bodies face +Z; the controller's yaw is for a −Z-facing model.
    const want = (c.yaw * 180) / Math.PI + 180;
    let d = ((want - this.yaw + 540) % 360) - 180;
    this.yaw += d * Math.min(1, dt * 16);
    if (Math.abs(d) > 120 && c.state === 'dodge') this.yaw = want;
    d = 0;
    this.root.setEulerAngles(0, this.yaw, 0);
    if (!this.animator) return;
    // Down: knocked out, or pinned under rubble (with the slab across them).
    const down = this.actor.dead || this.actor.flags.has('pinned');
    const cur = this.animator.current;
    if (down && cur !== 'ko' && cur !== 'lie_down') this.animator.play(this.actor.dead ? 'ko' : 'lie_down', 1e6);
    else if (!down && (cur === 'ko' || cur === 'lie_down')) this.animator.play(cur, 0);
    if (this.actor.flags.has('pinned') && !this.slab) this.addSlab();
    this.animator.setLocomotion(Math.hypot(c.vel.x, c.vel.z), c.grounded || c.state === 'wallrun');
    this.animator.update(dt);
    this.gear?.update();
  }

  private slab: pc.Entity | null = null;

  /** A 2.4 × 0.5 × 1.6 slab of concrete across a trapped civilian. */
  private addSlab(): void {
    const e = new pc.Entity('slab');
    const m = new pc.StandardMaterial();
    m.diffuse = new pc.Color().fromString('#6a6460');
    m.gloss = 0.15;
    m.update();
    e.addComponent('render', { type: 'box', material: m });
    e.setLocalScale(2.4, 0.5, 1.6);
    e.setLocalPosition(0, 0.55, 0.85);
    e.setLocalEulerAngles(4.6, (this.actor.id.length * 37) % 46 - 23, 3.4);
    this.root.addChild(e);
    this.slab = e;
  }

  destroy(): void {
    for (const e of this.gear?.entities ?? []) e.destroy();
    this.root.destroy();
  }
}
