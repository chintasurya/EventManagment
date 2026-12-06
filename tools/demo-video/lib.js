// Shared helpers for the demo recordings: visible cursor, captions, human-paced clicks and typing.
const { chromium } = require('playwright');

// 1600x900 CSS pixels at 2.4x density = 3840x2160 (4K UHD) frames.
const W = 1600, H = 900, DPR = Number(process.env.DPR || 2.4), JPEG_Q = Number(process.env.JPEG_Q || 88);
// Capture runs at about 10 fps in 4K, so our own motion (zooms, cursor) is recorded slowly and sped up in the edit.
const ZOOM_TR = 2500;

const CURSOR_JS = `
(() => {
  if (window.__demoCursor) return; window.__demoCursor = true;
  const add = () => {
    if (!document.documentElement || document.getElementById('__cur')) return;
    const c = document.createElement('div'); c.id = '__cur';
    c.style.cssText = 'position:fixed;z-index:2147483647;left:-40px;top:-40px;width:22px;height:22px;pointer-events:none;transition:transform .12s';
    c.innerHTML = '<svg width="22" height="22" viewBox="0 0 24 24"><path d="M4 2l16 9-7 2-3 7z" fill="#111" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg>';
    document.documentElement.appendChild(c);
    const ring = document.createElement('div'); ring.id = '__ring';
    ring.style.cssText = 'position:fixed;z-index:2147483646;width:34px;height:34px;margin:-17px 0 0 -17px;border-radius:50%;border:3px solid #ffcc00;opacity:0;pointer-events:none;transition:opacity .4s, transform .4s';
    document.documentElement.appendChild(ring);
  };
  document.addEventListener('mousemove', e => { add(); const c = document.getElementById('__cur'); if (c) { c.style.left = e.clientX - 3 + 'px'; c.style.top = e.clientY - 2 + 'px'; } }, true);
  document.addEventListener('mousedown', e => { add(); const r = document.getElementById('__ring'); if (r) { r.style.left = e.clientX + 'px'; r.style.top = e.clientY + 'px'; r.style.transition = 'none'; r.style.opacity = 1; r.style.transform = 'scale(.5)'; requestAnimationFrame(() => { r.style.transition = 'opacity .5s, transform .5s'; r.style.opacity = 0; r.style.transform = 'scale(1.4)'; }); } }, true);
})();`;

async function launch() {
  const proxy = process.env.HTTPS_PROXY ? { server: process.env.HTTPS_PROXY } : undefined;
  // The browser renders at 2.4x so screencast frames are 3840x2160 with sharp text.
  return chromium.launch({ executablePath: '/opt/pw-browsers/chromium-1243/chrome-linux64/chrome', proxy, args: [`--force-device-scale-factor=${DPR}`] });
}

async function context(browser, { timezoneId = 'America/Chicago' } = {}) {
  const ctx = await browser.newContext({
    viewport: { width: W, height: H }, timezoneId, locale: 'en-US', ignoreHTTPSErrors: true
  });
  await ctx.addInitScript(CURSOR_JS);
  return ctx;
}

const sleep = ms => new Promise(r => setTimeout(r, ms));

// Timeline of captions, title cards and zooms (seconds since the page, and its video, started).
let T0 = Date.now(), timeline = [], capture = null;
function mark(type, data = {}) { timeline.push({ t: (Date.now() - T0) / 1000, type, ...data }); }

/**
 * Starts the clock and a 4K frame capture of the page (Chrome screencast, JPEG frames on disk with timestamps).
 * Frames arrive only when the screen changes; build.py turns them into constant-rate video.
 */
