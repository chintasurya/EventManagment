// Shared helpers for the demo recordings: visible cursor, captions, human-paced clicks and typing.
const { chromium } = require('playwright');

const W = 1440, H = 900;

const CURSOR_JS = `
(() => {
  if (window.__demoCursor) return; window.__demoCursor = true;
  const add = () => {
    if (!document.body || document.getElementById('__cur')) return;
    const c = document.createElement('div'); c.id = '__cur';
    c.style.cssText = 'position:fixed;z-index:2147483647;left:-40px;top:-40px;width:22px;height:22px;pointer-events:none;transition:transform .12s';
    c.innerHTML = '<svg width="22" height="22" viewBox="0 0 24 24"><path d="M4 2l16 9-7 2-3 7z" fill="#111" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg>';
    document.body.appendChild(c);
    const ring = document.createElement('div'); ring.id = '__ring';
    ring.style.cssText = 'position:fixed;z-index:2147483646;width:34px;height:34px;margin:-17px 0 0 -17px;border-radius:50%;border:3px solid #ffcc00;opacity:0;pointer-events:none;transition:opacity .4s, transform .4s';
    document.body.appendChild(ring);
  };
  document.addEventListener('mousemove', e => { add(); const c = document.getElementById('__cur'); if (c) { c.style.left = e.clientX - 3 + 'px'; c.style.top = e.clientY - 2 + 'px'; } }, true);
  document.addEventListener('mousedown', e => { add(); const r = document.getElementById('__ring'); if (r) { r.style.left = e.clientX + 'px'; r.style.top = e.clientY + 'px'; r.style.transition = 'none'; r.style.opacity = 1; r.style.transform = 'scale(.5)'; requestAnimationFrame(() => { r.style.transition = 'opacity .5s, transform .5s'; r.style.opacity = 0; r.style.transform = 'scale(1.4)'; }); } }, true);
})();`;

async function launch() {
  const proxy = process.env.HTTPS_PROXY ? { server: process.env.HTTPS_PROXY } : undefined;
  return chromium.launch({ executablePath: '/opt/pw-browsers/chromium-1243/chrome-linux64/chrome', proxy });
}

async function context(browser, { videoDir, timezoneId = 'America/Chicago' } = {}) {
  const ctx = await browser.newContext({
    viewport: { width: W, height: H }, timezoneId, locale: 'en-US', ignoreHTTPSErrors: true,
    ...(videoDir ? { recordVideo: { dir: videoDir, size: { width: W, height: H } } } : {})
  });
  await ctx.addInitScript(CURSOR_JS);
  return ctx;
}

const sleep = ms => new Promise(r => setTimeout(r, ms));
// Extra time each caption stays up before the next action (the final cut plays at 2x).
const HOLD = Number(process.env.CAPTION_HOLD || 1800);
let mouse = { x: W / 2, y: H / 2 };

/** Caption bar at the bottom of the screen; null clears it. */
async function caption(page, text, step) {
  await page.evaluate(([t, s]) => {
    let c = document.getElementById('__cap');
    if (!t) { if (c) c.remove(); return; }
    if (!c) {
      c = document.createElement('div'); c.id = '__cap';
      c.style.cssText = 'position:fixed;left:50%;bottom:26px;transform:translateX(-50%);z-index:2147483645;max-width:1100px;background:rgba(17,17,28,.92);color:#fff;font:600 21px/1.35 -apple-system,Segoe UI,Helvetica,Arial,sans-serif;padding:14px 24px;border-radius:12px;box-shadow:0 8px 30px rgba(0,0,0,.35);pointer-events:none;text-align:center';
      document.body.appendChild(c);
    }
    c.innerHTML = (s ? '<span style="display:inline-block;background:#00b5e2;color:#001;border-radius:8px;padding:2px 10px;margin-right:12px;font-size:16px;vertical-align:2px">' + s + '</span>' : '') + t;
  }, [text, step || '']).catch(() => {});
  if (text) await sleep(HOLD);
}

/** Full-screen title card. */
async function titleCard(page, title, sub, ms = 3200) {
  await showCard(page, title, sub);
  await sleep(ms * 1.7);
  await hideCard(page);
}

async function hideCard(page) {
  await page.evaluate(() => { const d = document.getElementById('__title'); if (d) d.remove(); });
}

async function showCard(page, title, sub) {
  await page.evaluate(([t, s]) => {
    const d = document.createElement('div'); d.id = '__title';
    d.style.cssText = 'position:fixed;inset:0;z-index:2147483647;background:linear-gradient(135deg,#0b0b14 0%,#1b1340 55%,#3a0d4a 100%);color:#fff;display:flex;flex-direction:column;align-items:center;justify-content:center;font-family:-apple-system,Segoe UI,Helvetica,Arial,sans-serif;text-align:center;padding:40px';
    d.innerHTML = '<div style="font-size:15px;letter-spacing:4px;text-transform:uppercase;color:#00b5e2;margin-bottom:18px">Assemvo on Salesforce</div><div style="font-size:52px;font-weight:700;line-height:1.15;max-width:1100px">' + t + '</div>' + (s ? '<div style="font-size:22px;opacity:.85;margin-top:22px;max-width:1000px;line-height:1.45">' + s + '</div>' : '');
    document.body.appendChild(d);
  }, [title, sub || '']);
}

