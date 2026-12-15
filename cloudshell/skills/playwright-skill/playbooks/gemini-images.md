# Google Gemini (`gemini.google.com`) Parallel Image Pool Playbook

Use `$SKILL_DIR/playbooks/gemini-images.js` when generating multiple book plates or cover images via Google Gemini over CDP (`127.0.0.1:9222`) instead of slow serial `1`-tab generation.

## Verified Architecture & Speed Rules

1. **Dynamic 3-Tab Worker Pool (`concurrency = 3`, max `4`):** `generateBatchImages(chromium, items, outDir, { concurrency: 3 })` spawns dedicated background tabs (`bringFront: false`), fires prompts concurrently via single-packet `Input.insertText`, and dynamically pulls the next pending item as soon as any tab completes (`~3x-4x` faster than serial looping).
2. **Account Path Detection (`/u/N/app` vs `/app`):** `resolveGeminiAppUrl` matches whichever `gemini.google.com` tab is already signed in so multi-account Pro sessions never hit the wrong profile.
3. **Background Image Extraction & Clean Crop:** Always `await img.decode()` inside `page.evaluate()` after `naturalWidth >= 900` settles and `!mat-spinner` / Stop button disappears, then apply centered `92%` crop (`sx = 0.04 * nw`, `sw = 0.92 * nw`, `sh = 0.92 * nh`) to eliminate the bottom-right Gemini corner mark.
4. **Quota & Bot Circuit Breaker:** Never spin blind `21`-tab floods; any worker detecting `quota`, `reached your limit`, or `unable to create` triggers `sharedAbort` (`ANTI_BOT_GATE`) to halt sibling workers cleanly without wasting Pro credits.
5. **Quick Script Example:**
   ```js
   const gem = require('/home/food24villa/.gemini/config/skills/playwright-skill/playbooks/gemini-images');
   const out = await gem.generateBatchImages(chromium, items, outDir, { concurrency: 3, portraitOnly: true, format: 'png' });
   ```
