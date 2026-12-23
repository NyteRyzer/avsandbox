// Actors past this distance from the camera stop casting shadows: their
// shadows are a few pixels there, and each caster costs a draw per cascade.
import type { V3 } from '../world/layout';

export const ACTOR_SHADOW_RANGE = 30;

export function castsShadow(at: V3, cam: V3): boolean {
  const dx = at.x - cam.x, dy = at.y - cam.y, dz = at.z - cam.z;
  return dx * dx + dy * dy + dz * dz < ACTOR_SHADOW_RANGE * ACTOR_SHADOW_RANGE;
}
