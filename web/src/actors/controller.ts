// Kinematic character movement and free-running, ported from
// scripts/actors/actor.gd (_move_body, _try_mantle and the parkour branches).
// Pure logic: no engine imports. Characters are vertical cylinders resolved
// against the static CollisionWorld.
import type { CollisionWorld } from '../world/collision';
import { nearestRoadPoint, type V3 } from '../world/layout';

export type Movement = 'run' | 'speed' | 'grapple';
export type MoveInput = { move: V3; jump: boolean; jumpHeld: boolean; sprint: boolean; descend: boolean; dodge: boolean };
export type ControllerEvent = 'jump' | 'double_jump' | 'wall_kick' | 'wall_run' | 'mantle' | 'slide' | 'dodge' | 'land' | 'respawn';
export type ControllerState = 'ground' | 'air' | 'slide' | 'mantle' | 'wallrun' | 'dodge';

export const GRAVITY = 24;
export const RADIUS = 0.4;
export const HEIGHT = 1.8;
const ACCEL_GROUND = 14;
const ACCEL_AIR = 4;
const COYOTE = 0.12;
const JUMP_BUFFER = 0.15;
const WALL_RUN_MAX = 1.3;
const MANTLE_TIME = 0.35;
const DODGE_TIME = 0.55;
const DODGE_INVULN = 0.3;
const SLIDE_TIME = 0.75;
const GROUND_PROBE = -2; // a small downward speed while grounded keeps contact with the floor

const clamp = (v: number, a: number, b: number) => Math.max(a, Math.min(b, v));
const lerp = (a: number, b: number, t: number) => a + (b - a) * t;

export class Controller {
  pos: V3 = { x: 0, y: 0, z: 0 };
  vel: V3 = { x: 0, y: 0, z: 0 };
  grounded = false;
  /** Unit horizontal direction the body faces. */
  facing: V3 = { x: 0, y: 0, z: -1 };
  state: ControllerState = 'air';

  dodgeT = 0;
  invulnT = 0;
  slideT = 0;
  /** −1 when not mantling, else seconds into the climb. */
  mantleT = -1;
  wallRunT = 0;
  airJumps = 0;

  /** Grapple: pulled toward this point at 42 m/s; `pullLedge` climbs onto it on arrival. */
  pullTo: V3 | null = null;
  pullLedge = false;

  private sprintTime = 0;
  private coyote = 0;
  private jumpBuffer = 0;
  private descendWas = false;
  private stuckSteps = 0;
  private mantleFrom: V3 = { x: 0, y: 0, z: 0 };
  private mantleTo: V3 = { x: 0, y: 0, z: 0 };

  constructor(readonly world: CollisionWorld, readonly movement: Movement, readonly speedMult = 1, readonly parkour = true) {}

  /** Yaw in radians for a model facing −Z at yaw 0. */
  get yaw(): number { return Math.atan2(-this.facing.x, -this.facing.z); }

