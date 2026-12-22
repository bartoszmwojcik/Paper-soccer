# D41 — Login and user authentication come into scope, for the history
- Date, owner: 2026-12-22, product owner (session user)
- Context and the options weighed: a history tied to the browser through the existing browser id, without login (agent recommendation), or login now.
- Decision and why: login and user authentication (the owner's choice over the agent's recommendation). The owner gave no reason; the agent's reading is that a history then survives clearing the browser and changing device.
- Consequences, and what would make us revisit it: supersedes N02 and the "login later" part of D01; play itself stays open without login (D43). The server holds accounts for the first time, which is personal data: privacy notice and account deletion (Q24).
- Status: active
