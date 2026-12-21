import { describe, expect, it } from 'vitest';
import { QTE } from '../src/story/qte';
import { Loop } from '../src/core/loop';
import { Bus } from '../src/core/events';

function setup() {
  const loop = new Loop(() => {}, () => {});
  const bus = new Bus<{ qte_end: boolean }>();
  const qte = new QTE(loop, bus);
  const results: boolean[] = [];
  return { loop, bus, qte, results, done: (ok: boolean) => results.push(ok) };
}

describe('QTE', () => {
  it('a mash with 8 presses inside 3 s succeeds', () => {
    const { qte, loop, results, done } = setup();
    // A 6-press bar: the drain between presses means 8 presses are needed.
    qte.start('mash', { action: 'attack', presses: 6 }, done);
    for (let i = 0; i < 7; i++) { qte.press('attack'); loop.advance(0.3); }
    expect(results).toEqual([]);
    qte.press('attack');
    expect(results).toEqual([true]);
    expect(qte.active).toBe(false);
  });

  it('a mash with 7 presses and then a pause fails at the window end', () => {
    const { qte, loop, results, done } = setup();
    qte.start('mash', { action: 'attack', presses: 8 }, done);
    for (let i = 0; i < 7; i++) { qte.press('attack'); loop.advance(0.1); }
    expect(results).toEqual([]);
    loop.advance(3.5);
    expect(results).toEqual([false]);
  });

  it('the mash bar drains 0.12 per second', () => {
    const { qte, loop } = setup();
    qte.start('mash', { action: 'attack', presses: 4 }, () => {});
    qte.press('attack');
    expect(qte.fill).toBeCloseTo(0.25, 5);
    loop.advance(1);
    expect(qte.fill).toBeCloseTo(0.13, 2);
  });

  it('a press with the wrong key fails at once', () => {
    const { qte, results, done } = setup();
    qte.start('press', { action: 'interact' }, done);
    qte.press('jump');
    expect(results).toEqual([false]);
  });

  it('a sequence of 4 keys in order succeeds', () => {
    const { qte, loop, results, done } = setup();
    const keys = ['dodge', 'jump', 'attack', 'block'] as const;
    qte.start('sequence', { actions: [...keys], time: 1.3 }, done);
    for (const k of keys) { expect(qte.step).toBe(keys.indexOf(k)); qte.press(k); loop.advance(0.5); }
    expect(results).toEqual([true]);
  });

  it('slows time to 0.25 while active and restores it after', () => {
    const { qte, loop, bus } = setup();
    const ends: boolean[] = [];
    bus.on('qte_end', (ok) => ends.push(ok));
    qte.start('press', { action: 'interact' }, () => {});
    expect(loop.timeScale).toBe(0.25);
    qte.press('interact');
    expect(loop.timeScale).toBe(1);
    expect(ends).toEqual([true]);
  });

  it('a paused loop freezes the timer', () => {
    const { qte, loop } = setup();
    qte.start('press', { action: 'interact' }, () => {});
    loop.advance(0.5);
    const t = qte.t;
    loop.paused = true;
    loop.advance(5);
    loop.frame(1);
    expect(qte.t).toBe(t);
    expect(qte.active).toBe(true);
  });

  it('cancel() ends it without calling done', () => {
    const { qte, loop, results, done } = setup();
    qte.start('mash', { action: 'attack' }, done);
    qte.cancel();
    loop.advance(5);
    expect(results).toEqual([]);
    expect(qte.active).toBe(false);
    expect(loop.timeScale).toBe(1);
  });
});
