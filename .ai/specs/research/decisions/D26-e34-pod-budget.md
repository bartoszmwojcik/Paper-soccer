# D26 — E34 may use all remaining December pod-hours (19.35 h), each block still approved separately
- Date, owner: 2026-12-05, product owner (session user)
- Context and the options weighed: the ledger (`learn/runpod-hours.csv`) stands at 10.65 of 30 h; the spec planned 4 h (R6) for one MLP. Offered: 8 h, 12 h, all 19.35 h. The owner chose all 19.35 h.
- Decision and why: E34 may use up to the remaining 19.35 h. The 30 h ceiling of `pod-block.sh` (spec R4) and the account balance stay the hard limits. Each pod block is still asked for before it starts (the agent's proposal in the same exchange, standing practice on this account).
- Consequences, and what would make us revisit it: no reserve stays for other December work. Revisit if another December study needs pod time.
- Status: active
- Agent's note, not part of the decision (read 2026-12-05 through the RunPod GraphQL API, `clientBalance`): the account balance was $9.98 with no pods. 19.35 h at the `cpu3c-16-32` price of $0.48/h is about $9.30, so the balance is the tighter limit unless it is topped up.
