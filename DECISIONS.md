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
