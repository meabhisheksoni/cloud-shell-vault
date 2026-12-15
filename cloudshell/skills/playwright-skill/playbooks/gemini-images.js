/**
 * Parallel Google Gemini (gemini.google.com) image generation & clean crop extractor over CDP (:9222).
 * Runs a dynamic 3-tab background worker pool so prompts generate concurrently (~3-4x faster) with quota abort safety.
 */
const fs = require('node:fs');
const path = require('node:path');
const { writePerfRun } = require('../lib/scout');

const DEFAULT_GEMINI_URL = 'https://gemini.google.com/app';
const QUOTA_RE = /(something went wrong|unable to create|cannot generate|can't generate|quota|reached your limit|too many requests)/i;

async function resolveGeminiAppUrl(ctx, explicitUrl) {
  if (explicitUrl) return explicitUrl;
  const open = ctx.pages().find((p) => p.url().includes('gemini.google.com'));
  if (!open) return DEFAULT_GEMINI_URL;
  const m = open.url().match(/^https:\/\/gemini\.google\.com(\/u\/\d+)?/);
  return m ? `https://gemini.google.com${m[1] || ''}/app` : DEFAULT_GEMINI_URL;
}

async function generateOneInTab(page, cdp, baseUrl, item, { format = 'png', cropWatermark = true, minWidth = 900, portraitOnly = false } = {}) {
  await page.goto(baseUrl, { waitUntil: 'domcontentloaded', timeout: 30000 });
  if (page.url().includes('accounts.google.com')) {
    const err = new Error('Gemini login required (redirected to accounts.google.com)');
    err.code = 'ANTI_BOT_GATE';
    throw err;
  }
  const promptBox = page.locator('div[aria-label="Enter a prompt for Gemini"], rich-textarea [contenteditable="true"]').first();
  await promptBox.waitFor({ state: 'visible', timeout: 20000 });

  const prevSrcs = await page.evaluate(() => [...document.querySelectorAll('img')].map((i) => i.src).filter(Boolean));
  await promptBox.click();
  await cdp.send('Input.insertText', { text: String(item.prompt) });

  const sendBtn = page.locator('button[aria-label*="Send"], button.send-button').first();
  if (await sendBtn.isVisible().catch(() => false)) await sendBtn.click();
  else await page.keyboard.press('Enter');

  let ready = null;
  for (let p = 0; p < 55; p++) {
    await page.waitForTimeout(2000);
    const state = await page.evaluate(({ seen, minW }) => {
      const imgs = [...document.querySelectorAll('img')]
        .filter((img) => img.naturalWidth >= minW && img.naturalHeight >= minW && !seen.includes(img.src))
        .map((img) => ({ src: img.src, nw: img.naturalWidth, nh: img.naturalHeight }));
      const generating = !!document.querySelector('mat-spinner, button[aria-label*="Stop"], [aria-label*="Stop response"]');
      const respText = [...document.querySelectorAll('model-response, message-content, [data-message-author-role="model"]')]
        .map((el) => (el.innerText || '').trim())
        .filter(Boolean)
        .join(' | ');
      return { imgs, generating, respText: respText.slice(0, 240) };
    }, { seen: prevSrcs, minW: minWidth });

    if (state.imgs.length > 0 && !state.generating) {
      ready = state.imgs[state.imgs.length - 1];
      break;
    }
    if (!state.generating && p > 8 && state.imgs.length === 0 && QUOTA_RE.test(state.respText)) {
      const err = new Error(`Gemini quota/error: ${state.respText}`);
      err.code = 'ANTI_BOT_GATE';
      throw err;
    }
  }
  if (!ready) throw new Error(`Timeout waiting for Gemini image: ${item.id || item.filename}`);
  if (portraitOnly && ready.nh <= ready.nw) throw new Error(`Non-portrait output ${ready.nw}x${ready.nh}`);

  const mime = format === 'jpeg' ? 'image/jpeg' : 'image/png';
  const extracted = await page.evaluate(async ({ targetSrc, minW, crop, outMime }) => {
    const imgs = [...document.querySelectorAll('img')].filter((i) => i.src === targetSrc && i.naturalWidth >= minW);
    const img = imgs[imgs.length - 1];
    if (!img) return { error: 'Image node missing' };
    await img.decode().catch(() => {});
    const nw = img.naturalWidth;
    const nh = img.naturalHeight;
    const sx = crop ? Math.round(nw * 0.04) : 0;
    const sw = crop ? Math.round(nw * 0.92) : nw;
    const sh = crop ? Math.round(nh * 0.92) : nh;
    const c = document.createElement('canvas');
    c.width = sw;
    c.height = sh;
    c.getContext('2d').drawImage(img, sx, 0, sw, sh, 0, 0, sw, sh);
    return {
      sw,
      sh,
      dataUrl: outMime === 'image/jpeg' ? c.toDataURL('image/jpeg', 0.96) : c.toDataURL('image/png'),
    };
  }, { targetSrc: ready.src, minW: minWidth, crop: cropWatermark, outMime: mime });

  if (extracted.error) throw new Error(extracted.error);
  return { width: extracted.sw, height: extracted.sh, buf: Buffer.from(extracted.dataUrl.split(',')[1], 'base64') };
}

async function generateBatchImages(chromium, items, outDir, opts = {}) {
  const concurrency = Math.min(4, Math.max(1, opts.concurrency ?? 3));
  fs.mkdirSync(outDir, { recursive: true });
  const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
  const ctx = browser.contexts()[0];
  const baseUrl = await resolveGeminiAppUrl(ctx, opts.geminiUrl);
  const t0 = Date.now();
  const pending = items.filter((item) => {
    const p = path.join(outDir, item.filename);
    return !fs.existsSync(p) || fs.statSync(p).size < 100000;
  });

  let cursor = 0;
  let sharedAbort = null;
  const results = [];
  const failures = [];

  async function runWorker() {
    const page = await ctx.newPage();
    const cdp = await ctx.newCDPSession(page);
    try {
      while (!sharedAbort) {
        const idx = cursor++;
        if (idx >= pending.length) break;
        const item = pending[idx];
        const outPath = path.join(outDir, item.filename);
        const st = Date.now();
        try {
          const res = await generateOneInTab(page, cdp, baseUrl, item, opts);
          const tmp = `${outPath}.tmp-${process.pid}`;
          try {
            fs.writeFileSync(tmp, res.buf);
            fs.renameSync(tmp, outPath);
          } finally {
            if (fs.existsSync(tmp)) fs.unlinkSync(tmp);
          }
          results.push({ id: item.id, file: outPath, dims: `${res.width}x${res.height}`, ms: Date.now() - st });
        } catch (err) {
          if (err.code === 'ANTI_BOT_GATE') sharedAbort = err;
          failures.push({ id: item.id || item.filename, err: err.message });
        }
      }
    } finally {
      await cdp.detach().catch(() => {});
      await page.close().catch(() => {});
    }
  }

  try {
    const workers = Array.from({ length: Math.min(concurrency, Math.max(1, pending.length)) }, () => runWorker());
    await Promise.all(workers);
    writePerfRun('gemini-images', {
      mode: `cdp-pool-${concurrency}`,
      totalMs: Date.now() - t0,
      ok: failures.length === 0,
      steps: results.map((r) => ({ step: r.id || path.basename(r.file), ok: true, ms: r.ms })),
    });
    return { generated: results.length, skipped: items.length - pending.length, results, failures, abortedByGate: Boolean(sharedAbort) };
  } finally {
    await browser.close().catch(() => {});
  }
}

module.exports = { DEFAULT_GEMINI_URL, resolveGeminiAppUrl, generateOneInTab, generateBatchImages };
