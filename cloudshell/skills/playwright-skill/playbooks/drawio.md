# draw.io (`app.diagrams.net`) Playbook

Use `$SKILL_DIR/playbooks/drawio.js` whenever drawing diagrams on `app.diagrams.net` over CDP (`127.0.0.1:9222`).

## Verified UI Traps (Do Not Repeat)

1. **Skip landing splash:** Open `https://app.diagrams.net/?splash=0`.
2. **Sidebar shape selectors use `aria-label`, not `title`:** Read `(el.getAttribute('title') || el.getAttribute('aria-label') || '')` on `.geSidebarContainer .geItem`.
3. **Duplicate hidden DOM elements in Format panel:** `.geStyleButton[title="Style 8"]` and `.geFormatTitle` can resolve to hidden clones. Always filter by `el.offsetParent !== null` (`findVisibleBox`).
4. **Arrange numeric inputs append instead of overwriting if `Ctrl+A` lacks Windows VK:** Focus and call `el.select()` in DOM (`setArrangeField`), or use `pressKey(cdp, 'a', 'KeyA', 2)` (now auto-maps `vk = 65`), before `Input.insertText` + `Enter`. Also ensure `"Constrain proportions"` is unchecked before setting `Width` and `Height`.
5. **`.geSmConnectorTool` inserts an arrow rather than toggling draw mode:** Clicking `.geSmConnectorTool` drops a standalone horizontal arrow onto the canvas center. Do not drag from inside a card right after clicking it (that moves the card). Instead, use `connectCards()` to drag the inserted arrow's two `cursor: pointer` `<image>` endpoint handles onto source and target card borders.
6. **Card bottom-right resize handles sit ~10px outside box borders:** Avoid brittle corner handle drags; set exact `Width`, `Height`, `Left`, `Top` in `Arrange` (`pt` units) and call `hidePanelsAndFit(page)` before wiring arrows and taking screenshots.

## Quick Styles Reference (Simple Toolbar Theme)

- `Style 1`: White | `Style 2`: Soft Gray | `Style 3`: Soft Blue | `Style 4`: Soft Green
- `Style 5`: Soft Orange | `Style 6`: Soft Yellow | `Style 7`: Soft Red | `Style 8`: Soft Purple

## Minimal Usage Example

```javascript
const { chromium } = require('playwright');
const drawio = require('/home/food24villa/.gemini/config/skills/playwright-skill/playbooks/drawio');

const { browser, page, cdp } = await drawio.connectDrawio(chromium);
await drawio.setPanels(page, true, true);
await drawio.clearCanvas(page, cdp);

await drawio.addCard(page, cdp, { left: 220, top: 30, width: 320, height: 65, style: 'Style 8', text: 'Header' });
await drawio.addCard(page, cdp, { left: 220, top: 150, width: 320, height: 100, style: 'Style 3', text: 'Details\nPrice' });

await drawio.hidePanelsAndFit(page);
const [header, child] = await drawio.getCards(page);
await drawio.connectCards(page, header, child);
await page.mouse.click(60, 120); // Deselect
await page.screenshot({ path: '/tmp/drawio.png' });
await browser.close();
```
