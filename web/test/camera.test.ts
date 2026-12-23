import { afterEach, describe, expect, it } from 'vitest';
import * as pc from 'playcanvas';
import { CameraRig } from '../src/actors/camera';
import { CollisionWorld } from '../src/world/collision';

// A stand-in document: pointer lock requests answer through its listeners.
function fakeDocument() {
  const listeners = new Map<string, Set<() => void>>();
  const doc = {
    pointerLockElement: null as unknown,
    addEventListener: (t: string, f: () => void) => { if (!listeners.has(t)) listeners.set(t, new Set()); listeners.get(t)!.add(f); },
    removeEventListener: (t: string, f: () => void) => { listeners.get(t)?.delete(f); },
    fire: (t: string) => { for (const f of [...(listeners.get(t) ?? [])]) f(); },
    count: (t: string) => listeners.get(t)?.size ?? 0,
  };
  return doc;
}

describe('CameraRig pointer lock', () => {
  const g = globalThis as unknown as { document?: unknown };
  afterEach(() => { delete g.document; });

  it('one refusal does not latch drag-look: the next click retries and a granted lock clears it', () => {
    const doc = fakeDocument();
    g.document = doc;
    const world = new CollisionWorld([], { x0: -10, z0: -10, x1: 10, z1: 10 });
    const canvas0 = { getContext: () => null, addEventListener: () => {}, removeEventListener: () => {}, style: {} } as unknown as HTMLCanvasElement;
    const app = new pc.AppBase(canvas0);
    app.init({ graphicsDevice: new pc.NullGraphicsDevice(canvas0), componentSystems: [pc.CameraComponentSystem], resourceHandlers: [] } as unknown as pc.AppOptions);
    const cam = new CameraRig(app as pc.Application, world);
    let asks = 0;
    const canvas = { requestPointerLock: () => { asks++; } } as unknown as HTMLCanvasElement;
    cam.requestLock(canvas);
    doc.fire('pointerlockerror');
    expect(cam.dragFallback).toBe(true);
    cam.requestLock(canvas);
    expect(asks).toBe(2);
    doc.pointerLockElement = canvas;
    doc.fire('pointerlockchange');
    expect(cam.dragFallback).toBe(false);
    // Neither request leaves a listener behind to trip a later refusal.
    expect(doc.count('pointerlockerror')).toBe(0);
    expect(doc.count('pointerlockchange')).toBe(0);
  });
});
