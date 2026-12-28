// Draws the two other pictures Google Play asks for: the 512 px icon and the
// feature graphic. It also takes the see-through layer out of every picture,
// because Google Play refuses it in all but the icon. Run it after
// tool/store_pictures_test.dart. Needs Playwright with Chromium, and Python
// with Pillow. Usage: node tool/store_art.js
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { chromium } = require('playwright');

const root = path.join(__dirname, '..');
const read = (f) => fs.readFileSync(path.join(root, f));
const icon = read('icon/icon.svg').toString();
const font = read('site/font.woff2').toString('base64');

const lines = {
  'en-US': 'A baby monitor made of two phones',
  'pt-PT': 'Um intercomunicador de bebé feito de dois telemóveis',
  'fr-FR': 'Un babyphone fait de deux téléphones',
};

const page = (body) => `<!DOCTYPE html><style>
@font-face { font-family: A; src: url(data:font/woff2;base64,${font}); font-weight: 200 800; }
body { margin: 0; font-family: A; }
</style>${body}`;

const feature = (line) => page(`<div style="width:1024px;height:500px;position:relative;overflow:hidden;background:#f8c6bc;color:#2b0a12">
<svg style="position:absolute;left:560px;top:-30px" width="560" height="560" viewBox="0 0 560 560">
<circle cx="280" cy="280" r="270" fill="#fde8e3"/><circle cx="280" cy="280" r="205" fill="#2b0a12"/><circle cx="280" cy="280" r="170" fill="#f0998c"/></svg>
<div style="position:absolute;left:72px;top:0;height:500px;width:500px;display:flex;flex-direction:column;justify-content:center">
<div style="font-size:112px;font-weight:800;letter-spacing:-.03em;line-height:1">Papoila</div>
<div style="font-size:38px;font-weight:700;line-height:1.15;margin-top:22px;max-width:450px;text-wrap:balance">${line}</div></div></div>`);

(async () => {
  const browser = await chromium.launch();
  const tab = await browser.newPage();
  const draw = async (html, width, height, to) => {
    await tab.setViewportSize({ width, height });
    await tab.setContent(html);
    await tab.evaluate(() => document.fonts.ready);
    fs.mkdirSync(path.dirname(to), { recursive: true });
    await tab.screenshot({ path: to });
    return to;
  };
  const opaque = [];
  const icons = [];
  for (const [language, line] of Object.entries(lines)) {
    const images = path.join(root, 'fastlane/metadata/android', language, 'images');
    opaque.push(await draw(feature(line), 1024, 500, path.join(images, 'featureGraphic.png')));
    icons.push(await draw(page(icon.replace('<svg ', '<svg width="512" height="512" style="display:block" ')), 512, 512, path.join(images, 'icon.png')));
    const shots = path.join(images, 'phoneScreenshots');
    for (const f of fs.readdirSync(shots)) opaque.push(path.join(shots, f));
  }
  await browser.close();
  const convert = 'import sys\nfrom PIL import Image\nfor f in sys.argv[2:]: Image.open(f).convert(sys.argv[1]).save(f)';
  execFileSync('python3', ['-c', convert, 'RGB', ...opaque]);
  execFileSync('python3', ['-c', convert, 'RGBA', ...icons]);
})();
