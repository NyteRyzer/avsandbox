// The shell: title (with the exact disclaimer), Sandbox → character select with
// rendered portraits → play as Speedy, then the pause menu and Quit to Title.
import { serve, open, OUT } from './lib.mjs';

const DISCLAIMER = 'Fan-made and non-commercial. Not affiliated with or endorsed by DC, Warner Bros. or The CW.';
const srv = await serve();
const { browser, page, errors } = await open(srv.url + '?test=1');
let failed = false;
const check = (ok, msg) => { console.log((ok ? 'ok   ' : 'FAIL ') + msg); if (!ok) failed = true; };
try {
  await page.waitForSelector('.cc-title', { timeout: 120000 });
  await page.waitForTimeout(2500);
  check((await page.textContent('.cc-title .disclaimer')) === DISCLAIMER, 'disclaimer text exact');
  const buttons = await page.$$eval('.cc-title button', (b) => b.map((x) => x.textContent));
  check(buttons.join('|') === 'Story Mode|Sandbox|Controls', `title buttons: ${buttons.join(', ')}`);
  await page.screenshot({ path: OUT + 'menu-title.png' });

  await page.click('text=Sandbox');
  await page.waitForSelector('.cc-select', { timeout: 120000 });
  const cards = await page.$$eval('.cc-select .card', (c) => c.map((x) => ({ alias: x.querySelector('.alias').textContent, pic: x.querySelector('.pic').style.backgroundImage.length > 40, locked: x.disabled })));
  check(cards.length === 5 && cards.every((c) => c.pic && !c.locked), `5 unlocked cards with portraits: ${cards.map((c) => c.alias).join(', ')}`);
  await page.screenshot({ path: OUT + 'menu-select.png' });
  await page.click('.cc-select .card:has-text("SPEEDY")');
  await page.waitForFunction(() => window.__cc && window.__cc.ready, null, { timeout: 120000 });
  const who = await page.evaluate(() => window.__game.player.id);
  check(who === 'speedy', `playing as ${who}`);

  await page.keyboard.press('Escape');
  await page.waitForSelector('.cc-pause', { timeout: 5000 });
  const pb = await page.$$eval('.cc-pause button', (b) => b.map((x) => x.textContent));
  check(pb.join('|') === 'Resume|Controls|Quit to Title', `pause (sandbox): ${pb.join(', ')}`);
  await page.click('.cc-pause >> text=Controls');
  const rows = await page.$$eval('.cc-keys tr', (r) => r.length);
  check(rows === 15, `controls table has ${rows} rows`);
  await page.screenshot({ path: OUT + 'menu-controls.png' });
  await page.click('text=Back');
  await page.click('text=Resume');
  await page.waitForTimeout(200);
  const st = await page.evaluate(() => ({ paused: window.__game.loop.paused, menu: !!document.querySelector('.cc-pause') }));
  check(!st.paused && !st.menu, 'resumed');
  await page.keyboard.press('Escape');
  await page.screenshot({ path: OUT + 'menu-pause.png' });
  await page.locator('.cc-pause button', { hasText: 'Quit to Title' }).click({ timeout: 8000 });
  await page.waitForSelector('.cc-title', { timeout: 120000 });
  check(true, 'quit back to the title');
  check(errors.length === 0, `no console errors${errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''}`);
} catch (e) {
  check(false, String(e));
} finally {
  await browser.close();
  srv.stop();
}
process.exit(failed ? 1 : 0);
