import { serve, open, OUT } from './lib.mjs';
const srv = await serve();
const { browser, page, errors } = await open(srv.url + '?view=bodies' + (process.argv[2] ?? ''));
await page.waitForFunction(() => window.__bodiesReady === true, null, { timeout: 60000 }).catch(() => {});
await page.waitForTimeout(1500);
console.log(await page.evaluate(() => JSON.stringify(window.__dbg ?? null)));
await page.screenshot({ path: OUT + 'bodies-debug.png' });
console.log(errors.join('\n'));
await browser.close(); srv.stop();
