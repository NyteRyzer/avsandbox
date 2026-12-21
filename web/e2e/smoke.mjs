import { serve, open, OUT } from './lib.mjs';

const srv = await serve();
let code = 0;
try {
  const { browser, page, errors } = await open(srv.url);
  await page.waitForFunction(() => window.__booted === true, null, { timeout: 30000 });
  await page.waitForTimeout(1500);
  await page.screenshot({ path: OUT + 'smoke.png' });
  if (errors.length) { console.error('console errors:\n' + errors.join('\n')); code = 1; }
  else console.log('smoke ok');
  await browser.close();
} catch (e) { console.error(e); code = 1; }
srv.stop();
process.exit(code);
