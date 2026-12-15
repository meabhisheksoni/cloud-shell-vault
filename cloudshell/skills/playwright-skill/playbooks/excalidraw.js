/**
 * Verified Excalidraw (excalidraw.com) UI drawing helpers over remote CDP (127.0.0.1:9222).
 * Built atop lib/fast-cdp.js so drawing + labeling completes in <1s per shape group over SSH tunnels.
 */
const { connectCdpPage, pressKey, fastClick, fastStroke, fastText } = require('../lib/fast-cdp');

const EXCALIDRAW_URL = 'https://excalidraw.com';
const SAFE_BOUNDS = { minX: 240, maxX: 1045, minY: 105, maxY: 575 };

// Swatch order & verified hex data-testids on Excalidraw's left Stroke panel
const STROKE_INDEX = {
  black: 0,
  red: 1,
  green: 2,
  blue: 3,
  orange: 4,
};

const STROKE_HEX = {
  black: '#1e1e1e',
  red: '#e03131',
  green: '#2f9e44',
  blue: '#1971c2',
  orange: '#f08c00',
};

const FONT_SIZE_TESTIDS = {
  s: 'fontSize-small',
  small: 'fontSize-small',
  m: 'fontSize-medium',
  medium: 'fontSize-medium',
  l: 'fontSize-large',
  large: 'fontSize-large',
  xl: 'fontSize-very-large',
  'very-large': 'fontSize-very-large',
};

async function connectExcalidraw(chromium, opts = {}) {
  const conn = await connectCdpPage(chromium, 'excalidraw.com', EXCALIDRAW_URL, opts);
  await conn.page.waitForSelector('.excalidraw__canvas.interactive', { timeout: 20000 });
  const box = await conn.page.locator('.excalidraw__canvas.interactive').boundingBox();
  return { ...conn, ox: box.x, oy: box.y, bounds: box };
}

async function resetZoom(cdp) {
  await pressKey(cdp, '0', 'Digit0', 2);
}

async function clearCanvas(cdp) {
  await pressKey(cdp, 'a', 'KeyA', 2);
  await pressKey(cdp, 'Delete', 'Delete');
}

/** Click one of the top stroke color swatches ('black', 'red', 'green', 'blue', 'orange', '#hex', or 0..4). */
async function setStrokeColor(page, colorOrIdx) {
  await page.keyboard.press('r');
  const key = String(colorOrIdx).toLowerCase();
  const hex = key.startsWith('#') ? key : STROKE_HEX[key];
  if (hex) {
    const hexLoc = page.locator(`[data-testid="color-top-pick-${hex}"]`);
    if (await hexLoc.count()) {
      await hexLoc.first().click();
      return;
    }
  }
  const idx = typeof colorOrIdx === 'number' ? colorOrIdx : (STROKE_INDEX[key] ?? 0);
  await page.locator('[data-testid^="color-top-pick-"]').nth(idx).click();
}

/** Set Excalidraw active text size ('small'|'medium'|'large'|'very-large' or 's'|'m'|'l'|'xl'). */
async function setFontSize(page, size = 'medium') {
  const testId = FONT_SIZE_TESTIDS[String(size).toLowerCase()] || 'fontSize-medium';
  await page.keyboard.press('t');
  const input = page.locator(`[data-testid="${testId}"]`).first();
  if (await input.count()) {
    await input.click({ force: true });
  }
}

/** Set Excalidraw font family ('hand-drawn'|'normal'|'code'). */
async function setFontFamily(page, family = 'hand-drawn') {
  await page.keyboard.press('t');
  const btn = page.locator(`[data-testid="font-family-${family}"]`).first();
  if (await btn.count()) {
    await btn.click();
  }
}

/** Draw a 2-point shape ('r' rect, 'o' ellipse, 'a' arrow, 'l' line) and optional centered/inner text. */
async function drawLabeledShape(cdp, page, ox, oy, [x1, y1, x2, y2], toolKey = 'r', label = null, labelOffset = [18, 22]) {
  await fastStroke(cdp, ox, oy, [[x1, y1], [x2, y2]], toolKey);
  if (label) {
    await fastText(cdp, page, ox, oy, x1 + labelOffset[0], y1 + labelOffset[1], label);
  }
}

/** Switch to Selection tool and click empty canvas top-left inside safe bounds before screenshotting. */
async function deselect(cdp, page, ox, oy) {
  await pressKey(cdp, 'v', 'KeyV');
  await fastClick(cdp, ox + 240, oy + 115);
  await page.waitForTimeout(100);
}

module.exports = {
  EXCALIDRAW_URL,
  SAFE_BOUNDS,
  STROKE_INDEX,
  STROKE_HEX,
  connectExcalidraw,
  resetZoom,
  clearCanvas,
  setStrokeColor,
  setFontSize,
  setFontFamily,
  drawLabeledShape,
  deselect,
};
