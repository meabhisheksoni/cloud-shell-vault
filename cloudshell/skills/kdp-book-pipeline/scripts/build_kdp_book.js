/**
 * Reusable KDP Paperback Interior + Front/Wraparound Cover PDF Generator
 * Uses cached headless Chromium (zero extra npm/pip dependencies).
 *
 * Usage:
 *   PLAYWRIGHT_BROWSERS_PATH=/tmp/pw-browsers node ~/.gemini/config/skills/playwright-skill/run.js \
 *     ~/.gemini/config/skills/kdp-book-pipeline/scripts/build_kdp_book.js \
 *     --dir /tmp/coloring-book \
 *     --title "ANIMALS & FLOWERS" \
 *     --subtitle "COLORING BOOK" \
 *     --badge "Cute & Easy Bold Pages • Ages 4–8" \
 *     --blurb "Spark your child's imagination with adorable illustrations and bold outlines designed for ages 4–8."
 */
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require('playwright');

function parseArgs(argv) {
  const opts = {
    dir: '/tmp/kdp-book',
    title: 'KIDS COLORING',
    subtitle: 'COLORING BOOK',
    badge: 'Fun & Easy Bold Pages • Ages 4–8',
    blurb: "Spark your child's creativity with bold, easy-to-color illustrations designed for young artists.",
    trimW: 8.5,
    trimH: 11,
  };
  for (let i = 0; i < argv.length; i++) {
    const k = argv[i];
    const v = argv[i + 1];
    if (k === '--dir' && v) { opts.dir = v; i++; }
    else if (k === '--title' && v) { opts.title = v; i++; }
    else if (k === '--subtitle' && v) { opts.subtitle = v; i++; }
    else if (k === '--badge' && v) { opts.badge = v; i++; }
    else if (k === '--blurb' && v) { opts.blurb = v; i++; }
  }
  return opts;
}

function findHeadlessChrome() {
  const base = process.env.PLAYWRIGHT_BROWSERS_PATH || '/tmp/pw-browsers';
  if (fs.existsSync(base)) {
    for (const entry of fs.readdirSync(base)) {
      if (entry.startsWith('chromium_headless_shell-')) {
        const candidate = path.join(base, entry, 'chrome-headless-shell-linux64', 'chrome-headless-shell');
        if (fs.existsSync(candidate)) return candidate;
      }
    }
  }
  return undefined;
}

function toDataUri(filePath) {
  const ext = path.extname(filePath).slice(1).toLowerCase() || 'png';
  return `data:image/${ext === 'jpg' ? 'jpeg' : ext};base64,${fs.readFileSync(filePath).toString('base64')}`;
}

