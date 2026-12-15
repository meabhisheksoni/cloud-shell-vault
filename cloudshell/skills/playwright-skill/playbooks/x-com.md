# X / Twitter (`x.com`) Playbook

Use these verified selectors when automating `https://x.com/compose/post` over CDP (`127.0.0.1:9222`).

## Verified UI Traps & Controls (2026 Web UI)

1. **Modal vs Background Inline Composer Trap:** Navigating to `https://x.com/compose/post` leaves the Home timeline's inline `textarea` behind a modal backdrop (`[data-base-ui-portal]`), causing `.first()` locators to intercept pointer events and time out at `30s`. Always target `.last()` (`textarea[aria-label="What's happening?"].last()`, `[aria-label="Schedule post"].last()`) or scope to the top portal dialog.
2. **Free vs Paid Character Cap (`280` Weighted Chars):**
   - Free accounts enforce `aria-valuemax="280"` (`Upgrade to Plus to write longer posts and Articles` appears if exceeded).
   - Paid X Plus / Premium tiers unlock up to `25,000` weighted chars and X Articles (`~100,000` chars).
   - X weighted counting treats ASCII as `1`, URLs (`t.co`) as `23`, and non-BMP symbols/emojis (`₹`) as `2`.
3. **Native Web Scheduling Flow:**
   - Free accounts can schedule standalone single posts natively via `[aria-label="Schedule post"]` (up to `18` months ahead). Clicking `+` to stack a Thread disables native scheduling.
   - Inside the calendar popover: pick date (`button[aria-label="Monday, December 14, 2026"]`), scroll & click time (`10:00 AM`), click popover `"Schedule"`, then click the main composer `"Schedule"` submit button.
   - Verify queued items at `https://x.com/compose/post/unsent/scheduled`.
4. **Input Speed & Privacy:** Insert post text in one packet via `Input.insertText` (never per-character `keyboard.type()`). Never record user handles, cookies, passwords, or tokens in playbooks.
