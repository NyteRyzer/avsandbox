// The play session: the city, its collision world, the player and the camera,
// driven by the fixed-step loop. With ?test=1 it exposes window.__cc so the
// browser checks can drive and read the game without rendering every step.
import type * as pc from 'playcanvas';
import { Loop } from './core/loop';
import { Input, type Action } from './core/input';
import { Save, type SaveData } from './core/save';
import { Bus } from './core/events';
import { getCharacter, type CharacterDef } from './core/roster';
import { generateStarCity, landmark, type CityLayout, type V3 } from './world/layout';
import { CollisionWorld, boxesFromLayout } from './world/collision';
import { buildCity, type CityView } from './world/cityView';
import { setupAtmosphere, type Atmosphere } from './world/atmosphere';
import { Actor } from './actors/actor';
import { CameraRig } from './actors/camera';
import { ActorView } from './actors/actorView';
import type { ControllerEvent } from './actors/controller';
import { EnemyBrain, PedestrianBrain, brainKitFor } from './actors/ai';
import type { PoseName } from './actors/animator';
import { Kit, type KitContext, type Slot } from './combat/kits';
import { Projectiles } from './combat/projectiles';
import { Fx } from './combat/fx';
import { nearestTarget } from './combat/combat';
import { QTE, WRONG_KEYS } from './story/qte';
import { BossFight, type Lines } from './story/bossFight';
import { QteView } from './ui/qteView';
import { BossBar } from './ui/bossBar';
import { showBanner } from './ui/dom';

export type GameEvents = {
  controller: { actor: Actor; event: ControllerEvent };
  paused: boolean;
  ability: { actor: Actor; slot: Slot; kind: string };
  qte_end: boolean;
  boss_done: { id: string; escaped: boolean };
};

/** Which body pose each attack plays (by kind, then style). */
function poseFor(kind: string, style?: string): [PoseName, number] {
  if (kind === 'melee') return [style === 'kick' ? 'kick' : style === 'staff' ? 'staff' : style === 'flurry' ? 'flurry' : 'punch', 0.3];
  if (kind === 'arrow' || kind === 'explosive_arrow' || kind === 'arrow_storm' || kind === 'grapple') return ['bow_release', 0.3];
  if (kind === 'gun') return ['aim_gun', 0.25];
  if (kind === 'frag_grenade' || kind === 'bolt') return ['throw', 0.35];
  if (kind === 'sonic' || kind === 'sonic_scream') return ['scream', 0.5];
  return ['cast', 0.45];
}

export interface TestHooks {
  ready: boolean;
  state(): { pos: V3; hp: number; step?: string; mission?: string;
    qte?: { active: boolean; kind: string; want: string; step: number; fill: number; title: string };
    boss?: { id: string; hp: number; maxHp: number; phase: number } | null };
  /** Holds `action` for `ms` of real (unscaled) time. */
  press(action: Action, ms: number): void;
  hold(action: Action, down: boolean): void;
  aim(yaw: number, pitch: number): void;
  advance(seconds: number): void;
  teleport(x: number, y: number, z: number): void;
  stats(): { drawCalls: number; tris: number };
  screenshotMode(on: boolean): void;
  /** Spawns a character; `brain` gives it AI. Returns its index in actors(). */
  spawn(id: string, x: number, y: number, z: number, side?: 'hero' | 'villain' | 'civilian', brain?: boolean): number;
  actors(): { id: string; hp: number; pos: V3; stun: number }[];
  /** Starts a boss fight against a fresh `id` at (x, y, z). */
  boss(id: string, x: number, y: number, z: number, escape: boolean): void;
  /** Makes the player unhurtable (bots that test something other than survival). */
  god(on: boolean): void;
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

  readonly views = new Map<Actor, ActorView>();
  readonly kits = new Map<Actor, Kit>();
  readonly brains = new Map<Actor, EnemyBrain | PedestrianBrain>();
  readonly projectiles = new Projectiles();
  readonly fx: Fx;
  /** The lock-on target, if any (Z / MMB toggles it). */
  lockTarget: Actor | null = null;
  readonly qte: QTE;
  readonly bossFight: BossFight;
  private qteView: QteView;
  private bossBar: BossBar;
  /** When set, the camera is placed by hand (debug views) instead of following the player. */
  freeCamera = false;
  private prevPos: V3 = { x: 0, y: 0, z: 0 };
  private releases: { action: Action; t: number }[] = [];
  /** Unscaled seconds of play (test-hook key releases run on this). */
  private realTime = 0;
  private snapCamera = true;

