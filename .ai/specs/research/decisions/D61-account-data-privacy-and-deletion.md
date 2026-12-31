# D61 — What is kept about an account, what the privacy page says, and what deleting an account removes (answer to Q24)
- Date, owner: 2026-12-30, product owner (session user)
- Context and the options weighed: Q24 asked for the owner's answer before login went live on the public server. The agent proposed the answers in #408 and they shipped in #410. By #408, accounts have been on at the public server since release 0.4.0 (2026-12-28), before any confirmation was recorded. The alternative named for games not linked to the account was to replace every saved nickname equal to the deleted username.
- Decision and why: the owner confirms what shipped ("Potwierdzam"); no reason given.
  1. Kept about an account: the username, the creation date, the encrypted code key, its logins (start and last visit, no IP address or device), the history box and the count of history opens.
  2. The privacy notice is `web/privacy.html`, with the operator's name and contact from `--operator-file`.
  3. Deleting removes the account, its key and every login, and frees the username. The saved games stay for the statistics without the account mark, and in person-vs-person seats linked to the account without the nickname and the browser id. The other player keeps the game. Backups follow the operator's stated period.
  4. Accepted exception: a game played with the history box off is not linked to the account, so the nickname in it stays. Removing it would also catch other people who typed the same nickname. By #410, the deletion dialog and the privacy page say so.
- Consequences, and what would make us revisit it: accounts, and tournaments that need them (D60), may run on the public server. The privacy page must name what a tournament stores before tournaments go live there (#437). Whether `--operator-file` is set on the public server was not checked. Not legal advice. Revisit if new personal data is stored or on legal advice.
- Status: active (closes Q24)
