import { expect, test } from 'vitest';
import { all, getCharacter, isUnlocked } from '../src/core/roster';
import { Save } from '../src/core/save';
import { mulberry32 } from '../src/core/rng';
import { Bus } from '../src/core/events';

test('roster facts', () => {
  expect(getCharacter('green_arrow').primary.damage).toBe(24);
  expect(all()).toHaveLength(155);
  expect(() => getCharacter('nobody')).toThrow();
});

test('unlocks: sandbox frees everyone, story needs the unlock', () => {
  const s = Save.open(null);
  expect(isUnlocked(s, 'flash')).toBe(false);
  expect(isUnlocked(s, 'green_arrow')).toBe(true);
  s.data.mode = 'sandbox';
  expect(isUnlocked(s, 'flash')).toBe(true);
});

test('rng is seeded', () => {
  const a = mulberry32(1987), b = mulberry32(1987);
  for (let i = 0; i < 5; i++) expect(a()).toBe(b());
  expect(a()).toBeGreaterThanOrEqual(0);
});

test('bus delivers and unsubscribes', () => {
  const bus = new Bus<{ hit: number }>();
  let got = 0;
  const f = (n: number) => { got += n; };
  bus.on('hit', f);
  bus.emit('hit', 2);
  bus.off('hit', f);
  bus.emit('hit', 5);
  expect(got).toBe(2);
});
