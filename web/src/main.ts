import * as pc from 'playcanvas';

declare global {
  interface Window {
    __booted?: boolean;
    __probe?: Record<string, string>;
  }
}

/** Creates the WebGL2 PlayCanvas application on the canvas. */
export function boot(canvas: HTMLCanvasElement): pc.Application {
  const app = new pc.Application(canvas, {
    graphicsDeviceOptions: { deviceTypes: [pc.DEVICETYPE_WEBGL2], antialias: true, alpha: false },
    mouse: new pc.Mouse(canvas),
    keyboard: new pc.Keyboard(window),
  });
  app.setCanvasFillMode(pc.FILLMODE_FILL_WINDOW);
  app.setCanvasResolution(pc.RESOLUTION_AUTO);
  window.addEventListener('resize', () => app.resizeCanvas());
  return app;
}

function spinningBox(app: pc.Application): void {
  const camera = new pc.Entity('camera');
  camera.addComponent('camera', { clearColor: new pc.Color(0.05, 0.07, 0.1) });
  camera.setPosition(0, 1.5, 4);
  camera.lookAt(0, 0, 0);
  app.root.addChild(camera);
  const light = new pc.Entity('sun');
  light.addComponent('light', { type: 'directional' });
  light.setEulerAngles(45, 30, 0);
  app.root.addChild(light);
  const box = new pc.Entity('box');
  box.addComponent('render', { type: 'box' });
  app.root.addChild(box);
  app.on('update', (dt: number) => box.rotate(10 * dt, 20 * dt, 0));
}

/** Probe panel (?probe=1): reports what the hosting page allows. */
function probe(canvas: HTMLCanvasElement, app: pc.Application): void {
  const out: Record<string, string> = {};
  window.__probe = out;
  const panel = document.createElement('pre');
  panel.style.cssText = 'position:fixed;left:12px;top:12px;margin:0;padding:12px;background:#000c;color:#9fe0ff;font:14px monospace;z-index:9';
  document.body.appendChild(panel);
  const show = () => { panel.textContent = 'Click the page to run the probe.\n\n' + Object.entries(out).map(([k, v]) => `${k}: ${v}`).join('\n'); };
  out.webgl2 = app.graphicsDevice.isWebGL2 ? 'yes' : 'no';
  try {
    localStorage.setItem('cc-probe', '1');
    out.localStorage = localStorage.getItem('cc-probe') === '1' ? 'ok' : 'read mismatch';
    localStorage.removeItem('cc-probe');
  } catch (e) {
    out.localStorage = 'blocked (' + (e as Error).name + ')';
  }
  document.addEventListener('pointerlockchange', () => { out.pointerLock = document.pointerLockElement ? 'granted' : 'released'; show(); });
  document.addEventListener('pointerlockerror', () => { out.pointerLock = 'denied'; show(); });
  canvas.addEventListener('click', () => {
    out.focusAfterClick = document.hasFocus() ? 'yes' : 'no';
    try {
      const r = canvas.requestPointerLock() as unknown;
      if (r instanceof Promise) r.catch(() => { out.pointerLock = 'denied'; show(); });
    } catch {
      out.pointerLock = 'denied (threw)';
    }
    show();
  });
  window.addEventListener('keydown', (e) => { out.lastKey = e.code; show(); });
  show();
}

const canvas = document.getElementById('app') as HTMLCanvasElement | null;
if (canvas) {
  const app = boot(canvas);
  const params = new URLSearchParams(location.search);
  if (params.get('view') === 'city') void import('./debug/city').then((m) => m.cityView(app, params.has('test')));
  else if (params.get('view') === 'bodies') void import('./debug/bodies').then((m) => m.bodiesView(app));
  else if (params.get('view') === 'box') spinningBox(app);
  else if (params.get('view') === 'lineup') void import('./debug/lineup').then((m) => m.lineupView(app, canvas));
  else {
    const [mode, hero] = (params.get('autostart') ?? 'sandbox:green_arrow').split(':');
    void import('./game').then(({ Game }) => {
      const game = new Game(app, canvas, { test: params.has('test'), post: !params.has('nopost') });
      if (params.has('test')) (window as unknown as { __game: unknown }).__game = game;
      game.start(mode === 'story' ? 'story' : 'sandbox', hero || 'green_arrow');
    });
  }
  if (params.has('probe') || import.meta.env.VITE_PROBE) probe(canvas, app);
  app.start();
  window.__booted = true;
}
