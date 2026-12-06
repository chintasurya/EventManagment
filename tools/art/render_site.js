const { chromium } = require('/opt/node22/lib/node_modules/playwright');
const fs = require('fs');
(async () => {
  const b = await chromium.launch({ executablePath: '/opt/pw-browsers/chromium-1243/chrome-linux64/chrome' });
  const p = await b.newPage({ viewport: { width: 1200, height: 500 } });
  fs.mkdirSync('out', { recursive: true });
  for (const f of fs.readdirSync('.').filter(f => f.endsWith('.svg'))) {
    await p.setContent(`<html><body style="margin:0">${fs.readFileSync(f, 'utf8')}</body></html>`);
    await p.screenshot({ path: 'out/' + f.replace('.svg', '.jpg'), type: 'jpeg', quality: 86 });
  }
  // contact sheet for review
  const imgs = fs.readdirSync('out').filter(f => f.endsWith('.jpg')).sort();
  await p.setViewportSize({ width: 1240, height: 1100 });
  await p.setContent('<body style="margin:0;display:grid;grid-template-columns:repeat(3,400px);gap:10px;padding:10px;font:12px Arial">' + imgs.map(i => `<div><img src="file://${process.cwd()}/out/${i}" width="400"><div>${i}</div></div>`).join('') + '</body>');
  await p.waitForTimeout(500);
  await p.screenshot({ path: 'sheet.png', fullPage: true });
  await b.close();
})();
