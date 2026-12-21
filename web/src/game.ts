// The play session: the city, its collision world, the player and the camera,
// driven by the fixed-step loop. With ?test=1 it exposes window.__cc so the
// browser checks can drive and read the game without rendering every step.
import * as pc from 'playcanvas';
import { Loop } from './core/loop';
import { Input, type Action } from './core/input';
import { Save, type SaveData } from './core/save';
import { Bus } from './core/events';
import { getCharacter } from './core/roster';
import { generateStarCity, landmark, type CityLayout, type V3 } from './world/layout';
import { CollisionWorld, boxesFromLayout } from './world/collision';
import { buildCity, type CityView } from './world/cityView';
import { setupAtmosphere, type Atmosphere } from './world/atmosphere';
import { Actor } from './actors/actor';
import { CameraRig } from './actors/camera';
import type { ControllerEvent } from './actors/controller';

export type GameEvents = {
  controller: { actor: Actor; event: ControllerEvent };
  paused: boolean;
};

export interface TestHooks {
  ready: boolean;
  state(): { pos: V3; hp: number; step?: string; mission?: string; qte?: unknown; boss?: unknown };
  press(action: Action, ms: number): void;
  hold(action: Action, down: boolean): void;
  aim(yaw: number, pitch: number): void;
  advance(seconds: number): void;
  teleport(x: number, y: number, z: number): void;
  stats(): { drawCalls: number; tris: number };
  screenshotMode(on: boolean): void;
}

declare global {
  interface Window { __cc?: TestHooks }
}

export class Game {
  readonly loop: Loop;
  readonly input = new Input();
  readonly save: Save;
  readonly layout: CityLayout;
  readonly world: CollisionWorld;
  readonly bus = new Bus<GameEvents>();
  readonly camera: CameraRig;
  readonly atmosphere: Atmosphere;
  readonly view: CityView;
  player!: Actor;
  actors: Actor[] = [];

  private playerEntity: pc.Entity | null = null;
  private prevPos: V3 = { x: 0, y: 0, z: 0 };
  private releases: { action: Action; t: number }[] = [];
  private logicTime = 0;
  private snapCamera = true;

  constructor(readonly app: pc.Application, readonly canvas: HTMLCanvasElement, opts: { test?: boolean; post?: boolean } = {}) {
    this.save = Save.open();
    this.layout = generateStarCity();
    this.world = new CollisionWorld(boxesFromLayout(this.layout));
    this.camera = new CameraRig(app, this.world);
    this.atmosphere = setupAtmosphere(app, this.camera.entity, { post: opts.post ?? true });
    this.view = buildCity(app, this.layout);
    this.view.setNight(this.atmosphere.night);
    this.loop = new Loop((dt) => this.tick(dt), (alpha) => this.render(alpha));
    this.hookBrowser();
    app.on('update', (dt: number) => this.loop.frame(dt));
    if (opts.test) this.installHooks();
  }

  start(mode: SaveData['mode'], heroId: string): void {
    this.save.data.mode = mode;
    const spawn = landmark(this.layout, 'Star City Downtown')?.pos ?? { x: 0, y: 1, z: 0 };
    this.spawnPlayer(heroId, spawn);
    if (window.__cc) window.__cc.ready = true;
  }

  spawnPlayer(id: string, pos: V3): Actor {
    if (this.player) this.actors = this.actors.filter((a) => a !== this.player);
    this.player = new Actor(id, getCharacter(id), this.world, 'hero');
    this.actors.push(this.player);
    this.teleport(pos);
    if (!this.playerEntity) {
      // A placeholder body until the rigged characters arrive.
      const e = new pc.Entity('player');
      const mat = new pc.StandardMaterial();
      mat.diffuse = new pc.Color(0.16, 0.42, 0.2);
      mat.update();
      e.addComponent('render', { type: 'capsule', material: mat, castShadows: true });
      e.setLocalScale(0.8, 0.9, 0.8);
      this.app.root.addChild(e);
      this.playerEntity = e;
    }
    return this.player;
  }

  teleport(pos: V3): void {
    const c = this.player.ctrl;
    c.pos = { ...pos };
    c.vel = { x: 0, y: 0, z: 0 };
    this.prevPos = { ...pos };
    this.snapCamera = true;
  }