async function start(page, dir) {
  const fs = require('fs'), path = require('path');
  fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
  const cdp = await page.context().newCDPSession(page);
  const frames = []; let n = 0;
  cdp.on('Page.screencastFrame', f => {
    cdp.send('Page.screencastFrameAck', { sessionId: f.sessionId }).catch(() => {});
    const name = `f${String(n++).padStart(6, '0')}.jpg`;
    fs.writeFile(path.join(dir, name), Buffer.from(f.data, 'base64'), () => {});
    frames.push([f.metadata.timestamp, name]);
  });
  T0 = Date.now(); timeline = [];
  await cdp.send('Page.startScreencast', { format: 'jpeg', quality: JPEG_Q, maxWidth: Math.round(W * DPR), maxHeight: Math.round(H * DPR) });
  capture = { cdp, frames, dir };
  return T0;
}

async function saveTimeline(name) {
  mark('end');
  const fs = require('fs');
  fs.writeFileSync(`timeline-${name}.json`, JSON.stringify(timeline, null, 1));
  if (capture) {
    await capture.cdp.send('Page.stopScreencast').catch(() => {});
    await sleep(1500);
    fs.writeFileSync(require('path').join(capture.dir, 'frames.json'), JSON.stringify({ t0: T0 / 1000, frames: capture.frames }));
    capture = null;
  }
}
// Extra time each caption stays up before the next action (the final cut plays at 2x).
const HOLD = Number(process.env.CAPTION_HOLD || 1800);
let mouse = { x: W / 2, y: H / 2 };

/** Caption bar at the bottom of the screen; null clears it. */
// CAPTIONS=0 records without the caption bar (build.py adds subtitles that match the edit).
const DRAW_CAPTIONS = process.env.CAPTIONS !== '0';
async function caption(page, text, step) {
  if (DRAW_CAPTIONS) await page.evaluate(([t, s]) => {
    let c = document.getElementById('__cap');
    if (!t) { if (c) c.remove(); return; }
    if (!c) {
      c = document.createElement('div'); c.id = '__cap';
      c.style.cssText = 'position:fixed;left:50%;bottom:26px;transform:translateX(-50%);z-index:2147483645;max-width:1100px;background:rgba(17,17,28,.92);color:#fff;font:600 21px/1.35 -apple-system,Segoe UI,Helvetica,Arial,sans-serif;padding:14px 24px;border-radius:12px;box-shadow:0 8px 30px rgba(0,0,0,.35);pointer-events:none;text-align:center';
      document.documentElement.appendChild(c);
    }
    c.textContent = t;
  }, [text, step || '']).catch(() => {});
  mark(text ? 'cap' : 'capoff', text ? { text, step: step || '' } : {});
  if (text) await sleep(HOLD);
}

/** Full-screen title card. */
async function titleCard(page, title, sub, ms = 3200, say) {
  await showCard(page, title, sub, say);
  await sleep(ms * 1.7);
  await hideCard(page);
}

async function hideCard(page) {
  await page.evaluate(() => { const d = document.getElementById('__title'); if (d) d.remove(); });
}

