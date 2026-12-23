// The draw-call and triangle budgets with the cast on screen: the five slice
// heroes, Malcolm, three shadow demons and 24 pedestrians, all in view.
import { serve, open, OUT } from './lib.mjs';

const srv = await serve();
const { browser, page, errors } = await open(srv.url + '?test=1&autostart=sandbox:green_arrow');
let failed = false;
const check = (ok, msg) => { console.log((ok ? 'ok   ' : 'FAIL ') + msg); if (!ok) failed = true; };
try {
  await page.waitForFunction(() => window.__cc && window.__cc.ready, null, { timeout: 120000 });
  await page.evaluate(() => { window.__cc.aim(0, -6); window.__cc.advance(12); }); // the crowd fills in
  await page.waitForFunction(() => window.__game.crowd.people.length === 24, null, { timeout: 30000 });
  // Spawn the cast through the test hook and stand everyone in front of the camera.
  await page.evaluate(() => {
    const cc = window.__cc, g = window.__game;
    const p = cc.state().pos;
    ['spartan', 'black_canary', 'speedy', 'flash'].forEach((id, k) => cc.spawn(id, p.x - 4.5 + k * 3, p.y, p.z - 9, 'hero', false));
    cc.spawn('malcolm_merlyn', p.x, p.y, p.z - 16, 'villain', false);
    for (let k = 0; k < 3; k++) cc.spawn('shadow_demon', p.x - 4 + k * 4, p.y, p.z - 22, 'villain', false);
    g.crowd.enabled = false;
    g.crowd.people.forEach((a, k) => { a.ctrl.pos = { x: p.x - 12 + (k % 8) * 3.4, y: p.y, z: p.z - 28 - Math.floor(k / 8) * 4 }; g.brains.delete(a); });
  });
  await page.evaluate(() => window.__game.whenLoaded());
  await page.evaluate(() => window.__cc.advance(0.2));
  await page.waitForTimeout(1500);
  const s = await page.evaluate(() => ({ stats: window.__cc.stats(), actors: window.__game.actors.length, crowd: window.__game.crowd.people.length }));
  await page.screenshot({ path: OUT + 'budget-cast.png' });
  check(s.crowd === 24, `${s.crowd} pedestrians`);
  check(s.stats.drawCalls < 400, `draw calls ${s.stats.drawCalls} with ${s.actors} actors`);
  check(s.stats.tris < 1.5e6, `triangles ${(s.stats.tris / 1000).toFixed(0)}k`);
  check(errors.length === 0, `no console errors${errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''}`);
} catch (e) {
  check(false, String(e));
} finally {
  await browser.close();
  srv.stop();
}
process.exit(failed ? 1 : 0);
