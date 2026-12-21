// Green Arrow against Malcolm in the street: lock on, shoot, volley, and take
// fire back from an AI foe. Effects and projectiles must render without errors.
import { serve, open, OUT } from './lib.mjs';

const srv = await serve();
const { browser, page, errors } = await open(srv.url + '?test=1&autostart=sandbox:green_arrow');
let failed = false;
const check = (ok, msg) => { console.log((ok ? 'ok   ' : 'FAIL ') + msg); if (!ok) failed = true; };
try {
  await page.waitForFunction(() => window.__cc && window.__cc.ready, null, { timeout: 120000 });
  const r = await page.evaluate(() => {
    const cc = window.__cc;
    cc.aim(0, -8);
    cc.advance(0.5);
    const p = cc.state().pos;
    const i = cc.spawn('malcolm_merlyn', p.x, p.y, p.z - 12, 'villain', false);
    cc.advance(0.5);
    const hp0 = cc.actors()[i].hp;
    cc.press('lock_on', 50);
    cc.advance(0.1);
    cc.press('attack', 50);
    cc.advance(1);
    const hp1 = cc.actors()[i].hp;
    cc.press('special', 50);
    cc.advance(1.5);
    const hp2 = cc.actors()[i].hp;
    return { hp0, hp1, hp2, i };
  });
  check(r.hp1 < r.hp0, `arrow hit Malcolm (${r.hp0} → ${r.hp1})`);
  check(r.hp2 < r.hp1, `volley hit Malcolm (${r.hp1} → ${r.hp2})`);

  const back = await page.evaluate(() => {
    const cc = window.__cc;
    const p = cc.state().pos;
    const hp0 = cc.state().hp;
    cc.spawn('malcolm_merlyn', p.x + 6, p.y, p.z - 14, 'villain', true);
    cc.advance(6);
    return { hp0, hp1: cc.state().hp };
  });
  check(back.hp1 < back.hp0, `an AI Malcolm fought back (${back.hp0} → ${back.hp1})`);

  // A frame of effects in flight for the eye.
  await page.evaluate(() => { window.__cc.press('attack', 400); window.__cc.press('special', 50); });
  await page.waitForTimeout(250);
  await page.screenshot({ path: OUT + 'combat.png' });
  check(errors.length === 0, `no console errors${errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''}`);
} finally {
  await browser.close();
  srv.stop();
}
process.exit(failed ? 1 : 0);
