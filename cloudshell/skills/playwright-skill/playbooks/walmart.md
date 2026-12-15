# Walmart Canada (`walmart.ca`) Playbook

Anti-bot / verification challenges: **Active** (stop and ask user cleanly on CAPTCHA or Press & Hold gates).

- Search results often expose enough information to compare products before opening a product page
- Cards commonly include brand, title, price, ratings, fulfillment messaging, and promo details such as Subscribe to Save or pickup thresholds
- Walmart.com may first present a storefront or region-selection step and later a human-verification blocker ('Press & Hold' challenge); validation was more reliable on Walmart.ca
- On Walmart.ca product pages, verify one-time price separately from Subscribe to Save pricing and check pickup, express delivery, and standard delivery messages individually
- Treat promo labels, fulfillment thresholds, and returns messaging as separate signals and verify them individually
- If you hit a 'Press & Hold' or 'verify you are human' challenge, STOP and tell the user — never attempt to bypass
