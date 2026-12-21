import { serve, open, OUT } from './lib.mjs';
const srv = await serve();
let code = 0;
try {
  const { browser, page, errors } = await open(srv.url + '?view=bodies');
  await page.waitForFunction(() => window.__bodiesReady === true, null, { timeout: 60000 });
  await page.waitForTimeout(2500);
  await page.screenshot({ path: OUT + 'bodies.png' });
  if (errors.length) { console.error(errors.join('\n')); code = 1; } else console.log('bodies ok');
  await browser.close();
} catch (e) { console.error(e); code = 1; }
srv.stop();
process.exit(code);