function escapeHtml(s) {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

(async () => {
  const opts = parseArgs(process.argv.slice(2));
  const pages = fs
    .readdirSync(opts.dir)
    .filter((f) => /^page_\d+\.(png|jpe?g|webp)$/i.test(f))
    .sort();
  if (!pages.length) throw new Error(`No page_XX.png files found in ${opts.dir}`);

  const coverRaw = ['cover_raw.png', 'cover_raw.jpg', 'cover_raw.webp']
    .map((f) => path.join(opts.dir, f))
    .find((p) => fs.existsSync(p));
  if (!coverRaw) throw new Error(`cover_raw.png not found in ${opts.dir}`);

  // Single-sided layout: Title (1) + Notice (2) + 2*N pages + Certificate + Blank End
  let totalPages = 2 + pages.length * 2 + 2;
  const padBlanks = totalPages < 24 ? 24 - totalPages : 0;
  totalPages += padBlanks;

  // KDP white-paper spine thickness: 0.002252 in/page; 0.125 in bleed on outer edges
  const spineIn = Number((totalPages * 0.002252).toFixed(3));
  const panelW = opts.trimW + 0.125;
  const coverW = Number((panelW * 2 + spineIn).toFixed(3));
  const coverH = Number((opts.trimH + 0.25).toFixed(3));

  const executablePath = findHeadlessChrome();
  const browser = await chromium.launch({ headless: true, ...(executablePath ? { executablePath } : {}) });

  try {
    const pageUris = pages.map((f, idx) => ({ num: idx + 1, uri: toDataUri(path.join(opts.dir, f)) }));

    // 1. KDP Interior PDF
    const p1 = await browser.newPage();
    const interiorHtml = `<!DOCTYPE html><html><head><meta charset="utf-8"><style>
      @page { size: ${opts.trimW}in ${opts.trimH}in; margin: 0; }
      * { box-sizing: border-box; margin: 0; padding: 0; }
      body { font-family: 'DejaVu Sans', Arial, sans-serif; background: #fff; color: #111; }
      .sheet { width: ${opts.trimW}in; height: ${opts.trimH}in; padding: 0.55in; display: flex; flex-direction: column; align-items: center; justify-content: center; page-break-after: always; }
      .sheet:last-child { page-break-after: auto; }
      .box { width: 100%; height: 100%; border: 6px solid #111; border-radius: 28px; padding: 0.9in 0.7in; display: flex; flex-direction: column; align-items: center; justify-content: space-between; text-align: center; }
      .t { font-size: 42pt; font-weight: 800; line-height: 1.15; }
      .sub { font-size: 18pt; margin-top: 14px; font-weight: 600; }
      .belongs { width: 85%; border: 3px dashed #222; border-radius: 18px; padding: 26px 22px; font-size: 17pt; font-weight: 700; }
      .line { border-bottom: 3px solid #111; height: 42px; margin-top: 18px; }
      .art { width: 100%; height: 100%; display: flex; align-items: center; justify-content: center; }
      .art img { max-width: 100%; max-height: 100%; object-fit: contain; }
    </style></head><body>
      <div class="sheet"><div class="box">
        <div><div class="t">${escapeHtml(opts.title)}<br/>${escapeHtml(opts.subtitle)}</div><div class="sub">${escapeHtml(opts.badge)}</div></div>
        <div style="font-size:46pt;letter-spacing:16px;">★ ☆ ★ ☆ ★</div>
        <div class="belongs">THIS BOOK BELONGS TO:<div class="line"></div></div>
      </div></div>
      <div class="sheet"><div style="text-align:center;max-width:5.5in;font-size:13pt;line-height:1.7;color:#555;">
        <strong style="color:#111;font-size:16pt;">Single-Sided Pages</strong><br/><br/>
        Printed single-sided with blank reverse pages to reduce bleed-through from crayons, pencils, and markers.
      </div></div>
      ${pageUris.map((p) => `<div class="sheet"><div class="art"><img src="${p.uri}"/></div></div><div class="sheet"></div>`).join('\n')}
      ${Array.from({ length: padBlanks }, () => `<div class="sheet"></div>`).join('\n')}
      <div class="sheet"><div class="box" style="justify-content:center;gap:28px;">
        <div style="font-size:44pt;letter-spacing:14px;">☆ ★ ☆ ★ ☆</div>
        <div style="font-size:36pt;font-weight:800;">GREAT JOB,<br/>SUPER ARTIST!</div>
        <div style="font-size:17pt;line-height:1.6;max-width:85%;">You completed all ${pages.length} creative pages!</div>
        <div class="belongs">AWARDED TO:<div class="line"></div></div>
      </div></div>
      <div class="sheet"></div>
    </body></html>`;
    await p1.setContent(interiorHtml, { waitUntil: 'load' });
    const interiorPdf = path.join(opts.dir, `kdp_interior_${totalPages}p.pdf`);
    await p1.pdf({ path: interiorPdf, width: `${opts.trimW}in`, height: `${opts.trimH}in`, printBackground: true });
    await p1.close();

    // 2. Front Cover PNG + KDP Wraparound Cover PDF
    const coverUri = toDataUri(coverRaw);
    const sampleIdx = [0, 1, Math.min(4, pageUris.length - 1), pageUris.length - 1];
    const samples = sampleIdx.map((i) => pageUris[i].uri);

    const fp = await browser.newPage({ viewport: { width: 850, height: 1100 }, deviceScaleFactor: 2 });
    await fp.setContent(`<!DOCTYPE html><html><head><meta charset="utf-8"><style>
      * { box-sizing:border-box; margin:0; padding:0; }
      body { width:850px; height:1100px; overflow:hidden; font-family:'DejaVu Sans',Arial,sans-serif; }
      .c { position:relative; width:850px; height:1100px; }
      img.bg { position:absolute; inset:0; width:100%; height:100%; object-fit:cover; object-position:center bottom; }
      .tz { position:absolute; top:20px; left:24px; width:640px; display:flex; flex-direction:column; align-items:flex-start; gap:6px; }
      .t1 { font-size:44px; font-weight:900; line-height:1.04; color:#ffe24a; -webkit-text-stroke:3px #172b5f; text-shadow:0 4px 0 #172b5f,0 8px 16px rgba(10,25,65,.45); white-space:nowrap; }
      .t2 { font-size:38px; font-weight:900; line-height:1.04; color:#fff; -webkit-text-stroke:2.6px #172b5f; text-shadow:0 4px 0 #172b5f,0 8px 16px rgba(10,25,65,.45); white-space:nowrap; }
      .pill { margin-top:2px; background:linear-gradient(135deg,#ff5f6d,#ff8c42); color:#fff; font-size:16px; font-weight:800; padding:6px 16px; border-radius:999px; border:2.5px solid #fff; box-shadow:0 4px 12px rgba(0,0,0,.28); }
    </style></head><body><div class="c"><img class="bg" src="${coverUri}"/><div class="tz">
      <div class="t1">${escapeHtml(opts.title)}</div><div class="t2">${escapeHtml(opts.subtitle)}</div><div class="pill">${escapeHtml(opts.badge)}</div>
    </div></div></body></html>`, { waitUntil: 'load' });
    const frontPng = path.join(opts.dir, 'book_cover_front.png');
    await fp.screenshot({ path: frontPng });
    await fp.close();

    const kp = await browser.newPage({ viewport: { width: Math.round(coverW * 96), height: Math.round(coverH * 96) }, deviceScaleFactor: 1 });
    await kp.setContent(`<!DOCTYPE html><html><head><meta charset="utf-8"><style>
      @page { size: ${coverW}in ${coverH}in; margin: 0; }
      * { box-sizing:border-box; margin:0; padding:0; }
      body { width:${coverW}in; height:${coverH}in; font-family:'DejaVu Sans',Arial,sans-serif; }
      .wrap { width:${coverW}in; height:${coverH}in; display:flex; overflow:hidden; background:linear-gradient(180deg,#1ea7ff 0%,#7ad7ff 55%,#7fd957 82%,#4eb837 100%); }
      .back { width:${panelW}in; height:${coverH}in; padding:0.75in 0.75in 0.7in 0.8in; display:flex; flex-direction:column; justify-content:space-between; }
      .spine { width:${spineIn}in; height:${coverH}in; background:#1790e8; }
      .front { width:${panelW}in; height:${coverH}in; position:relative; overflow:hidden; }
      .front img.bg { position:absolute; inset:0; width:100%; height:100%; object-fit:cover; object-position:center bottom; }
      .ft { position:absolute; top:0.28in; left:0.32in; width:6.45in; display:flex; flex-direction:column; align-items:flex-start; gap:0.06in; }
      .t1 { font-size:43pt; font-weight:900; line-height:1.04; color:#ffe24a; -webkit-text-stroke:2.8px #172b5f; text-shadow:0 4px 0 #172b5f,0 8px 16px rgba(10,25,65,.45); white-space:nowrap; }
      .t2 { font-size:37pt; font-weight:900; line-height:1.04; color:#fff; -webkit-text-stroke:2.5px #172b5f; text-shadow:0 4px 0 #172b5f,0 8px 16px rgba(10,25,65,.45); white-space:nowrap; }
      .pill { margin-top:0.02in; background:linear-gradient(135deg,#ff5f6d,#ff8c42); color:#fff; font-size:15.5pt; font-weight:800; padding:0.07in 0.19in; border-radius:999px; border:2.5px solid #fff; box-shadow:0 4px 12px rgba(0,0,0,.28); }
      .card { background:rgba(255,255,255,.94); border-radius:26px; border:4px solid #fff; padding:0.34in 0.4in; box-shadow:0 10px 26px rgba(14,45,92,.18); }
      .bh { font-size:24pt; font-weight:900; color:#172b5f; text-align:center; margin-bottom:0.12in; }
      .bc { font-size:13pt; line-height:1.55; color:#243754; text-align:center; }
      .thumbs { display:grid; grid-template-columns:repeat(2,1fr); gap:0.22in; margin-top:0.22in; }
      .thumb { background:#fff; border:4px solid #172b5f; border-radius:18px; padding:0.12in; height:2.65in; display:flex; align-items:center; justify-content:center; box-shadow:0 6px 14px rgba(0,0,0,.14); }
      .thumb img { max-width:100%; max-height:100%; object-fit:contain; }
      .blist { background:rgba(255,255,255,.94); border-radius:16px; padding:0.16in 0.22in; font-size:10.5pt; font-weight:700; color:#172b5f; line-height:1.55; max-width:4.85in; }
    </style></head><body><div class="wrap">
      <div class="back">
        <div>
          <div class="card"><div class="bh">Hours of Creative Fun!</div><div class="bc">${escapeHtml(opts.blurb)}</div></div>
          <div class="thumbs">${samples.map((s) => `<div class="thumb"><img src="${s}"/></div>`).join('')}</div>
        </div>
        <div><div class="blist">
          ✓ ${pages.length} Unique High-Resolution Illustrations<br/>
          ✓ Single-Sided Pages to Prevent Bleed-Through<br/>
          ✓ Large ${opts.trimW}&quot; x ${opts.trimH}&quot; Trim Size
        </div></div>
      </div>
      <div class="spine"></div>
      <div class="front"><img class="bg" src="${coverUri}"/><div class="ft">
        <div class="t1">${escapeHtml(opts.title)}</div><div class="t2">${escapeHtml(opts.subtitle)}</div><div class="pill">${escapeHtml(opts.badge)}</div>
      </div></div>
    </div></body></html>`, { waitUntil: 'load' });
    const kdpCoverPdf = path.join(opts.dir, 'book_cover_kdp.pdf');
    await kp.pdf({ path: kdpCoverPdf, width: `${coverW}in`, height: `${coverH}in`, printBackground: true });
    await kp.screenshot({ path: path.join(opts.dir, 'cover_kdp_preview.png') });
    await kp.close();

    console.log(JSON.stringify({ interiorPdf, kdpCoverPdf, frontPng, totalPages, coverW, coverH, spineIn }));
  } finally {
    await browser.close();
  }
})();