  constructor(readonly app: pc.Application, readonly canvas: HTMLCanvasElement, opts: { test?: boolean; post?: boolean } = {}) {
    this.save = Save.open();
    this.layout = generateStarCity();
    this.world = new CollisionWorld(boxesFromLayout(this.layout));
    this.camera = new CameraRig(app, this.world);
    this.atmosphere = setupAtmosphere(app, this.camera.entity, { post: opts.post ?? true });
    this.view = buildCity(app, this.layout);
    this.view.setNight(this.atmosphere.night);
    this.fx = new Fx(app);
    this.loop = new Loop((dt) => this.tick(dt), (alpha) => this.render(alpha));
    this.loop.realStep = (dt) => this.realTick(dt);
    this.qte = new QTE(this.loop, this.bus);
    this.bossFight = new BossFight(this.qte, {
      banner: (t, c) => showBanner(t, c),
      vanish: (b) => this.despawn(b),
    });
    this.bossFight.onDone = (id, escaped) => { this.bossBar.set(null); this.bus.emit('boss_done', { id, escaped }); };
    this.qteView = new QteView(this.qte);
    this.bossBar = new BossBar();
    this.bus.on('qte_end', (ok) => showBanner(ok ? 'SUCCESS!' : 'MISSED!', ok ? '#60ff90' : '#ff6a6a', 1.2));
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
    if (this.player) this.despawn(this.player);
    this.player = this.spawnActor(getCharacter(id), pos, 'hero');
    this.teleport(pos);
    return this.player;
  }

  /** Adds an actor with its visible body. */
  spawnActor(def: CharacterDef, pos: V3, side: Actor['side'] = def.side): Actor {
    const a = new Actor(def.id, def, this.world, side);
    a.ctrl.pos = { ...pos };
    this.actors.push(a);
    this.views.set(a, new ActorView(this.app, a));
    if (side !== 'civilian') this.kits.set(a, new Kit(a, def));
    return a;
  }

  /** Spawns `def` as a boss (`mult` times the health) and starts its fight. */
  startBoss(def: CharacterDef, pos: V3, opts: { mult?: number; escape?: boolean; introLines?: Lines; outroLines?: Lines } = {}): Actor {
    const b = this.spawnActor(def, pos, 'villain');
    b.makeBoss(opts.mult ?? 2);
    this.think(b);
    this.bossFight.begin(b, opts);
    this.bossBar.set(b);
    return b;
  }

  /** Unscaled time: boss phases (QTEs step themselves on the loop). */
  private realTick(dt: number): void {
    this.realTime += dt;
    for (const r of this.releases.filter((x) => x.t <= this.realTime)) this.input.inject(r.action, false);
    this.releases = this.releases.filter((x) => x.t > this.realTime);
    if (this.player) this.bossFight.step(dt, this.player);
  }

  /** Gives a non-player actor a brain: enemies hunt the player, civilians wander. */
  think(a: Actor): void {
    this.brains.set(a, a.side === 'civilian' ? new PedestrianBrain(a) : new EnemyBrain(a, brainKitFor(a.def)));
  }

  private kitContext(aim: KitContext['aim']): KitContext {
    return { world: this.world, actors: this.actors, projectiles: this.projectiles, aim, loop: this.loop, fx: (k, at, x) => this.fx.spawn(k, at, x) };
  }

  /** Uses one of an actor's ability slots; plays its pose and announces it. */
  useAbility(a: Actor, slot: Slot, aim: KitContext['aim']): boolean {
    const kit = this.kits.get(a);
    if (!kit?.use(slot, this.kitContext(aim))) return false;
    const atk = kit.attack(slot)!;
    const [pose, dur] = poseFor(atk.kind, atk.style);
    this.views.get(a)?.play(pose, dur);
    this.bus.emit('ability', { actor: a, slot, kind: atk.kind });
    return true;
  }

  /** Where the player is aiming: the lock-on target, else whatever is under the crosshair. */
  playerAim(): KitContext['aim'] {
    const from = this.player.chest();
    let to;
    if (this.lockTarget && !this.lockTarget.dead) {
      // Lead a moving target by the flight time of a fast shot.
      const t = this.lockTarget, c = t.chest();
      const ft = Math.hypot(c.x - from.x, c.y - from.y, c.z - from.z) / 90;
      to = { x: c.x + t.ctrl.vel.x * ft, y: c.y, z: c.z + t.ctrl.vel.z * ft };
    }
    else {
      const c = this.camera.entity.getPosition();
      const d = this.camera.lookDir();
      const hit = this.world.raycast({ x: c.x, y: c.y, z: c.z }, d, 150);
      const far = hit ? hit.dist : 150;
      to = { x: c.x + d.x * far, y: c.y + d.y * far, z: c.z + d.z * far };
    }
    const l = Math.hypot(to.x - from.x, to.y - from.y, to.z - from.z) || 1;
    return { x: (to.x - from.x) / l, y: (to.y - from.y) / l, z: (to.z - from.z) / l };
  }

  despawn(a: Actor): void {
    this.views.get(a)?.destroy();
    this.views.delete(a);
    this.kits.get(a)?.clear();
    this.kits.delete(a);
    this.brains.delete(a);
    if (this.lockTarget === a) this.lockTarget = null;
    this.actors = this.actors.filter((x) => x !== a);
  }

