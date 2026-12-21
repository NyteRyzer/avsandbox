// Story Mode's runner, ported from scripts/world/missions.gd: walks the current
// mission's steps, spawns what they need, saves progress on every step, and
// handles the player being knocked out (Review Focus 4).
import type { Actor } from '../actors/actor';
import { combatEvents } from '../combat/combat';
import type { Loop } from '../core/loop';
import { mulberry32 } from '../core/rng';
import { all, getCharacter, type CharacterDef } from '../core/roster';
import type { Save } from '../core/save';
import { civilianDef, shadowDemonDef } from '../core/npcs';
import type { CollisionWorld } from '../world/collision';
import { landmark, nearestRoadPoint, rooftopNear, snapToRoad, type CityLayout, type V3 } from '../world/layout';
import type { BossFight, Lines } from './bossFight';
import { aerial, black, bossDur, closeUp, missionDur, overShoulder, sky, title, twoShot, type Shot } from './cutscene';
import { ACTS, MISSIONS, RAMP, VOICES, type Mission, type ShotSpec, type Step } from './missions';
import type { QTE } from './qte';

export interface StoryHost {
  layout: CityLayout; world: CollisionWorld; save: Save; loop: Loop; qte: QTE; bossFight: BossFight;
  player: Actor; actors: Actor[];
  director: { active: boolean; play(shots: Shot[], done: (skipped: boolean) => void): void };
  notifier: { push(text: string, color?: string): void };
  banner(text: string, color: string): void;
  teleport(pos: V3): void;
  spawnActor(def: CharacterDef, pos: V3, side?: Actor['side']): Actor;
  think(a: Actor): void;
  despawn(a: Actor): void;
  /** Lays a trapped civilian down under a slab (render only). */
  pin?(a: Actor): void;
  /** The KO overlay: on with who did it, then off. */
  knockout?(on: boolean, by: string): void;
  /** Clears the player's running powers (time slow, invisibility). */
  resetPowers?(): void;
}

const KO_TIME = 3.5;
const GOTO_RADIUS = 30;
const RESCUE_SPAWN = 90;
const DEFEAT_SPAWN = 120;
export const END_CARD = 'End of the playable slice. More of Crisis City is on the way.';
const PLAYER_COLOR = '#5aff6a';
const BOSS_COLOR = '#ff6a5a';

export class StoryRunner {
  chapter: number;
  stepIndex: number;
  foes: Actor[] = [];
  trapped: Actor[] = [];
  private spawnedFor = -1;
  private sceneRunning = false;
  private seenDead = false;
  private bossGone = false;
  private clearT = 0;
  private saved = 0;
  private retryAt = new Map<Actor, number>();
  private time = 0;
  private koT = -1;
  private begun = -1;
  private unsub: () => void;

  constructor(private readonly host: StoryHost, private readonly rnd: () => number = mulberry32(7)) {
    const st = host.save.data.story;
    this.chapter = Math.max(0, st.mission);
    this.stepIndex = Math.max(0, st.step);
    const onDied = (e: { actor: Actor; source: Actor | null }) => { if (e.actor === this.host.player) this.knockedOut(e.source); };
    combatEvents.on('actor_died', onDied);
    this.unsub = () => combatEvents.off('actor_died', onDied);
    const bf = host.bossFight;
    const prev = bf.onDone;
    bf.onDone = (id, escaped) => { prev?.(id, escaped); if (escaped) this.bossGone = true; };
  }

  dispose(): void { this.unsub(); }

  /** Back to the start of the current mission (the pause menu's Restart Mission). */
  restart(): void {
    const h = this.host;
    h.qte.cancel();
    h.bossFight.reset();
    this.cleanup();
    this.stepIndex = 0;
    this.begun = -1;
    this.clearT = 0;
    this.persist();
    const start = landmark(h.layout, 'Star City Downtown');
    if (start && h.player && !h.player.dead) h.teleport(start.pos);
  }

  get storyOn(): boolean { return this.host.save.data.mode === 'story'; }
  get complete(): boolean { return this.chapter >= MISSIONS.length; }
  get ko(): boolean { return this.koT >= 0; }
  mission(): Mission | null { return MISSIONS[this.chapter] ?? null; }
  currentStep(): Step | null { return this.mission()?.steps[this.stepIndex] ?? null; }

