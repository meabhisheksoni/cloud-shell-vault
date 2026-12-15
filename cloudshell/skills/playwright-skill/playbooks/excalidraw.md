# Excalidraw (`excalidraw.com`) Playbook

Use `$SKILL_DIR/playbooks/excalidraw.js` (and `lib/fast-cdp.js`) whenever drawing diagrams live on `excalidraw.com` via UI tools.

## Verified UI Traps & Guardrails

1. **Safe canvas zone (`1099 x 599` laptop viewport):** Call `resetZoom(cdp)` (`Ctrl+0`) first, then keep all shapes and labels inside `x: 240..1045, y: 105..575`. Avoid `x < 210` (left panel) and `y < 100` (top toolbar). Keep bottom-right corner (`x > 1000, y > 550`) clear of Excalidraw's help/shield icons.
2. **Avoid 4-point `'l'` polylines:** Multi-point line strokes leave Excalidraw in point-editing mode (`Escape` traps). Use crisp 2-point shapes (`'r'`, `'o'`, `'a'`, `'l'`).
3. **Color, font size & family controls:**
   - Top Stroke swatches map directly via `[data-testid="color-top-pick-#..."]`: `black=#1e1e1e`, `red=#e03131`, `green=#2f9e44`, `blue=#1971c2`, `orange=#f08c00` (`setStrokeColor(page, 'blue')`). Always activate `'r'` before selecting a swatch.
   - Text controls (`setFontSize`, `setFontFamily`): press `'t'` first so the left Text panel mounts, then click `[data-testid="fontSize-small|medium|large|very-large"]` and `[data-testid="font-family-hand-drawn|normal|code"]`.
4. **Container label padding:** Leave `18–24 px` inset inside rounded rectangles (`labelOffset = [18, 22]`) so multi-line text never clips against corner borders.
5. **Single-script Heart Diagram speed pattern:** Reuse the open tab (`connectExcalidraw`), run all `setStrokeColor` + `fastStroke` + `fastText` loops inside **one Node execution** (`0` inter-turn AI gaps, `Input.insertText` + `Promise.all`), then finish cleanly with `deselect(cdp, page, ox, oy)` (`'v'` + `fastClick`) before screenshotting.
