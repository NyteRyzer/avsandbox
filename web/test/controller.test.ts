import { describe, expect, it } from 'vitest';
import { Controller, type MoveInput, type ControllerEvent } from '../src/actors/controller';
import { CollisionWorld, type AABB } from '../src/world/collision';
import { LAND, STAR_CENTER, nearestRoadPoint } from '../src/world/layout';

const DT = 1 / 60;
const box = (x0: number, y0: number, z0: number, x1: number, y1: number, z1: number): AABB => ({ min: { x: x0, y: y0, z: z0 }, max: { x: x1, y: y1, z: z1 } });
// Flat floor, a 2 m wall (face at x = 10), a 10 m wall (face at x = -10), a 3 m platform (x 30..40).
const BOXES = [box(10, 0, -20, 12, 2, 20), box(-12, 0, -20, -10, 10, 20), box(30, 0, -5, 40, 3, 5)];
const world = () => new CollisionWorld(BOXES, { x0: -500, z0: -500, x1: 500, z1: 500 });

const input = (o: Partial<MoveInput> = {}): MoveInput => ({
  move: { x: 0, y: 0, z: 0 }, jump: false, jumpHeld: false, sprint: false, descend: false, dodge: false, ...o,
});
const fwd = { x: 0, y: 0, z: 1 };
const flat = (c: Controller) => Math.hypot(c.vel.x, c.vel.z);

function run(c: Controller, seconds: number, inp: MoveInput | ((t: number) => MoveInput), events: ControllerEvent[] = []): ControllerEvent[] {
  const n = Math.round(seconds / DT);
  for (let i = 0; i < n; i++) events.push(...c.step(DT, typeof inp === 'function' ? inp(i * DT) : inp));
  return events;
}
function settled(c: Controller) {
  run(c, 0.2, input());
  expect(c.grounded).toBe(true);
}

