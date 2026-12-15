# ChatGPT (`chatgpt.com`) Playbook

Anti-bot / Cloudflare Turnstile: **Active**. For batch image generation and `blob:` extraction without `Downloads`, also see [chatgpt-images.md](./chatgpt-images.md).

Composer is a ProseMirror `contenteditable`, NOT a `<textarea>`.

## Typing into the composer
- `agent-browser fill` / `.value =` does NOT work. Direct `element.value = '...'` does nothing.
- use `Input.insertText` (`cdp.send('Input.insertText', { text })` or `agent-browser keyboard inserttext`) after focusing the editor element.
- Always verify text appeared before clicking the Send button.

## Cloudflare interstitial
- First navigation to chatgpt.com often shows a brief 'Checking your browser' Cloudflare Turnstile gate. Wait 3–5s before interacting — composer isn't clickable until it clears.
- If stuck on the gate for >15s, STOP and tell the user. Do not try to bypass.

## Navigation
- Conversation: chatgpt.com/c/{uuid} — direct link to a specific chat.
- Share: chatgpt.com/share/{uuid} — read-only view of someone else's chat.
- New chat: chatgpt.com/ (no path) — blank composer.

## Reading a streaming response
- Tokens stream in progressively. The turn is complete when the 'Stop' button next to the composer disappears and the composer becomes interactive again.
- Do NOT read the response body before the stop button disappears — you'll get partial text.
