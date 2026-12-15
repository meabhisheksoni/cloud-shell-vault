# Claude Web (`claude.ai`) Playbook

Anti-bot / Cloudflare Turnstile: **Active**. Composer is a ProseMirror `contenteditable` with `[data-testid="chat-input"]`.

## Typing
- Prefer `[data-testid="chat-input"]` over class-based selectors (classes change on deploy).
- `agent-browser fill` / `.value =` does NOT work. use `Input.insertText` (`cdp.send('Input.insertText', { text })` or `agent-browser keyboard inserttext`) after focusing the editor element.
- Verify text appeared before sending.

## Auth
- Everything requires sign-in (OIDC). Fresh browser fingerprints sometimes get a Cloudflare Turnstile challenge on the first visit — wait for it to clear.

## Reading a streaming response
- Same signal as chatgpt: the 'Stop' button disappearing marks turn-complete. Read only after that.
- Artifacts (code blocks, documents) render in a right-hand panel. To read artifact contents, target the panel, not the message bubble.

## Navigation
- Conversation: claude.ai/chat/{uuid}
- Project: claude.ai/project/{uuid}
- Share: claude.ai/share/{uuid}
