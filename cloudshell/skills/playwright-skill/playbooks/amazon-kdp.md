# Amazon KDP (`kdp.amazon.com`) Paperback & Hardcover Upload Playbook

Use `$SKILL_DIR/playbooks/amazon-kdp.js` (`fillDetails`, `selectCategories`, `uploadContent`, `fillPricing`) alongside these verified rules when creating, uploading interior/cover PDFs, pricing, and submitting paperbacks or hardcovers on `https://kdp.amazon.com` via `agent-browser --cdp 9222` + Playwright CDP buffer injection (`127.0.0.1:9222`). All trim sizes, paper types, finishes, categories, and AI disclosure choices are passed dynamically per book (`zero hardcoded trims`; always query `https://kdp.amazon.com/cover-calculator` first).

## Hardcover Differences (Case Laminate)
- **Minimum Page Count:** `75` pages minimum (`75–550`), even count.
- **Exact Cover Dimensions:** Always query `https://kdp.amazon.com/cover-calculator` directly for exact Trim + Page Count + Paper/Ink (`e.g. 8.25 x 11 in, 84p Premium Color -> 18.461" x 12.417" full wrap, 0.591" exterior wrap bleed, 0.394" hinge, 0.386" spine`). Keep ISBN barcode space (`~2.05" x 1.25"`) clear on bottom-right back board.
- **Expanded Distribution Ineligible:** KDP Hardcover trims like `8.25 x 11` Premium Color are ineligible for Expanded Distribution (`normal KDP behavior, zero toggle needed`).

## Verified Page Flow & Traps

### 1. Bookshelf -> Create Paperback
- Open `https://kdp.amazon.com/en_US/bookshelf` (if redirected to Amazon login/2FA/CAPTCHA, stop and let the user sign in).
- Click `+ Create new title or series` -> `Create paperback` -> lands on `/en_US/title-setup/paperback/new/details`.

### 2. Page 1: Paperback Details (`.../details`)
- **Standard Fields:**
  - Title: `#data-print-book-title` | Subtitle: `#data-print-book-subtitle`
  - Author: `#data-print-book-primary-author-first-name`, `#data-print-book-primary-author-last-name`
  - Keywords: `#data-print-book-keywords-0` ... `#data-print-book-keywords-6`
  - Publishing Rights: radio `I own the copyright and I hold necessary publishing rights.`
  - Primary Audience (explicit content): radio `No` (must be clicked to enable `Choose categories` button!) + Reading age comboboxes (`#data-print-book-reading-interest-age-start-in` / `end-inpu`).
- **TRAP — CKEditor Description (`iframe[title="Rich Text Editor, editor1"]`):**
  - Typing/filling directly inside the iframe `body` leaves KDP's bound model empty and triggers `"Description: Please complete this before continuing."` on save.
  - **Fix:** Update via `CKEDITOR.instances` inside `page.evaluate()`:
    ```js
    const inst = window.CKEDITOR.instances[Object.keys(window.CKEDITOR.instances)[0]];
    inst.setData('<p>' + text + '</p>');
    inst.updateElement();
    inst.fire('change');
    inst.fire('blur');
    ```
    Also sync `#data-print-book-description` (`input` + `change` events).
- **Categories Modal (`Choose categories`):**
  - After clicking `Choose categories`, pick cascading React comboboxes (e.g. `Children's Books` -> `Activities, Crafts & Games` -> `Activity Books` -> `Coloring Books` -> `Nonfiction` checkbox) -> `Save categories`.
  - **Ref Rotation Trap:** Saving categories re-renders the main form and invalidates earlier `agent-browser` `@eN` refs. Re-snapshot before clicking `Save and Continue`.

### 3. Page 2: Paperback Content (`.../content`)
- **ISBN:** Click `Assign ISBN` (for free KDP ISBN) before expecting `Launch Previewer` to enable; note KDP holds manuscript processing until ISBN is assigned.
- **TRAP — Sticky Header Covers Trim Size Options (`<h3.css-nv2jk2>`):**
  - Clicking `8.5 x 11 in` in the open `Trim Size` listbox can fail if scrolled under a sticky `<h3>`. Always call `.scrollIntoViewIfNeeded()` on the target `[role="option"]` before `.click()`.
- **Zero-Dialog File Uploads Over Remote CDP (`127.0.0.1:9222`):**
  - Never click OS file-picker buttons without interception; Windows File Explorer cannot be driven by Cloud Shell agents.
  - **Manuscript PDF (`Upload manuscript`):** Intercept `filechooser` and inject buffer directly:
    ```js
    const [fc] = await Promise.all([
      page.waitForEvent('filechooser', { timeout: 15000 }),
      page.getByRole('button', { name: 'Upload manuscript' }).click(),
    ]);
    await fc.setFiles({ name: 'interior.pdf', mimeType: 'application/pdf', buffer: fs.readFileSync(interiorPath) });
    ```
    Wait until `Manuscript "<name>" uploaded successfully` appears.
  - **Cover PDF (`Upload a cover you already have (print-ready PDF only)`):**
    - After selecting the radio option, KDP mounts a direct `<input type="file" accept=".pdf">`.
    - **Trap:** Calling `waitForEvent('filechooser')` on `Upload your cover file` can time out while manuscript state updates. Instead, inject the buffer **directly** into the input:
      ```js
      await page.locator('input[type="file"][accept=".pdf"]').setInputFiles({
        name: 'cover.pdf', mimeType: 'application/pdf', buffer: fs.readFileSync(coverPath),
      });
      ```
- **AI-Generated Content Disclosure (`Yes`):**
  - Select `Yes` when using AI-generated illustrations, then open the 3 `#select--*` comboboxes (`Text`, `Images`, `Translations`) and select accurate values (e.g. `None`, `Many AI-generated images, with minimal or no editing`, `None`).
- **Where is Rights & Pricing?**
  - It is NOT inside `Launch Previewer`. After reviewing Previewer, click **`Save and Continue`** at the bottom of `Paperback Content` to advance to `/pricing`.

### 4. Page 3: Paperback Rights & Pricing (`.../pricing`)
- **Territories:** `All territories (worldwide rights)` is selected by default.
- **Pricing & Royalties (`#price-input-usd`):**
  - Fill USD list price and press `Tab` so KDP auto-converts all international marketplaces (`CA`, `JP`, `UK`, `AU`, `EU`, `PL`, `SE`) and displays Printing Cost + Royalties.
  - Amazon retail royalty jumps from **`50%`** (below `$9.99`) to **`60%`** (`$9.99+`).
  - **Expanded Distribution:** Eligible non-low-content books with worldwide rights and price above minimum automatically compute **`40%` Expanded Distribution royalty** (list price × `0.40` − printing cost) alongside `60%` Amazon royalty, with no separate toggle needed.
- **Submit Guardrail:**
  - Never click `Publish Your Paperback Book` without explicit user instruction on price and confirmation.
  - After publishing, KDP redirects to `/en_US/bookshelf?publishedId=<id>` and shows `"Your paperback has been submitted"` plus an optional `"Start your eBook now"` cross-sell (close/skip for print-only coloring books).