  setPaused(on: boolean): void {
    if (this.loop.paused === on) return;
    this.loop.paused = on;
    if (on) this.input.blur();
    this.bus.emit('paused', on);
  }

  private tick(dt: number): void {
    this.logicTime += dt;
    for (const r of this.releases.filter((x) => x.t <= this.logicTime)) this.input.inject(r.action, false);
    this.releases = this.releases.filter((x) => x.t > this.logicTime);
    const m = this.input.mouseDelta();
    this.camera.look(m.x, m.y);

    if (this.player) {
      const p = this.player, i = this.input;
      const { forward, right } = this.camera.yawBasis();
      const f = (i.down('move_forward') ? 1 : 0) - (i.down('move_back') ? 1 : 0);
      const s = (i.down('move_right') ? 1 : 0) - (i.down('move_left') ? 1 : 0);
      let mx = forward.x * f + right.x * s, mz = forward.z * f + right.z * s;
      const l = Math.hypot(mx, mz);
      if (l > 1) { mx /= l; mz /= l; }
      this.prevPos = { ...p.pos };
      const events = p.ctrl.step(dt, {
        move: { x: mx, y: 0, z: mz }, jump: i.pressed('jump'), jumpHeld: i.down('jump'),
        sprint: i.down('sprint'), descend: i.down('descend'), dodge: i.pressed('dodge'),
      });
      for (const e of events) {
        if (e === 'respawn') { this.prevPos = { ...p.pos }; this.snapCamera = true; }
        this.bus.emit('controller', { actor: p, event: e });
      }
    }
    this.input.endFrame();
  }

  private render(alpha: number): void {
    const dt = 1 / 60;
    if (this.loop.paused) this.input.endFrame();
    if (!this.player) return;
    const a = this.prevPos, b = this.player.pos;
    const pos = { x: a.x + (b.x - a.x) * alpha, y: a.y + (b.y - a.y) * alpha, z: a.z + (b.z - a.z) * alpha };
    if (this.playerEntity) {
      this.playerEntity.setPosition(pos.x, pos.y + 0.9, pos.z);
      this.playerEntity.setEulerAngles(0, (this.player.ctrl.yaw * 180) / Math.PI, 0);
    }
    this.camera.follow(pos, dt, this.snapCamera);
    this.snapCamera = false;
    const camPos = this.camera.entity.getPosition();
    this.atmosphere.update(dt, camPos);
    this.view.update(camPos);
  }

  /** Pause on Esc, focus loss, a hidden tab, or losing pointer lock; click to resume. */
  private hookBrowser(): void {
    this.input.attach(this.canvas);
    window.addEventListener('keydown', (e) => { if (e.code === 'Escape') this.setPaused(true); });
    window.addEventListener('blur', () => this.setPaused(true));
    document.addEventListener('visibilitychange', () => { if (document.hidden) this.setPaused(true); });
    let wasLocked = false;
    document.addEventListener('pointerlockchange', () => {
      if (wasLocked && !this.camera.locked) this.setPaused(true);
      wasLocked = this.camera.locked;
    });
    this.canvas.addEventListener('mousedown', () => {
      this.camera.setDragging(true);
      if (this.loop.paused) this.setPaused(false);
      this.camera.requestLock(this.canvas);
    });
    window.addEventListener('mouseup', () => this.camera.setDragging(false));
  }

  private installHooks(): void {
    window.__cc = {
      ready: false,
      state: () => ({ pos: { ...this.player.pos }, hp: this.player.hp }),
      press: (action, ms) => {
        this.input.inject(action, true);
        this.releases.push({ action, t: this.logicTime + ms / 1000 });
      },
      hold: (action, down) => this.input.inject(action, down),
      aim: (yaw, pitch) => this.camera.aim(yaw, pitch),
      advance: (seconds) => this.loop.advance(seconds),
      teleport: (x, y, z) => this.teleport({ x, y, z }),
      stats: () => this.view.stats(),
      screenshotMode: (on) => document.body.classList.toggle('screenshot', on),
    };
  }
}
