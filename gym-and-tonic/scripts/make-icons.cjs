// App icon: a weight plate that is also a slice of lime. Run: npm run icons (needs Playwright).
const { chromium } = require('playwright');
const seg = Array.from({ length: 8 }, (_, i) => `<path transform="rotate(${i * 45})" d="M0-66 L-52-150 Q0-182 52-150 Z" fill="#8FD14A" stroke="#8FD14A" stroke-width="14" stroke-linejoin="round"/>`).join('');
const svg = (r) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="100%" height="100%"><rect width="512" height="512" fill="#1B1C20"/>
<g transform="translate(256 256) scale(${r})"><circle r="206" fill="#1B8549"/><circle r="184" fill="#F1F8DC"/>${seg}
<circle r="52" fill="#D5D7DB"/><circle r="52" fill="none" stroke="#9A9DA4" stroke-width="7"/><circle r="23" fill="#1B1C20"/></g></svg>`;
(async () => {
  const b = await chromium.launch();
  for (const [f, s, r] of [['icon-192', 192, 1.1], ['icon-512', 512, 1.1], ['apple-touch-icon', 180, 1.02], ['icon-maskable-512', 512, 0.94]]) {
    const p = await b.newPage({ viewport: { width: s, height: s } });
    await p.setContent(`<body style="margin:0">${svg(r)}`);
    await p.screenshot({ path: `${__dirname}/../public/${f}.png` });
  }
  await b.close();
})();
