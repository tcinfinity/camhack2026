# Status — Last Signal

Updated: 2026-11-28 (bootstrap)

## Milestones

| # | Milestone | Owner | Branch | PR | State |
|---|---|---|---|---|---|
| B | Bootstrap: skeleton, contracts, stubs, CI | Lead | main | – | done |
| M0 | Skeleton: PS1 pipeline test scene, capture | A | feat/fx-ps1-pipeline | – | starting |
| M1 | Link hardening + tests + drive-a-cube scene | A | – | – | queued |
| M2 | HUD components (§4) + demo scene | A | – | – | queued |
| M3 | Run to the Mine | B | feat/run-core | – | starting |
| M4 | Launch tutorial | B | – | – | queued |
| M5 | Mining + block editor + blackout | C | feat/blocks-interpreter | – | starting |
| M6 | Flow, story cards, radio, demo mode | A | – | – | queued |
| M7 | Stretch (shop, boss) | – | – | – | not planned for the demo |

## Blockers

None.

## Next 3 tasks per worker

- **A:** (1) M0 pipeline test scene with fog and a spinning rover, checked by capture. (2) M1 Link tests and drive-a-cube scene. (3) M2 HUD: link panel, uplink queue, status panel.
- **B:** (1) Run core: lanes, speed steps, delayed rover, road from `levels/run_01.json`. (2) Command markers and slopes. (3) Hazards and pickups with HUD tracking.
- **C:** (1) Interpreter + `tests/test_interpreter.gd`. (2) Grid world and level loader for 4a–4c. (3) Block editor with drag and drop.

## Demo-path checklist (`--demo`)

- [ ] Title → Launch starts
- [ ] Launch completable, true-position helper turns off with the radio line
- [ ] Story card → Run
- [ ] Run completable in ~40 s (demo), markers on the road, falling rock dodgeable
- [ ] Story card → Mining
- [ ] Program upload works, late highlight visible
- [ ] Blackout: banner, LOS screen, rockfall; `if rock ahead` survives, blind program crashes
- [ ] End card, no errors in the log
- [ ] Whole run about 2 minutes
