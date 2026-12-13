# Amazon India (`amazon.in`) Playbook

Use these verified selectors when searching and extracting products on `https://www.amazon.in`.

## Verified Search Result Selectors (`[data-component-type="s-search-result"]`)

1. **Do NOT use plain `h2` for Apple/brand listings:** Amazon India puts only the brand name (`"Apple"`) inside the first `h2`. Extract the full product title from `[data-cy="title-recipe"]`.
2. **Canonical product link:** Query `[data-cy="title-recipe"] a[href*="/dp/"]` (or `a.a-link-normal[href*="/dp/"]`) and strip `?` and `/ref=` suffixes to keep clean `/dp/<ASIN>` URLs.
3. **Price & delivery:**
   - Price: `.a-price .a-offscreen`
   - Rating: `.a-icon-alt`
   - Delivery / low stock note: `[data-cy="delivery-recipe"]`
   - Sponsored check: `/Sponsored/i.test(el.innerText.slice(0, 120))`
4. **Product Detail Page (PDP) verification:**
   - Title: `#productTitle`
   - Availability: `#availability` (`"In stock"`, `"Only 1 left in stock."`)
   - Seller: `#merchantInfoFeature_feature_div`
5. **CAPTCHA guardrail:** Check `document.body.innerText` for `"Type the characters you see"` immediately after loading; if present, stop and report to the user without attempting bypass.
