# Stack Overflow (`stackoverflow.com`) Playbook

- Question URL: stackoverflow.com/questions/{id}/{slug-title}. Always follow the redirect to the canonical slug URL before reading — anchors like #answer-{id} only resolve there.
- Closed-question banner (.js-post-notice, .s-notice) appears at the top of closed/duplicate questions. Read it BEFORE the top answer — duplicate-marked questions link to the canonical answer, which may live on a different question.
- Answers are sorted by votes by default; the accepted answer has a green checkmark icon (.accepted-answer / aria-label='Accepted').
- Voting, commenting, and posting require sign-in and an internal fkey CSRF token. Scraping read-only content works unauth.
- For pure data extraction, prefer the Stack Exchange API — free, 300 req/sec unauthenticated, no DOM churn risk.
- Pagination on question lists: `?tab=votes&page=N&pagesize=15` query params, NOT numbered page buttons.
