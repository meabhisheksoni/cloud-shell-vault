# X / Twitter (`x.com`) Playbook

Use these verified rules when automating `https://x.com` over CDP (`127.0.0.1:9222`) via `agent-browser` or Playwright (`fast-cdp.js`).

## Reading pages (CRITICAL)
- X loads content asynchronously — page looks empty for 3-5 seconds after navigation.
- `snapshot -i` often returns ONLY "To view keyboard shortcuts" — tweets haven't loaded yet.
- DO NOT re-navigate to the same URL. That resets loading and makes it worse.
- Instead: wait 5 seconds, then use `agent-browser get text body` / `document.body.innerText` — it reads visible text and is more reliable.
- If `agent-browser get text body` / `document.body.innerText` returns nothing, scroll down once and try again.

## Search
- URL: x.com/search?q={encoded_query}&src=typed_query&f=live
- After navigating, wait 5 seconds, then `agent-browser get text body` / `document.body.innerText` (NOT `snapshot -i`).
- Scroll down once to load more tweets, then `agent-browser get text body` / `document.body.innerText` again.
- Tweet URLs in page text follow pattern: /status/{id}

## Text input (CRITICAL — Draft.js)
- `agent-browser fill` / `.value =` DOES NOT WORK — Draft.js ignores programmatic input.
- character-by-character typing GARBLES TEXT.
- ONLY RELIABLE METHOD — use `Input.insertText` (`cdp.send('Input.insertText', { text })` or `agent-browser keyboard inserttext`) after focusing the editor element.
- Always verify text appeared by reading after insertion.

## Replying to a tweet
1. Navigate to tweet URL (x.com/{handle}/status/{id})
2. Wait 3 seconds, read the page
3. Click the reply/comment icon (speech bubble) in the action bar
4. use `Input.insertText` (`fast-cdp.js` or `agent-browser keyboard inserttext`) to insert text (see above)
5. Verify text appeared, then click blue "Reply" button
6. Wait 2 seconds to confirm reply posted

## Known traps
- DO NOT scroll looking for "Post your reply" — reply box appears after clicking comment icon
- x.com/compose/post may open — that's fine, type and click Reply there
- "Leave site?" dialog — ALWAYS click Cancel, finish posting first
- Reply button is disabled until text is entered — verify first
- Space replies 15+ seconds apart (rate limiting)
- NEVER navigate to the same URL you're already on

## Composer Traps, 280 vs 25k Tiers & Scheduling (2026 Verified)

1. **Modal vs Background Inline Composer Trap:** Navigating to `https://x.com/compose/post` leaves the Home timeline inline `textarea` behind a modal backdrop (`[data-base-ui-portal]`), causing `.first()` locators to intercept pointer events and time out at `30s`. Always target `.last()` (`textarea[aria-label="What's happening?"].last()`, `[aria-label="Schedule post"].last()`) or scope to the top portal dialog.
2. **Free vs Paid Character Cap (`280` Weighted Chars):** Free accounts enforce `aria-valuemax="280"`; Paid X Plus / Premium tiers unlock `25,000` weighted chars (`URLs = 23`, non-BMP emojis/`₹` = `2`, ASCII = `1`).
3. **Native Web Scheduling Flow:** Free accounts can schedule single posts via `[aria-label="Schedule post"]` up to `18` months ahead (`+` Thread stacks disable native scheduling). Select date (`button[aria-label="..."]`), time, click popover `Schedule`, then main `Schedule`. Verify queue at `https://x.com/compose/post/unsent/scheduled`.
4. **Input Speed & Privacy:** Insert text in one packet via `Input.insertText` / `agent-browser keyboard inserttext`. Never save user handles, cookies (`auth_token`, `ct0`), passwords, or tokens in playbooks.
