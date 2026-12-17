/**
 * Pipelined CDP helpers for low-latency remote-tunnel browser control (127.0.0.1:9222).
 * Avoids sequential per-character and per-step round-trip delays over SSH tunnels.
 */
const { performance } = require('node:perf_hooks');

async function connectCdpPage(chromium, urlMatch, fallbackUrl, opts = {}) {
  const {
    newTab = false,
    bringFront = false,
    endpoint = process.env.CDP_ENDPOINT || 'http://127.0.0.1:9222',
  } = opts;
  const browser = await chromium.connectOverCDP(endpoint);
  const ctx = browser.contexts()[0] || (await browser.newContext());
  let page = !newTab && urlMatch ? ctx.pages().find((p) => p.url().includes(urlMatch)) : null;
  if (!page) {
    page = await ctx.newPage();
    if (fallbackUrl) {
      await page.goto(fallbackUrl, { waitUntil: 'domcontentloaded' });
    }
  }
  if (bringFront) await page.bringToFront();
  const cdp = await ctx.newCDPSession(page);
  return { browser, ctx, page, cdp };
}

const VK_MAP = {
  Backspace: 8,
  Tab: 9,
  Enter: 13,
  Escape: 27,
  Delete: 46,
  F2: 113,
};

function resolveVirtualKey(key, explicitVk) {
  if (explicitVk) return explicitVk;
  if (VK_MAP[key]) return VK_MAP[key];
  if (typeof key === 'string' && key.length === 1) {
    return key.toUpperCase().charCodeAt(0);
  }
  return undefined;
}

/** Dispatch a single key press+release with Windows virtual key support (needed for Ctrl+A/Z/V over CDP). */
async function pressKey(cdp, key, code, modifiers = 0, windowsVirtualKeyCode) {
  const base = { key, code, modifiers };
  const vk = resolveVirtualKey(key, windowsVirtualKeyCode);
  if (vk) base.windowsVirtualKeyCode = vk;
  await Promise.all([
    cdp.send('Input.dispatchKeyEvent', { ...base, type: 'keyDown' }),
    cdp.send('Input.dispatchKeyEvent', { ...base, type: 'keyUp' }),
  ]);
}

/** Measure a single async step into an in-memory array with 0 network/disk overhead during execution. */
async function withTiming(metrics, step, fn) {
  const t0 = performance.now();
  try {
    const result = await fn();
    if (Array.isArray(metrics)) metrics.push({ step, ok: true, ms: Math.round(performance.now() - t0) });
    return result;
  } catch (err) {
    if (Array.isArray(metrics)) {
      metrics.push({
        step,
        ok: false,
        ms: Math.round(performance.now() - t0),
        err: String(err?.message || err).slice(0, 120),
      });
    }
    throw err;
  }
}

/** Fast DOM recon for visible interactive controls with semantic locator synthesis & destructive tagging. */
async function probeVisibleUI(page, limit = 40) {
  return page.evaluate((maxItems) => {
    const isVis = (el) => {
      if (!el) return false;
      const cs = getComputedStyle(el);
      if (cs.display === 'none' || cs.visibility === 'hidden' || cs.opacity === '0') return false;
      if (el.offsetParent === null && cs.position !== 'fixed') return false;
      const r = el.getBoundingClientRect();
      return r.width > 4 && r.height > 4;
    };
    const escAttr = (v) => String(v).replace(/\\/g, '\\\\').replace(/"/g, '\\"').slice(0, 80);
    const destructiveRe = /\b(publish|delete|remove|destroy|pay|buy|checkout|purchase|transfer|send|post|tweet|reply|comment|submit|confirm)\b/i;
    const controls = [];
    for (const el of document.querySelectorAll('button, a, input, textarea, select, [role="button"], [role="textbox"], [role="combobox"], .geItem, [data-testid]')) {
      if (!isVis(el)) continue;
      const r = el.getBoundingClientRect();
      const testId = el.getAttribute('data-testid');
      const aria = el.getAttribute('aria-label');
      const title = el.getAttribute('title');
      const nameAttr = el.getAttribute('name');
      const idAttr = el.id;
      const role = el.getAttribute('role') || el.tagName.toLowerCase();
      const label = (aria || title || testId || el.innerText || el.value || el.getAttribute('placeholder') || '')
        .trim()
        .replace(/\s+/g, ' ')
        .slice(0, 60);
      if (!label) continue;

      let selector = null;
      if (testId) selector = `[data-testid="${escAttr(testId)}"]`;
      else if (idAttr && !/[0-9]{4,}|[a-f0-9]{8,}/i.test(idAttr) && /^[A-Za-z_][A-Za-z0-9_-]*$/.test(idAttr)) selector = `#${idAttr}`;
      else if (aria) selector = `${el.tagName.toLowerCase()}[aria-label="${escAttr(aria)}"]`;
      else if (nameAttr) selector = `${el.tagName.toLowerCase()}[name="${escAttr(nameAttr)}"]`;
      else if (title) selector = `${el.tagName.toLowerCase()}[title="${escAttr(title)}"]`;

      let matchCount = 1;
      if (selector) {
        try { matchCount = document.querySelectorAll(selector).length; } catch { selector = null; }
      }
      const isDestructive = destructiveRe.test(label) || (el.tagName === 'BUTTON' && el.getAttribute('type') === 'submit');
      controls.push({
        tag: el.tagName,
        role,
        cls: (el.className || '').toString().slice(0, 45),
        label,
        selector,
        matchCount,
        isDestructive,
        cx: Math.round(r.left + r.width / 2),
        cy: Math.round(r.top + r.height / 2),
        w: Math.round(r.width),
        h: Math.round(r.height),
      });
      if (controls.length >= maxItems) break;
    }
    return { url: location.href, title: document.title, controls };
  }, limit);
}

/** Build and dispatch a pipelined mouse path in one Promise.all burst (1 RTT over SSH tunnels). */
async function dispatchMousePath(cdp, pts, prefixCmds = [], withButtons = true) {
  const cmds = [...prefixCmds];
  const rx = (v) => Math.round(v);
  const ry = (v) => Math.round(v);
  cmds.push(
    cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: rx(pts[0][0]), y: ry(pts[0][1]) }),
    cdp.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: rx(pts[0][0]), y: ry(pts[0][1]), button: 'left', clickCount: 1 })
  );
  for (let i = 1; i < pts.length; i++) {
    const ev = { type: 'mouseMoved', x: rx(pts[i][0]), y: ry(pts[i][1]) };
    if (withButtons) {
      ev.button = 'left';
      ev.buttons = 1;
    }
    cmds.push(cdp.send('Input.dispatchMouseEvent', ev));
  }
  const last = pts[pts.length - 1];
  cmds.push(
    cdp.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: rx(last[0]), y: ry(last[1]), button: 'left', clickCount: 1 })
  );
  await Promise.all(cmds);
}

