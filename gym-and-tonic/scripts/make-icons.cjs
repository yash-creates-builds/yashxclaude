// App icon: nine days as dots, filling up. Run: npm run icons (needs Playwright).
const { chromium } = require('playwright');
const dots = Array.from({ length: 9 }, (_, i) => {
  const at = `cx="${(i % 3) * 112 - 112}" cy="${112 - Math.floor(i / 3) * 112}"`;
  return i < 6 ? `<circle ${at} r="42" fill="#331A04"/>` : `<circle ${at} r="38" fill="none" stroke="#331A04" stroke-width="8"/>`;
}).join('');
const svg = (r) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="100%" height="100%"><defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset=".1" stop-color="#FDFCFA"/><stop offset="1" stop-color="#F8E964"/></linearGradient></defs>
<rect width="512" height="512" fill="url(#g)"/><g transform="translate(256 256) scale(${r})">${dots}</g></svg>`;
(async () => {
  const b = await chromium.launch();
  for (const [f, s, r] of [['icon-192', 192, 1.1], ['icon-512', 512, 1.1], ['apple-touch-icon', 180, 1.1], ['icon-maskable-512', 512, 0.95]]) {
    const p = await b.newPage({ viewport: { width: s, height: s } });
    await p.setContent(`<body style="margin:0">${svg(r)}`);
    await p.screenshot({ path: `${__dirname}/../public/${f}.png` });
  }
  await b.close();
})();
