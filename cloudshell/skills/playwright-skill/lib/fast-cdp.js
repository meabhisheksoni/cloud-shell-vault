/**
 * Pipelined CDP helpers for low-latency remote-tunnel browser control (127.0.0.1:9222).
 * Avoids sequential per-character and per-step round-trip delays over SSH tunnels.
 */
async function connectCdpPage(chromium, urlMatch, fallbackUrl) {
  const browser = await chromium.connectOverCDP('http://127.0.0.1:9222');
  const ctx = browser.contexts()[0];
  let page = urlMatch ? ctx.pages().find((p) => p.url().includes(urlMatch)) : null;
  if (!page) {
    page = await ctx.newPage();
    if (fallbackUrl) {
      await page.goto(fallbackUrl, { waitUntil: 'domcontentloaded' });
    }
  }
  await page.bringToFront();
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

/** Fast DOM recon for visible interactive UI controls (avoids 30s timeouts on hidden duplicates). */
async function probeVisibleUI(page, limit = 40) {
  return page.evaluate((maxItems) => {
    const isVis = (el) => {
      if (!el || el.offsetParent === null) return false;
      const r = el.getBoundingClientRect();
      return r.width > 4 && r.height > 4;
    };
    const controls = [];
    for (const el of document.querySelectorAll('button, a, input, [role="button"], .geItem, [data-testid]')) {
      if (!isVis(el)) continue;
      const r = el.getBoundingClientRect();
      const label = (
        el.getAttribute('aria-label') ||
        el.getAttribute('title') ||
        el.getAttribute('data-testid') ||
        el.innerText ||
        el.value ||
        ''
      ).trim().replace(/\s+/g, ' ').slice(0, 60);
      if (!label) continue;
      controls.push({
        tag: el.tagName,
        cls: (el.className || '').toString().slice(0, 45),
        label,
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

async function fastStroke(cdp, ox, oy, pts, toolKey = null) {
  const cmds = [];
  if (toolKey) {
    const code = `Key${toolKey.toUpperCase()}`;
    cmds.push(
      cdp.send('Input.dispatchKeyEvent', { type: 'keyDown', key: toolKey, code }),
      cdp.send('Input.dispatchKeyEvent', { type: 'keyUp', key: toolKey, code })
    );
  }
  const rx = (v) => Math.round(ox + v);
  const ry = (v) => Math.round(oy + v);
  cmds.push(
    cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: rx(pts[0][0]), y: ry(pts[0][1]) }),
    cdp.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: rx(pts[0][0]), y: ry(pts[0][1]), button: 'left', clickCount: 1 })
  );
  for (let i = 1; i < pts.length; i++) {
    cmds.push(
      cdp.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: rx(pts[i][0]), y: ry(pts[i][1]), button: 'left', buttons: 1 })
    );
  }
  const last = pts[pts.length - 1];
  cmds.push(
    cdp.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: rx(last[0]), y: ry(last[1]), button: 'left', clickCount: 1 })
  );
  await Promise.all(cmds);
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

module.exports = { connectCdpPage, pressKey, probeVisibleUI, fastStroke, fastText };
