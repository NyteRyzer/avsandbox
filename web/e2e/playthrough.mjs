// Plays the slice as a new player: Story Mode → New Story → the prologue
// (skipped after its first shot) → Mission 01 end to end, walking the roads to
// each objective (no teleports), mashing the debris and clash QTEs, answering
// the combo, and watching Malcolm escape and the end card. Screenshots each
// step to e2e/out/play-<step>.png and writes docs/superpowers/notes/phase1-playthrough.md.
import { writeFileSync } from 'node:fs';
import { serve, open, OUT } from './lib.mjs';

const NOTES = new URL('../../docs/superpowers/notes/phase1-playthrough.md', import.meta.url).pathname;
const LIMIT = 240;
const srv = await serve();
const { browser, page, errors } = await open(srv.url + '?test=1');
let failed = false;
const rows = [];
const check = (ok, msg) => { console.log((ok ? 'ok   ' : 'FAIL ') + msg); if (!ok) failed = true; };

// The bot runs in the page: one call plays `seconds` of simulated time.
const BOT = () => {
  const cc = window.__cc, g = window.__game;
  const CELL = 80;
  const bot = {
    route: [], routeFor: '', last: null, stuckT: 0, lastPos: null, sim: 0,
    st: () => cc.state(),
    road(p) {
      const gx = Math.round(p.x / CELL) * CELL, gz = Math.round(p.z / CELL) * CELL;
      return Math.abs(p.x - gx) < Math.abs(p.z - gz) ? { x: gx, z: p.z, axis: 'x' } : { x: p.x, z: gz, axis: 'z' };
    },
    plan(p, t) {
      const a = bot.road(p);
      const rx = Math.round(t.x / CELL) * CELL, rz = Math.round(t.z / CELL) * CELL;
      bot.route = a.axis === 'x' ? [a, { x: a.x, z: rz }, { x: t.x, z: rz }, t] : [a, { x: rx, z: a.z }, { x: rx, z: t.z }, t];
    },
    steer(p, w, run = true) {
      const dx = w.x - p.x, dz = w.z - p.z;
      cc.aim((Math.atan2(-dx, -dz) * 180) / Math.PI, -10);
      cc.hold('move_forward', true);
      cc.hold('sprint', run);
    },
    stop() { cc.hold('move_forward', false); cc.hold('sprint', false); },
    /** Walks the road grid to `t`. Returns the distance left. */
    walkTo(t, dt) {
      const p = bot.st().pos;
      const key = `${Math.round(t.x)},${Math.round(t.z)}`;
      if (bot.routeFor !== key) { bot.plan(p, t); bot.routeFor = key; }
      while (bot.route.length > 1 && Math.hypot(bot.route[0].x - p.x, bot.route[0].z - p.z) < 4) bot.route.shift();
      bot.steer(p, bot.route[0]);
      // Stuck against something: hop (the controller mantles and wall-runs).
      if (bot.lastPos && Math.hypot(p.x - bot.lastPos.x, p.z - bot.lastPos.z) < 0.05 * dt * 60) bot.stuckT += dt; else bot.stuckT = 0;
      bot.lastPos = p;
      if (bot.stuckT > 0.8) { cc.press('jump', 120); bot.stuckT = 0; bot.routeFor = ''; }
      return Math.hypot(t.x - p.x, t.z - p.z);
    },
    foes() { return g.runner.foes.filter((a) => !a.dead && g.actors.includes(a)); },
    fight(dt) {
      const foes = bot.foes();
      const p = bot.st().pos;
      if (!foes.length) { bot.stop(); cc.hold('attack', false); return; }
      foes.sort((a, b) => Math.hypot(a.pos.x - p.x, a.pos.z - p.z) - Math.hypot(b.pos.x - p.x, b.pos.z - p.z));
      const f = foes[0];
      const d = Math.hypot(f.pos.x - p.x, f.pos.z - p.z);
      if (d > 16) { bot.steer(p, f.pos); cc.hold('attack', false); return; }
      bot.stop();
      const dx = f.pos.x - p.x, dz = f.pos.z - p.z;
      cc.aim((Math.atan2(-dx, -dz) * 180) / Math.PI, -6);
      if (!g.lockTarget || g.lockTarget.dead) { g.lockTarget = null; cc.press('lock_on', 30); }
      cc.hold('attack', true);
      if (g.player.energy >= 60 && Math.random() < dt) cc.press('special', 30);
    },
    qte() {
      const q = bot.st().qte;
      if (!q.active) return false;
      bot.stop();
      cc.hold('attack', false);
      cc.press(q.want, 25);
      return true;
    },
    /** Plays `seconds`; returns a summary. */
    play(seconds) {
      const dt = 0.1;
      for (let t = 0; t < seconds; t += dt) {
        const s = bot.st();
        if (s.cinematic) { cc.skipCutscene(); bot.stop(); cc.advance(dt); bot.sim += dt; continue; }
        if (!bot.qte()) {
          if (s.dead) bot.stop();
          else if (s.step === 'goto') bot.walkTo(s.target, dt);
          else if (s.step === 'rescue') {
            const tr = g.runner.trapped;
            if (!tr.length) bot.walkTo(s.target, dt);
            else {
              tr.sort((a, b) => Math.hypot(a.pos.x - s.pos.x, a.pos.z - s.pos.z) - Math.hypot(b.pos.x - s.pos.x, b.pos.z - s.pos.z));
              const d = bot.walkTo(tr[0].pos, dt);
              if (d < 2.2) bot.stop();
            }
          } else if (s.step === 'defeat') {
            if (!bot.foes().length && Math.hypot(s.target.x - s.pos.x, s.target.z - s.pos.z) > 60) bot.walkTo(s.target, dt);
            else bot.fight(dt);
          } else bot.stop();
        }
        cc.advance(dt);
        bot.sim += dt;
      }
      const s = bot.st();
      return { mission: s.mission, step: s.step, stepIndex: s.stepIndex, sim: bot.sim, pos: s.pos, target: s.target, hp: s.hp, dead: s.dead,
        boss: s.boss, foes: bot.foes().map((f) => ({ id: f.id, hp: Math.round(f.hp), d: Math.round(Math.hypot(f.pos.x - s.pos.x, f.pos.z - s.pos.z)) })),
        notes: s.notifications, banners: s.banners, cinematic: s.cinematic };
    },
  };
  window.__bot = bot;
};