  step(dt: number, inp: MoveInput): ControllerEvent[] {
    const ev: ControllerEvent[] = [];
    const wasGrounded = this.grounded;
    let base = 6.5 * this.speedMult;
    let sprint = base * 1.75;
    let jump = 8.5;
    if (this.movement === 'speed') { base = 8; sprint = 62 * this.speedMult; jump = 10; }
    else if (this.movement === 'grapple') jump = 9.5;

    const moveLen = Math.hypot(inp.move.x, inp.move.z);
    if (inp.sprint && this.grounded && moveLen > 0.5 && this.movement !== 'speed') this.sprintTime += dt;
    else if (this.grounded) this.sprintTime = 0;
    sprint *= 1 + clamp((this.sprintTime - 1.2) / 2.5, 0, 1) * 0.35;
    const target = inp.sprint ? sprint : base;

    this.dodgeT = Math.max(0, this.dodgeT - dt);
    this.invulnT = Math.max(0, this.invulnT - dt);
    if (inp.dodge && this.dodgeT <= 0 && this.mantleT < 0) {
      let d = { x: inp.move.x, z: inp.move.z };
      if (Math.hypot(d.x, d.z) < 0.2) d = { x: -this.facing.x, z: -this.facing.z };
      const l = Math.hypot(d.x, d.z) || 1;
      const sp = this.movement === 'speed' ? 45 : 22;
      this.dodgeT = DODGE_TIME;
      this.invulnT = Math.max(this.invulnT, DODGE_INVULN);
      this.vel = { x: (d.x / l) * sp, y: this.grounded ? 2 : this.vel.y, z: (d.z / l) * sp };
      ev.push('dodge');
    }

    let wallRunning = false;
    if (this.pullTo && this.mantleT < 0) {
      const t = this.pullTo;
      const dx = t.x - this.pos.x, dy = t.y - this.pos.y, dz = t.z - this.pos.z;
      const d = Math.hypot(dx, dy, dz);
      if (d < 2.2 || inp.jump) {
        if (this.pullLedge && !inp.jump) {
          this.mantleFrom = { ...this.pos };
          this.mantleTo = { x: t.x, y: t.y + 0.05, z: t.z };
          this.mantleT = 0;
          ev.push('mantle');
        } else this.vel = { x: this.vel.x * 0.3, y: 9, z: this.vel.z * 0.3 };
        this.pullTo = null;
      } else {
        this.vel = { x: (dx / d) * 42, y: (dy / d) * 42, z: (dz / d) * 42 };
        const res = this.world.sweepCapsule(this.pos, RADIUS, HEIGHT, { x: this.vel.x * dt, y: this.vel.y * dt, z: this.vel.z * dt });
        this.pos = res.pos;
        this.grounded = false;
      }
    } else if (this.mantleT >= 0) {
      this.stepMantle(dt);
    } else {
      const parkour = this.parkour;
      let desired = { x: inp.move.x * target, z: inp.move.z * target };
      let accel = this.grounded ? ACCEL_GROUND : ACCEL_AIR;
      if (this.grounded) { this.airJumps = parkour ? 1 : 0; this.wallRunT = 0; }

      const descendPressed = inp.descend && !this.descendWas;
      this.descendWas = inp.descend;
      const flatSpeed = Math.hypot(this.vel.x, this.vel.z);
      if (parkour && this.slideT <= 0 && descendPressed && this.grounded && inp.sprint && flatSpeed > 8 && this.movement !== 'speed') {
        const s = Math.max(flatSpeed * 1.3, 16);
        this.vel.x = (this.vel.x / flatSpeed) * s;
        this.vel.z = (this.vel.z / flatSpeed) * s;
        this.slideT = SLIDE_TIME;
        ev.push('slide');
      }
      if (this.slideT > 0) {
        this.slideT = Math.max(0, this.slideT - dt);
        desired = { x: this.vel.x * 0.97, z: this.vel.z * 0.97 };
        accel = 1.5;
        if (inp.jump && this.grounded) this.slideT = 0; // jumping out keeps the speed
      }

      const wallN = this.grounded ? null : this.wallNormal();
      // Ledges: jump at a wall, or reach for one in mid-air.
      if (parkour && moveLen > 0.5 && ((inp.jump && this.grounded) || (!this.grounded && wallN && this.vel.y < 6))) {
        if (this.tryMantle(inp.move, this.grounded ? 3.2 : 2.4)) {
          ev.push('mantle');
          this.finish(ev, wasGrounded);
          return ev;
        }
      }

      const k = clamp(accel * dt, 0, 1);
      this.vel.x = lerp(this.vel.x, desired.x, k);
      this.vel.z = lerp(this.vel.z, desired.z, k);

      if (inp.jump) this.jumpBuffer = JUMP_BUFFER;
      this.coyote = this.grounded ? COYOTE : Math.max(0, this.coyote - dt);
      let gravity = !this.grounded;
      if (this.jumpBuffer > 0 && this.coyote > 0) {
        this.vel.y = jump;
        this.jumpBuffer = 0;
        this.coyote = 0;
        gravity = true;
        ev.push('jump');
      } else if (inp.jump && parkour && !this.grounded && wallN) {
        const hx = this.vel.x, hz = this.vel.z;
        this.vel = { x: wallN.x * 10 + hx * 0.4, y: jump * 1.05, z: wallN.z * 10 + hz * 0.4 };
        this.airJumps = 1;
        this.wallRunT = 0;
        this.jumpBuffer = 0;
        ev.push('wall_kick');
      } else if (inp.jump && parkour && !this.grounded && this.airJumps > 0) {
        this.airJumps--;
        this.vel.y = jump * 0.95;
        if (moveLen > 0.3) {
          const s = Math.max(Math.hypot(this.vel.x, this.vel.z), target) / moveLen;
          this.vel.x = inp.move.x * s;
          this.vel.z = inp.move.z * s;
        }
        this.jumpBuffer = 0;
        ev.push('double_jump');
      } else if (parkour && this.movement !== 'speed' && !this.grounded && inp.sprint && wallN
        && Math.hypot(this.vel.x, this.vel.z) > 6 && this.wallRunT < WALL_RUN_MAX) {
        if (this.wallRunT === 0) ev.push('wall_run');
        this.wallRunT = Math.min(WALL_RUN_MAX, this.wallRunT + dt);
        this.vel.y = lerp(3.5, -2, this.wallRunT / WALL_RUN_MAX);
        this.vel.x -= wallN.x * 2; // hug the wall
        this.vel.z -= wallN.z * 2;
        wallRunning = true;
        gravity = false;
      }
      this.jumpBuffer = Math.max(0, this.jumpBuffer - dt);

      // Integrate with the average vertical speed over the step: exact for constant gravity.
      const vy0 = gravity ? this.vel.y : (this.grounded && this.vel.y <= 0 ? GROUND_PROBE : this.vel.y);
      const vy1 = gravity ? vy0 - GRAVITY * dt : vy0;
      this.vel.y = vy1;
      const res = this.world.sweepCapsule(this.pos, RADIUS, HEIGHT, { x: this.vel.x * dt, y: ((vy0 + vy1) / 2) * dt, z: this.vel.z * dt });
      this.pos = res.pos;
      if (res.ceiling && this.vel.y > 0) this.vel.y = 0;
      this.grounded = res.grounded && this.vel.y <= 0.5;
      if (this.grounded && this.vel.y < 0) this.vel.y = 0;

      if (moveLen > 0.1) {
        const t = clamp(dt * 14, 0, 1);
        const fx = lerp(this.facing.x, inp.move.x / moveLen, t), fz = lerp(this.facing.z, inp.move.z / moveLen, t);
        const fl = Math.hypot(fx, fz);
        if (fl > 1e-4) this.facing = { x: fx / fl, y: 0, z: fz / fl };
      }
    }

    // Out of bounds: buried in a box, in the sea, or fallen through.
    if (this.world.insideBox(this.pos)) this.stuckSteps++;
    else this.stuckSteps = 0;
    const inSea = this.world.isWater(this.pos.x, this.pos.z) && this.pos.y < -0.4;
    if (this.stuckSteps >= 2 || inSea || this.pos.y < -3) {
      this.respawn(this.pos);
      ev.push('respawn');
    }

    this.state = this.pullTo ? 'air' : this.mantleT >= 0 ? 'mantle'
      : this.slideT > 0 ? 'slide'
        : wallRunning ? 'wallrun'
          : this.dodgeT > DODGE_TIME - DODGE_INVULN ? 'dodge'
            : this.grounded ? 'ground' : 'air';
    this.finish(ev, wasGrounded);
    return ev;
  }

