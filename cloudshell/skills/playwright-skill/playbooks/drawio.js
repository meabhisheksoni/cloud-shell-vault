/**
 * Verified draw.io (app.diagrams.net/?splash=0) UI automation helpers over remote CDP.
 * Encapsulates panel visibility toggles, Arrange inputs, Quick Styles, and arrow handles.
 */
const { connectCdpPage, pressKey } = require('../lib/fast-cdp');

const DRAWIO_URL = 'https://app.diagrams.net/?splash=0';

/** Find the center of the first visible DOM element matching a predicate, or null. */
async function findVisibleBox(page, selector, predicateFn, arg = null) {
  return page.evaluate(
    ({ sel, fnStr, extra }) => {
      const matchFn = new Function('el', 'arg', `return (${fnStr})(el, arg);`);
      for (const el of document.querySelectorAll(sel)) {
        if (el.offsetParent === null) continue;
        const r = el.getBoundingClientRect();
        if (r.width <= 0 || r.height <= 0) continue;
        if (matchFn(el, extra)) {
          return {
            left: r.left,
            top: r.top,
            width: r.width,
            height: r.height,
            cx: Math.round(r.left + r.width / 2),
            cy: Math.round(r.top + r.height / 2),
          };
        }
      }
      return null;
    },
    { sel: selector, fnStr: predicateFn.toString(), extra: arg }
  );
}

/** Open or reuse a draw.io tab and wait for the diagram container to mount. */
async function connectDrawio(chromium, url = DRAWIO_URL) {
  const conn = await connectCdpPage(chromium, 'diagrams.net', url);
  await conn.page.waitForSelector('.geDiagramContainer', { timeout: 25000 });
  return conn;
}

/** Toggle left Shapes and right Format sidebars to desired visibility state. */
async function setPanels(page, showShapes, showFormat) {
  const shapesVis = Boolean(await findVisibleBox(page, '.geSidebarContainer:not(.geFormatContainer)', () => true));
  if (shapesVis !== showShapes) {
    await page.locator('.geSmShapesBtn').click();
    await page.waitForTimeout(200);
  }
  const fmtVis = Boolean(await findVisibleBox(page, '.geFormatContainer', () => true));
  if (fmtVis !== showFormat) {
    await page.locator('.geSmPanelBtn').click();
    await page.waitForTimeout(200);
  }
}

/** Reset zoom to 100% and delete all elements from the active canvas. */
async function clearCanvas(page, cdp) {
  await pressKey(cdp, '0', 'Digit0', 2);
  await page.waitForTimeout(150);
  await page.mouse.click(500, 300);
  await page.waitForTimeout(100);
  await pressKey(cdp, 'a', 'KeyA', 2);
  await page.waitForTimeout(100);
  await pressKey(cdp, 'Delete', 'Delete');
  await page.waitForTimeout(200);
}

/** Overwrite a visible Arrange numeric input using DOM select() so existing "pt" text never appends. */
async function setArrangeField(page, cdp, fieldTitle, value) {
  const ok = await page.evaluate((t) => {
    const el = Array.from(document.querySelectorAll('.geFormatContainer input')).find(
      (x) => (x.getAttribute('title') || '') === t && x.offsetParent !== null
    );
    if (!el) return false;
    el.focus();
    el.select();
    return true;
  }, fieldTitle);
  if (!ok) return false;
  await page.waitForTimeout(50);
  await cdp.send('Input.insertText', { text: String(value) });
  await pressKey(cdp, 'Enter', 'Enter');
  await page.waitForTimeout(100);
  return true;
}

/** Add, label, style, and exactly position a Rounded Rectangle card on draw.io. */
async function addCard(page, cdp, { left, top, width, height, style = 'Style 3', text, shapeTitle = 'Rounded Rectangle' }) {
  const shapeBox = await findVisibleBox(
    page,
    '.geSidebarContainer .geItem',
    (el, target) => (el.getAttribute('title') || el.getAttribute('aria-label') || '') === target,
    shapeTitle
  );
  if (!shapeBox) throw new Error(`Sidebar shape not visible: ${shapeTitle}`);

  await page.mouse.move(shapeBox.cx, shapeBox.cy);
  await page.mouse.down();
  await page.mouse.move(460, 260, { steps: 4 });
  await page.mouse.up();
  await page.waitForTimeout(200);

  if (text) {
    await pressKey(cdp, 'F2', 'F2');
    await page.waitForTimeout(100);
    await cdp.send('Input.insertText', { text });
    await pressKey(cdp, 'Escape', 'Escape');
    await page.waitForTimeout(150);
  }

  const styleTab = await findVisibleBox(page, '.geFormatContainer .geFormatTitle', (el) => el.innerText.trim() === 'Style');
  if (styleTab) {
    await page.mouse.click(styleTab.cx, styleTab.cy);
    await page.waitForTimeout(120);
  }
  const styleBtn = await findVisibleBox(
    page,
    'button.geStyleButton',
    (el, target) => (el.getAttribute('title') || '') === target,
    style
  );
  if (styleBtn) {
    await page.mouse.click(styleBtn.cx, styleBtn.cy);
    await page.waitForTimeout(100);
  }

  const arrangeTab = await findVisibleBox(page, '.geFormatContainer .geFormatTitle', (el) => el.innerText.trim() === 'Arrange');
  if (arrangeTab) {
    await page.mouse.click(arrangeTab.cx, arrangeTab.cy);
    await page.waitForTimeout(120);
  }
  await page.evaluate(() => {
    const cb = Array.from(document.querySelectorAll('.geFormatContainer input')).find(
      (x) => (x.getAttribute('title') || '') === 'Constrain proportions' && x.offsetParent !== null
    );
    if (cb && cb.checked) cb.click();
  });

  await setArrangeField(page, cdp, 'Width', width);
  await setArrangeField(page, cdp, 'Height', height);
  await setArrangeField(page, cdp, 'Left', left);
  await setArrangeField(page, cdp, 'Top', top);
}

