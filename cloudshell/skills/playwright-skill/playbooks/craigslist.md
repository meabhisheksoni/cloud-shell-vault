# Craigslist Housing (`craigslist.org`) Playbook

- URL pattern: https://[city].craigslist.org/search/apa?minAsk={min}&maxAsk={max}&bedrooms={n}
- Sort by 'newest' to avoid stale listings — older listings are frequently scams or already rented
- Listings may or may not have photos; listings without photos are higher risk, flag them
- Contact is always via an anonymized email relay — no built-in application flow
- Scam flags to warn the user about: price >25% below market, 'owner overseas', 'send deposit to hold', asks to text/WhatsApp before viewing, generic stock photos
- Never follow links off craigslist for a 'verified listings site' — those are almost always phishing
- Show the user any inquiry message before sending, and wait for explicit approval
