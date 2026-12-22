# D45 — Log in with a username and a code from an authenticator app, no password
- Date, owner: 2026-12-22, product owner (session user)
- Context and the options weighed (Q21): password only (agent recommendation), password with a passkey later, a code from an authenticator app, a passkey, or leaving it open.
- Decision and why: the authenticator code. Owner: "phone either available or user uses it to play directly. it should be very easy to use, no looking for an app, etc."
- Consequences, and what would make us revisit it: supersedes D42's password. The server keeps a shared secret per account, which must be protected like a password. A lost phone means the administrator resets the account. The owner's constraint "no looking for an app" may conflict with a method that needs an authenticator app on the phone (Q28); revisit if the spec finds that most phones need an app installed first.
- Status: active