describe('Controller', () => {
  it('walks at 6.5 m/s', () => {
    const c = new Controller(world(), 'run', 1);
    settled(c);
    run(c, 2, input({ move: fwd }));
    expect(flat(c)).toBeCloseTo(6.5, 1);
  });

  it('sprints at 11.375', () => {
    const c = new Controller(world(), 'run', 1);
    settled(c);
    run(c, 1.0, input({ move: fwd, sprint: true }));
    expect(Math.abs(flat(c) - 11.375)).toBeLessThan(0.1);
  });

  it('momentum reaches 1.35× after 3.7 s', () => {
    const c = new Controller(world(), 'run', 1);
    settled(c);
    run(c, 4.5, input({ move: fwd, sprint: true }));
    expect(Math.abs(flat(c) - 11.375 * 1.35)).toBeLessThan(0.15);
  });

  it('jump apex ≈ 8.5²/(2·24)', () => {
    const c = new Controller(world(), 'run', 1);
    settled(c);
    const events = c.step(DT, input({ jump: true, jumpHeld: true }));
    expect(events).toContain('jump');
    let top = c.pos.y;
    for (let i = 0; i < 90; i++) { c.step(DT, input({ jumpHeld: true })); top = Math.max(top, c.pos.y); }
    expect(Math.abs(top - (8.5 * 8.5) / 48)).toBeLessThan(0.05);
  });

  it('coyote jump 0.1 s after leaving a ledge', () => {
    const c = new Controller(world(), 'run', 1, false);
    c.pos = { x: 39, y: 3, z: 0 };
    settled(c);
    let t = 0;
    while (c.grounded && t < 2) { c.step(DT, input({ move: { x: 1, y: 0, z: 0 } })); t += DT; }
    expect(c.grounded).toBe(false);
    run(c, 0.1, input({ move: { x: 1, y: 0, z: 0 } }));
    const ev = c.step(DT, input({ jump: true }));
    expect(ev).toContain('jump');
    expect(c.vel.y).toBeGreaterThan(8);
  });

  it('buffered jump 0.1 s before landing', () => {
    const c = new Controller(world(), 'run', 1, false);
    c.pos = { x: 0, y: 0.48, z: 0 }; // lands 0.2 s after release
    run(c, 0.1, input());
    expect(c.grounded).toBe(false);
    const events = run(c, 0.25, (t) => input({ jump: t === 0 }));
    expect(events).toContain('jump');
    expect(c.pos.y).toBeGreaterThan(0.5);
  });

  it('double jump once only', () => {
    const c = new Controller(world(), 'run', 1);
    settled(c);
    c.step(DT, input({ jump: true }));
    run(c, 0.3, input());
    const first = c.step(DT, input({ jump: true }));
    expect(first).toContain('double_jump');
    expect(c.vel.y).toBeCloseTo(8.5 * 0.95 - 24 * DT, 2); // end-of-step speed, after one tick of gravity
    run(c, 0.2, input());
    const vy = c.vel.y;
    const second = c.step(DT, input({ jump: true }));
    expect(second).not.toContain('double_jump');
    expect(c.vel.y).toBeLessThan(vy);
  });

  it('wall kick pushes away from the wall', () => {
    const c = new Controller(world(), 'run', 1);
    c.pos = { x: -9.6, y: 3, z: 0 };
    c.step(DT, input({ move: { x: -1, y: 0, z: 0 } }));
    const ev = c.step(DT, input({ move: { x: -1, y: 0, z: 0 }, jump: true }));
    expect(ev).toContain('wall_kick');
    expect(c.vel.x).toBeGreaterThan(5);
    expect(c.vel.y).toBeGreaterThan(8.5);
  });

  it('wall run holds height for ≤1.3 s', () => {
    const c = new Controller(world(), 'run', 1);
    c.pos = { x: -9.6, y: 2, z: -18 };
    c.vel = { x: 0, y: 0, z: 11 };
    const along = { x: -0.3, y: 0, z: 0.954 };
    const y0 = c.pos.y;
    let maxRun = 0, ranAt12 = 0, sawRun = false;
    run(c, 2.5, (t) => {
      if (c.state === 'wallrun') sawRun = true;
      maxRun = Math.max(maxRun, c.wallRunT);
      if (Math.abs(t - 1.2) < DT / 2) ranAt12 = c.pos.y;
      return input({ move: along, sprint: true });
    });
    expect(sawRun).toBe(true);
    expect(maxRun).toBeLessThanOrEqual(1.3 + 1e-6);
    expect(ranAt12).toBeGreaterThan(y0);
    expect(c.pos.y).toBeLessThan(y0); // it ends and you drop
  });

  it('mantles a 2 m wall, not a 10 m wall', () => {
    const low = new Controller(world(), 'run', 1);
    low.pos = { x: 9.2, y: 0, z: 0 };
    settled(low);
    const ev = run(low, 0.6, (t) => input({ move: { x: 1, y: 0, z: 0 }, jump: t === 0 }));
    expect(ev).toContain('mantle');
    expect(low.pos.y).toBeCloseTo(2, 1);
    expect(low.pos.x).toBeGreaterThan(10);

    const high = new Controller(world(), 'run', 1);
    high.pos = { x: -9.2, y: 0, z: 0 };
    settled(high);
    const ev2 = run(high, 1.2, (t) => input({ move: { x: -1, y: 0, z: 0 }, jump: t === 0 }));
    expect(ev2).not.toContain('mantle');
    expect(high.pos.y).toBeLessThan(2);
  });

  it('slide needs >8 m/s', () => {
    const fast = new Controller(world(), 'run', 1);
    settled(fast);
    run(fast, 1, input({ move: fwd, sprint: true }));
    const ev = fast.step(DT, input({ move: fwd, sprint: true, descend: true }));
    expect(ev).toContain('slide');
    expect(fast.state).toBe('slide');
    expect(flat(fast)).toBeGreaterThanOrEqual(15.5);

    const slow = new Controller(world(), 'run', 1);
    settled(slow);
    run(slow, 1, input({ move: fwd }));
    const ev2 = slow.step(DT, input({ move: fwd, sprint: true, descend: true }));
    expect(ev2).not.toContain('slide');
  });

  it('dodge gives 0.3 s invuln', () => {
    const c = new Controller(world(), 'run', 1);
    settled(c);
    const ev = c.step(DT, input({ dodge: true }));
    expect(ev).toContain('dodge');
    expect(c.invulnT).toBeGreaterThan(0.28);
    run(c, 0.25, input());
    expect(c.invulnT).toBeGreaterThan(0);
    run(c, 0.07, input());
    expect(c.invulnT).toBe(0);
    expect(c.step(DT, input({ dodge: true }))).not.toContain('dodge'); // still recovering (0.55 s)
  });

  it('flash sprint 62', () => {
    const c = new Controller(world(), 'speed', 1);
    settled(c);
    run(c, 2, input({ move: fwd, sprint: true }));
    expect(Math.abs(flat(c) - 62)).toBeLessThan(0.5);
  });

  it('unstuck from inside a box', () => {
    // Two boxes sharing a face: pushing out of one lands you in the other.
    const w = new CollisionWorld([box(-1425, 0, -530, -1415, 20, -520), box(-1415, 0, -530, -1405, 20, -520)]);
    const c = new Controller(w, 'run', 1);
    const start = { x: -1415.1, y: 0, z: -525 };
    c.pos = { ...start };
    const ev = run(c, 0.1, input());
    expect(ev).toContain('respawn');
    expect(w.insideBox(c.pos)).toBeNull();
    const road = nearestRoadPoint(start);
    expect(Math.hypot(c.pos.x - road.x, c.pos.z - road.z)).toBeLessThan(1);
  });

  it('fall in sea → road', () => {
    const w = new CollisionWorld([]);
    const c = new Controller(w, 'run', 1);
    c.pos = { x: STAR_CENTER.x + LAND + 20, y: 1, z: STAR_CENTER.z };
    const ev = run(c, 1.5, input());
    expect(ev).toContain('respawn');
    expect(w.isWater(c.pos.x, c.pos.z)).toBe(false);
    expect(c.pos.y).toBeGreaterThanOrEqual(0);
  });
});