  /** Puts the body on the road point nearest `p`, at rest. */
  respawn(p: V3): void {
    this.pos = nearestRoadPoint(p);
    this.vel = { x: 0, y: 0, z: 0 };
    this.mantleT = -1;
    this.slideT = 0;
    this.wallRunT = 0;
    this.stuckSteps = 0;
    this.pullTo = null;
    this.grounded = false;
  }

  private finish(ev: ControllerEvent[], wasGrounded: boolean): void {
    if (this.grounded && !wasGrounded && !ev.includes('respawn')) ev.push('land');
  }

  private stepMantle(dt: number): void {
    this.mantleT += dt;
    const k = clamp(this.mantleT / MANTLE_TIME, 0, 1);
    const upK = clamp(k * 1.7, 0, 1);
    const hk = k * k;
    const f = this.mantleFrom, t = this.mantleTo;
    this.pos = { x: lerp(f.x, t.x, hk), y: lerp(f.y, t.y, upK), z: lerp(f.z, t.z, hk) };
    this.vel = { x: 0, y: 0, z: 0 };
    if (k >= 1) {
      this.mantleT = -1;
      const dx = t.x - f.x, dz = t.z - f.z, l = Math.hypot(dx, dz);
      this.vel = l > 0.1 ? { x: (dx / l) * 4, y: 0, z: (dz / l) * 4 } : { x: 0, y: 0, z: 0 };
      this.airJumps = 1;
      this.grounded = true;
    }
  }

