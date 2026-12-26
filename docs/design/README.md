# Design references — Last Signal

Put this folder in the repo at `docs/design/`. Agents: open these images before building HUD or rendering work.

| File | What it shows | Status |
|---|---|---|
| 01-run-hud-final.png | Run to the Mine: PS1 feed + the first HUD | Reference for the **Mk I** feed and for *which information* the HUD shows. HUD styling is superseded by 06/07 |
| 02-run-hud-early-layout.png | Earlier HUD layout with on-road command markers and Δt slider idea | Reference for command markers only; style superseded by 01 |
| 03-loss-of-signal.png | Solar conjunction blackout screen | Source of truth for the LOS screen |
| 04-feed-only-ps1.png | The 3D feed with no HUD (320×180 upscaled ×5, 15-bit, dithered) | Target for the Mk I pipeline |
| 05-raw-telemetry-vector.png | Amber wireframe "raw telemetry" look | For the reveal, blackout extras and boss fakes only |
| 06-cam-mk2-hud-minimal.png | Camera Mk II feed + the new minimal HUD | **Source of truth for the HUD style** (CB-001) |
| 07-cam-mk4-hud-minimal.png | Camera Mk IV feed + the same HUD | Source of truth for the top-tier look |
| 08-feed-only-cam-mk2.png | Mk II feed with no HUD | Target for the Mk II pipeline |
| 09-feed-only-cam-mk4.png | Mk IV feed with no HUD (natural bumpy road, light shafts, haze) | Target for lighting, terrain and road |
| 10-deep-dig.png | Deep dig: side-on sonar map, radio shadow at 80 m, program editor | **Retired** by CB-005 (the side-on view is replaced by top-down layers) |
| 11-base-hub-mk4.png | The base hub at Mk IV | Reference for the base hub (CB-003) |
| 12-deep-dig-tutorial.png | Deep dig, layer 1 cave tutorial: manual control, pause-and-teach overlay | **Source of truth for the dig tutorial** (CB-005) |
| 13-deep-dig-layer.png | Deep dig, layer 2 mid-game: program running, hazards, gated rock | **Source of truth for the deep-dig look and HUD layout** (CB-005) |

Notes:
- Change brief `docs/change-briefs/CB-005.md` introduced 12 and 13 (the "Minimal, darker shading" boards) and retired 10. The console-style dig mock-ups on the design canvas were not adopted; do not use them.
- Change brief `docs/change-briefs/CB-002.md` introduced 10 and moves the programming mode underground; the top-down mining screens in earlier captures are no longer on the demo path.
- Change brief `docs/change-briefs/CB-001.md` introduced 06–09: camera tiers Mk I–IV, the panel-free HUD, and the natural dirt road with projected lane guides.
- HUD font: B612 (drawn for Airbus cockpit displays, OFL), regular and bold, in `hud/fonts/`. It replaces the Barlow of CB-001 and of the images here. Caps are set close, corners are square, and a picked menu item is inverse video; cyan is only for commands going up. Do not add small caps labels above titles, middle dots between words, glass panels or grid backdrops.
- The road has no painted lines at any tier, Mk I included; lanes read from the rover's subtle projected cyan guides.
- New HUD behaviours not drawn here (see the build prompt §4): tracked identifiers that follow objects as they pass, slide-in notifications that hold for a few seconds, and high-priority warning banners with hazard stripes.
