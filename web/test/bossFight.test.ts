import { describe, expect, it } from 'vitest';
import { BossFight, COMBO_POOL } from '../src/story/bossFight';
import { QTE } from '../src/story/qte';
import { Loop } from '../src/core/loop';
import { Actor } from '../src/actors/actor';
import { getCharacter } from '../src/core/roster';
import { CollisionWorld } from '../src/world/collision';
import { applyDamage } from '../src/combat/combat';

function setup(opts: { escape?: boolean; cutscene?: boolean } = {}) {
  const w = new CollisionWorld([], { x0: -500, z0: -500, x1: 500, z1: 500 });
  const boss = new Actor('malcolm_merlyn', getCharacter('malcolm_merlyn'), w, 'villain');
  boss.makeBoss(2.0);
  boss.ctrl.pos = { x: 0, y: 0, z: -8 };
  const player = new Actor('green_arrow', getCharacter('green_arrow'), w, 'hero');
  const fight = { boss, player, qte: undefined as unknown as QTE, bf: undefined as unknown as BossFight, done: [] as [string, boolean][], banners: [] as string[] };
  const loop = new Loop(() => {}, () => {});
  fight.qte = new QTE(loop);
  fight.bf = new BossFight(fight.qte, {
    banner: (t) => fight.banners.push(t),
    cutscene: opts.cutscene ? () => { /* never ends */ } : undefined,
    rnd: () => 0.5,
  });
  fight.bf.onDone = (id, escaped) => fight.done.push([id, escaped]);
  fight.bf.begin(boss, { introLines: [], outroLines: [['malcolm_merlyn', 'This isn\'t over.']], escape: opts.escape ?? false });
  return fight;
}

describe('BossFight', () => {
  it('Malcolm as a boss has 250 hp', () => {
    expect(setup().boss.maxHp).toBe(250);
  });

  it('at 64% the clash starts: mash attack, 12 presses, 3.6 s', () => {
    const { boss, player, qte, bf } = setup();
    boss.hp = 160;
    bf.step(1 / 60, player);
    expect(qte.active).toBe(true);
    expect(qte.kind).toBe('mash');
    expect(qte.presses).toBe(12);
    expect(qte.window).toBeCloseTo(3.6);
    expect(qte.title).toBe('CLASH!  Overpower Malcolm Merlyn');
    expect(bf.phase).toBe(2);
  });

  it('a clash win takes 25 hp from him', () => {
    const { boss, player, qte, bf } = setup();
    boss.hp = 160;
    bf.step(1 / 60, player);
    for (let i = 0; i < 12; i++) qte.press('attack');
    expect(boss.hp).toBeCloseTo(135, 5);
  });

  it("a clash loss takes 18% of the player's max hp", () => {
    const { boss, player, qte, bf } = setup();
    boss.hp = 160;
    bf.step(1 / 60, player);
    const hp = player.hp;
    for (let i = 0; i < 300; i++) qte.realStep(1 / 60);
    expect(hp - player.hp).toBeCloseTo(player.maxHp * 0.18, 5);
  });

  it('at 32% the combo has 4 keys from the pool', () => {
    const { boss, player, qte, bf } = setup();
    boss.hp = 160;
    bf.step(1 / 60, player);
    qte.cancel();
    boss.hp = 80;
    bf.step(1 / 60, player);
    expect(qte.kind).toBe('sequence');
    expect(qte.actions.length).toBe(4);
    for (const a of qte.actions) expect(COMBO_POOL).toContain(a);
    expect(qte.title).toBe('MALCOLM MERLYN UNLEASHES A COMBO!  Counter it');
    expect(bf.phase).toBe(3);
  });

  it('at 5% an escaping boss turns invulnerable and gets away once', () => {
    const { boss, player, bf, done, banners } = setup({ escape: true });
    boss.hp = 12;
    bf.step(1 / 60, player);
    expect(boss.invulnerable).toBe(true);
    bf.step(1 / 60, player);
    expect(done).toEqual([['malcolm_merlyn', true]]);
    expect(banners).toContain('MALCOLM MERLYN ESCAPED');
    expect(bf.active()).toBe(false);
  });

  it('a hit that would kill an escaping boss leaves him to escape, not die', () => {
    const { boss, player, bf, done, banners } = setup({ escape: true });
    boss.hp = 20; // 8%: above the escape mark
    applyDamage(boss, 40, null, { x: 0, y: 0, z: 0 });
    expect(boss.dead).toBe(false);
    bf.step(1 / 60, player);
    bf.step(1 / 60, player);
    expect(done).toEqual([['malcolm_merlyn', true]]);
    expect(banners).not.toContain('MALCOLM MERLYN DEFEATED');
  });

  it('an escape whose cutscene never ends clears after 6 s', () => {
    const { boss, player, bf, done } = setup({ escape: true, cutscene: true });
    boss.hp = 12;
    bf.step(1 / 60, player);
    expect(bf.escaping).toBe(true);
    for (let i = 0; i < 5 * 60; i++) bf.step(1 / 60, player);
    expect(bf.escaping).toBe(true);
    for (let i = 0; i < 61 + 60; i++) bf.step(1 / 60, player);
    expect(bf.escaping).toBe(false);
    expect(done).toEqual([['malcolm_merlyn', true]]);
  });
});
