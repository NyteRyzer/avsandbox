// The city at five fixed camera poses: screenshots plus draw-call and triangle budgets.
import { serve, open, OUT } from './lib.mjs';

const srv = await serve();
let code = 0;
try {
  const { browser, page, errors } = await open(srv.url + '?view=city&test=1' + (process.argv[2] ?? ''));
  await page.waitForFunction(() => window.__cityReady === true, null, { timeout: 120000 });
  const lm = await page.evaluate(() => window.__cc.landmarks);
  const at = (n) => lm.find((l) => l.name === n).pos;
  const q = at('Queen Consolidated'), d = at('Star City Downtown'), v = at('Verdant');
  const poses = [
    ['street-queen', [q.x - 45, 2, q.z - 70, q.x, 40, q.z]],
    ['rooftop-downtown', [d.x + 40, 75, d.z + 60, d.x - 60, 30, d.z - 120]],
    ['glades', [v.x - 30, 3, v.z - 40, v.x, 6, v.z]],
    ['docks', [d.x - 200, 12, d.z + 520, d.x, 0, d.z + 610]],
    ['aerial', [d.x - 380, 260, d.z - 380, d.x, 0, d.z]],
  ];
  for (const [name, p] of poses) {
    await page.evaluate((p) => window.__cc.camera(...p), p);
    await page.waitForTimeout(1500);
    const s = await page.evaluate(() => window.__cc.stats());
    await page.screenshot({ path: `${OUT}city-${name}.png` });
    const ok = s.drawCalls < 400 && s.tris < 1.5e6;
    console.log(`${name}: drawCalls ${s.drawCalls}, tris ${s.tris} ${ok ? 'ok' : 'OVER BUDGET'}`);
    if (!ok) code = 1;
  }
  if (errors.length) { console.error(errors.join('\n')); code = 1; }
  await browser.close();
} catch (e) { console.error(e); code = 1; }
srv.stop();
process.exit(code);
