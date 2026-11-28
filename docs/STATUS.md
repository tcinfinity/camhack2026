# Status — Last Signal

Updated: 2026-11-28 (CB-001 adopted; 217 tests on the contracts branch; Godot 4.7.2)

## Milestones

Change brief CB-001 (approved 2026-11-28) adds the rows marked CB. Rule: the demo path comes first; `demo-v0.2` is the fallback build. Cut order if time runs short: CB-5b → CB-1b → the rest.

| # | Milestone | Owner | PRs | State |
|---|---|---|---|---|
| B | Bootstrap: skeleton, contracts, stubs, CI | Lead | – | done |
| M0 | PS1 pipeline, capture | A | #4 | done |
| M1 | Link + tests + drive-a-cube scene | A | #5, #10, #37, #39 | done by tests; feel needs Timothy |
| M2 | HUD components (§4) | A | #7, #12, #16, #20, #44, #49 | done (old style); restyle is CB-4 |
| M3 | Run to the Mine | B, C | #3 … #40 | done by tests and capture; terrain and road redo is CB-3 |
| M4 | Launch tutorial | B | #21, #24, #26, #28, #48 | done by tests and capture |
| M5 | Mining + block editor + blackout | C | #2, #8, #14, #19, #46 | done by tests and capture; extended by CB-5 |
| M6 | Flow, story cards, demo mode | A | #27, #30, #41 | done: automated demo 122.9 s, no errors |
| CB-0 | CB-001 contracts, stubs, fonts, design refs | Lead | this PR | in review |
| CB-1a (M2.5) | Camera tiers Mk I, II, IV: `FeedView.apply_tier`, post shader, Mk IV lighting rig in `MarsEnvironment`, sky shader, F8, glitch rate per tier | A | – | next for A |
| CB-1b | Tier extras: Mk III, heat haze, Sensors → Camera upgrade branch, Echo fakes at Mk I | A | – | after CB-1a; second to cut |
| CB-3 | Natural terrain and dirt road: ruts, bumps, dust patches, soft edge, no painted lines at any tier, subtle projected lane guides, canyon walls, Mk IV-ready models, Run Mk I→II | B | – | next for B (lane-marker part first) |
| CB-4 | HUD restyle to 06/07: no panels, Barlow, new layout, objective block, tier badge | D (new) | – | starts once CB-0 merges |
| CB-5a | Mining: `HazardDirector`, `abort` / `retreat`, sensor blocks, `move_to_safe_tile`, Deep Canyon site hosting 4c, `levels/sites/` | C | – | next for C |
| CB-5b | Extra playable site (second of four) | C | – | only if time allows; first to cut |
| M6.5 (CB-5.1) | Holographic globe, four sites, Title → Globe → Mission | D, then A | – | after CB-4 |
| M7 | Stretch: upgrade shop, boss; Solkin encounter merged behind its flag (off) | – | #29 | not planned |

Tags: `demo-v0.1` (`ef3de0e`), `demo-v0.2` (`7016851`, Godot 4.7.2, letterboxed feed, review fixes).

## Blockers

None. Nobody has played the game by hand yet; Timothy's playtest is still the gate for feel.

Open question for Timothy: the packet strip. Green/red dots (his request) or cyan/amber arrowheads (CB-001, image 06)? Dots stay until he says.

## Next 3 tasks per worker

- **A:** (1) Finish the in-flight tracker fix. (2) CB-1a camera tiers, Mk IV lighting rig, sky. (3) CB-1b extras.
- **B:** (1) Finish the in-flight Run camera fix. (2) CB-3: remove painted road lines and add subtle lane guides at Mk I. (3) CB-3: dirt road, terrain, Mk IV-ready models, Run Mk I→II.
- **C:** (1) CB-5a HazardDirector with warning rule, `abort` / `retreat`. (2) Sensor blocks and `move_to_safe_tile`. (3) Deep Canyon site and `levels/sites/`.
- **D:** (1) CB-4 HUD restyle. (2) Objective block and tier badge. (3) M6.5 globe screen.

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
- [x] Whole run about 2 minutes (122.9 s); CB-001 allows 2–2.5 minutes once the globe is in
- [ ] Played start to finish by a person