/** Animated scanner frame over an element (a phone camera reading a QR code). */
async function scanEffect(page, locator, ms = 2600) {
  const bb = await locator.first().boundingBox();
  await page.evaluate(([x, y, w, h]) => {
    const d = document.createElement('div'); d.id = '__scan';
    d.style.cssText = `position:fixed;left:${x - 14}px;top:${y - 14}px;width:${w + 28}px;height:${h + 28}px;z-index:2147483640;pointer-events:none;border-radius:14px;box-shadow:0 0 0 4px #00b5e2, 0 0 30px rgba(0,181,226,.6);overflow:hidden`;
    d.innerHTML = '<div style="position:absolute;left:0;right:0;height:4px;background:#00e5ff;box-shadow:0 0 18px 6px rgba(0,229,255,.7);animation:__sc 1.1s ease-in-out infinite alternate"></div><style>@keyframes __sc{from{top:4%}to{top:94%}}</style>';
    document.body.appendChild(d);
  }, [bb.x, bb.y, bb.width, bb.height]);
  await sleep(ms);
  await page.evaluate(() => { const d = document.getElementById('__scan'); if (d) d.remove(); });
}

async function moveTo(page, x, y) {
  const steps = Math.max(8, Math.round(Math.hypot(x - mouse.x, y - mouse.y) / 25));
  await page.mouse.move(x, y, { steps });
  mouse = { x, y };
}

/** Scroll into view, glide the cursor over, pause, click. */
async function click(page, locator, { pause = 450, after = 700 } = {}) {
  const l = locator.first();
  await l.waitFor({ state: 'visible', timeout: 45000 });
  await l.scrollIntoViewIfNeeded();
  const b = await l.boundingBox();
  await moveTo(page, b.x + b.width / 2, b.y + b.height / 2);
  await sleep(pause);
  await page.mouse.down(); await page.mouse.up();
  await sleep(after);
}

async function hover(page, locator, ms = 600) {
  const l = locator.first();
  await l.scrollIntoViewIfNeeded();
  const b = await l.boundingBox();
  await moveTo(page, b.x + b.width / 2, b.y + b.height / 2);
  await sleep(ms);
}

/** Click a field then type at a readable pace. */
async function type(page, locator, text, { delay = 45, clear = true } = {}) {
  await click(page, locator, { pause: 250, after: 150 });
  if (clear) { await page.keyboard.press('Control+A'); await page.keyboard.press('Backspace'); }
  await page.keyboard.type(text, { delay });
  await sleep(300);
}

/** Smooth scroll of the page (or of the element under the cursor) by dy pixels. */
async function scroll(page, dy, ms = 900) {
  const n = Math.max(1, Math.round(ms / 60));
  for (let i = 0; i < n; i++) { await page.mouse.wheel(0, dy / n); await sleep(60); }
  await sleep(300);
}

/** Shows an email as the recipient sees it, in a mail-style panel over the page. */
async function emailOverlay(page, { html: raw, subject, to, from = 'Assemvo Events' }) {
  const html = require('./org').inlineImages(raw);
  await page.evaluate(([html, subject, to, from]) => {
    const o = document.createElement('div'); o.id = '__mail';
    o.style.cssText = 'position:fixed;inset:0;z-index:2147483600;background:rgba(10,10,20,.55);display:flex;align-items:center;justify-content:center;font-family:-apple-system,Segoe UI,Helvetica,Arial,sans-serif;opacity:0;transition:opacity .4s';
    const box = document.createElement('div');
    box.style.cssText = 'width:820px;height:830px;background:#fff;border-radius:14px;overflow:hidden;display:flex;flex-direction:column;box-shadow:0 20px 60px rgba(0,0,0,.45)';
    const esc = t => String(t).replace(/[&<>]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' }[c]));
    box.innerHTML = '<div style="padding:14px 20px;border-bottom:1px solid #e5e7eb;background:#f8f9fb"><div style="font-size:12px;letter-spacing:1.5px;text-transform:uppercase;color:#6b7280;margin-bottom:6px">Email inbox</div><div style="font-size:19px;font-weight:700;color:#111;margin-bottom:4px">' + esc(subject) + '</div><div style="font-size:14px;color:#4b5563"><b>' + esc(from) + '</b> &nbsp;to ' + esc(to) + '</div></div>';
    const f = document.createElement('iframe'); f.style.cssText = 'flex:1;border:0;width:100%'; f.srcdoc = html;
    box.appendChild(f); o.appendChild(box); document.body.appendChild(o);
    requestAnimationFrame(() => { o.style.opacity = 1; });
  }, [html, subject, to, from]);
  await sleep(2500);
}

async function closeOverlay(page) {
  await page.evaluate(() => { const o = document.getElementById('__mail'); if (o) o.remove(); });
  await sleep(500);
}

/** Scrolls inside the email panel. */
async function scrollEmail(page, dy, ms = 1400) {
  await moveTo(page, 720, 520);
  await scroll(page, dy, ms);
}

module.exports = { showCard, hideCard, scanEffect, launch, context, caption, titleCard, click, hover, type, scroll, moveTo, sleep, emailOverlay, closeOverlay, scrollEmail, W, H };
