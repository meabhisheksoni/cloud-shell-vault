/**
 * Verified Excalidraw (excalidraw.com) UI drawing helpers over remote CDP (127.0.0.1:9222).
 * Built atop lib/fast-cdp.js so drawing + labeling completes in <1s per shape group over SSH tunnels.
 */
const { connectCdpPage, pressKey, fastStroke, fastText } = require('../lib/fast-cdp');

const EXCALIDRAW_URL = 'https://excalidraw.com';
const SAFE_BOUNDS = { minX: 240, maxX: 1045, minY: 105, maxY: 575 };

// Swatch order on Excalidraw's left Stroke panel
const STROKE_INDEX = {
  black: 0,
  red: 1,
  green: 2,
  blue: 3,
  orange: 4,
};

async function connectExcalidraw(chromium) {
  const conn = await connectCdpPage(chromium, 'excalidraw.com', EXCALIDRAW_URL);
  await conn.page.waitForSelector('.excalidraw__canvas.interactive', { timeout: 20000 });
  const box = await conn.page.locator('.excalidraw__canvas.interactive').boundingBox();
  return { ...conn, ox: box.x, oy: box.y, bounds: box };
}

async function clearCanvas(cdp) {
  await pressKey(cdp, 'a', 'KeyA', 2);
  await pressKey(cdp, 'Delete', 'Delete');
}

/** Click one of the top stroke color swatches ('black', 'red', 'green', 'blue', 'orange', or 0..4). */
async function setStrokeColor(page, colorOrIdx) {
  const idx = typeof colorOrIdx === 'number' ? colorOrIdx : (STROKE_INDEX[String(colorOrIdx).toLowerCase()] ?? 0);
  await page.keyboard.press('r');
  await page.locator('[data-testid^="color-top-pick-"]').nth(idx).click();
}

/** Draw a 2-point shape ('r' rect, 'o' ellipse, 'a' arrow, 'l' line) and optional centered/inner text. */
async function drawLabeledShape(cdp, page, ox, oy, [x1, y1, x2, y2], toolKey = 'r', label = null, labelOffset = [15, 20]) {
  await fastStroke(cdp, ox, oy, [[x1, y1], [x2, y2]], toolKey);
  if (label) {
    await fastText(cdp, page, ox, oy, x1 + labelOffset[0], y1 + labelOffset[1], label);
  }
}

/** Switch to Selection tool and click empty canvas top-left inside safe bounds before screenshotting. */
async function deselect(cdp, page, ox, oy) {
  await pressKey(cdp, 'v', 'KeyV');
  await page.mouse.click(ox + 240, oy + 115);
  await page.waitForTimeout(120);
}

module.exports = {
  EXCALIDRAW_URL,
  SAFE_BOUNDS,
  STROKE_INDEX,
  connectExcalidraw,
  clearCanvas,
  setStrokeColor,
  drawLabeledShape,
  deselect,
};
