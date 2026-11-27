# D13 — Goal line: the middle point is not occupied, and a pass may run along the goal line
- Date, owner: 2026-11-27, product owner (session user)
- Context and the options weighed: Q07 asked whether the middle point of the goal line is occupied like other side points (R03) and whether a pass may run along the goal line (R02 treats side segments as used).
- Decision and why: "the middle point of the goal line is not occupied, a pass can go along the goal line." Reason not stated.
- Consequences, and what would make us revisit it: R12 is an exception to R02 and R03 for the goal line only. The agent reads the two goal posts as staying occupied (they lie on the board side); this is an assumption, not stated by the owner. Both engines and the UI must implement it; the prototype in `.ai/prototypes/notebook-look/rules.js` still treats the goal-mouth line as a used side.
- Status: active
