import { describe, expect, it } from 'vitest';
import { StoryRunner, type StoryHost } from '../src/story/runner';
import { MISSIONS, VOICES, RAMP } from '../src/story/missions';
import type { Shot } from '../src/story/cutscene';
import { QTE } from '../src/story/qte';
import { BossFight } from '../src/story/bossFight';
import { Loop } from '../src/core/loop';
import { Save } from '../src/core/save';
import { getCharacter, type CharacterDef } from '../src/core/roster';
import { Actor } from '../src/actors/actor';
import { applyDamage } from '../src/combat/combat';
import { generateStarCity, landmark, nearestRoadPoint, type V3 } from '../src/world/layout';
import { CollisionWorld, boxesFromLayout } from '../src/world/collision';

const layout = generateStarCity();
const world = new CollisionWorld(boxesFromLayout(layout));
const DT = 1 / 60;

function fake(story = { mission: 0, step: 0 }) {
  const save = Save.open(null);
  save.data.mode = 'story';
  save.data.story = { ...story, furthest: story.mission };
  const loop = new Loop(() => {}, () => {});
  const qte = new QTE(loop);
  // As in the game: an escaped boss is despawned.
  const bossFight = new BossFight(qte, { vanish: (b) => host.despawn(b) });
  const notes: [string, string][] = [];
  const plays: { shots: Shot[]; done: (skipped: boolean) => void }[] = [];
  const player = new Actor('green_arrow', getCharacter('green_arrow'), world, 'hero');
  const host: StoryHost & { notes: typeof notes; plays: typeof plays } = {
    layout, world, save, loop, qte, bossFight, player, actors: [player], notes, plays,
    director: { active: false, play: (shots, done) => { plays.push({ shots, done }); } },
    notifier: { push: (text, color = '#ffffff') => { notes.push([text, color]); } },
    banner: () => {},
    teleport: (p) => { player.ctrl.pos = { ...p }; player.ctrl.vel = { x: 0, y: 0, z: 0 }; },
    spawnActor: (def: CharacterDef, pos: V3, side = def.side) => {
      const a = new Actor(def.id, def, world, side);
      a.ctrl.pos = { ...pos };
      host.actors.push(a);
      return a;
    },
    think: () => {},
    despawn: (a) => { host.actors = host.actors.filter((x) => x !== a); },
  };
  const runner = new StoryRunner(host, () => 0.5);
  return { host, runner, player, save, qte, loop };
}

const put = (a: Actor, p: V3) => { a.ctrl.pos = { ...p }; };
const at = (name: string) => landmark(layout, name)!.pos;
const run = (r: StoryRunner, seconds: number) => { for (let i = 0; i < Math.round(seconds / DT); i++) r.step(DT); };

