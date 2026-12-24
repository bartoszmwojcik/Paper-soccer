# D42 — Log in with a username and password, no email
- Date, owner: 2026-12-22, product owner (session user)
- Context and the options weighed: (a) username and password, no email (agent recommendation: least personal data, no outside service; a forgotten password is reset only by the admin); (b) email and password with a reset link; (c) sign in with Google or similar. The owner chose (a) and asked whether an easier way works on any device, such as a code from an app (Q21).
- Decision and why: (a), with the question in Q21 left open.
- Consequences, and what would make us revisit it: no email is stored and no mail is sent; a lost password is reset by the admin. Revisit with Q21's answer or if lost passwords become a complaint.
- Status: superseded by D45 (2026-12-22) for the password; "no email" stays
