// Sandbox as Green Arrow at Star City Downtown: walk, jump, and pause on blur.
import { serve, open, OUT } from './lib.mjs';

const srv = await serve();
const { browser, page, errors } = await open(srv.url + '?test=1&autostart=sandbox:green_arrow');
let failed = false;
const check = (ok, msg) => { console.log((ok ? 'ok   ' : 'FAIL ') + msg); if (!ok) failed = true; };
try {
  await page.waitForFunction(() => window.__cc && window.__cc.ready, null, { timeout: 120000 });
  const s0 = await page.evaluate(() => window.__cc.state());
  await page.evaluate(() => { window.__cc.hold('move_forward', true); window.__cc.advance(2); window.__cc.hold('move_forward', false); });
  const s1 = await page.evaluate(() => window.__cc.state());
  const moved = Math.hypot(s1.pos.x - s0.pos.x, s1.pos.z - s0.pos.z);
  check(moved > 10, `walked ${moved.toFixed(2)} m in 2 s`);

  const y0 = s1.pos.y;
  const peak = await page.evaluate(() => {
    window.__cc.press('jump', 100);
    let top = -1e9;
    for (let i = 0; i < 30; i++) { window.__cc.advance(1 / 60); top = Math.max(top, window.__cc.state().pos.y); }
    return top;
  });
  check(peak > y0 + 1, `jump rose ${(peak - y0).toFixed(2)} m`);

  await page.evaluate(() => window.__cc.advance(1));
  const s2 = await page.evaluate(() => {
    window.dispatchEvent(new Event('blur'));
    window.__cc.hold('move_forward', true);
    const a = window.__cc.state().pos;
    window.__cc.advance(1);
    const b = window.__cc.state().pos;
    window.__cc.hold('move_forward', false);
    return { a, b };
  });
  const d = Math.hypot(s2.b.x - s2.a.x, s2.b.y - s2.a.y, s2.b.z - s2.a.z);
  check(d < 1e-6, `paused after blur (moved ${d.toFixed(4)} m)`);

  await page.waitForTimeout(500);
  await page.screenshot({ path: OUT + 'walk.png' });
  check(errors.length === 0, `no console errors${errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''}`);
} catch (e) {
  check(false, String(e));
} finally {
  await browser.close();
  srv.stop();
}
process.exit(failed ? 1 : 0);
