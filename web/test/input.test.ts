import { expect, test } from 'vitest';
import { Input } from '../src/core/input';

test('pressed is true for one frame', () => {
  const i = new Input();
  i.inject('attack', true);
  expect(i.pressed('attack')).toBe(true);
  expect(i.down('attack')).toBe(true);
  i.endFrame();
  expect(i.pressed('attack')).toBe(false);
  expect(i.down('attack')).toBe(true);
});

test('keys map to actions', () => {
  const i = new Input();
  i.key('KeyW', true);
  i.key('ShiftLeft', true);
  i.key('KeyG', true);
  expect(i.down('move_forward')).toBe(true);
  expect(i.down('sprint')).toBe(true);
  expect(i.pressed('interact')).toBe(true);
  i.mouseButton(0, true);
  i.mouseButton(2, true);
  expect(i.pressed('attack')).toBe(true);
  expect(i.pressed('secondary')).toBe(true);
});

test('blur clears held keys', () => {
  const i = new Input();
  i.key('KeyW', true);
  i.blur();
  expect(i.down('move_forward')).toBe(false);
});

test('a key held by two bindings stays down until both release', () => {
  const i = new Input();
  i.key('KeyW', true);
  i.key('ArrowUp', true);
  i.key('KeyW', false);
  expect(i.down('move_forward')).toBe(true);
});

test('mouse delta accumulates and resets each frame', () => {
  const i = new Input();
  i.mouseMove(3, -2);
  i.mouseMove(1, 1);
  expect(i.mouseDelta()).toEqual({ x: 4, y: -1 });
  i.endFrame();
  expect(i.mouseDelta()).toEqual({ x: 0, y: 0 });
});
