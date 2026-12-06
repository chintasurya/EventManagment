// Renders subtitle images for build.py: one transparent 3840x2160 PNG per line, caption bar at the bottom.
// Usage: node caps.js build/caps.json   ([{ "file": "...png", "text": "..." }, ...])
const { chromium } = require('playwright');
const fs = require('fs');

(async () => {
  const items = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
  const b = await chromium.launch({ executablePath: '/opt/pw-browsers/chromium-1243/chrome-linux64/chrome' });
  const p = await (await b.newContext({ viewport: { width: 1600, height: 900 }, deviceScaleFactor: 2.4 })).newPage();
  for (const it of items) {
    await p.setContent(`<html style="background:transparent"><body style="margin:0;background:transparent">
      <div id="c" style="position:fixed;left:50%;bottom:30px;transform:translateX(-50%);max-width:1100px;width:max-content;background:rgba(17,17,28,.9);color:#fff;
        font:600 23px/1.38 -apple-system,Segoe UI,Helvetica,Arial,sans-serif;padding:14px 26px;border-radius:12px;box-shadow:0 8px 30px rgba(0,0,0,.35);text-align:center"></div></body></html>`);
    await p.evaluate(t => { document.getElementById('c').textContent = t; }, it.text);
    await p.screenshot({ path: it.file, omitBackground: true });
  }
  await b.close();
})().catch(e => { console.error(e); process.exit(1); });
