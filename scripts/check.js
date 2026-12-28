// End to end checks with real pointer events: controls (both orientations), a full race, the live loop.
const path = require('path');
let playwright;
try { playwright = require('playwright'); } catch (e) { playwright = require(path.join(process.env.HOME || '', '.npm-global/lib/node_modules/playwright')); }
const root = path.resolve(__dirname, '..');
const base = process.env.PAGE || 'file://' + path.join(root, 'web/index.html');

(async () => {
  const browser = await playwright.chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  let failed = 0;
  const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', what); if (!ok) failed++; };
  const open = async (w, h, query) => {
    const page = await browser.newPage({ viewport: { width: w, height: h }, hasTouch: true });
    page.errors = [];
    page.on('console', m => { if (m.type() === 'error') page.errors.push(m.text().slice(0, 400)); });
    page.on('pageerror', e => page.errors.push(e.message.slice(0, 400)));
    await page.goto(base + query);
    await page.waitForFunction(() => window.IFGame && window.IFGame.ready(), null, { timeout: 120000 });
    return page;
  };
  const press = async (page, id, at = [0.5, 0.5]) => {
    const r = await page.locator('#' + id).boundingBox();
    await page.mouse.move(r.x + r.width * at[0], r.y + r.height * at[1]);
    await page.mouse.down();
  };

  for (const [label, w, h] of [['landscape', 844, 390], ['portrait', 390, 844]]) {
    const page = await open(w, h, '?manual');
    const run = s => page.evaluate(t => IFGame.run(t), s);
    await page.evaluate(() => IFGame.start('coast'));
    await run(5);
    await press(page, 'gas'); await run(3); await page.mouse.up();
    const v = await page.evaluate(() => IFGame.car().v);
    check(v > 25, `${label}: gas pedal accelerates (${v.toFixed(1)} m/s)`);
    await press(page, 'brake'); await run(1); await page.mouse.up();
    const v2 = await page.evaluate(() => IFGame.car().v);
    check(v2 < v - 15, `${label}: brake pedal slows (${v2.toFixed(1)} m/s)`);
    // the wheel: press on its right hand side as the player sees it
    await press(page, 'gas'); await run(1); await page.mouse.up();
    await press(page, 'wheel', label === 'portrait' ? [0.5, 0.92] : [0.92, 0.5]);
    await run(0.4);
    const steer = await page.evaluate(() => IFGame.car().steer);
    await page.mouse.up();
    check(steer > 0.3, `${label}: wheel turns right (${steer.toFixed(2)})`);
    await page.evaluate(() => { IFGame.car().nitro = 1; });
    await press(page, 'nitro'); await run(0.3); await page.mouse.up();
    check(await page.evaluate(() => IFGame.car().nitroOn), `${label}: nitro button`);
    if (label === 'portrait') { await page.evaluate(() => IFGame.draw()); await page.screenshot({ path: path.join(root, 'shots/portrait.png'), timeout: 120000 }); }
    if (label === 'landscape') {
      await page.evaluate(() => { IFGame.autopilot(true); IFGame.run(130); });
      const st = await page.evaluate(() => IFGame.state());
      check(st.mode === 'results' && st.car.finish > 0, `full race reaches results (place ${st.pos})`);
      const coins = await page.evaluate(() => JSON.parse(localStorage.getItem('ilyass-fast-save')).coins);
      check(coins > 0, `prize saved (${coins})`);
      await page.evaluate(() => IFGame.draw());
      await page.screenshot({ path: path.join(root, 'shots/results.png'), timeout: 120000 });
    }
    check(!page.errors.length, `${label}: no console errors ${page.errors.slice(0, 3).join(' | ')}`);
    await page.close();
  }

  const live = await open(640, 300, '');
  await live.locator('[data-go="maps"]').click({ timeout: 90000 });
  await live.locator('.card').nth(2).click({ timeout: 90000 });
  await live.waitForFunction(() => IFGame.ready() && IFGame.state().mode === 'race', null, { timeout: 120000 });
  await live.waitForTimeout(6000);
  check(!live.errors.length, `live loop on the city map runs ${live.errors.slice(0, 3).join(' | ')}`);
  await browser.close();
  process.exit(failed ? 1 : 0);
})().catch(e => { console.error(e.message.slice(0, 1500)); process.exit(1); });
