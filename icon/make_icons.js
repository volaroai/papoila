// Draws every icon file of the app from one shape: the listening circle
// holding a small one. Needs Playwright with Chromium.
// Usage: node icon/make_icons.js
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const root = path.join(__dirname, '..');
const res = path.join(root, 'android/app/src/main/res');
const PINK = '#F0998C', CREAM = '#FBE3DE', BLACK = '#000000';

const n = (v) => String(+v.toFixed(3));

const dot = (x, y, r) =>
  `M${n(x - r)},${n(y)}A${n(r)},${n(r)} 0 1 1 ${n(x + r)},${n(y)}A${n(r)},${n(r)} 0 1 1 ${n(x - r)},${n(y)}Z`;

/**
 * A big circle of radius r around (c, c), and the small one it holds.
 * The gap around the small one opens the big one's edge. It sits in the middle,
 * because off to one side it looks like the glint in an eye.
 */
function mark(c, r, { away = 15, held = 15, gap = 4.5 } = {}) {
  const k = r / 26, d = away * k, hole = (held + gap) * k, up = -Math.PI / 2;
  const at = (angle, distance) => [c + distance * Math.cos(angle), c + distance * Math.sin(angle)];
  // Where the gap crosses the big circle's edge, either side of the small one.
  const half = Math.acos((r * r + d * d - hole * hole) / (2 * r * d));
  const point = (angle) => at(angle, r).map(n).join();
  return {
    big: `M${point(up + half)}A${n(r)},${n(r)} 0 1 1 ${point(up - half)}`
      + `A${n(hole)},${n(hole)} 0 1 0 ${point(up + half)}Z`,
    small: dot(...at(up, d), held * k),
  };
}

/** Lost contact: the ring is broken, as on the checking screen. */
const alarm = {
  ring: 'M9.2,2.9A9.5,9.5 0 0 0 9.2,21.1M14.8,2.9A9.5,9.5 0 0 1 14.8,21.1',
  mark: 'M12,7V12.8M12,16.8V16.9',
};

const vector = (size, box, paths) => `<?xml version="1.0" encoding="utf-8"?>
<!-- Drawn by icon/make_icons.js. Change it there. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="${size}dp"
    android:height="${size}dp"
    android:viewportWidth="${box}"
    android:viewportHeight="${box}">
${paths}
</vector>
`;
const fill = (d, color) => `    <path
        android:fillColor="${color}"
        android:pathData="${d}" />`;
const line = (d, width) => `    <path
        android:pathData="${d}"
        android:strokeColor="#FFFFFFFF"
        android:strokeLineCap="round"
        android:strokeWidth="${width}" />`;

function write(file, text) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, text);
}

const pair = (m, big, small) => `${fill(m.big, big)}\n${fill(m.small, small)}`;
const icon = mark(54, 26);
// Fewer pixels, so the circle fills the space and the gap is wider.
const small = mark(12, 10.5, { away: 14.5, held: 14, gap: 5.5 });
write(`${res}/drawable/ic_launcher_foreground.xml`, vector(108, 108, pair(icon, '#FFF0998C', '#FFFBE3DE')));
write(`${res}/drawable/ic_launcher_monochrome.xml`, vector(108, 108, pair(icon, '#FFFFFFFF', '#FFFFFFFF')));
write(`${res}/drawable/ic_notification.xml`, vector(24, 24, pair(small, '#FFFFFFFF', '#FFFFFFFF')));
write(`${res}/drawable/ic_notification_alarm.xml`,
  vector(24, 24, `${line(alarm.ring, 2)}\n${line(alarm.mark, 2.6)}`));
// The round icon on its own, for the start-up screen before Android 12.
write(`${res}/drawable/splash_icon.xml`, vector(96, 72, [
  fill(dot(36, 36, 36), '#FF000000'),
  pair(mark(36, 26), '#FFF0998C', '#FFFBE3DE')].join('\n')));

const svg = (body, box = '0 0 1024 1024') =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${box}">${body}</svg>`;
const shape = (m, big = PINK, small = CREAM) =>
  `<path d="${m.big}" fill="${big}"/><path d="${m.small}" fill="${small}"/>`;
const ground = `<path d="M0 0H1024V1024H0Z" fill="${BLACK}"/>`;
const apple = mark(512, 360);
const macTile = `<rect x="100" y="100" width="824" height="824" rx="185.4" fill="${BLACK}"/>`;
const art = {
  full: svg(ground + shape(apple)),
  dark: svg(shape(apple)),
  tinted: svg(shape(apple, '#FFFFFF', '#FFFFFF')),
  mac: svg(macTile + shape(mark(512, 290))),
  // Android launchers from before adaptive icons draw this as it is.
  legacy: svg(`<circle cx="512" cy="512" r="470" fill="${BLACK}"/>${shape(mark(512, 340))}`),
  round: svg(`<circle cx="512" cy="512" r="512" fill="${BLACK}"/>${shape(mark(512, 370))}`),
};
write(path.join(__dirname, 'icon.svg'), `${art.full}\n`);

const ios = path.join(root, 'ios/Runner/Assets.xcassets');
const mac = path.join(__dirname, 'macos/AppIcon.appiconset');
const json = (value) => `${JSON.stringify(value, null, 2)}\n`;
const info = { version: 1, author: 'xcode' };
const appearance = (value) => ({ appearances: [{ appearance: 'luminosity', value }] });
const iosImage = (filename, extra = {}) =>
  ({ ...extra, filename, idiom: 'universal', platform: 'ios', size: '1024x1024' });
write(`${ios}/AppIcon.appiconset/Contents.json`, json({
  images: [iosImage('icon.png'), iosImage('icon-dark.png', appearance('dark')),
    iosImage('icon-tinted.png', appearance('tinted'))], info }));
write(`${mac}/Contents.json`, json({
  images: [16, 32, 128, 256, 512].flatMap((s) => [1, 2].map((scale) => ({
    filename: `app_icon_${s * scale}.png`, idiom: 'mac', scale: `${scale}x`, size: `${s}x${s}` }))),
  info }));

const files = [
  [`${ios}/AppIcon.appiconset/icon.png`, 'full', 1024],
  [`${ios}/AppIcon.appiconset/icon-dark.png`, 'dark', 1024],
  [`${ios}/AppIcon.appiconset/icon-tinted.png`, 'tinted', 1024],
  ...[1, 2, 3].map((s) => [`${ios}/LaunchImage.imageset/LaunchImage${s > 1 ? `@${s}x` : ''}.png`, 'round', 120 * s]),
  ...[16, 32, 64, 128, 256, 512, 1024].map((s) => [`${mac}/app_icon_${s}.png`, 'mac', s]),
  ...Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })
    .map(([d, s]) => [`${res}/mipmap-${d}/ic_launcher.png`, 'legacy', s]),
];

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (const [file, name, size] of files) {
    await page.setViewportSize({ width: size, height: size });
    await page.setContent(`<style>body{margin:0}svg{display:block;width:${size}px}</style>${art[name]}`);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    await page.screenshot({ path: file, omitBackground: name !== 'full' });
  }
  await browser.close();
})();
