---
name: kdp-book-pipeline
description: Fast zero-screenshot, zero-OS-file-picker pipeline to create and publish Amazon KDP paperbacks (coloring books, activity books, illustrated books) for any niche using ChatGPT web image extraction, local headless Chromium PDF/cover assembly, and direct CDP buffer upload. Activate when the user asks to create a new KDP book, coloring book, generate images via ChatGPT and combine into PDF/cover, or upload a book to Amazon KDP.
---

# KDP Book Pipeline (Zero-Screenshot & Zero-File-Picker)

End-to-end automated pipeline for turning a book niche idea into a KDP-ready interior PDF, wraparound cover PDF, and submitted KDP paperback draft using **DOM-only CDP automation (`agent-browser --cdp 9222` + Playwright buffer injection)**—no noVNC `<canvas>` screenshots and no Windows File Explorer dialogs.

## Prerequisites & Playbooks

Before running browser steps, consult our playbooks and fast helpers:
- `$HOME/.gemini/config/skills/playwright-skill/playbooks/gemini-images.md` (`gemini-images.js`: `3`-tab parallel pool) or `chatgpt-images.md`
- `$HOME/.gemini/config/skills/playwright-skill/playbooks/amazon-kdp.md` (`amazon-kdp.js`: single-batch Paperback & Hardcover form runners)

## Pipeline Architecture

1. **Generate & Extract Artwork (`chatgpt.com` via CDP `:9222`):**
   - Open `https://chatgpt.com` via `agent-browser --session <name> --cdp 9222`.
   - Send niche-specific interior prompts (e.g., 10+ coloring pages with thick black outlines on pure white background, portrait 3:4) plus 1 text-free vibrant full-color cover prompt with open sky/header space at the top third.
   - Track `lastSrc` (`blob:https://chatgpt.com/...`) instead of `imgs.length` (due to ChatGPT DOM virtualization) and pull image bytes directly via in-page `fetch(img.src)` to `/tmp/<book-slug>/page_01..NN.png` and `cover_raw.png`.

2. **Build Print-Ready KDP Interior & Wraparound Cover Locally:**
   - Use `$HOME/.gemini/config/skills/kdp-book-pipeline/scripts/build_kdp_book.js` with cached Chromium (`/tmp/pw-browsers/chromium_headless_shell-1234/.../chrome-headless-shell`)—zero extra `npm` or Python installs needed!
   - **KDP Paperback Constraints Built-In:**
     - Minimum **24 pages** (`8.5" x 11"` No Bleed, `0.55"` margins): Title / "Belongs To" page + Single-Sided Bleed-Protection Notice + `N` illustration pages each paired with a blank reverse side + "Certificate of Creativity" closing page (+ padding blanks if `<24` pages).
     - **Automatic Cover Geometry (`0.125"` bleed):** `coverWidth = 2 * (trimWidth + 0.125) + (pageCount * 0.002252)` (white paper), `coverHeight = trimHeight + 0.25`. For `24` pages at `8.5" x 11"`, `17.304" x 11.25"`.
     - **Cover Design Guardrails:** Title & subtitle pill placed strictly in the top ~20% sky zone with `white-space: nowrap` so characters/subjects stay uncovered; back cover includes blurb, 2x2 sample interior thumbnails, bullet highlights on bottom-left, and empty bottom-right space reserved for KDP's ISBN barcode.
   - Always inspect the rendered `book_cover_front.png` and `cover_kdp_preview.png` via `read_file` before uploading to KDP.

3. **Upload & Submit on Amazon KDP (`kdp.amazon.com` via CDP `:9222`):**
   - Fill **Paperback Details** (using `CKEDITOR.instances` API for Description and `Primary Audience = No` before Categories).
   - On **Paperback Content**, set Trim Size (`scrollIntoViewIfNeeded()` on option), Cover Finish, truthful **AI-Generated Content** disclosure, and upload both PDFs straight from Cloud Shell `/tmp/<book-slug>/` via Playwright buffer injection (`filechooser` for Manuscript, direct `input[type="file"][accept=".pdf"]` for Cover).
   - **Never click `Assign ISBN` or `Publish Your Paperback Book` without user confirmation** on Author Name, Print Previewer check, and List Price (`$9.99+` unlocks `60%` Amazon royalty + `40%` Expanded Distribution when eligible).
