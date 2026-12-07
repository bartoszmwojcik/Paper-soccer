# D35 — Games are saved to disk so the admin view and statistics survive restarts
- Date, owner: 2026-12-06, product owner (session user)
- Context and the options weighed: after D31 (memory only) the agent reported that the running server had started that morning after a machine reboot, that the deploy before it was the previous afternoon, and that no deploy history is kept, so the statistics window may often be under a day (A09). The owner was asked whether to keep memory only or save to disk.
- Decision and why: "Zapisuj na dysk". Supersedes D31 and N10. The owner asked for the brief to record the decision and its consequences.
- Consequences, and what would make us revisit it: saved games become persisted data, a protected surface (`BACKWARD_COMPATIBILITY.md`); the store must live outside the directory `deploy.sh` replaces; how long games are kept and whether players' unfinished games come back after a restart are open (Q18, Q19); a browser id kept on disk for a long time makes Q16 weigh more.
- Status: active
