# Decisions

Date · decision · reason. Newest at the bottom.

| Date | Decision | Reason |
|---|---|---|
| 2026-11-28 | Godot **4.6.1 stable**, pinned locally and in CI. | It is what is installed on Timothy's machine; CI downloads the same official build. |
| 2026-11-28 | CI downloads the official Linux binary from the Godot GitHub release instead of using the `barichello/godot-ci` image. | Guarantees the exact version and avoids depending on an image tag existing. |
| 2026-11-28 | The bootstrap (skeleton, contracts, stubs, CI) was committed straight to `main`. | The repo was empty, so there was nothing to branch from. Everything after it goes through PRs. |
| 2026-11-28 | `HUD` is an autoload scene, so missions call `HUD.notify(...)` directly. | The brief's API is written as `HUD.track(...)`; one shared instance also keeps the look consistent. |
| 2026-11-28 | Added `FeedView` (`fx/FeedView.gd`) as the single shared PS1 pipeline, and a `Mission` base class with a `finished` signal. | Workers B and C need the pipeline and the flow hook before Worker A's milestones land. |
| 2026-11-28 | The lead wrote a working first version of `Link.gd` (not an empty stub) plus five tests. Worker A owns it from here. | Missions cannot be built or felt against a link that never delivers. |
| 2026-11-28 | Link has two clocks: `now` always advances, `link_time` stops during a blackout. | Holding every queue becomes one rule instead of per-entry bookkeeping. |
| 2026-11-28 | Snapshots taken during a blackout go into `history` but are never transmitted. | "Nothing is delivered" and the later reveal still has the full record. |
| 2026-11-28 | `displayed_state()` interpolates from the previous to the newest arrived snapshot, so the picture is up to one snapshot interval (0.1 s) older than `delay`. | Smooth motion with no extrapolation; the extra lag is not noticeable. |
| 2026-11-28 | Delivery order always equals send order, even if the delay drops or a big program upload is in flight. | The brief requires order to be preserved. |
| 2026-11-28 | Input actions are registered in code (`Controls.gd`), and only the lead edits `project.godot`. | Avoids merge conflicts in `project.godot` between three workers. |
| 2026-11-28 | Fonts Chakra Petch and JetBrains Mono (OFL) are vendored in `hud/fonts/`. | Downloaded from the Google Fonts repository; licences are beside them. |
| 2026-11-28 | PR screenshots are committed under `docs/captures/<branch>/`. | The `gh` CLI cannot upload images to a PR body; committed files can be linked and reviewed locally. |
| 2026-11-28 | Demo-mode target lengths: launch 30 s, run 40 s, mining 50 s. | Fits Launch → Run → Mining plus cards into about 2 minutes. |
| 2026-11-28 | No Codex reviewer for now; workers are Claude only. A Gemini reviewer may be added later. Until then the lead reviews every PR alone. | Timothy's call: Codex reviews were not expected to be good enough. |
| 2026-11-28 | Worker agents run in Claude Code auto permission mode with a project allowlist in `.claude/settings.json`. | Approved by Timothy so workers do not stop on routine commands. |
| 2026-11-28 | Run camera sits low behind the rover (about 11° down), as in `docs/design/01-run-hud-final.png`, not the brief's "about 45°". | The design image is the source of truth for the look, and landing markers 50–60 m ahead must be on screen. |
| 2026-11-28 | The Run mission finishes when the DISPLAYED rover reaches the mine. `speed_step` is an accepted snapshot key. | The player should see the arrival; the HUD can show the displayed speed step. |
| 2026-11-28 | Worker agents run on Opus 5.5 at high effort; the lead stays on Fable. | Timothy has limited Fable usage. |
| 2026-11-28 | The post shader's dither spans two 15-bit steps and scanlines are halved. | Matches the visible checker grain of `docs/design/04-feed-only-ps1.png`. |
| 2026-11-28 | `--capture` uses `RenderingServer.force_draw`. | Godot stops drawing when its window is occluded, so awaiting a frame could hang forever. |
| 2026-11-28 | Interpreter: empty battery ends as `done` with `stop_reason` "battery"; the crashed block stays highlighted; `repeat_until` can run zero times. | Fills gaps in the program contract; chosen by Worker C and approved. |
| 2026-11-28 | Placeholder audio uses pre-generated `AudioStreamWAV` tones, not `AudioStreamGenerator`. Buses are created in code. | Simpler, no per-frame buffer feeding, and `project.godot` stays untouched. Swap points for recorded audio exist. |
| 2026-11-28 | Falling rocks and lava bombs are timed to land when the TRUE rover would arrive at its current speed; sky hazards within 6 s of a checkpoint restart are skipped. | Makes "slow down to let it land in front of you" work and keeps restarts fair. |
| 2026-11-28 | Stay on Godot 4.6.1 for now. | Upgrading mid-build would conflict with every open branch and risk the tuned look; revisit once the demo path is complete. |
| 2026-11-28 | Mining 4c opens with the blind program already loaded; the fix is three drags (wrap the move in `if rock ahead`). | A 12-block program cannot be built by hand in a 3-minute live demo. |
| 2026-11-28 | The 4c conjunction countdown starts at the first upload (or at a scheduled time if nothing is uploaded) and lasts 8 s (6 s in demo), not the brief's 10 s; the blackout is 30 s (20 s in demo). | Makes the planted rock always land ahead of the rover; with 10 s the rover reached the ore before the rock fell. |
| 2026-11-28 | 4c is won by collecting the goal alone; 4a and 4b still require the return to base. | A return trip would need a second `if` wrap and break the short live fix. |
| 2026-11-28 | In mining mode HUD notifications stack on the left; the loss-of-signal card sits between the uplink queue and the block editor, which stays usable during the blackout. | The right third of the screen belongs to the block editor. Run keeps the layout of design 01. |
| 2026-11-28 | Worker C took over the Run power-ups PR (#18) from Worker B. | C finished M5 and B is on Launch, which is on the demo path. |
| 2026-11-28 | `--demo --autoplay` plays the whole flow with a bot (`scenes/DemoPilot.gd`); a test fails if the demo exceeds 150 s of game time. | Proves the M6 check without a person and guards the demo length from now on. |
| 2026-11-28 | Launch asteroid field eased (slower, fewer, less aimed rocks). | It is the tutorial; a simulated slow-reacting player now takes 0 hits in demo length. |
| 2026-11-28 | The Solkin encounter adds a `reply` command type and stays behind `solkin_encounter` (off). | Stretch content must not risk the demo path. |
| 2026-11-28 | Upgraded to Godot **4.7.2 stable** (local and CI). It is installed beside 4.6.1 at `~/Applications/Godot-4.7.2.app`; `tools/godot.sh` prefers it. | Timothy asked for the latest version once the demo path was complete. All 180 tests pass on it, the import changed no files, and Run, Mining, Launch, pipeline and title captures match 4.6.1. |
| 2026-11-28 | Packet strip shows small dots: green uplink, red downlink. | Timothy: the cyan arrowheads looked too much like ore. Only the strip changed. |
| 2026-11-28 | `Tuning.DOWNLINK_SCALE` per mission (0 = live video, 1 = delayed telemetry), all 1.0 for now; F8 cycles it while playing. | Timothy wants to decide by playtesting Run whether the return delay helps. |
| 2026-11-28 | The feed keeps 16:9 with bars on other window shapes. | The demo runs on Timothy's 16:10 MacBook screen. |
| 2026-11-28 | Worker C reviewed Run independently (issue #35); findings fixed in #39 and #40. Same review under way for Launch and the flow. | Stands in for the second-model reviewer. |
| 2026-11-28 | Signal boost eases `delay_scale` in and out; `use_powerup` carries the `kind` Earth saw; the snapshot carries `boost_left`. | Review findings: markers were wrong during a booster, the picture jumped and froze, and E on an empty slot spent a later pickup. |
| 2026-11-28 | **Adopted change brief CB-001** (camera tiers, minimal HUD, natural terrain, mining sites and live hazards), approved by Timothy. Where it conflicts with the build prompt, the brief wins. | Timothy's instruction. Contract additions landed first (CONTRACTS §9–§10) with compiling stubs. |
| 2026-11-28 | CB-001's `CameraFeed` is the existing `FeedView` class with `apply_tier`; it is not renamed. | All three missions already build on `FeedView`; a rename buys nothing. |
| 2026-11-28 | F8 now cycles the camera tier (CB-001); the return-delay cycle moved to F9. | The brief assigns F8 to tiers; Timothy's downlink test key is kept on the next key. |
| 2026-11-28 | CB-001 work is scheduled as follow-up PRs behind the demo path; cut order if time runs short: extra sites, then tier extras (Mk III, upgrade shop branch, story hook), then the rest. | The brief's priority rule. `demo-v0.2` stays the fallback build. |
| 2026-11-28 | The road loses its painted edge lines and lane dashes at every tier, including Mk I; lanes read from subtle projected cyan guides. | Timothy: make the current low-res look closer to the new designs. |
| 2026-11-28 | A fourth short-lived worker (D, Opus 5.5) takes the HUD restyle, then the globe screen. | Worker A would otherwise hold the camera pipeline, the HUD restyle, the sky and the globe in sequence. |
| 2026-11-28 | Barlow and Barlow Condensed (OFL) vendored in `hud/fonts/`. | CB-001 §4. |
| 2026-11-28 | Open: the packet strip. Timothy asked for small green/red dots earlier today; CB-001 and image 06 show small cyan/amber arrowheads. Dots stay until Timothy says which. | Two instructions from the same day disagree. |
| 2026-11-28 | Mining uses `MarsEnvironment.preset = "top_down"` (higher, softer sun, no volumetrics). | The chase-camera sun made the board dark with shadow streaks at Mk II. |
| 2026-11-28 | A tier change while the picture is frozen (blackout or freeze glitch) keeps the frozen frame; the new resolution applies when the picture moves again. | Review #66: F8 during the loss-of-signal screen wiped the last received frame. |
| 2026-11-28 | Run upgrades the camera from Mk I to Mk II at 170 m, with a notification and a radio line. | CB-001 §1 (Run Mk I→II); it lands early enough to show in the demo. |
| 2026-11-28 | Deep Canyon hosts level 4c only; the globe reads the real site files and has no fallback table. | Keeps one source of truth for site data (Worker C's `levels/sites/`). |
| 2026-11-28 | In `--demo --autoplay` the globe is a 3.8 s opening shot that selects Deep Canyon and launches. | Keeps the automated demo at about 2 minutes (126.7 s). |
| 2026-11-28 | Worker C reviewed the CB-001 work independently (issue #66); findings 1, 3, 4 and 5 are fixed, 2 and 6 are with Worker B. | Stands in for the second-model reviewer. |
| 2026-11-28 | Run delay ramp lowered from 1.5 → 2.5 s to **1.0 → 1.6 s**. Launch (0.3 → 0.6 s) and Mining (5 s) unchanged. | Timothy's playtest: very hard. He did not name the mission; Run is where live steering under delay bites. |
| 2026-11-28 | `Link.dev_scale` (persists across missions) and a dev panel on ` / § with a live delay slider; `-` / `=` change it and Shift+Enter skips, for MacBooks without the Fn row. | Timothy asked for a skip key and a way to adjust the delay on the go. |
| 2026-11-28 | Story and end cards restyled to the CB-001 look (no box, Barlow, thin rules). | The lead's call after the visual pass; CB-001 §4 only names the HUD. Revert #79 if Timothy prefers the boxed cards. |
| 2026-11-28 | Run builds its road in chunks on worker threads; only the near chunks block `_ready`. | Run's start froze for about half a second. Verified with three soak runs and a start capture; revert #80 if a road section ever goes missing. |
| 2026-11-28 | Road items hide 1.5 m after the rover passes them, and command markers are gone 5 m before the rover. | A jumped lava crack filled the bottom of the frame, and a marker beam showed through the rover's mast. |
| 2026-11-28 | **Adopted change brief CB-002** (splash and saves, Earth launch cutscene, slow tutorial with teach beats, dust-storm landing, globe as base hub, endless prospecting runs with scooping and banking, economy and loadouts, deep digs), approved by Timothy. It wins over the build prompt and CB-001 where they conflict. | Timothy's instruction. Contracts and compiling stubs landed first (CONTRACTS §11–§13). |
| 2026-11-28 | The top-down Mining mission, its solar-conjunction blackout and level 4c leave the demo path; the deep dig's radio shadow takes over that beat. The code stays in the repo. | CB-002 §5 replaces grid mining with deep digs. |
| 2026-11-28 | CB-001's unstarted items (tier extras CB-1b, second playable site CB-5b) are dropped behind CB-002. | CB-002 re-plans unstarted milestones around a new demo path. |
| 2026-11-28 | Demo length target is now about 3 minutes; the soak test limit rises from 150 s to 210 s when the new flow lands. | CB-002 demo path. |
| 2026-11-28 | `Economy` is what the player owns; `GameState.ore` remains only as a per-mission score. | One source of truth for spending. |
| 2026-11-28 | Command states come from `Link.command_states()` / `command_status()`; `in_flight_commands()` keeps its meaning (not yet at the craft). | Road markers and the uplink queue already depend on the old meaning. |
| 2026-11-28 | Status light colours as in CB-002 (white idle, red sent, yellow received, green confirmed), to be confirmed by Timothy at the first playtest. Red here breaks the red-means-hazard rule. | The brief asks the planner to confirm the mapping. |
| 2026-11-28 | Launch always renders at Mk IV (`CAMERA_TIER_START.launch = 4`); the Mars feed starts at lower tiers. | CB-002 §1.2: Earth footage is full quality; the drop to the grainy Mars feed is part of the story. |
| 2026-11-28 | A fifth worker (E, Opus 5.5) takes the Earth launch cutscene, TMI burn and the dust-storm landing. | Worker B would otherwise hold both the whole opening and the endless-run loop. |
| 2026-11-28 | Cut order if time runs short: (1) site discovery and unlock by distance, chassis beyond Scrap Bot and Prospector, upgrades screen; (2) load slots and settings (keep one autosave); (3) dig consumables other than the echo probe, ×2 speed, dig upgrades; (4) cutscene detail between liftoff and orbit, Mars orbit insertion and entry cutscene; (5) the story run as a separate authored level. Never cut: splash → launch → one teach beat → landing → hub → run with a bank → results → dig with radio shadow and echo probe. | Keeps the 3-minute demo path intact while shedding breadth first. |
