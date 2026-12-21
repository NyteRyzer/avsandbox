// ?view=lineup: the slice's eight characters in a row on the street in front of
// SCPD, for checking costumes, gear and walk cycles (e2e/lineup.mjs).
import type * as pc from 'playcanvas';
import { Game } from '../game';
import { getCharacter } from '../core/roster';
import { civilianDef, shadowDemonDef } from '../core/npcs';
import { landmark } from '../world/layout';
import { mulberry32 } from '../core/rng';

export async function lineupView(app: pc.Application, canvas: HTMLCanvasElement): Promise<void> {
  const game = new Game(app, canvas, { test: true });
  const scpd = landmark(game.layout, 'SCPD')!.pos;
  const z0 = scpd.z - 6;
  const ids = ['green_arrow', 'spartan', 'black_canary', 'speedy', 'flash', 'malcolm_merlyn', 'shadow_demon', 'civilian'];
  const x0 = scpd.x - ((ids.length - 1) * 1.7) / 2;
  game.start('sandbox', 'green_arrow');
  game.teleport({ x: x0, y: 0, z: z0 });
  const actors = [game.player];
  for (let i = 1; i < ids.length; i++) {
    const id = ids[i];
    const def = id === 'shadow_demon' ? shadowDemonDef() : id === 'civilian' ? civilianDef(mulberry32(5), 1) : getCharacter(id);
    actors.push(game.spawnActor(def, { x: x0 + i * 1.7, y: 0, z: z0 }));
  }
  for (const a of actors) a.ctrl.facing = { x: 0, y: 0, z: -1 };
  game.freeCamera = true;
  await game.whenLoaded();
  const cam = game.camera.entity;
  (window as unknown as Record<string, unknown>).__lineup = {
    ready: true,
    row: actors.map((a) => ({ id: a.def.id, x: a.pos.x, z: a.pos.z })),
    camera(x: number, y: number, z: number, tx: number, ty: number, tz: number) { cam.setPosition(x, y, z); cam.lookAt(tx, ty, tz); },
    walk(on: boolean) { for (const a of actors) a.ctrl.vel = on ? { x: 0, y: 0, z: -1.8 } : { x: 0, y: 0, z: 0 }; },
    pose(name: string, dur: number) { for (const a of actors) game.views.get(a)?.play(name as never, dur); },
  };
}
