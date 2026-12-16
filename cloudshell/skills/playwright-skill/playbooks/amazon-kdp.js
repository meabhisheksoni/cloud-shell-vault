/**
 * Reusable Amazon KDP (kdp.amazon.com) dynamic Paperback & Hardcover helpers over CDP (:9222).
 * All book dimensions, paper, finish, categories, and AI disclosure values are caller-supplied (zero hardcoded trim sizes).
 * Stops strictly before Assign ISBN or Publish unless explicit user confirmation is given.
 */
const fs = require('node:fs');

async function selectDropdownOption(page, triggerSel, optionText) {
  if (!optionText) return false;
  const trigger = page.locator(triggerSel).first();
  if (!(await trigger.isVisible().catch(() => false))) return false;
  const tag = await trigger.evaluate((el) => el.tagName);
  if (tag === 'SELECT') {
    await trigger.selectOption({ label: String(optionText) }).catch(async () => {
      await trigger.selectOption(String(optionText));
    });
    return true;
  }
  await trigger.click();
  const re = new RegExp(String(optionText).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i');
  const opt = page.locator('[role="option"], li[role="menuitem"], .a-dropdown-link').filter({ hasText: re }).first();
  await opt.waitFor({ state: 'visible', timeout: 8000 });
  await opt.scrollIntoViewIfNeeded(); // Sticky <h3> header covers scrolled trim/age options on KDP.
  await opt.click();
  return true;
}

async function selectCategories(page, categories) {
  if (!Array.isArray(categories) || categories.length === 0) return false;
  const openBtn = page.getByRole('button', { name: /Choose categories/i }).first();
  await openBtn.waitFor({ state: 'visible', timeout: 10000 });
  await openBtn.click();
  for (const step of categories) {
    const label = typeof step === 'string' ? step : step.label;
    const re = new RegExp(String(label).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i');
    const cb = page.getByLabel(re).first();
    if (await cb.isVisible().catch(() => false)) {
      await cb.scrollIntoViewIfNeeded();
      await cb.check().catch(() => cb.click());
      continue;
    }
    const sel = page.locator('select:visible').last();
    if (await sel.isVisible().catch(() => false)) {
      await sel.selectOption({ label: String(label) }).catch(async () => {
        const optVal = await sel.evaluate((s, pat) => {
          const r = new RegExp(pat, 'i');
          const m = [...s.options].find((o) => r.test(o.textContent || ''));
          return m ? m.value : null;
        }, String(label).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));
        if (optVal !== null) await sel.selectOption(optVal);
      });
    }
  }
  const saveBtn = page.getByRole('button', { name: /Save categories/i }).first();
  if (await saveBtn.isVisible().catch(() => false)) await saveBtn.click();
  return true;
}

async function fillDetails(page, cdp, meta) {
  await page.locator('#data-print-book-title').waitFor({ state: 'visible', timeout: 20000 });
  const setField = async (sel, val) => {
    if (!val) return;
    const loc = page.locator(sel).first();
    await loc.click();
    await page.evaluate((s) => {
      const el = document.querySelector(s);
      if (el) { el.focus(); el.select?.(); }
    }, sel);
    await cdp.send('Input.insertText', { text: String(val) });
  };
  await setField('#data-print-book-title', meta.title);
  await setField('#data-print-book-subtitle', meta.subtitle);
  await setField('#data-print-book-primary-author-first-name', meta.authorFirst);
  await setField('#data-print-book-primary-author-last-name', meta.authorLast);

  if (meta.descriptionHtml) {
    await page.evaluate((html) => {
      const inst = window.CKEDITOR && window.CKEDITOR.instances[Object.keys(window.CKEDITOR.instances)[0]];
      if (inst) { inst.setData(html); inst.updateElement(); inst.fire('change'); inst.fire('blur'); }
      const raw = document.querySelector('#data-print-book-description');
      if (raw) {
        raw.value = html;
        raw.dispatchEvent(new Event('input', { bubbles: true }));
        raw.dispatchEvent(new Event('change', { bubbles: true }));
      }
    }, meta.descriptionHtml);
  }

  if (Array.isArray(meta.keywords)) {
    for (let i = 0; i < Math.min(7, meta.keywords.length); i++) {
      await setField(`#data-print-book-keywords-${i}`, meta.keywords[i]);
    }
  }
  await page.getByLabel(/I own the copyright/i).check().catch(() => {});
  if (meta.explicitContent === false) {
    await page.getByRole('radio', { name: /^No$/i }).first().check().catch(() => {});
  }
  if (meta.readingAgeMin) await selectDropdownOption(page, '#data-print-book-reading-interest-age-start-in', meta.readingAgeMin);
  if (meta.readingAgeMax) await selectDropdownOption(page, '#data-print-book-reading-interest-age-end-inpu', meta.readingAgeMax);
  if (meta.categories) await selectCategories(page, meta.categories);
}

async function clickRadioOrLabel(page, labelText) {
  if (!labelText) return false;
  const re = new RegExp(String(labelText).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i');
  const loc = page.getByLabel(re).first();
  if (await loc.isVisible().catch(() => false)) {
    await loc.scrollIntoViewIfNeeded();
    await loc.check().catch(() => loc.click());
    return true;
  }
  const btn = page.locator('label, [role="radio"], button').filter({ hasText: re }).first();
  if (await btn.isVisible().catch(() => false)) {
    await btn.scrollIntoViewIfNeeded();
    await btn.click();
    return true;
  }
  return false;
}

async function uploadContent(page, specs) {
  if (specs.inkPaper) await clickRadioOrLabel(page, specs.inkPaper);
  if (specs.trimSize) {
    const trimmed = String(specs.trimSize);
    const selected = await selectDropdownOption(page, '#data-print-book-trim-size, [aria-label*="Trim"], button:has-text("Select a different size"), #trim-size-btn', trimmed);
    if (!selected) await clickRadioOrLabel(page, trimmed);
  }
  if (specs.bleed) await clickRadioOrLabel(page, specs.bleed);
  if (specs.coverFinish) await clickRadioOrLabel(page, specs.coverFinish);

  if (specs.interiorPdf && fs.existsSync(specs.interiorPdf)) {
    const [fc] = await Promise.all([
      page.waitForEvent('filechooser', { timeout: 15000 }),
      page.getByRole('button', { name: /Upload manuscript/i }).click(),
    ]);
    await fc.setFiles({
      name: specs.interiorName || 'interior.pdf',
      mimeType: 'application/pdf',
      buffer: fs.readFileSync(specs.interiorPdf),
    });
  }
  if (specs.coverPdf && fs.existsSync(specs.coverPdf)) {
    await clickRadioOrLabel(page, 'Upload a cover you already have');
    await page.locator('input[type="file"][accept=".pdf"]').setInputFiles({
      name: specs.coverName || 'cover.pdf',
      mimeType: 'application/pdf',
      buffer: fs.readFileSync(specs.coverPdf),
    });
  }
  if (specs.aiGenerated === true || specs.aiDisclosure) {
    await page.locator('#data-print-book-is-ai-generated-content-true, input[value="true"]').first().check().catch(() => {});
    const ai = specs.aiDisclosure || {};
    const boxes = page.locator('[id^="select--"]');
    const mapping = [ai.text, ai.images, ai.translations];
    const count = await boxes.count();
    for (let i = 0; i < Math.min(3, count); i++) {
      if (!mapping[i]) continue;
      const box = boxes.nth(i);
      await box.scrollIntoViewIfNeeded();
      await box.click();
      const opt = page.locator('[role="option"], li').filter({
        hasText: new RegExp(String(mapping[i]).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i'),
      }).first();
      await opt.waitFor({ state: 'visible', timeout: 5000 });
      await opt.scrollIntoViewIfNeeded();
      await opt.click();
    }
  }
}

async function fillPricing(page, cdp, priceUsd) {
  const box = page.locator('#price-input-usd').first();
  await box.waitFor({ state: 'visible', timeout: 20000 });
  await box.click();
  await page.evaluate(() => {
    const el = document.querySelector('#price-input-usd');
    if (el) { el.focus(); el.select?.(); }
  });
  await cdp.send('Input.insertText', { text: String(priceUsd) });
  await page.keyboard.press('Tab');
  await page.waitForTimeout(1200);
  return page.evaluate(() => document.body.innerText.slice(0, 1500));
}

async function openLiveBookForContentUpdate(page, titleMatch) {
  await page.goto('https://kdp.amazon.com/en_US/bookshelf', { waitUntil: 'domcontentloaded', timeout: 25000 });
  await page.waitForTimeout(2500);
  const re = new RegExp(String(titleMatch).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i');
  const row = page.locator('[id^="title-"], .mt-row, div[id]').filter({ hasText: re }).filter({ hasText: /Paperback/i }).last();
  await row.waitFor({ state: 'visible', timeout: 15000 });
  const rowTxt = (await row.innerText()).replace(/\s+/g, ' ');
  if (/Paperback\s+In\s+review/i.test(rowTxt)) {
    throw new Error('Paperback is currently "In review" on KDP; cannot edit content until review finishes.');
  }
  const directHref = await row.locator('a[id^="print_edit_content-"], a:has-text("Edit paperback content")').first().getAttribute('href').catch(() => null);
  if (directHref) {
    await page.goto(new URL(directHref, 'https://kdp.amazon.com').href, { waitUntil: 'domcontentloaded', timeout: 25000 });
  } else {
    const actionBtn = row.locator('button[aria-label*="more actions" i], button.overflow-action-button, button:has-text("...")').first();
    await actionBtn.scrollIntoViewIfNeeded();
    await actionBtn.click();
    const editContent = page.locator('a, button, [role="menuitem"]').filter({ hasText: /Edit paperback content/i }).first();
    await editContent.waitFor({ state: 'visible', timeout: 8000 });
    await editContent.click();
  }
  await page.getByRole('button', { name: /Upload manuscript/i }).waitFor({ state: 'visible', timeout: 25000 });
  return { ok: true, rowText: rowTxt.slice(0, 220), url: page.url() };
}

module.exports = { selectDropdownOption, selectCategories, fillDetails, uploadContent, fillPricing, openLiveBookForContentUpdate };
