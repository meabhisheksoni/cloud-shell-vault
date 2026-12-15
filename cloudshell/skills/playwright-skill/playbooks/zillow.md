# Zillow (`zillow.com`) Playbook

Anti-bot / verification challenges: **Active** (stop and ask user cleanly on CAPTCHA or Press & Hold gates).

- Sign in first for full contact info and saved searches; anonymous users see degraded data
- Use 'For Rent' in the top nav, then refine by price, beds, and 'Move-in Date'
- Results have a split map + list view — switch to list view for cleaner data extraction
- Listing cards include price, beds/baths, address, and 'Apply' or 'Request a tour' buttons
- 'Request a tour' and 'Contact' buttons submit forms — draft the message and wait for explicit user approval before clicking submit
- Never enter SSN, payment info, or background check data without confirming the user is on an official Zillow Application flow
- Zillow frequently serves a CAPTCHA / 'Press & Hold' challenge for automated traffic — if you hit one, STOP and tell the user, do not bypass