describe('StoryRunner', () => {
  it('the prologue scene completes when the director is done', () => {
    const { runner, host } = fake();
    runner.step(DT);
    runner.step(DT);
    expect(host.plays.length).toBe(1);
    expect(host.plays[0].shots.length).toBe(MISSIONS[0].steps[0].shots!.length);
    expect(runner.chapter).toBe(0);
    host.plays[0].done(false);
    expect(runner.chapter).toBe(1);
    expect(runner.stepIndex).toBe(0);
    // Act I's title card follows.
    expect(host.plays[1].shots[0].title).toBe('ACT I');
  });

  it('rooftop puts the player on a roof 15–71 m up near downtown', () => {
    const { runner, player } = fake({ mission: 1, step: 0 });
    runner.step(DT);
    const d = at('Star City Downtown');
    expect(player.pos.y).toBeGreaterThanOrEqual(15);
    expect(player.pos.y).toBeLessThanOrEqual(71);
    expect(Math.hypot(player.pos.x - d.x, player.pos.z - d.z)).toBeLessThan(400);
    expect(runner.stepIndex).toBe(1);
  });

  it('goto SCPD completes within 30 m, not at 31 m', () => {
    const { runner, player } = fake({ mission: 1, step: 1 });
    const s = at('SCPD');
    put(player, { x: s.x + 31, y: 0, z: s.z });
    runner.step(DT);
    expect(runner.stepIndex).toBe(1);
    expect(runner.targetPos()).not.toBeNull();
    put(player, { x: s.x + 29.5, y: 0, z: s.z });
    runner.step(DT);
    expect(runner.stepIndex).toBe(2);
  });

  it('rescue spawns 3 civilians only within 90 m, and completes after 3 rescues', () => {
    const { runner, player, host, qte, save } = fake({ mission: 1, step: 2 });
    const s = at('SCPD');
    put(player, { x: s.x + 95, y: 0, z: s.z });
    runner.step(DT);
    expect(host.actors.length).toBe(1);
    put(player, { x: s.x + 80, y: 0, z: s.z });
    runner.step(DT);
    const trapped = host.actors.filter((a) => a.side === 'civilian');
    expect(trapped.length).toBe(3);
    for (const c of trapped) {
      put(player, { x: c.pos.x + 2, y: 0, z: c.pos.z });
      runner.step(DT);
      expect(qte.active).toBe(true);
      expect(qte.title).toBe('LIFT THE DEBRIS!');
      for (let i = 0; i < 8; i++) qte.press('interact');
      runner.step(DT);
    }
    expect(host.notes.map((n) => n[0])).toContain('Saved! 0 to go.');
    expect(runner.stepIndex).toBe(3);
    expect(save.data.story.step).toBe(3);
  });

  it('radio pushes 3 lines in the speakers\' colours', () => {
    const { runner, host } = fake({ mission: 1, step: 3 });
    runner.step(DT);
    const lines = host.notes.filter((n) => n[0].startsWith('John Diggle') || n[0].startsWith('Oliver Queen'));
    expect(lines.length).toBe(3);
    expect(lines[0][1]).toBe(VOICES['John Diggle']);
    expect(lines[1][1]).toBe(VOICES['Oliver Queen']);
    expect(runner.stepIndex).toBe(4);
  });

  it('the first defeat spawns 3 grounded shadow demons at the act I ramp', () => {
    const { runner, player, host } = fake({ mission: 1, step: 4 });
    put(player, at('Star City Downtown'));
    runner.step(DT);
    const foes = host.actors.filter((a) => a.side === 'villain');
    expect(foes.length).toBe(3);
    for (const f of foes) {
      expect(f.id).toBe('shadow_demon');
      expect(f.power).toBeCloseTo(0.9 * RAMP[1], 6);
      expect(f.ctrl.movement).toBe('run');
    }
    expect(runner.tracker()).toContain('(3 left)');
  });

  it('the boss step makes Malcolm a boss at 2x health', () => {
    const { runner, player, host } = fake({ mission: 1, step: 6 });
    put(player, at('Queen Consolidated'));
    runner.step(DT);
    const m = host.actors.find((a) => a.id === 'malcolm_merlyn')!;
    expect(m.boss).toBe(true);
    expect(m.maxHp).toBe(250);
    expect(m.name).toBe('Malcolm Merlyn (BOSS)');
    expect(host.bossFight.boss).toBe(m);
  });

  it('the defeat step moves on 8 s after the last foe falls, even if the boss never finishes', () => {
    const { runner, player, host } = fake({ mission: 1, step: 6 });
    put(player, at('Queen Consolidated'));
    runner.step(DT);
    const m = host.actors.find((a) => a.id === 'malcolm_merlyn')!;
    // Malcolm is scripted to escape and can't be killed, so fell him directly.
    m.hp = 0; m.dead = true;
    run(runner, 7.5);
    expect(runner.chapter).toBe(1);
    run(runner, 1);
    expect(runner.chapter).toBe(2);
  });

  it('finishing m01 unlocks its heroes and moves the story on', () => {
    const { runner, player, save, host } = fake({ mission: 1, step: 6 });
    put(player, at('Queen Consolidated'));
    const score = save.data.score;
    runner.step(DT);
    // The demons die; Malcolm drops to his escape mark and gets away.
    for (const f of host.actors.filter((a) => a.side === 'villain')) applyDamage(f, 9999, null, { x: 0, y: 0, z: 0 });
    for (let i = 0; i < 2 * 60; i++) { runner.step(DT); host.bossFight.step(DT, player); }
    expect(host.actors.some((a) => a.id === 'malcolm_merlyn')).toBe(false);
    run(runner, 9);
    for (const id of ['spartan', 'overwatch', 'black_canary', 'speedy', 'arsenal']) expect(save.data.unlocked).toContain(id);
    expect(save.data.story).toMatchObject({ mission: 2, step: 0 });
    expect(save.data.score).toBe(score + 300 + 120);
    expect(runner.complete).toBe(true);
    expect(host.notes.map((n) => n[0])).toContain('End of the playable slice. More of Crisis City is on the way.');
  });

  it('dying mid-rescue cancels the QTE and revives at a road point after 3.5 s, on the same step', () => {
    const { runner, player, host, qte, loop } = fake({ mission: 1, step: 2 });
    const s = at('SCPD');
    put(player, { x: s.x + 20, y: 0, z: s.z });
    runner.step(DT);
    const c = host.actors.find((a) => a.side === 'civilian')!;
    put(player, { x: c.pos.x + 2, y: 0, z: c.pos.z + 2 });
    runner.step(DT);
    expect(qte.active).toBe(true);
    const killer = new Actor('malcolm_merlyn', getCharacter('malcolm_merlyn'), world, 'villain');
    applyDamage(player, 9999, killer, { x: 0, y: 0, z: 0 });
    expect(player.dead).toBe(true);
    expect(qte.active).toBe(false);
    expect(loop.timeScale).toBe(1);
    expect(host.notes.map((n) => n[0])).toContain('KNOCKED OUT by Malcolm Merlyn');
    run(runner, 3.4);
    expect(player.dead).toBe(true);
    run(runner, 0.2);
    expect(player.dead).toBe(false);
    expect(player.hp).toBe(player.maxHp);
    const road = nearestRoadPoint({ x: c.pos.x + 2, y: 0, z: c.pos.z + 2 });
    expect(player.pos.x).toBeCloseTo(road.x, 3);
    expect(player.pos.z).toBeCloseTo(road.z, 3);
    expect(runner.stepIndex).toBe(2);
    runner.dispose();
  });

  it('restart goes back to step 0 of the mission and clears its foes', () => {
    const { runner, player, host, save } = fake({ mission: 1, step: 6 });
    put(player, at('Queen Consolidated'));
    runner.step(DT);
    expect(host.actors.some((a) => a.id === 'malcolm_merlyn')).toBe(true);
    runner.restart();
    expect(runner.chapter).toBe(1);
    expect(runner.stepIndex).toBe(0);
    expect(save.data.story).toMatchObject({ mission: 1, step: 0 });
    expect(host.actors.some((a) => a.id === 'malcolm_merlyn')).toBe(false);
    expect(host.bossFight.boss).toBeNull();
  });

  it('a save at mission 1 step 3 resumes at the radio step', () => {
    const { runner } = fake({ mission: 1, step: 3 });
    expect(runner.chapter).toBe(1);
    expect(runner.stepIndex).toBe(3);
    expect(runner.currentStep()?.do).toBe('radio');
  });
});
