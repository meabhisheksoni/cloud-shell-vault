# Excalidraw (`excalidraw.com`) Playbook

Use `$SKILL_DIR/playbooks/excalidraw.js` (and `lib/fast-cdp.js`) whenever drawing diagrams live on `excalidraw.com` via UI tools.

## Verified UI Traps & Guardrails

1. **Safe canvas zone (`1099 x 599` laptop viewport):** Keep all shapes and labels inside `x: 240..1045, y: 105..575`. Avoid `x < 210` (left Stroke panel) and `y < 100` (top toolbar). Keep bottom-right corner (`x > 1000, y > 550`) clear of Excalidraw's help/shield icons.
2. **Avoid 4-point `'l'` polylines:** Multi-point line strokes leave Excalidraw in point-editing mode (`Escape` traps). Use crisp 2-point shapes (`'r'`, `'o'`, `'a'`, `'l'`).
3. **Color selection:** Top Stroke swatches map cleanly by `nth(idx)` on `[data-testid^="color-top-pick-"]`: `0=Black`, `1=Red`, `2=Green`, `3=Blue`, `4=Orange`. Always activate `'r'` first so the Stroke panel is visible before clicking a swatch.
4. **Always use pipelined CDP (`fastStroke`, `fastText`):** Over `~217 ms` SSH tunnels, standard `keyboard.type` takes seconds per word, whereas `Input.insertText` + `Promise.all` finishes in `<1s`.
5. **Deselect before screenshot:** Switch to `'v'` and click empty canvas `(ox + 240, oy + 115)` so no dashed blue selection box spoils the final screenshot.
