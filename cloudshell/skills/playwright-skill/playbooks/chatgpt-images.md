# ChatGPT (`chatgpt.com`) Batch Image Generation & Extraction Playbook

Use this playbook when automating batch image generation and local extraction from `https://chatgpt.com` over Chrome CDP (`127.0.0.1:9222`) without screenshots or Windows `Downloads` dialogs.

## Verified Selectors & DOM Traps

1. **Image Generation Prompt Submission:**
   - Composer input: `#prompt-textarea, div[contenteditable="true"]` (use `.last()`).
   - Submit button: `button[data-testid="send-button"]` (or `Enter`).
   - Active streaming indicator: `button[aria-label*="Stop"], button[data-testid="stop-button"]`.
   - For coloring books, request: `"thick clean black outlines on pure solid white background, zero shading, zero gray, zero gradients, portrait orientation"`.
   - For cover illustrations, request: `"NO text, NO letters, NO words anywhere"` and leave open sky/background space at the top third so crisp vector typography can be overlaid locally in HTML/CSS.

2. **DOM Virtualization Trap (NEVER Count Total `<img>` Nodes!):**
   - ChatGPT lazy-unloads or virtualizes earlier turns in long chats (often keeping only the most recent ~3 `img[alt^="Generated image"]` elements mounted).
   - **Fix:** Never check `imgs.length > prevCount`. Always track **`lastSrc`** (the `blob:https://chatgpt.com/...` `src` of the last `main img` with `alt.startsWith('Generated image') && naturalWidth >= 512`).
   - Generation is complete when `!stopBtn && lastSrc && lastSrc !== prevLastSrc && lastW >= 512`.

3. **Zero-Dialog In-Memory Extraction (`blob:` -> Local Disk):**
   - Do not click Download buttons that write to the Chrome host's `Downloads` folder.
   - Instead, inside `page.evaluate()`, run `await fetch(img.src)` on the `blob:` URL inside the authenticated ChatGPT tab, encode bytes to base64, and write directly to `/tmp/<project>/page_XX.png` on the agent host (~0.2s per 1–2 MB PNG).

4. **Rate-Limit & Anti-Bot Guardrails:**
   - Poll `main.innerText` while waiting; abort immediately if rate-limit/upgrade prompts appear (`reached.*limit`, `image generation limit`, `upgrade to plus`, `too many requests`).
   - If redirected to `auth.openai.com` Cloudflare Turnstile or login, stop immediately and ask the user to complete verification in the visible Chrome tab.
