# D33 — Players are told apart by an anonymous browser id; the owner's games are marked
- Date, owner: 2026-12-06, product owner (session user)
- Context and the options weighed: games are anonymous today, so the owner's own games would inflate the counts. Options offered: (a) nothing; (b) mark games started from a browser holding the admin token; (c) (b) plus an anonymous random id kept in the browser's `localStorage`, to count distinct players; (d) IP addresses, which are personal data under the GDPR. The agent recommended (c).
- Decision and why: (c), the owner's answer "2c". No IP addresses are stored.
- Consequences, and what would make us revisit it: a player on two devices, or one who clears storage or plays in a private window, counts as several players. Whether storing the id needs a notice or consent is open (Q16).
- Status: active