async function showCard(page, title, sub, say) {
  await page.evaluate(([t, s]) => {
    const d = document.createElement('div'); d.id = '__title';
    d.style.cssText = 'position:fixed;inset:0;z-index:2147483647;background:linear-gradient(135deg,#0b0b14 0%,#1b1340 55%,#3a0d4a 100%);color:#fff;display:flex;flex-direction:column;align-items:center;justify-content:center;font-family:-apple-system,Segoe UI,Helvetica,Arial,sans-serif;text-align:center;padding:40px';
    d.innerHTML = '<div style="font-size:15px;letter-spacing:4px;text-transform:uppercase;color:#00b5e2;margin-bottom:18px">Assemvo on Salesforce</div><div style="font-size:52px;font-weight:700;line-height:1.15;max-width:1100px">' + t + '</div>' + (s ? '<div style="font-size:22px;opacity:.85;margin-top:22px;max-width:1000px;line-height:1.45">' + s + '</div>' : '');
    document.documentElement.appendChild(d);
  }, [title, sub || '']);
  mark('title', { title, say: say || title });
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

/**
 * Smooth zoom in on a key element, hold, zoom back out. Scales <body> (or the email panel when one is open);
 * captions and the cursor sit outside it, so they stay sharp and in place.
 */
async function zoom(page, locator, { hold = 2600, max = 1.9, pad = 1.3 } = {}) {
  const l = locator.first();
  try { await l.waitFor({ state: 'visible', timeout: 20000 }); } catch (e) { return; }
  const b = await l.boundingBox();
  if (!b) return;
  // Inside a Lightning dialog, zoom the dialog itself: scaling <body> hides fixed-position dialogs.
  await l.evaluate(el => {
    let n = el; window.__zoomIn = null;
    while (n) {
      if (n.classList && n.classList.contains('slds-modal__container')) { window.__zoomIn = n; break; }
      n = n.parentNode || n.host;
    }
  }).catch(() => {});
  mark('zin');
  await page.evaluate(([b, max, pad, tr]) => {
    const W = innerWidth, H = innerHeight;
    const T = document.querySelector('#__mail > div') || window.__zoomIn || document.body;
    const s = Math.max(1.3, Math.min(max, W / (b.width * pad), (H - 170) / (b.height * pad)));
    const cx = W / 2, cy = (H - 90) / 2;
    const fx = Math.min(Math.max(b.x + b.width / 2, cx / s), W - (W - cx) / s);
    const fy = Math.min(Math.max(b.y + b.height / 2, cy / s), H - (H - cy) / s);
    const R = T.getBoundingClientRect();
    const tx = cx - s * fx + (s - 1) * R.left, ty = cy - s * fy + (s - 1) * R.top;
    window.__zoomT = T; window.__zoomOv = document.documentElement.style.overflow;
    document.documentElement.style.overflow = 'hidden';
    const cur = document.getElementById('__cur'); if (cur) { cur.style.transition = 'opacity .4s'; cur.style.opacity = 0; }
    T.style.transformOrigin = '0 0'; T.style.willChange = 'transform';
    T.style.transition = `transform ${tr}ms cubic-bezier(.45,0,.2,1)`;
    requestAnimationFrame(() => { T.style.transform = `translate(${tx}px, ${ty}px) scale(${s})`; });
  }, [b, max, pad, ZOOM_TR]);
  await sleep(ZOOM_TR + 80); mark('zind');
  await sleep(hold);
  mark('zouts');
  await page.evaluate(() => { const T = window.__zoomT; if (T) T.style.transform = 'translate(0px, 0px) scale(1)'; });
  await sleep(ZOOM_TR + 80);
  await page.evaluate(() => {
    const T = window.__zoomT; if (T) { T.style.transform = ''; T.style.transition = ''; T.style.willChange = ''; T.style.transformOrigin = ''; }
    document.documentElement.style.overflow = window.__zoomOv || '';
    const cur = document.getElementById('__cur'); if (cur) cur.style.opacity = 1;
  });
  mark('zout');
}

async function moveTo(page, x, y) {
  const steps = Math.max(14, Math.round(Math.hypot(x - mouse.x, y - mouse.y) / 14));
  const x0 = mouse.x, y0 = mouse.y;
  for (let i = 1; i <= steps; i++) {
    const k = i / steps, e = k < .5 ? 2 * k * k : 1 - Math.pow(-2 * k + 2, 2) / 2;
    await page.mouse.move(x0 + (x - x0) * e, y0 + (y - y0) * e);
    await sleep(22);
  }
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
    box.appendChild(f); o.appendChild(box); document.documentElement.appendChild(o);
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
  await moveTo(page, W / 2, 520);
  await scroll(page, dy, ms);
}

module.exports = { start, mark, saveTimeline, zoom, showCard, hideCard, scanEffect, launch, context, caption, titleCard, click, hover, type, scroll, moveTo, sleep, emailOverlay, closeOverlay, scrollEmail, W, H };
