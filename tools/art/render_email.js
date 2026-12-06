const { chromium } = require('/opt/node22/lib/node_modules/playwright');
const fs = require('fs');
(async () => {
  const b = await chromium.launch({ executablePath: '/opt/pw-browsers/chromium-1243/chrome-linux64/chrome' });
  const p = await b.newPage({ viewport: { width: 1200, height: 500 } });
  fs.mkdirSync('out/email', { recursive: true });
  for (const f of fs.readdirSync('email').filter(f => f.endsWith('.svg'))) {
    await p.setContent(`<html><body style="margin:0">${fs.readFileSync('email/' + f, 'utf8')}</body></html>`);
    await p.screenshot({ path: 'out/email/' + f.replace('.svg', '.jpg'), type: 'jpeg', quality: 86 });
  }
  await b.close();
})();