  /** The HUD's tracker: act and title, then the step's label. */
  tracker(): string {
    if (!this.storyOn) return '';
    if (this.complete) return 'CRISIS CITY · ' + END_CARD;
    const m = this.mission()!;
    const act = ACTS[m.act] ?? ['', ''];
    let text = `${act[0]} · ${m.title.toUpperCase()}\n`;
    const s = this.currentStep();
    if (!s) return text;
    text += s.label ?? '';
    if (s.do === 'defeat' && this.spawnedFor === this.stepIndex) text += ` (${this.foes.filter((a) => !a.dead && this.host.actors.includes(a)).length} left)`;
    if (s.do === 'rescue' && this.spawnedFor === this.stepIndex) text += ` (${this.trapped.length} left)`;
    return text;
  }

  /** Where the objective marker and minimap point. */
  targetPos(): V3 | null {
    if (!this.storyOn || this.complete) return null;
    const s = this.currentStep();
    if (!s || !s.at || !['goto', 'rescue', 'defeat'].includes(s.do)) return null;
    return this.where(s.at);
  }

  /** The centre of a running fight (the crowd keeps clear of it). */
  fightCenter(): V3 | null {
    const s = this.currentStep();
    return this.storyOn && s?.do === 'defeat' && s.at ? this.where(s.at) : null;
  }

  /** Call every real-time step. */
  step(dt: number): void {
    this.time += dt;
    if (this.koT >= 0) {
      this.koT += dt;
      if (this.koT >= KO_TIME) this.revive();
      return;
    }
    if (!this.storyOn || this.complete || this.host.director.active) return;
    if (this.begun !== this.chapter) this.beginMission();
    const s = this.currentStep();
    if (!s) { this.completeMission(); return; }
    const p = this.host.player.pos;
    switch (s.do) {
      case 'scene':
        if (!this.sceneRunning) {
          this.sceneRunning = true;
          this.host.director.play(this.shots(s.shots ?? []), () => { this.sceneRunning = false; this.nextStep(); });
        }
        break;
      case 'radio':
        for (const [who, line] of s.lines ?? []) this.host.notifier.push(`${who}: "${line}"`, VOICES[who] ?? '#ffffff');
        this.nextStep();
        break;
      case 'rooftop': {
        const roof = rooftopNear(this.host.layout, this.where(s.at!));
        if (roof) this.host.teleport(roof);
        this.nextStep();
        break;
      }
      case 'goto': {
        const t = this.where(s.at!);
        if (Math.hypot(p.x - t.x, p.z - t.z) < (s.radius ?? GOTO_RADIUS)) this.nextStep();
        break;
      }
      case 'rescue':
        this.tickRescue(s, p);
        break;
      case 'defeat':
        this.tickDefeat(s, p, dt);
        break;
    }
  }

  private beginMission(): void {
    this.begun = this.chapter;
    const m = this.mission()!;
    if (this.stepIndex === 0) {
      const act = ACTS[m.act] ?? ['', ''];
      this.host.banner(`${act[0]}: ${m.title.toUpperCase()}`, '#ff9a6a');
    }
    if (m.hero) this.unlock(m.hero);
    this.spawnedFor = -1;
    this.sceneRunning = false;
  }

  private where(at: string): V3 {
    const lm = landmark(this.host.layout, at);
    if (lm) return lm.pos;
    const p = this.host.player;
    return { x: p.pos.x + p.ctrl.facing.x * 30, y: p.pos.y, z: p.pos.z + p.ctrl.facing.z * 30 };
  }

  private persist(): void {
    const st = this.host.save.data.story;
    st.mission = this.chapter;
    st.step = this.stepIndex;
    st.furthest = Math.max(st.furthest, this.chapter);
    this.host.save.write();
  }

  private nextStep(): void {
    this.spawnedFor = -1;
    this.clearT = 0;
    this.stepIndex++;
    this.persist();
    if (!this.currentStep()) this.completeMission();
  }

  private unlock(id: string): boolean {
    const u = this.host.save.data.unlocked;
    if (u.includes(id)) return false;
    u.push(id);
    return true;
  }