/** Hide sidebars and fit the diagram cleanly inside the viewport. */
async function hidePanelsAndFit(page) {
  await setPanels(page, false, false);
  const fit = await findVisibleBox(page, 'button, a', (el) =>
    /fit/i.test(el.getAttribute('title') || el.getAttribute('aria-label') || '')
  );
  if (fit) {
    await page.mouse.click(fit.cx, fit.cy);
    await page.waitForTimeout(300);
  }
}

/** Read deduplicated screen bounding boxes of cards on the canvas (minWidth filters noise). */
async function getCards(page, minWidth = 100, minHeight = 40) {
  return page.evaluate(
    ({ mw, mh }) => {
      const raw = Array.from(document.querySelectorAll('.geDiagramContainer svg rect'))
        .map((r) => {
          const b = r.getBoundingClientRect();
          return {
            left: Math.round(b.left),
            top: Math.round(b.top),
            right: Math.round(b.right),
            bottom: Math.round(b.bottom),
            width: Math.round(b.width),
            height: Math.round(b.height),
          };
        })
        .filter((b) => b.left > 40 && b.top > 60 && b.right < 1080 && b.width >= mw && b.height >= mh);

      const clusters = [];
      for (const b of raw) {
        if (!clusters.some((c) => Math.abs(c.left - b.left) < 15 && Math.abs(c.top - b.top) < 15)) {
          clusters.push(b);
        }
      }
      return clusters.sort((a, b) => a.top - b.top || a.left - b.left);
    },
    { mw: minWidth, mh: minHeight }
  );
}

async function getArrowHandles(page) {
  return page.evaluate(() =>
    Array.from(document.querySelectorAll('.geDiagramContainer svg image'))
      .map((el) => ({ cursor: getComputedStyle(el).cursor, rect: el.getBoundingClientRect() }))
      .filter((x) => x.cursor === 'pointer' && x.rect.width > 5 && x.rect.width < 24)
      .map((x) => ({
        cx: Math.round(x.rect.left + x.rect.width / 2),
        cy: Math.round(x.rect.top + x.rect.height / 2),
      }))
  );
}

/**
 * Connect two card bounding boxes safely by clicking .geSmConnectorTool (which inserts a standalone arrow)
 * and dragging its two cursor:pointer endpoint handles onto src bottom and dst top.
 */
async function connectCards(page, srcRect, dstRect, { srcXFrac = 0.5, dstXFrac = 0.5, insertNew = true } = {}) {
  if (insertNew) {
    await page.locator('.geSmConnectorTool').click();
    await page.waitForTimeout(200);
  }
  const hs = (await getArrowHandles(page)).sort((a, b) => a.cx - b.cx);
  if (hs.length < 2) return false;
  const tail = hs[0];
  const oldHead = hs[hs.length - 1];

  await page.mouse.move(tail.cx, tail.cy);
  await page.mouse.down();
  await page.mouse.move(Math.round(srcRect.left + srcRect.width * srcXFrac), Math.round(srcRect.bottom - 4), { steps: 6 });
  await page.mouse.up();
  await page.waitForTimeout(140);

  const hs2 = await getArrowHandles(page);
  hs2.sort((a, b) => Math.hypot(a.cx - oldHead.cx, a.cy - oldHead.cy) - Math.hypot(b.cx - oldHead.cx, b.cy - oldHead.cy));
  const head = hs2[0] || oldHead;

  await page.mouse.move(head.cx, head.cy);
  await page.mouse.down();
  await page.mouse.move(Math.round(dstRect.left + dstRect.width * dstXFrac), Math.round(dstRect.top + 4), { steps: 6 });
  await page.mouse.up();
  await page.waitForTimeout(140);
  return true;
}

module.exports = {
  DRAWIO_URL,
  findVisibleBox,
  connectDrawio,
  setPanels,
  clearCanvas,
  addCard,
  hidePanelsAndFit,
  getCards,
  connectCards,
};
