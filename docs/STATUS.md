# Status — Last Signal

Updated: 2026-11-28 (after PRs #1–#4)

## Milestones

| # | Milestone | Owner | Branch | PR | State |
|---|---|---|---|---|---|
| B | Bootstrap: skeleton, contracts, stubs, CI | Lead | main | – | done |
| M0 | Skeleton: PS1 pipeline test scene, capture | A | feat/fx-ps1-pipeline | #4 | **done** (acceptance met by capture) |
| M1 | Link hardening + tests + drive-a-cube scene | A | – | – | in progress |
| M2 | HUD components (§4) + demo scene | A | – | – | queued |
| M3 | Run to the Mine | B | feat/run-markers-slopes | #3 merged (core) | in progress: markers and slopes next |
| M4 | Launch tutorial | B | – | – | queued |
| M5 | Mining + block editor + blackout | C | – | #2 merged (interpreter, 19 tests) | in progress: grid and levels next |
| M6 | Flow, story cards, radio, demo mode | A | – | – | queued |
| M7 | Stretch (shop, boss) | – | – | – | not planned for the demo |

## Blockers

None. Workers run on Opus 5.5 (high effort); B is switched, A and C switch when their current turn ends. No second-model reviewer yet.

## Next 3 tasks per worker

- **A:** (1) M1 Link tests and drive-a-cube scene. (2) HUD theme, link panel, uplink queue, status panel. (3) Notifications, banners, radio subtitles.
- **B:** (1) Command markers and slopes. (2) Hazards, pickups, hull and checkpoint. (3) Power-ups.
- **C:** (1) Grid world, levels 4a–4c, upload through Link. (2) Block editor with drag and drop. (3) Blackout and rockfall on 4c.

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