  /** Resolves once every current actor's body has loaded. */
  whenLoaded(): Promise<void> {
    return Promise.all([...this.views.values()].map((v) => v.ready)).then(() => undefined);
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
        this.views.get(p)?.onEvent(e);
        this.bus.emit('controller', { actor: p, event: e });
      }
      p.stunT = Math.max(0, p.stunT - dt);
      p.blocking = i.down('block') && !p.dead;
      if (i.pressed('lock_on')) {
        this.lockTarget = this.lockTarget ? null : nearestTarget(p, this.actors, 30, 60, this.camera.yawBasis().forward);
      }
      if (this.lockTarget?.dead) this.lockTarget = null;
      if (this.qte.active) {
        // Every fresh key goes to the prompt; no attacks while it's up.
        for (const a of WRONG_KEYS) if (i.pressed(a)) this.qte.press(a);
      } else if (!p.blocking && !p.dead) {
        const binds: [Parameters<Input['pressed']>[0], Slot][] = [['attack', 'primary'], ['secondary', 'secondary'], ['special', 'special'], ['ability', 'utility']];
        for (const [action, slot] of binds) {
          // Primary fires while held; the rest on press.
          if (slot === 'primary' ? i.down(action) : i.pressed(action)) this.useAbility(p, slot, this.playerAim());
        }
      }
    }
    this.stepOthers(dt);
    for (const kit of this.kits.values()) kit.step(dt);
    for (const hit of this.projectiles.step(dt, this.world, this.actors)) {
      this.fx.spawn(hit.p.blast ? 'shockwave' : 'spark', hit.point, hit.p.blast ? { radius: hit.p.blast.radius, color: '#ffb060' } : {});
    }
    this.input.endFrame();
  }

  /** Brains, then bodies, for everyone but the player. */
  private stepOthers(dt: number): void {
    const p = this.player;
    const target = p && !p.dead && !p.flags.has('invisible') ? p : null;
    for (const a of this.actors) {
      if (a === p) continue;
      const brain = this.brains.get(a);
      const out = brain instanceof EnemyBrain ? brain.step(dt, { target, actors: this.actors })
        : brain ? brain.step(dt) : { move: { x: 0, y: 0, z: 0 }, jump: false, jumpHeld: false, sprint: false, descend: false, dodge: false };
      for (const e of a.ctrl.step(dt, out)) this.views.get(a)?.onEvent(e);
      if (!('attack' in out) || !target) continue;
      const o = out as { attack?: boolean; secondary?: boolean; special?: boolean };
      const from = a.chest(), to = target.chest();
      const l = Math.hypot(to.x - from.x, to.y - from.y, to.z - from.z) || 1;
      const aim = { x: (to.x - from.x) / l, y: (to.y - from.y) / l, z: (to.z - from.z) / l };
      if (o.attack) this.useAbility(a, 'primary', aim);
      if (o.secondary) this.useAbility(a, 'secondary', aim);
      if (o.special) this.useAbility(a, 'special', aim);
    }
  }

  private render(alpha: number): void {
    const dt = 1 / 60;
    if (this.loop.paused) this.input.endFrame();
    if (!this.player) return;
    const a = this.prevPos, b = this.player.pos;
    const pos = { x: a.x + (b.x - a.x) * alpha, y: a.y + (b.y - a.y) * alpha, z: a.z + (b.z - a.z) * alpha };
    const animDt = this.loop.paused ? 0 : dt * this.loop.timeScale;
    for (const [actor, view] of this.views) view.update(animDt, actor === this.player ? pos : actor.pos);
    if (!this.freeCamera) this.camera.follow(pos, dt, this.snapCamera);
    this.snapCamera = false;
    const camPos = this.camera.entity.getPosition();
    this.atmosphere.update(dt, camPos);
    this.fx.syncProjectiles(this.projectiles.live);
    this.fx.update(animDt);
    this.qteView.update(dt);
    this.bossBar.update();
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
      state: () => {
        const q = this.qte, b = this.bossFight.boss;
        return {
          pos: { ...this.player.pos }, hp: this.player.hp,
          qte: { active: q.active, kind: q.kind, want: q.active ? q.want : '', step: q.step, fill: q.fill, title: q.title },
          boss: b ? { id: b.id, hp: b.hp, maxHp: b.maxHp, phase: this.bossFight.phase } : null,
        };
      },
      press: (action, ms) => {
        this.input.inject(action, true);
        this.releases.push({ action, t: this.realTime + ms / 1000 });
      },
      hold: (action, down) => this.input.inject(action, down),
      aim: (yaw, pitch) => this.camera.aim(yaw, pitch),
      advance: (seconds) => this.loop.advance(seconds),
      teleport: (x, y, z) => this.teleport({ x, y, z }),
      stats: () => this.view.stats(),
      screenshotMode: (on) => document.body.classList.toggle('screenshot', on),
      spawn: (id, x, y, z, side, brain) => {
        const a = this.spawnActor(getCharacter(id), { x, y, z }, side);
        if (brain) this.think(a);
        return this.actors.indexOf(a);
      },
      god: (on) => { if (on) this.player.flags.add('invuln'); else this.player.flags.delete('invuln'); },
      boss: (id, x, y, z, escape) => { this.startBoss(getCharacter(id), { x, y, z }, { escape }); },
      actors: () => this.actors.map((a) => ({ id: a.id, hp: a.hp, pos: { ...a.pos }, stun: a.stunT })),
    };
  }
}
