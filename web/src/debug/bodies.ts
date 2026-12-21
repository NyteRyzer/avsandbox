// ?view=bodies: the three base bodies side by side, each playing a locomotion
// clip, with a checker on the costume UVs and the model's texture as detail.
import * as pc from 'playcanvas';
import { applyPose, instantiate, loadBody, locomotionClips, poseFromClip, type BodyKind, type LocoClip } from '../actors/body';

function checker(app: pc.Application): pc.Texture {
  const c = document.createElement('canvas');
  c.width = 1024; c.height = 512;
  const g = c.getContext('2d')!;
  for (let y = 0; y < 16; y++) for (let x = 0; x < 32; x++) {
    g.fillStyle = (x + y) % 2 ? '#c03030' : '#e8e8e8';
    if (x >= 16) g.fillStyle = (x + y) % 2 ? '#3050c0' : '#e8e8e8';
    g.fillRect(x * 32, y * 32, 32, 32);
  }
  const t = new pc.Texture(app.graphicsDevice, { width: 1024, height: 512 });
  t.setSource(c);
  return t;
}

export async function bodiesView(app: pc.Application): Promise<void> {
  const cam = new pc.Entity('cam');
  cam.addComponent('camera', { clearColor: new pc.Color(0.2, 0.22, 0.26) });
  cam.setPosition(0, 1.2, 5.5);
  cam.lookAt(0, 0.95, 0);
  app.root.addChild(cam);
  const sun = new pc.Entity('sun');
  sun.addComponent('light', { type: 'directional', intensity: 1.2 });
  sun.setEulerAngles(40, 30, 0);
  app.root.addChild(sun);
  app.scene.ambientLight = new pc.Color(0.35, 0.35, 0.4);
  const tex = checker(app);
  const { clips } = await locomotionClips();
  const kinds: [BodyKind, LocoClip][] = [['male', 'walk'], ['female', 'idle'], ['soldier', 'run']];
  const bodies = await Promise.all(kinds.map(async ([k, clip], i) => {
    const b = instantiate(app, await loadBody(app, k), {});
    b.entity.setPosition((i - 1) * 1.4, 0, 0);
    for (const mi of b.meshInstances) {
      const m = new pc.StandardMaterial();
      m.diffuseMap = tex;
      m.diffuseMapUv = 1;
      const d = b.template.detail.get((mi as pc.MeshInstance & { primMaterial?: string }).primMaterial ?? '');
      if (d) { m.diffuseDetailMap = d; m.diffuseDetailMode = 'mul'; m.diffuseDetailMapUv = 0; }
      m.update();
      mi.material = m;
    }
    app.root.addChild(b.entity);
    return { b, clip };
  }));
  let t = 0;
  app.on('update', (dt: number) => {
    t += dt;
    for (const { b, clip } of bodies) applyPose(b, poseFromClip(b, clips.get(clip)!, t));
  });
  (window as unknown as { __bodiesReady: boolean }).__bodiesReady = true;
}
