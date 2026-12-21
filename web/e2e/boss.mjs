// Malcolm as an escaping boss: shoot him down, win the clash by mashing, answer
// the combo key by key, and watch him escape. Screenshots the prompts.
import { serve, open, OUT } from './lib.mjs';

const srv = await serve();
const { browser, page, errors } = await open(srv.url + '?test=1&autostart=sandbox:green_arrow');
let failed = false;
const check = (ok, msg) => { console.log((ok ? 'ok   ' : 'FAIL ') + msg); if (!ok) failed = true; };
try {
  await page.waitForFunction(() => window.__cc && window.__cc.ready, null, { timeout: 120000 });
  await page.evaluate(() => {
    const cc = window.__cc;
    cc.god(true);
    cc.aim(0, -8);
    const p = cc.state().pos;
    cc.boss('malcolm_merlyn', p.x, p.y, p.z - 14, true);
    cc.advance(0.2);
    cc.press('lock_on', 50);
    cc.advance(0.1);
  });
  // Shoot until a prompt shows (or 40 s of game time).
  const fight = async () => page.evaluate(() => {
    const cc = window.__cc;
    for (let i = 0; i < 400; i++) {
      const s = cc.state();
      if (s.qte.active || !s.boss) return s;
      cc.press('attack', 60);
      cc.advance(0.1);
    }
    return cc.state();
  });
  let s = await fight();
  check(s.qte.active && s.qte.kind === 'mash', `clash prompt: ${s.qte.title}`);
  await page.waitForTimeout(300);
  await page.screenshot({ path: OUT + 'boss-clash.png' });
  const hpBefore = s.boss.hp;
  s = await page.evaluate(() => {
    const cc = window.__cc;
    for (let i = 0; i < 14 && cc.state().qte.active; i++) { cc.press('attack', 30); cc.advance(0.06); }
    return cc.state();
  });
  check(!s.qte.active && s.boss.hp < hpBefore, `clash won (${hpBefore.toFixed(0)} → ${s.boss.hp.toFixed(0)})`);

  s = await fight();
  check(s.qte.active && s.qte.kind === 'sequence', `combo prompt: ${s.qte.title}`);
  await page.waitForTimeout(300);
  await page.screenshot({ path: OUT + 'boss-combo.png' });
  s = await page.evaluate(() => {
    const cc = window.__cc;
    for (let i = 0; i < 6 && cc.state().qte.active; i++) { cc.press(cc.state().qte.want, 30); cc.advance(0.1); }
    return cc.state();
  });
  check(!s.qte.active && s.boss.phase === 3, 'combo countered');

  s = await fight();
  await page.evaluate(() => window.__cc.advance(0.5));
  const left = await page.evaluate(() => ({ s: window.__cc.state(), ids: window.__cc.actors().map((a) => a.id) }));
  check(!left.s.boss && !left.ids.includes('malcolm_merlyn'), 'Malcolm escaped and is gone');
  await page.waitForTimeout(200);
  await page.screenshot({ path: OUT + 'boss-escaped.png' });
  check(errors.length === 0, `no console errors${errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''}`);
} catch (e) {
  check(false, String(e));
} finally {
  await browser.close();
  srv.stop();
}
process.exit(failed ? 1 : 0);
