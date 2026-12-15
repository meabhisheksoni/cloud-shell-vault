/**
 * Reusable Amazon KDP (kdp.amazon.com) Paperback & Hardcover batched form helpers over CDP (:9222).
 * Stops strictly before Assign ISBN or Publish unless explicit user confirmation is supplied.
 */
const fs = require('node:fs');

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
}

async function uploadContent(page, specs) {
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
    const uploadCoverRadio = page.getByLabel(/Upload a cover you already have/i);
    if (await uploadCoverRadio.isVisible().catch(() => false)) await uploadCoverRadio.check();
    await page.locator('input[type="file"][accept=".pdf"]').setInputFiles({
      name: specs.coverName || 'cover.pdf',
      mimeType: 'application/pdf',
      buffer: fs.readFileSync(specs.coverPdf),
    });
  }
  if (specs.aiGenerated === true) {
    await page.locator('#data-print-book-is-ai-generated-content-true, input[value="true"]').first().check().catch(() => {});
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

module.exports = { fillDetails, uploadContent, fillPricing };
