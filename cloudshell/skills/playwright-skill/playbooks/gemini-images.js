/**
 * Single-Tab Google Gemini (gemini.google.com/u/N/image) image queue & clean extractor over CDP (:9222).
 * Uses ONE tab via New chat -> Images, monitors left-sidebar progress spinners, harvests finished chats,
 * counts successes vs generation errors, and retries failed items cleanly.
 */
const fs = require('node:fs');
const path = require('node:path');
const { writePerfRun } = require('../lib/scout');

const DEFAULT_GEMINI_URL = 'https://gemini.google.com/u/1/image';
const QUOTA_RE = /(something went wrong|unable to create|cannot generate|can't generate|quota|reached your limit|too many requests)/i;
const ERROR_TITLE_RE = /(error|failed)/i;

async function findLocalChrome() {
  const candidates = [
    '/tmp/pw-browsers/chromium_headless_shell-1234/chrome-headless-shell-linux64/chrome-headless-shell',
    '/tmp/pw-browsers/chromium_headless_shell-1259/chrome-headless-shell-linux64/chrome-headless-shell',
    '/usr/bin/chromium',
    '/usr/bin/google-chrome',
  ];
  return candidates.find((c) => fs.existsSync(c));
}

async function resolveGeminiUrl(ctx, explicitUrl) {
  if (explicitUrl) return explicitUrl;
  const open = ctx.pages().find((p) => p.url().includes('gemini.google.com'));
  if (!open) return DEFAULT_GEMINI_URL;
  const m = open.url().match(/^https:\/\/gemini\.google\.com(\/u\/\d+)?/);
  return m ? `https://gemini.google.com${m[1] || ''}/image` : DEFAULT_GEMINI_URL;
}

async function openImageComposer(page, baseUrl) {
  const newChatBtn = page.locator('a:has-text("New chat")').first();
  const imagesNav = page.locator('a[href$="/image"], a:has-text("Images")').first();
  if (await imagesNav.isVisible().catch(() => false)) {
    if (await newChatBtn.isVisible().catch(() => false)) {
      await newChatBtn.click().catch(() => {});
      await page.waitForTimeout(450);
    }
    await imagesNav.click().catch(() => {});
    await page.waitForTimeout(700);
  } else {
    await page.goto(baseUrl, { waitUntil: 'domcontentloaded', timeout: 25000 });
  }
  if (page.url().includes('accounts.google.com')) {
    const err = new Error('Gemini login required (redirected to accounts.google.com)');
    err.code = 'ANTI_BOT_GATE';
    throw err;
  }
  const box = page.locator('div[aria-label="Describe your image"], div[aria-label="Ask Gemini"], div[aria-label="Enter a prompt for Gemini"], rich-textarea [contenteditable="true"]').first();
  await box.waitFor({ state: 'visible', timeout: 20000 });
  return box;
}

async function listSidebarChats(page) {
  return page.evaluate(() => {
    const seen = new Set();
    const out = [];
    for (const a of document.querySelectorAll('a[href*="/app/"]')) {
      const r = a.getBoundingClientRect();
      if (r.left > 320 || r.height === 0) continue;
      const href = a.href;
      if (seen.has(href)) continue;
      seen.add(href);
      const hasSpinner = !!a.querySelector('mat-spinner, [role="progressbar"], svg[class*="spin"], .spinner, [class*="loading"], [class*="progress"]');
      out.push({
        title: (a.innerText || '').replace(/\s+/g, ' ').trim(),
        href,
        pathname: new URL(href).pathname,
        hasSpinner,
      });
    }
    return out;
  });
}

async function downloadAndSaveImage(ctx, getLocalPage, imgSrc, outPath, { format = 'jpeg', cropWatermark = false, fullRes = true } = {}) {
  const hiUrl = (fullRes && /googleusercontent\.com|lh3\.google/.test(imgSrc))
    ? imgSrc.replace(/=(?:[whs]\d+[^?#]*)$/, '=s0')
    : imgSrc;
  let resp = await ctx.request.get(hiUrl);
  if (!resp.ok() && hiUrl !== imgSrc) {
    resp = await ctx.request.get(imgSrc);
  }
  if (!resp.ok()) throw new Error(`HTTP ${resp.status()} downloading generated image`);
  const rawBuf = await resp.body();
  const ct = resp.headers()['content-type'] || 'image/webp';
  const outMime = format === 'png' ? 'image/png' : 'image/jpeg';
  const lp = await getLocalPage();
  const conv = await lp.evaluate(async ({ uri, crop, mime }) => {
    const img = new Image();
    img.src = uri;
    await img.decode();
    const nw = img.naturalWidth;
    const nh = img.naturalHeight;
    const sx = crop ? Math.round(nw * 0.04) : 0;
    const sw = crop ? Math.round(nw * 0.92) : nw;
    const sh = crop ? Math.round(nh * 0.92) : nh;
    const c = document.createElement('canvas');
    c.width = sw;
    c.height = sh;
    c.getContext('2d').drawImage(img, sx, 0, sw, sh, 0, 0, sw, sh);
    return { w: sw, h: sh, b64: (mime === 'image/jpeg' ? c.toDataURL('image/jpeg', 0.94) : c.toDataURL('image/png')).split(',')[1] };
  }, { uri: `data:${ct};base64,${rawBuf.toString('base64')}`, crop: cropWatermark, mime: outMime });

  const buf = Buffer.from(conv.b64, 'base64');
  const tmp = `${outPath}.tmp-${process.pid}`;
  try {
    fs.writeFileSync(tmp, buf);
    fs.renameSync(tmp, outPath);
  } finally {
    if (fs.existsSync(tmp)) fs.unlinkSync(tmp);
  }
  return { width: conv.w, height: conv.h, bytes: buf.length };
}

function normalizePromptKey(promptText) {
  return String(promptText || '')
    .replace(/^Strictly vertical 3:4 engraving artwork\.\s*/i, '')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 44);
}

async function readChatPane(page, minW) {
  return page.evaluate((mw) => {
    const pane = document.querySelector('bard-sidenav-content, mat-sidenav-content, [role="main"]') || document.body;
    const paneText = (pane ? pane.innerText : '').replace(/\s+/g, ' ').trim();
    const imgs = [...document.querySelectorAll('img')]
      .filter((i) => i.naturalWidth >= mw && i.naturalHeight >= mw)
      .map((i) => ({ src: i.src, nw: i.naturalWidth, nh: i.naturalHeight }));
    const hasImgTag = [...document.querySelectorAll('img')]
      .some((i) => (i.src || '').includes('googleusercontent.com') || (i.src || '').includes('lh3.google'));
    const generating = !!document.querySelector('mat-spinner, [aria-label*="Stop"], button[aria-label*="Stop"]');
    return { pathname: location.pathname, paneText, imgs, hasImgTag, generating };
  }, minW);
}

async function navigateAndVerifyChat(page, pathname, chatHref, prevText = '') {
  const anchor = page.locator(`a[href="${pathname}"]`).first();
  if (await anchor.isVisible().catch(() => false)) {
    await anchor.scrollIntoViewIfNeeded().catch(() => {});
    await anchor.click({ timeout: 5000 }).catch(() => {});
    for (let i = 0; i < 10; i++) {
      await page.waitForTimeout(300);
      const cur = await page.evaluate(() => ({
        p: location.pathname,
        t: (document.querySelector('bard-sidenav-content, mat-sidenav-content') || document.body).innerText.slice(0, 260),
      }));
      if (cur.p === pathname && cur.t !== prevText && cur.t.length > 20) return;
    }
  }
  await page.goto(chatHref, { waitUntil: 'domcontentloaded', timeout: 25000 }).catch(() => {});
  await page.waitForTimeout(1500);
}

async function harvestSidebarChats(page, ctx, getLocalPage, items, outDir, opts = {}) {
  const links = (await listSidebarChats(page)).slice(0, opts.scanLimit ?? 32);
  const minW = opts.minWidth ?? 700;
  let harvested = 0;
  let errorChats = 0;

  for (const lk of links) {
    const prevState = await readChatPane(page, minW);
    await navigateAndVerifyChat(page, lk.pathname, lk.href, prevState.paneText.slice(0, 260));
    let chat = await readChatPane(page, minW);
    if (chat.pathname !== lk.pathname) continue;

    const matched = items.find((it) => chat.paneText.includes(normalizePromptKey(it.prompt)));
    if (!matched) {
      if (ERROR_TITLE_RE.test(lk.title)) errorChats++;
      continue;
    }

    const outPath = path.join(outDir, matched.filename);
    if (fs.existsSync(outPath) && fs.statSync(outPath).size >= 100000) continue;

    // Wait up to 6s for high-res Googleusercontent image to decode on newly opened missing chats
    for (let w = 0; w < 6 && !chat.imgs.length; w++) {
      await page.waitForTimeout(1000);
      chat = await readChatPane(page, minW);
    }

    if (!chat.imgs.length) {
      errorChats++;
      continue;
    }
    const saved = await downloadAndSaveImage(ctx, getLocalPage, chat.imgs[chat.imgs.length - 1].src, outPath, opts);
    harvested++;
    console.log(`HARVESTED_SIDEBAR: ${matched.filename} (${saved.width}x${saved.height}) from "${lk.title}" [${lk.pathname}]`);
  }
  return { harvested, errorChats };
}

async function generateBatchSingleTab(chromium, items, outDir, opts = {}) {
  const waveSize = Math.min(5, Math.max(1, opts.waveSize ?? 4));
  const maxRetries = opts.maxRetries ?? 2;
  const maxItems = opts.limit ?? Infinity;
  fs.mkdirSync(outDir, { recursive: true });

  const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
  const ctx = browser.contexts()[0];
  const baseUrl = await resolveGeminiUrl(ctx, opts.geminiUrl);
  const t0 = Date.now();

  let page = ctx.pages().find((p) => p.url().includes('gemini.google.com/u/')) || ctx.pages().find((p) => p.url().includes('gemini.google.com')) || await ctx.newPage();
  await page.bringToFront().catch(() => {});
  const cdp = await ctx.newCDPSession(page);

  let localBrowser = null;
  let localPage = null;
  const getLocalPage = async () => {
    if (!localPage) {
      localBrowser = await chromium.launch({ executablePath: await findLocalChrome(), args: ['--no-sandbox', '--disable-gpu'] });
      localPage = await localBrowser.newPage();
    }
    return localPage;
  };

  try {
    await page.goto(baseUrl, { waitUntil: 'domcontentloaded', timeout: 25000 });
    await page.waitForTimeout(2000);

    // 1. Audit and harvest any completed backend images from left sidebar before sending new prompts
    const initialAudit = opts.skipInitialHarvest
      ? { harvested: 0, errorChats: 0 }
      : await harvestSidebarChats(page, ctx, getLocalPage, items, outDir, opts);

    const getPending = () => items.filter((it) => {
      const p = path.join(outDir, it.filename);
      return !fs.existsSync(p) || fs.statSync(p).size < 100000;
    });

    const results = [];
    const failedCounts = new Map();
    let totalErrorsSeen = initialAudit.errorChats;
    let round = 0;

    while (round <= maxRetries) {
      let pending = getPending().slice(0, maxItems);
      if (pending.length === 0) break;
      round++;
      const currentWaveSize = round === 1 ? waveSize : 1; // retry solo on round > 1
      console.log(`ROUND ${round}: ${pending.length} pending plates (waveSize=${currentWaveSize})`);

      for (let i = 0; i < pending.length; i += currentWaveSize) {
        const wave = pending.slice(i, i + currentWaveSize);
        const queued = [];

        for (const item of wave) {
          const box = await openImageComposer(page, baseUrl);
          const prevSidebar = new Set((await listSidebarChats(page)).map((x) => x.href));
          const promptText = round > 1 ? `Strictly vertical 3:4 engraving artwork. ${item.prompt}` : String(item.prompt);

          await box.click();
          await page.waitForTimeout(200);
          await cdp.send('Input.insertText', { text: promptText });
          await page.waitForTimeout(250);

          const sendBtn = page.locator('button[aria-label*="Send"], button.send-button').first();
          if (await sendBtn.isVisible().catch(() => false)) await sendBtn.click();
          else await page.keyboard.press('Enter');

          // Confirm sidebar item spawned for this submission before clicking New chat
          let spawned = null;
          for (let w = 0; w < 24; w++) {
            await page.waitForTimeout(500);
            const cur = await listSidebarChats(page);
            spawned = cur.find((x) => !prevSidebar.has(x.href));
            if (spawned) break;
          }
          if (!spawned && wave.length === 1) {
            spawned = { href: page.url(), pathname: new URL(page.url()).pathname, title: item.filename };
          }
          if (spawned) queued.push({ item, chatHref: spawned.href, pathname: spawned.pathname, st: Date.now() });
          console.log(`QUEUED: ${item.filename} -> ${spawned ? spawned.pathname : page.url()}`);
        }

        // Wait cleanly for sidebar spinners in this wave to complete
        const deadline = Date.now() + 120000;
        while (Date.now() < deadline) {
          await page.waitForTimeout(4000);
          const cur = await listSidebarChats(page);
          const active = queued.some((q) => {
            const row = cur.find((x) => x.pathname === q.pathname);
            return row && row.hasSpinner;
          });
          if (!active) break;
        }

        // Inspect each queued chat in the SAME single tab, verifying both pathname and user prompt
        const minW = opts.minWidth ?? 700;
        for (const q of queued) {
          const prevPane = await readChatPane(page, minW);
          if (prevPane.pathname !== q.pathname) {
            await navigateAndVerifyChat(page, q.pathname, q.chatHref, prevPane.paneText.slice(0, 260));
          }

          const promptKey = normalizePromptKey(q.item.prompt);
          let ready = null;
          let errMsg = '';
          for (let p = 0; p < 50; p++) {
            await page.waitForTimeout(p === 0 ? 1500 : 1800);
            const st = await readChatPane(page, minW);
            const pathOk = st.pathname === q.pathname;
            const promptOk = st.paneText.includes(promptKey);

            if (pathOk && promptOk && st.imgs.length > 0 && !st.generating) {
              ready = st.imgs[st.imgs.length - 1];
              break;
            }
            if (pathOk && !st.generating && p > 8 && QUOTA_RE.test(st.paneText.slice(-300))) {
              errMsg = st.paneText.slice(-300);
              break;
            }
          }

          if (ready) {
            const outPath = path.join(outDir, q.item.filename);
            const saved = await downloadAndSaveImage(ctx, getLocalPage, ready.src, outPath, opts);
            results.push({ id: q.item.filename, file: outPath, dims: `${saved.width}x${saved.height}`, ms: Date.now() - q.st });
            console.log(`SAVED: ${q.item.filename} (${saved.width}x${saved.height})`);
          } else {
            totalErrorsSeen++;
            failedCounts.set(q.item.filename, (failedCounts.get(q.item.filename) || 0) + 1);
            console.log(`FAILED_ITEM: ${q.item.filename} ${errMsg || 'no image returned'}`);
            if (QUOTA_RE.test(errMsg) && /quota|reached your limit/i.test(errMsg)) {
              const err = new Error(`Gemini quota reached: ${errMsg}`);
              err.code = 'ANTI_BOT_GATE';
              throw err;
            }
          }
        }
      }
    }

    const stillMissing = getPending().map((x) => x.filename);
    const summary = {
      mode: 'single-tab-sidebar-queue',
      initialHarvested: initialAudit.harvested,
      initialErrorChats: initialAudit.errorChats,
      generated: results.length,
      totalErrorsObserved: totalErrorsSeen,
      remainingMissing: stillMissing.length,
      stillMissing,
      totalMs: Date.now() - t0,
    };
    writePerfRun('gemini-images', {
      mode: 'single-tab-sidebar-queue',
      totalMs: summary.totalMs,
      ok: stillMissing.length === 0,
      steps: results.map((r) => ({ step: r.id, ok: true, ms: r.ms })),
    });
    return summary;
  } finally {
    await cdp.detach().catch(() => {});
    await localBrowser?.close().catch(() => {});
    await browser.close().catch(() => {});
  }
}

module.exports = {
  DEFAULT_GEMINI_URL,
  resolveGeminiUrl,
  openImageComposer,
  generateBatchImages: generateBatchSingleTab,
  generateBatchSingleTab,
};
