// Renders assets/brand/*.svg into every app icon size (Android, iOS, store)
// with the preinstalled Playwright Chromium. Run from the repo root:
//   node tool/brand/render_icons.js
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..', '..');
const brand = (f) => fs.readFileSync(path.join(root, 'assets/brand', f), 'utf8');
const res = (p) => path.join(root, 'android/app/src/main/res', p);
const densities = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  async function render(svg, size, out) {
    await page.setViewportSize({ width: size, height: size });
    await page.setContent(
      '<html><body style="margin:0;background:transparent">' +
        svg.replace('<svg ', `<svg width="${size}" height="${size}" `) +
        '</body></html>',
    );
    fs.mkdirSync(path.dirname(out), { recursive: true });
    await page.screenshot({ path: out, omitBackground: true, clip: { x: 0, y: 0, width: size, height: size } });
  }
  for (const [d, k] of Object.entries(densities)) {
    await render(brand('tilly_icon.svg'), 48 * k, res(`mipmap-${d}/ic_launcher.png`));
    await render(brand('tilly_adaptive_foreground.svg'), 108 * k, res(`mipmap-${d}/ic_launcher_foreground.png`));
    await render(brand('tilly_adaptive_background.svg'), 108 * k, res(`mipmap-${d}/ic_launcher_background.png`));
    await render(brand('tilly_adaptive_monochrome.svg'), 108 * k, res(`mipmap-${d}/ic_launcher_monochrome.png`));
  }
  const iosDir = path.join(root, 'ios/Runner/Assets.xcassets/AppIcon.appiconset');
  const contents = JSON.parse(fs.readFileSync(path.join(iosDir, 'Contents.json'), 'utf8'));
  for (const image of contents.images) {
    const pts = parseFloat(image.size.split('x')[0]);
    await render(brand('tilly_icon_square.svg'), Math.round(pts * parseInt(image.scale, 10)), path.join(iosDir, image.filename));
  }
  await render(brand('tilly_icon_square.svg'), 512, path.join(root, 'assets/brand/store/google_play_icon_512.png'));
  await render(brand('tilly_icon.svg'), 1024, path.join(root, 'assets/brand/store/tilly_icon_1024.png'));
  await render(brand('tilly_icon.svg'), 192, path.join(root, 'assets/brand/store/email_logo_192.png'));
  await browser.close();
  console.log('icons rendered');
})();
