import { describe, expect, it } from 'vitest';
import { ACTOR_SHADOW_RANGE, castsShadow } from '../src/actors/shadowLod';

describe('actor shadow LOD', () => {
  it('casts within range of the camera and not beyond', () => {
    const cam = { x: 0, y: 2, z: 0 };
    expect(ACTOR_SHADOW_RANGE).toBe(30);
    expect(castsShadow({ x: 0, y: 0, z: -20 }, cam)).toBe(true);
    expect(castsShadow({ x: 0, y: 0, z: -31 }, cam)).toBe(false);
    expect(castsShadow({ x: 22, y: 0, z: -22 }, cam)).toBe(false);
  });
});