const shot = async (name) => { await page.waitForTimeout(400); await page.screenshot({ path: `${OUT}play-${name}.png` }); };

try {
  await page.waitForSelector('.cc-title', { timeout: 120000 });
  await page.click('text=Story Mode');
  await page.click('text=New Story');
  await page.waitForFunction(() => window.__cc && window.__cc.ready, null, { timeout: 120000 });
  await page.evaluate(BOT);
  await page.evaluate(() => window.__cc.advance(1));
  await shot('prologue');
  let s = await page.evaluate(() => window.__cc.state());
  check(s.mission === 'prologue' && s.cinematic, 'the prologue opens the story');

  const names = { prologue: 'prologue', '0': 'rooftop', '1': 'scpd', '2': 'rescue', '3': 'radio', '4': 'demons', '5': 'queen-consolidated', '6': 'malcolm' };
  let key = 'prologue', start = 0, r, sawBossBar = false;
  const label = (r) => (r.mission === 'prologue' ? 'prologue' : r.mission === 'm01' ? String(r.stepIndex) : 'end');
  for (;;) {
    r = await page.evaluate(() => window.__bot.play(1));
    if (r.boss && !sawBossBar) sawBossBar = await page.evaluate(() => !!document.querySelector('.cc-boss.on'));
    const now = label(r);
    if (now !== key) {
      const t = r.sim - start;
      console.log(`step ${names[key] ?? key} done in ${t.toFixed(1)} s (sim ${r.sim.toFixed(1)} s)`);
      rows.push([names[key] ?? key, t]);
      await shot(names[key] ?? key);
      key = now;
      start = r.sim;
      if (now === 'end') break;
    }
    if (r.sim - start > LIMIT) {
      console.log('STUCK', JSON.stringify({ step: names[key] ?? key, pos: r.pos, target: r.target, dist: r.target ? Math.hypot(r.target.x - r.pos.x, r.target.z - r.pos.z) : null, foes: r.foes, boss: r.boss, hp: r.hp, dead: r.dead }));
      await shot('stuck');
      failed = true;
      break;
    }
  }
  if (!failed) {
    await page.evaluate(() => window.__bot.play(3));
    s = await page.evaluate(() => window.__cc.state());
    check(sawBossBar, 'the boss health bar shows during the Malcolm fight');
    check(s.banners.includes('MALCOLM MERLYN ESCAPED'), 'banner: MALCOLM MERLYN ESCAPED');
    check(s.notifications.includes('End of the playable slice. More of Crisis City is on the way.'), 'the end card');
    check(s.mission === 'done', `story finished (${s.mission})`);
    const qtes = s.banners.filter((b) => b === 'SUCCESS!' || b === 'MISSED!');
    check(qtes.length >= 4, `QTE results: ${qtes.join(', ')} (3 debris + clash, combo when in melee range)`);
    console.log('banners:', s.banners.join(' | '));
    await shot('end');
  }
  check(errors.length === 0, `no console errors${errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''}`);
} catch (e) {
  check(false, String(e));
} finally {
  const total = rows.reduce((a, [, t]) => a + t, 0);
  writeFileSync(NOTES, `# Phase 1 playthrough\n\nThe bot in \`web/e2e/playthrough.mjs\` plays the slice as a new player: Story Mode, New Story, the prologue (skipped after its first shot), then Mission 01 on foot along the roads.\n\n| Step | Simulated seconds | Screenshot |\n|---|---|---|\n${rows.map(([n, t]) => `| ${n} | ${t.toFixed(1)} | \`web/e2e/out/play-${n}.png\` |`).join('\n')}\n\nTotal: ${total.toFixed(1)} simulated seconds. Result: ${failed ? 'FAILED' : 'passed'}.\n`);
  await browser.close();
  srv.stop();
}
process.exit(failed ? 1 : 0);
