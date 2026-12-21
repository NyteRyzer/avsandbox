// ?view=city: the city with a free camera (WASD + mouse drag, Shift faster) and
// test hooks to place the camera and read render stats.
import * as pc from 'playcanvas';
import { generateStarCity } from '../world/layout';
import { buildCity } from '../world/cityView';
import { setupAtmosphere } from '../world/atmosphere';

export function cityView(app: pc.Application, test: boolean): void {
  const layout = generateStarCity();
  const cam = new pc.Entity('cam');
  cam.addComponent('camera', { fov: 60 });
  app.root.addChild(cam);
  const atm = setupAtmosphere(app, cam, { post: !new URLSearchParams(location.search).has('nopost') });
  const view = buildCity(app, layout);
  view.setNight(atm.night);
  const q = layout.landmarks.find((l) => l.name === 'Queen Consolidated')!.pos;
  cam.setPosition(q.x - 60, 3, q.z - 90);
  cam.lookAt(q.x, 60, q.z);
  let yaw = cam.getEulerAngles().y, pitch = cam.getEulerAngles().x;
  const keys = new Set<string>();
  window.addEventListener('keydown', (e) => keys.add(e.code));
  window.addEventListener('keyup', (e) => keys.delete(e.code));
  let drag = false;
  window.addEventListener('mousedown', () => { drag = true; });
  window.addEventListener('mouseup', () => { drag = false; });
  window.addEventListener('mousemove', (e) => {
    if (!drag) return;
    yaw -= e.movementX * 0.2; pitch = Math.max(-89, Math.min(89, pitch - e.movementY * 0.2));
    cam.setEulerAngles(pitch, yaw, 0);
  });
  app.on('update', (dt: number) => {
    const sp = (keys.has('ShiftLeft') ? 120 : 30) * dt;
    const f = cam.forward.clone().mulScalar(sp), r = cam.right.clone().mulScalar(sp);
    if (keys.has('KeyW')) cam.translate(f);
    if (keys.has('KeyS')) cam.translate(f.mulScalar(-1));
    if (keys.has('KeyD')) cam.translate(r);
    if (keys.has('KeyA')) cam.translate(r.mulScalar(-1));
    atm.update(dt, cam.getPosition());
    view.update(cam.getPosition());
  });
  if (test) {
    (window as unknown as Record<string, unknown>).__cc = {
      stats: () => view.stats(),
      camera: (x: number, y: number, z: number, tx: number, ty: number, tz: number) => {
        cam.setPosition(x, y, z);
        cam.lookAt(tx, ty, tz);
        yaw = cam.getEulerAngles().y; pitch = cam.getEulerAngles().x;
      },
      landmarks: layout.landmarks,
      lightning: () => atm.lightning(),
    };
  }
  (window as unknown as { __cityReady: boolean }).__cityReady = true;
}
