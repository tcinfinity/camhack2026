# Status — Last Signal

Updated: 2026-11-28 (after PRs #1–#30; 176 tests on main; tag demo-v0.1)

## Milestones

| # | Milestone | Owner | PRs | State |
|---|---|---|---|---|
| B | Bootstrap: skeleton, contracts, stubs, CI | Lead | – | done |
| M0 | PS1 pipeline, capture | A | #4 | **done** |
| M1 | Link + tests + drive-a-cube scene | A | #5, #10 | **done** by tests; "delay feels right" needs Timothy |
| M2 | HUD components (§4) | A | #7, #12, #16, #20 | **done** by capture |
| M3 | Run to the Mine | B, C | #3, #9, #11, #13, #17, #18, #23, #25 | **done** by tests and capture (bot: 0 hits, 42.7 s in demo) |
| M4 | Launch tutorial | B | #21, #24, #26, #28 | **done** by tests and capture |
| M5 | Mining + block editor + blackout | C | #2, #8, #14, #19 | **done** by tests and capture |
| M6 | Flow, story cards, radio, demo mode | A | #27, #30 | **done**: automated demo run 122.9 s game time, no errors |
| M7 | Stretch | B | #29 | Solkin encounter in review (flag off). Shop and boss not planned |

Tagged `demo-v0.1` at `ef3de0e`.

## Blockers

None. **Nobody has played the game by hand yet**: every check above is a test, a bot or a screenshot. Timothy's playtest is the next gate.

Open decisions for Timothy: Godot upgrade (staying on 4.6.1; 4.7.2 is the latest stable); whether the demo screen is 16:9 (the feed stretches on other shapes).

## Next 3 tasks per worker

- **A:** (1) README and presenter notes. (2) Letterbox the feed on non-16:9 windows. (3) Fixes from the playtest and the Run review.
- **B:** (1) Rebase the Solkin PR (#29). (2) Public read-only accessors for the demo pilot. (3) Fixes from the playtest and the Run review.
- **C:** (1) Run mission review (GitHub issue). (2) Same review for Launch and the flow. (3) Fixes from the playtest.

## Demo-path checklist (`--demo`)

Checked by the automated run (`tools/godot.sh --path . -- --demo --autoplay`), not yet by a person.

- [x] Title → Launch starts
- [x] Launch completable, true-position helper turns off with the radio line
- [x] Story card → Run
- [x] Run completable in ~40 s (demo), markers on the road, falling rock dodgeable
- [x] Story card → Mining
- [x] Program upload works, late highlight visible
- [x] Blackout: banner, LOS screen, rockfall; `if rock ahead` survives, blind program crashes
- [x] End card, no errors in the log
- [x] Whole run about 2 minutes (122.9 s)
- [ ] Played start to finish by a person
