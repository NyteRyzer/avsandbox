import { expect, test } from 'vitest';
import { Loop } from '../src/core/loop';

const make = () => {
  const c = { steps: 0, logic: 0, real: 0, renders: 0 };
  const loop = new Loop((dt) => { c.steps++; c.logic += dt; }, () => { c.renders++; });
  loop.realStep = (dt) => { c.real += dt; };
  return { loop, c };
};

test('a huge frame (hidden tab) runs at most 6 steps', () => {
  const { loop, c } = make();
  loop.frame(5);
  expect(c.steps).toBe(6);
});

test('one 60 Hz frame is one step', () => {
  const { loop, c } = make();
  loop.frame(1 / 60);
  expect(c.steps).toBe(1);
  expect(c.renders).toBe(1);
});

test('paused: no logic and no real-time steps', () => {
  const { loop, c } = make();
  loop.paused = true;
  loop.frame(1);
  expect(c.steps).toBe(0);
  expect(c.real).toBe(0);
});

test('time scale slows logic but not real time', () => {
  const { loop, c } = make();
  loop.timeScale = 0.25;
  for (let i = 0; i < 4; i++) loop.frame(1 / 60);
  expect(c.logic).toBeCloseTo(1 / 60, 5);
  expect(c.real).toBeCloseTo(4 / 60, 5);
});

test('advance runs steps without rendering', () => {
  const { loop, c } = make();
  loop.advance(1);
  expect(c.steps).toBe(60);
  expect(c.renders).toBe(0);
  expect(c.real).toBeCloseTo(1, 5);
});

test('scales from several sources multiply', () => {
  const { loop } = make();
  loop.setScale('qte', 0.25);
  loop.setScale('kit', 0.5);
  expect(loop.timeScale).toBeCloseTo(0.125);
  loop.setScale('qte', 1);
  expect(loop.timeScale).toBeCloseTo(0.5);
});
