// Drives the game in headless Chromium and saves screenshots to shots/.
// usage: node scripts/shoot.js [scenario ...]
const path = require('path');
const fs = require('fs');
let playwright;
try { playwright = require('playwright'); } catch (e) { playwright = require(path.join(process.env.HOME || '', '.npm-global/lib/node_modules/playwright')); }

const root = path.resolve(__dirname, '..');
const page_url = process.env.PAGE || 'file://' + path.join(root, 'web/index.html') + '?manual';
const want = process.argv.slice(2);
const [W, H] = (process.env.SIZE || '844x390').split('x').map(Number);

(async () => {
  fs.mkdirSync(path.join(root, 'shots'), { recursive: true });
  const browser = await playwright.chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--allow-file-access-from-files'] });
  const page = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1.5, hasTouch: true });
  const errors = [];
  page.on('console', m => { if (m.type() === 'error' || m.type() === 'warning') errors.push(m.text().slice(0, 600)); });
  page.on('pageerror', e => errors.push(e.message.slice(0, 600)));
  await page.goto(page_url);
  const ready = () => page.waitForFunction(() => window.IFGame && window.IFGame.ready(), null, { timeout: 90000 });
  const shot = async name => {
    const t = Date.now();
    await page.evaluate(() => { IFGame.draw(); IFGame.draw(); });
    await page.screenshot({ path: path.join(root, 'shots', name + '.png'), timeout: 120000 });
    console.log('shot', name, Date.now() - t, 'ms');
  };
  try {
    await ready();
    for (const s of want.length ? want : ['menu', 'atlas:9']) {
      const [kind, arg] = s.split(':');
      if (['menu', 'garage', 'maps', 'champ', 'settings'].includes(kind)) {
        await page.evaluate(([k, a]) => { IFGame.go(k); if (a) IFGame.setCar(+a); }, [kind, arg]);
        await ready();
        await shot(s.replace(':', '-'));
      } else {
        await page.evaluate(k => { IFGame.autopilot(false); IFGame.start(k); }, kind);
        await ready();
        await page.evaluate(t => { IFGame.autopilot(true); IFGame.run(t); }, +(arg || 9));
        console.log(JSON.stringify(await page.evaluate(() => IFGame.state())));
        await shot(s.replace(':', '-'));
      }
    }
  } finally {
    if (errors.length) console.log('ERRORS:\n' + [...new Set(errors)].slice(0, 8).join('\n'));
    await browser.close();
  }
})().catch(e => { console.error(e.message.slice(0, 2000)); process.exit(1); });
