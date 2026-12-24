# cami-privileges

**Question:** With the editors' and the admin actions' authority put back on CAMI (privileges named
`sc_<domain>_<permission>`), do the groups the change touches (`ws`, `games`, `rounds`, `features`, `tooling`) pass
as they did on indev before it?

Run: `./compose.sh` (the composed tree: jaycemod's with `addons/sandcastle` the checkout at `/home/user/sandcastle`,
foundation, nextsoldier and wartactics the indev trees under the session scratchpad, `SCRATCH=` its folder), then
`./run_group.sh GROUP [LABEL]` (check_lua.sh on one group of it, both passes; the whole output kept as
`results/<LABEL>-<GROUP>.log`, the failures and totals printed).

Status: answered, 2026-12-24 (sandcastle 94f70b4): ws 858 -> 904 passed, games 1302 -> 1298, rounds 2108 and features 1436 unchanged, 0 failed; tooling 566 passed and 2 failed before and after. Delete once the indev merge lands.
