// Story mode from a fresh save: the prologue plays and skips, Act I's card,
// the rooftop start, the walk to SCPD and the first rescue.
import { serve, open, OUT } from './lib.mjs';

const srv = await serve();
const { browser, page, errors } = await open(srv.url + '?test=1&autostart=story:green_arrow');
let failed = false;
const check = (ok, msg) => { console.log((ok ? 'ok   ' : 'FAIL ') + msg); if (!ok) failed = true; };
const st = () => page.evaluate(() => window.__cc.state());
try {
  await page.waitForFunction(() => window.__cc && window.__cc.ready, null, { timeout: 120000 });
  await page.evaluate(() => window.__cc.advance(0.5));
  let s = await st();
  check(s.mission === 'prologue' && s.cinematic, `prologue playing (${s.mission}, cinematic ${s.cinematic})`);
  await page.evaluate(() => window.__cc.advance(1.5));
  await page.waitForTimeout(300);
  await page.screenshot({ path: OUT + 'story-prologue.png' });
  // Run to the aerial shots.
  await page.evaluate(() => window.__cc.advance(26));
  await page.waitForTimeout(300);
  await page.screenshot({ path: OUT + 'story-aerial.png' });
  await page.evaluate(() => { window.__cc.skip(); window.__cc.advance(0.2); });
  s = await st();
  check(s.mission === 'm01' && s.cinematic, 'Act I card after the prologue');
  await page.evaluate(() => { window.__cc.skip(); window.__cc.advance(0.5); });
  s = await st();
  check(s.stepIndex === 1 && s.pos.y > 14, `started on a roof (y ${s.pos.y.toFixed(1)}), step ${s.step}`);
  await page.waitForTimeout(300);
  await page.screenshot({ path: OUT + 'story-rooftop.png' });
  check(/ACT I/.test(s.tracker) && /evacuation/.test(s.tracker), `tracker: ${s.tracker.replace('\n', ' / ')}`);

  // Walk to SCPD (teleport near it, then step in).
  const scpd = await page.evaluate(() => window.__game.layout.landmarks.find((l) => l.name === 'SCPD').pos);
  await page.evaluate((p) => { window.__cc.teleport(p.x + 20, 0.5, p.z); window.__cc.advance(0.5); }, scpd);
  s = await st();
  check(s.step === 'rescue', `reached SCPD → ${s.step}`);
  await page.evaluate(() => window.__cc.advance(1));
  const trapped = await page.evaluate(() => window.__game.runner.trapped.map((a) => ({ ...a.pos })));
  check(trapped.length === 3, `${trapped.length} civilians trapped`);
  await page.waitForTimeout(1500); // let the bodies load and lie down (advance() doesn't render)
  await page.evaluate((c) => { window.__cc.teleport(c.x + 2, 0.5, c.z + 1); window.__cc.advance(0.3); }, trapped[0]);
  s = await st();
  check(s.qte.active && s.qte.title === 'LIFT THE DEBRIS!', 'debris QTE up');
  await page.waitForTimeout(300);
  await page.screenshot({ path: OUT + 'story-rescue.png' });
  await page.evaluate(() => { for (let i = 0; i < 9; i++) { window.__cc.press('interact', 20); window.__cc.advance(0.05); } window.__cc.advance(0.5); });
  s = await st();
  check(/2 left/.test(s.tracker), `one saved: ${s.tracker.replace('\n', ' / ')}`);
  const stats = await page.evaluate(() => window.__cc.stats());
  check(stats.drawCalls < 400, `draw calls ${stats.drawCalls}, tris ${(stats.tris / 1000).toFixed(0)}k`);
  check(errors.length === 0, `no console errors${errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''}`);
} catch (e) {
  check(false, String(e));
} finally {
  await browser.close();
  srv.stop();
}
process.exit(failed ? 1 : 0);
