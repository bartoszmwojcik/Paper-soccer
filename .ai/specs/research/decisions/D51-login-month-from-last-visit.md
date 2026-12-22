# D51 — The month of a login counts from the last visit; logging out ends only this device's login
- Date, owner: 2026-12-22, product owner (session user)
- Context and the options weighed (Q29): the month counted from the login or from the last visit; logging out on this device only or everywhere.
- Decision and why: "from the last visit. end this device only login".
- Consequences, and what would make us revisit it: a player who visits at least once a month never has to enter a code again on that device. A stolen login stays valid while it is used, so the administrator's account reset must end every login of that account. Revisit if such a theft happens.
- Status: active