  private completeMission(): void {
    const m = this.mission()!;
    const h = this.host;
    this.cleanup();
    const reward = 300 + this.chapter * 120;
    h.save.data.score += reward;
    const names: string[] = [];
    for (const id of m.unlock ?? []) if (this.unlock(id)) names.push(byIdAlias(id));
    if (m.act > 0) {
      h.banner(`MISSION COMPLETE: ${m.title.toUpperCase()}`, '#60ff90');
      h.notifier.push(`MISSION COMPLETE: ${m.title}  +${reward}`, '#60ff90');
    }
    if (m.unlock_note) h.notifier.push(m.unlock_note, '#ffd23a');
    if (names.length) h.notifier.push('UNLOCKED: ' + names.join(', '), '#ffd23a');
    if (m.next) h.notifier.push(m.next, '#ffc8a0');
    const p = h.player;
    p.hp = p.maxHp;
    const nextAct = MISSIONS[this.chapter + 1]?.act ?? -1;
    if (nextAct !== m.act && nextAct > 0) {
      const act = ACTS[nextAct];
      h.director.play([title(act[0], act[1], 3)], () => {});
    }
    this.chapter++;
    this.stepIndex = 0;
    this.persist();
    if (this.complete) {
      h.notifier.push(END_CARD, '#ffd23a');
      h.banner('END OF THE SLICE', '#ffd23a');
    }
  }

  private cleanup(): void {
    for (const a of [...this.foes, ...this.trapped]) if (a !== this.host.player) this.host.despawn(a);
    this.foes = [];
    this.trapped = [];
    this.spawnedFor = -1;
    this.seenDead = false;
    this.bossGone = false;
    this.sceneRunning = false;
  }

  // --- Cutscene shots ---------------------------------------------------------

  private shot([cam, speaker, line]: ShotSpec): Shot {
    const color = VOICES[speaker] ?? '#ffd27a';
    const dur = missionDur(line);
    const p = this.host.player;
    switch (cam) {
      case 'black': return black(speaker, line, color, dur);
      case 'title': return title(speaker, line, 4.5);
      case 'player': return { ...closeUp(p, dur, line, color), speaker };
      case 'boss': return { ...closeUp(this.foes[0] ?? p, dur, line, color), speaker };
      case 'sky': return sky(p, dur, speaker, line, color);
      default: return aerial(p.pos, Math.max(dur, 3), speaker, line, color, this.rnd);
    }
  }

  private shots(specs: ShotSpec[]): Shot[] { return specs.map((s) => this.shot(s)); }

  /** Boss exchanges from [who, line] pairs. */
  bossShots(lines: Lines, boss: Actor): Shot[] {
    const p = this.host.player;
    return lines.map(([who, line]) => {
      const dur = bossDur(line);
      if (who === 'player') return closeUp(p, dur, line, PLAYER_COLOR);
      if (who === 'over') return overShoulder(p, boss, dur, line, PLAYER_COLOR);
      if (who === 'two') return twoShot(p, boss, dur, '', line);
      return closeUp(boss, dur, line, BOSS_COLOR);
    });
  }

  // --- Rescue and defeat ------------------------------------------------------

  private tickRescue(s: Step, p: V3): void {
    const at = this.where(s.at!);
    const h = this.host;
    if (this.spawnedFor !== this.stepIndex) {
      if (Math.hypot(p.x - at.x, p.z - at.z) < RESCUE_SPAWN) this.spawnTrapped(at, s.count ?? 3);
      return;
    }
    this.trapped = this.trapped.filter((c) => h.actors.includes(c));
    for (const c of this.trapped) {
      if (h.qte.active || h.player.dead) break;
      if (Math.hypot(c.pos.x - p.x, c.pos.y - p.y, c.pos.z - p.z) >= 3.5 || this.time < (this.retryAt.get(c) ?? 0)) continue;
      h.qte.start('mash', { action: 'interact', presses: 8, time: 3.0, title: 'LIFT THE DEBRIS!' }, (ok) => {
        if (ok) this.rescue(c);
        else this.retryAt.set(c, this.time + 1.5);
      });
      break;
    }
    if (!this.trapped.length) {
      if (this.saved > 0) this.nextStep();
      else this.spawnedFor = -1;
    }
  }