  /** Grab the top of a wall ahead (up to `reach` above the feet) if there's room to stand. */
  private tryMantle(move: V3, reach: number): boolean {
    const l = Math.hypot(move.x, move.z);
    if (l < 0.3) return false;
    const fwd = { x: move.x / l, y: 0, z: move.z / l };
    const from = { x: this.pos.x, y: this.pos.y + 0.9, z: this.pos.z };
    const wall = this.world.raycast(from, fwd, 1.1);
    if (!wall || !wall.box) return false;
    const probe = { x: wall.point.x + fwd.x * 0.45, z: wall.point.z + fwd.z * 0.45 };
    const topFrom = { x: probe.x, y: this.pos.y + reach + 0.4, z: probe.z };
    const top = this.world.raycast(topFrom, { x: 0, y: -1, z: 0 }, reach + 0.1);
    if (!top || top.normal.y < 0.7) return false;
    const h = top.point.y - this.pos.y;
    if (h < 0.55 || h > reach) return false;
    const head = this.world.raycast({ x: top.point.x, y: top.point.y + 0.2, z: top.point.z }, { x: 0, y: 1, z: 0 }, 1.7);
    if (head) return false;
    this.mantleFrom = { ...this.pos };
    this.mantleTo = { x: top.point.x + fwd.x * 0.35, y: top.point.y + 0.05, z: top.point.z + fwd.z * 0.35 };
    this.mantleT = 0;
    this.vel = { x: 0, y: 0, z: 0 };
    return true;
  }

  /** Outward normal of a wall touching the body's side, if any. */
  private wallNormal(): V3 | null {
    const r = RADIUS + 0.08;
    let best: V3 | null = null, bestD = Infinity;
    for (const i of this.world.near(this.pos.x, this.pos.z, r)) {
      const b = this.world.boxes[i];
      if (this.pos.y + 0.3 >= b.max.y || this.pos.y + HEIGHT - 0.2 <= b.min.y) continue;
      const cx = clamp(this.pos.x, b.min.x, b.max.x), cz = clamp(this.pos.z, b.min.z, b.max.z);
      const dx = this.pos.x - cx, dz = this.pos.z - cz;
      const d = Math.hypot(dx, dz);
      if (d > r || d < 1e-6 || d >= bestD) continue;
      bestD = d;
      best = { x: dx / d, y: 0, z: dz / d };
    }
    return best;
  }
}