/** Single-RTT click via pipelined CDP mouseMoved + mousePressed + mouseReleased. */
async function fastClick(cdp, x, y) {
  const px = Math.round(x);
  const py = Math.round(y);
  await Promise.all([
    cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: px, y: py }),
    cdp.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: px, y: py, button: 'left', clickCount: 1 }),
    cdp.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: px, y: py, button: 'left', clickCount: 1 }),
  ]);
}

/** Single-RTT drag-and-drop via pipelined CDP mouse events (replaces sequential mouse.move steps). */
async function fastDrag(cdp, x1, y1, x2, y2, midSteps = 2) {
  const pts = [[x1, y1]];
  for (let i = 1; i <= midSteps; i++) {
    const t = i / (midSteps + 1);
    pts.push([x1 + (x2 - x1) * t, y1 + (y2 - y1) * t]);
  }
  pts.push([x2, y2]);
  await dispatchMousePath(cdp, pts, [], true);
}

/** Select the first visible matching DOM input, overwrite via single-packet insertText, and submit. */
async function fastInputOverwrite(page, cdp, selector, matchFn, arg, value, pressEnter = true) {
  const found = await page.evaluate(
    ({ sel, fnStr, extra }) => {
      const pred = fnStr ? new Function('el', 'arg', `return (${fnStr})(el, arg);`) : () => true;
      for (const el of document.querySelectorAll(sel)) {
        const cs = getComputedStyle(el);
        if (cs.display === 'none' || cs.visibility === 'hidden') continue;
        if (el.offsetParent === null && cs.position !== 'fixed') continue;
        const r = el.getBoundingClientRect();
        if (r.width <= 0 || r.height <= 0) continue;
        if (!pred(el, extra)) continue;
        el.focus();
        if (typeof el.select === 'function') el.select();
        return true;
      }
      return false;
    },
    { sel: selector, fnStr: matchFn ? matchFn.toString() : null, extra: arg ?? null }
  );
  if (!found) return false;
  await cdp.send('Input.insertText', { text: String(value) });
  if (pressEnter) await pressKey(cdp, 'Enter', 'Enter');
  return true;
}

async function fastStroke(cdp, ox, oy, pts, toolKey = null) {
  const prefixCmds = [];
  if (toolKey) {
    const code = `Key${toolKey.toUpperCase()}`;
    prefixCmds.push(
      cdp.send('Input.dispatchKeyEvent', { type: 'keyDown', key: toolKey, code }),
      cdp.send('Input.dispatchKeyEvent', { type: 'keyUp', key: toolKey, code })
    );
  }
  const absPts = pts.map(([x, y]) => [ox + x, oy + y]);
  await dispatchMousePath(cdp, absPts, prefixCmds, true);
}

async function fastText(cdp, page, ox, oy, x, y, text) {
  const px = Math.round(ox + x);
  const py = Math.round(oy + y);
  await Promise.all([
    cdp.send('Input.dispatchKeyEvent', { type: 'keyDown', key: 't', code: 'KeyT' }),
    cdp.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 't', code: 'KeyT' }),
    cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: px, y: py }),
    cdp.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: px, y: py, button: 'left', clickCount: 1 }),
    cdp.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: px, y: py, button: 'left', clickCount: 1 }),
  ]);
  await page.waitForTimeout(80);
  await cdp.send('Input.insertText', { text });
  await pressKey(cdp, 'Escape', 'Escape', 0, 27);
}

module.exports = {
  connectCdpPage,
  pressKey,
  withTiming,
  probeVisibleUI,
  fastClick,
  fastDrag,
  fastInputOverwrite,
  fastStroke,
  fastText,
};
