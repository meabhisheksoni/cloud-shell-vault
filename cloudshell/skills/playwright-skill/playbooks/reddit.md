# Reddit (`reddit.com`) Playbook

Anti-bot / spam protection: **Active**.

- Posts are listed in a feed - click on post title to view full post and comments
- Comments are nested/threaded - each comment has its own reply button underneath
- Upvote (up arrow) and downvote (down arrow) buttons are to the left of each post/comment
- To comment, scroll to comment box at top of comments section, or click reply under a specific comment
- Use the search bar at top to find subreddits or posts
- r/subredditname format for community names

## API-First Discovery & Anti-Shadowban Hygiene
- For thread search/reading, prefer public JSON routes (`https://www.reddit.com/r/<sub/or/search>.json`) or authenticated OAuth API reads first before loading heavy feed pages.
- Avoid rapid, clockwork, or templated automated commenting across subreddits (triggers silent shadowban and AutoMod purges); verify subreddit rules and get explicit human approval before bulk public replies.