  private rescue(c: Actor): void {
    if (!this.trapped.includes(c)) return;
    this.trapped = this.trapped.filter((x) => x !== c);
    this.host.despawn(c);
    this.saved++;
    this.host.notifier.push(`Saved! ${this.trapped.length} to go.`, '#60ff90');
  }

  private spawnTrapped(at: V3, n: number): void {
    this.spawnedFor = this.stepIndex;
    this.saved = 0;
    this.trapped = [];
    for (let k = 0; k < n; k++) {
      const ang = (k * Math.PI * 2) / n;
      const road = snapToRoad({ x: at.x + Math.cos(ang) * 12, y: 0, z: at.z + Math.sin(ang) * 12 });
      const c = this.host.spawnActor(civilianDef(this.rnd, 100 + k), { x: road.x, y: road.y + 0.5, z: road.z }, 'civilian');
      c.flags.add('pinned');
      this.host.pin?.(c);
      this.trapped.push(c);
    }
    this.host.notifier.push('People are trapped under the rubble. Get to them!', '#60ff90');
  }

  private tickDefeat(s: Step, p: V3, dt: number): void {
    const at = this.where(s.at!);
    if (this.spawnedFor !== this.stepIndex) {
      if (Math.hypot(p.x - at.x, p.z - at.z) < DEFEAT_SPAWN) this.spawnFoes(s, at);
      return;
    }
    let standing = 0;
    for (const a of this.foes) {
      if (a.dead) this.seenDead = true;
      else if (this.host.actors.includes(a)) standing++;
    }
    if (standing > 0 || this.host.director.active) { this.clearT = 0; return; }
    this.clearT += dt;
    const bf = this.host.bossFight;
    if (!this.seenDead && !this.bossGone) this.spawnedFor = -1; // cleared away by something else: set them up again
    else if ((!bf.boss && !bf.escaping) || this.clearT > 8) this.nextStep();
  }

  private spawnFoes(s: Step, at: V3): void {
    const h = this.host;
    this.spawnedFor = this.stepIndex;
    this.seenDead = false;
    this.bossGone = false;
    this.clearT = 0;
    this.foes = [];
    const road = nearestRoadPoint(at);
    const ramp = RAMP[this.mission()!.act] ?? 1;
    for (const id of s.foes ?? []) {
      let def = id === 'shadow_demon' ? shadowDemonDef() : getCharacter(id);
      // The opening fight stays on the ground, where a new player can reach them.
      if (s.grounded) def = { ...def, movement: 'run' };
      const pos = { x: road.x + (this.rnd() * 12 - 6), y: road.y, z: road.z + (this.rnd() * 12 - 6) };
      const a = h.spawnActor(def, pos, h.player.side === 'villain' ? 'hero' : 'villain');
      if (s.boss && !this.foes.some((f) => f.boss)) {
        a.makeBoss(s.mult ?? 3);
        a.name += ' (BOSS)';
      }
      // The story eases you in: Act I foes hit softer, full strength from Act III.
      a.power *= ramp;
      h.think(a);
      this.foes.push(a);
    }
    h.notifier.push("They're here. Take them down!", '#ff8060');
    const boss = this.foes.find((f) => f.boss);
    if (boss) h.bossFight.begin(boss, { introLines: s.intro as Lines | undefined, outroLines: s.outro as Lines | undefined, escape: !!s.escape });
  }

  // --- Knocked out --------------------------------------------------------------

  private knockedOut(by: Actor | null): void {
    const h = this.host;
    h.qte.cancel();
    h.bossFight.cancel();
    h.loop.setScale('qte', 1);
    h.loop.setScale('time_slow', 1);
    h.resetPowers?.();
    const name = by ? by.name.replace(' (BOSS)', '') : 'the fall';
    h.notifier.push(`KNOCKED OUT by ${name}`, '#ff6a6a');
    h.knockout?.(true, name);
    this.koT = 0;
  }

  private revive(): void {
    const p = this.host.player;
    this.koT = -1;
    p.dead = false;
    p.hp = p.maxHp;
    p.stunT = 0;
    p.staggerAcc = 0;
    this.host.teleport(nearestRoadPoint(p.pos));
    this.host.knockout?.(false, '');
  }
}

function byIdAlias(id: string): string {
  return all().find((c) => c.id === id)?.alias ?? id;
}
