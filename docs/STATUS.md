# Status — Last Signal

Updated: 2026-11-28 late (main `99067b7`, 485 tests, demo soak 148.4 s; only the landing is missing from the CB-002 demo path)

## Milestones

CB-002 (approved 2026-11-28) re-plans everything not yet started around a new demo path. `demo-v0.5` is the fallback build (old flow). Rows marked ★ are on the 3-minute demo path.

| # | Milestone | Owner | State |
|---|---|---|---|
| M0–M6, CB-001 | Delay engine, HUD, camera tiers, Run, Launch tutorial, top-down Mining, globe, flow | A–D | done by tests and captures (PRs #2–#86); Timothy has started playtesting |
| CB2-0 | CB-002 contracts, stubs (Economy, Loadout, RunState, SiteRegistry, SaveGame, HUD.teach, Link command states), data tables | Lead | done (#88) |
| CB2-1 ★ | Link command states hardened; splash (New Game · Load) and one autosave slot; new flow: splash → launch → landing → hub → loadout → run or dig → results → hub | A | done (#90, #94, #99, #105, #113, #114); landing not wired yet |
| CB2-2 ★ | HUD: command status light, `HUD.teach` pause-and-teach overlay, BANKED / UNBANKED and cargo, dig status keys | D | done (#89, #101, #102, #112) |
| CB2-3 ★ | Earth launch: pad at dawn, countdown, hold Space, fire and smoke, short cut to orbit, TMI burn with gauge | E (new) | done (#100, #110) |
| CB2-4 ★ | Tutorial field slowed to half speed and density, delay 0.2 → 1.0 s, four teach beats, status light in use | B | done (#92) |
| CB2-5 ★ | Dust-storm landing: nose camera, flames, tilt, throttle, cutoff under 0.8 s delay; soft, hard and crash outcomes | E | in progress (E, draft #115) |
| CB2-6 ★ | Prospecting runs: endless chunk generation with a difficulty curve, scooping and rich patches, cargo bar, uplink pads, `bank` and `return`, unbanked loss with the explicit warnings | B | done (#95, #103, #107) |
| CB2-7 ★ | Loadout screen (Scrap Bot always free, cost, risk warning) and results screen with sieving breakdown and yield tables | D (screens), C (yields) | done (#93, #106, #111) |
| CB2-8 ★ | Deep dig per image 10: side-on grid, strata, sonar-only visibility, radio shadow at 80 m, real dig times, editor restyle and new blocks, simulate on mapped area, echo probe | C | demo slice done (#91, #98, #104, #108) |
| CB2-9 | Story run: the authored run shortened to ~60 s with the Solkin encounter on, introducing scooping and banking | B | after CB2-6 |
| CB2-10 | Site discovery by distance with pity timer, "?" on the globe, unlock by total distance | B (rolls), A (globe) | after CB2-6 |
| CB2-11 | Upgrades at the hub (Comms, Autonomy, Sensors, Materials, Refinery, dig branches); chassis beyond Prospector; modules | A, D | last |
| CB2-12 | Dig extras: other consumables, ×2 speed, hazards (gas, cave-in, heat, magma), dig upgrades | C | after CB2-8 |
| CB2-13 | Launch extras: staging and max-Q beats, Mars orbit insertion, entry cutscene; load slots and settings | E, A | last |

Dropped behind CB-002: CB-001 tier extras (CB-1b) and the second top-down mining site (CB-5b). The top-down Mining mission stays in the repo, off the demo path.

Cut order if time runs short: CB2-10, then CB2-11, then CB2-13, then CB2-12, then CB2-9 (the demo can go straight to a prospecting run).

Tags: `demo-v0.1` … `demo-v0.5` (`5df8bf1`, old flow), `demo-v0.6` (`99067b7`, CB-002 flow without the landing).

## CB-003 (adopted 2026-11-29; behind the CB-002 demo path)

| WS | What | Folders | Owner | State |
|---|---|---|---|---|
| CB3-0 | Contracts and stubs, `FEED_DELAY` (default 0), audit of 2 x delay | `autoload/`, `docs/CONTRACTS.md`, `project.godot` | Lead (via A) | in progress |
| WS-1 | Base diorama and buildings | `base/`, `art/base/`, `data/buildings.json`, `data/upgrades.json`, `tools/blender/` | wave 1 | after CB3-0 |
| WS-2 | Combat and weapons | `combat/`, `data/weapons.json` | wave 1 | after CB3-0 |
| WS-3 | Story and cutscenes | `story/`, `cutscenes/`, `autoload/StoryDirector.gd` | wave 1 | after CB3-0 |
| WS-4 | Ice, Polar Rim, water | `mechanics/surfaces/`, `levels/sites/polar_rim/`, `art/polar/` | wave 1 | after CB3-0 |
| WS-5 | Echo minibosses | `enemies/` | wave 2 | after WS-2 |
| WS-6 | Earth logistics | `logistics/`, `data/earth_recipes.json` | wave 2 | after WS-1 |
| WS-7 | Bosses and The Silence | `bosses/` | last | after WS-2, WS-3, WS-5 |

Backlog only (no milestone blocks on it): **WS-8** graphics pipeline and GPU roadmap (CB-003 section 8): GPU Cycles renders, real volumetrics, SDFGI, GPU particles, triplanar terrain, LODs, `Tuning.GRAPHICS_QUALITY`.

CB-003 cut order: Defence Grid, Frost Warden, cargo escort, Earth recipe variety, boss 2 dead zone, full final-boss phases (keep the scripted IN SYNC), section 8.

## Blockers

None. Open questions for Timothy: status-light colours (CB-002 asks to confirm at the first playtest); the packet strip (dots or arrowheads); whether Run at 1.0 → 1.6 s is the right difficulty. Also: the dig radio shadow blocks commands only and an unprogrammed bot below it is lost after 6 s (#104); any surface run reveals a site's deposit and the authored story run is off the hub flow (#114); 3 consumable slots and battery 1 = 1 s (#106).

## Next 3 tasks per worker

- **A:** (1) Wire the landing into the flow when #115 merges. Then parked.
- **B:** parked (CB2-6 done; CB2-9 story run is a stretch item).
- **C:** parked (CB2-8 demo slice done; CB2-12 is a stretch item).
- **D:** parked (CB2-2 and CB2-7 screens done).
- **E:** (1) Dust-storm landing (draft #115).

## Demo-path checklist (`--demo`, CB-002, about 3 minutes)

- [x] Splash → New Game goes to the pad (by tests and the soak, not yet by a person)
- [x] Countdown, hold Space, fire and smoke, cut to orbit, TMI burn (by tests and the soak, not yet by a person)
- [x] Slow tutorial with at least one teach beat; status light cycles red → yellow → green (by tests and the soak, not yet by a person)
- [ ] Dust-storm landing with the nose camera; soft, hard and crash outcomes
- [x] Hub (globe) → loadout with the Scrap Bot free and the unbanked warning (by tests and the soak, not yet by a person)
- [x] Surface run: scooping, one bank at an uplink pad, UNBANKED and BANKED counters (by tests and the soak, not yet by a person)
- [x] Results screen with the sieving breakdown (by tests and the soak, not yet by a person)
- [x] Deep dig: upload, blind stretch below 80 m, echo-probe reveal (by tests and the soak, not yet by a person)
- [ ] Whole run about 3 minutes, no errors in the log
- [ ] Played start to finish by a person
