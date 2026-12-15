# Google Gemini (`gemini.google.com`) Single-Tab Sidebar Image Queue Playbook

Use `$SKILL_DIR/playbooks/gemini-images.js` (`generateBatchSingleTab`) when generating book plates or cover images via Google Gemini over CDP (`127.0.0.1:9222`) inside **one single tab**.

## Verified Architecture & Speed Rules

1. **Single-Tab `New chat` -> `Images` Sidebar Queue:** Reuse **one** Gemini tab (`https://gemini.google.com/u/N/image`). Never spawn `3+` competing Chrome tabs for image creation. Submit clean waves (`waveSize = 4`), clicking top-left `New chat` -> `Images` between prompts so every job runs concurrently on Gemini's backend with a visible progress circle in the left sidebar (`All` list).
2. **Audit Sidebar Before Re-Prompting:** Scan recent sidebar anchors (`a[href*="/app/"]`), read `<main>` prompt text, harvest any already-completed generations that hadn't been saved to disk yet, and count `Error` / `Failed` sidebar items explicitly so failed prompts are automatically retried.
3. **Zero Canvas-Taint Extraction (`lh3.google.com`):** Try in-page `<canvas>` first; on cross-origin `SecurityError`, fetch full-resolution bytes (`1752×2336`) via `page.context().request.get(src)` and convert cleanly through a local headless Chromium page (`cropWatermark: false` by default on `/u/1/image`, or `true` if watermark is present).
4. **Pro Account Routing & Quota Circuit Breaker:** Detect `/u/N/image` (`Abhishek Soni` Pro profile on `/u/1/image`), match `Describe your image` / `Ask Gemini`, and abort cleanly on quota limit messages (`ANTI_BOT_GATE`).
5. **Quick Script Example:**
   ```js
   const gem = require('/home/food24villa/.gemini/config/skills/playwright-skill/playbooks/gemini-images');
   const out = await gem.generateBatchSingleTab(chromium, items, outDir, { waveSize: 4, format: 'jpeg', cropWatermark: false });
   ```
