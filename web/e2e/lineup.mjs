// The eight slice characters on the street by SCPD: front and side shots of the
// row, then a close-up of each one mid-walk.
import { serve, open, OUT } from './lib.mjs';

const srv = await serve();
const { browser, page, errors } = await open(srv.url + '?view=lineup&nopost');
let failed = false;
try {
  await page.waitForFunction(() => window.__lineup && window.__lineup.ready, null, { timeout: 180000 });
  const row = await page.evaluate(() => window.__lineup.row);
  const cx = (row[0].x + row[row.length - 1].x) / 2, z = row[0].z;
  await page.evaluate(([cx, z]) => window.__lineup.camera(cx, 1.5, z - 9, cx, 1.0, z), [cx, z]);
  await page.waitForTimeout(1500);
  await page.screenshot({ path: OUT + 'lineup-front.png' });
  await page.evaluate(([cx, z]) => window.__lineup.camera(cx - 9, 1.6, z - 6, cx, 1.0, z), [cx, z]);
  await page.waitForTimeout(800);
  await page.screenshot({ path: OUT + 'lineup-side.png' });
  await page.evaluate(() => window.__lineup.walk(true));
  for (const r of row) {
    await page.evaluate(([x, z]) => window.__lineup.camera(x + 1.4, 1.35, z - 2.4, x, 1.0, z), [r.x, r.z]);
    await page.waitForTimeout(700);
    await page.screenshot({ path: OUT + `lineup-${r.id}.png` });
  }
  if (errors.length) { console.log('console errors:', errors.slice(0, 5).join(' | ')); failed = true; }
  else console.log('lineup ok');
} catch (e) {
  console.log('FAIL', String(e));
  console.log(errors.slice(0, 5).join(' | '));
  failed = true;
} finally {
  await browser.close();
  srv.stop();
}
process.exit(failed ? 1 : 0);
