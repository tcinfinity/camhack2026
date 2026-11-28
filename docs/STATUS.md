# Status — Last Signal

Updated: 2026-11-28 (CB-002 adopted; 328 tests on the contracts branch; Godot 4.7.2)

## Milestones

CB-002 (approved 2026-11-28) re-plans everything not yet started around a new demo path. `demo-v0.5` is the fallback build (old flow). Rows marked ★ are on the 3-minute demo path.

| # | Milestone | Owner | State |
|---|---|---|---|
| M0–M6, CB-001 | Delay engine, HUD, camera tiers, Run, Launch tutorial, top-down Mining, globe, flow | A–D | done by tests and captures (PRs #2–#86); Timothy has started playtesting |
| CB2-0 | CB-002 contracts, stubs (Economy, Loadout, RunState, SiteRegistry, SaveGame, HUD.teach, Link command states), data tables | Lead | this PR |
| CB2-1 ★ | Link command states hardened; splash (New Game · Load) and one autosave slot; new flow: splash → launch → landing → hub → loadout → run or dig → results → hub | A | next for A |
| CB2-2 ★ | HUD: command status light, `HUD.teach` pause-and-teach overlay, BANKED / UNBANKED and cargo, dig status keys | D | next for D |
| CB2-3 ★ | Earth launch: pad at dawn, countdown, hold Space, fire and smoke, short cut to orbit, TMI burn with gauge | E (new) | starts once CB2-0 merges |
| CB2-4 ★ | Tutorial field slowed to half speed and density, delay 0.2 → 1.0 s, four teach beats, status light in use | B | next for B (small) |
| CB2-5 ★ | Dust-storm landing: nose camera, flames, tilt, throttle, cutoff under 0.8 s delay; soft, hard and crash outcomes | E | after CB2-3 |
| CB2-6 ★ | Prospecting runs: endless chunk generation with a difficulty curve, scooping and rich patches, cargo bar, uplink pads, `bank` and `return`, unbanked loss with the explicit warnings | B | after CB2-4 |
| CB2-7 ★ | Loadout screen (Scrap Bot always free, cost, risk warning) and results screen with sieving breakdown and yield tables | D (screens), C (yields) | after CB2-2 |
| CB2-8 ★ | Deep dig per image 10: side-on grid, strata, sonar-only visibility, radio shadow at 80 m, real dig times, editor restyle and new blocks, simulate on mapped area, echo probe | C | next for C |
| CB2-9 | Story run: the authored run shortened to ~60 s with the Solkin encounter on, introducing scooping and banking | B | after CB2-6 |
| CB2-10 | Site discovery by distance with pity timer, "?" on the globe, unlock by total distance | B (rolls), A (globe) | after CB2-6 |
| CB2-11 | Upgrades at the hub (Comms, Autonomy, Sensors, Materials, Refinery, dig branches); chassis beyond Prospector; modules | A, D | last |
| CB2-12 | Dig extras: other consumables, ×2 speed, hazards (gas, cave-in, heat, magma), dig upgrades | C | after CB2-8 |
| CB2-13 | Launch extras: staging and max-Q beats, Mars orbit insertion, entry cutscene; load slots and settings | E, A | last |

Dropped behind CB-002: CB-001 tier extras (CB-1b) and the second top-down mining site (CB-5b). The top-down Mining mission stays in the repo, off the demo path.

Cut order if time runs short: CB2-10, then CB2-11, then CB2-13, then CB2-12, then CB2-9 (the demo can go straight to a prospecting run).

Tags: `demo-v0.1` … `demo-v0.5` (`5df8bf1`, old flow).

## Blockers

None. Open questions for Timothy: status-light colours (CB-002 asks to confirm at the first playtest); the packet strip (dots or arrowheads); whether Run at 1.0 → 1.6 s is the right difficulty.

## Next 3 tasks per worker

- **A:** (1) Link command states with tests. (2) Splash and autosave. (3) New flow with the hub.
- **B:** (1) Slow tutorial field with teach beats. (2) Endless runs: chunks, scooping, pads, banking. (3) Story run.
- **C:** (1) Deep-dig world and sonar reveal. (2) Dig editor restyle, new blocks, simulate. (3) Yield tables and echo probe.
- **D:** (1) Status light. (2) `HUD.teach` overlay. (3) Banked / unbanked counters, then loadout and results screens.
- **E:** (1) Earth launch pad, countdown, fire and smoke. (2) Cut to orbit and TMI burn. (3) Dust-storm landing.

## Demo-path checklist (`--demo`, CB-002, about 3 minutes)

- [ ] Splash → New Game goes to the pad
- [ ] Countdown, hold Space, fire and smoke, cut to orbit, TMI burn
- [ ] Slow tutorial with at least one teach beat; status light cycles red → yellow → green
- [ ] Dust-storm landing with the nose camera; soft, hard and crash outcomes
- [ ] Hub (globe) → loadout with the Scrap Bot free and the unbanked warning
- [ ] Surface run: scooping, one bank at an uplink pad, UNBANKED and BANKED counters
- [ ] Results screen with the sieving breakdown
- [ ] Deep dig: upload, blind stretch below 80 m, echo-probe reveal
- [ ] Whole run about 3 minutes, no errors in the log
- [ ] Played start to finish by a person
