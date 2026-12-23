// Third-person orbit camera: 4.5 m behind and 1.6 m up, pulled in when a wall
// is in the way. Mouse-look uses pointer lock; where the host page denies it
// (an Artifact iframe may), it falls back to looking while a button is held.
import * as pc from 'playcanvas';
import type { CollisionWorld } from '../world/collision';
import type { V3 } from '../world/layout';

const DIST = 4.5;
const UP = 1.6;
const SENS = 0.15; // degrees per pixel
const PITCH_MIN = -60, PITCH_MAX = 70;

export class CameraRig {
  yaw = 0;      // degrees, 0 looks along −Z
  pitch = -12;  // degrees, positive looks up
  readonly entity: pc.Entity;
  /** True while pointer lock is being refused; mouse-look then needs a held button. */
  dragFallback = false;
  private dragging = false;
  private dist = DIST;
  private pending: (() => void) | null = null;

  constructor(app: pc.Application, private readonly world: CollisionWorld) {
    this.entity = new pc.Entity('camera');
    this.entity.addComponent('camera', { fov: 62, nearClip: 0.1, farClip: 2000 });
    app.root.addChild(this.entity);
  }

  get locked(): boolean { return typeof document !== 'undefined' && document.pointerLockElement != null; }

  /**
   * Requests pointer lock. A refusal switches to drag-look, but only until a
   * later request succeeds: a browser that refuses a quick re-lock after Esc
   * must not leave the session on drag-look. Every click asks again.
   */
  requestLock(canvas: HTMLCanvasElement): void {
    if (this.locked || this.pending) return;
    const done = () => {
      document.removeEventListener('pointerlockerror', deny);
      document.removeEventListener('pointerlockchange', change);
      this.pending = null;
    };
    const deny = () => { done(); this.dragFallback = true; };
    const change = () => { if (this.locked) { done(); this.dragFallback = false; } };
    this.pending = done;
    document.addEventListener('pointerlockerror', deny);
    document.addEventListener('pointerlockchange', change);
    try {
      const r = canvas.requestPointerLock() as unknown;
      if (r instanceof Promise) r.catch(deny);
    } catch {
      deny();
    }
  }

  setDragging(on: boolean): void { this.dragging = on; }

  /** Applies a mouse movement if mouse-look is active (locked, or dragging in fallback). */
  look(dx: number, dy: number): void {
    if (!this.locked && !(this.dragFallback && this.dragging)) return;
    this.aim(this.yaw - dx * SENS, this.pitch - dy * SENS);
  }

  aim(yaw: number, pitch: number): void {
    this.yaw = ((yaw % 360) + 360) % 360;
    this.pitch = Math.max(PITCH_MIN, Math.min(PITCH_MAX, pitch));
  }

  /** WASD basis on the ground plane: forward and right for the current yaw. */
  yawBasis(): { forward: V3; right: V3 } {
    const r = (this.yaw * Math.PI) / 180;
    return { forward: { x: -Math.sin(r), y: 0, z: -Math.cos(r) }, right: { x: Math.cos(r), y: 0, z: -Math.sin(r) } };
  }

  /** Unit direction the lens looks along. */
  lookDir(): V3 {
    const yr = (this.yaw * Math.PI) / 180, pr = (this.pitch * Math.PI) / 180;
    return { x: -Math.sin(yr) * Math.cos(pr), y: Math.sin(pr), z: -Math.cos(yr) * Math.cos(pr) };
  }

  /** Places the camera behind `target` (the feet), pulled in by obstacles. */
  follow(target: V3, dt: number, snap = false): void {
    const yr = (this.yaw * Math.PI) / 180, pr = (this.pitch * Math.PI) / 180;
    const dir = { x: -Math.sin(yr) * Math.cos(pr), y: Math.sin(pr), z: -Math.cos(yr) * Math.cos(pr) };
    const pivot = { x: target.x, y: target.y + UP, z: target.z };
    const back = { x: -dir.x, y: -dir.y, z: -dir.z };
    const hit = this.world.raycast(pivot, back, DIST + 0.3);
    let want = DIST;
    if (hit) want = Math.max(0.6, hit.dist - 0.3);
    // Street level: don't dip the lens below the road.
    if (pivot.y + back.y * want < 0.25 && back.y < 0) want = Math.min(want, (pivot.y - 0.25) / -back.y);
    this.dist = snap || want < this.dist ? want : this.dist + (want - this.dist) * Math.min(1, dt * 6);
    this.entity.setPosition(pivot.x + back.x * this.dist, pivot.y + back.y * this.dist, pivot.z + back.z * this.dist);
    this.entity.setEulerAngles(this.pitch, this.yaw, 0);
  }
}
