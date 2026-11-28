# Design references — Last Signal

Put this folder in the repo at `docs/design/`. Agents: open these images before building HUD or rendering work.

| File | What it shows | Status |
|---|---|---|
| 01-run-hud-final.png | Run to the Mine: PS1 feed + crisp high-tech HUD | **Source of truth** for look and HUD layout |
| 02-run-hud-early-layout.png | Earlier HUD layout with on-road command markers and Δt slider idea | Reference for command markers only; style superseded by 01 |
| 03-loss-of-signal.png | Solar conjunction blackout screen | Source of truth for the LOS screen |
| 04-feed-only-ps1.png | The 3D feed with no HUD (320×180 upscaled ×5, 15-bit, dithered) | Target for the render pipeline |
| 05-raw-telemetry-vector.png | Amber wireframe "raw telemetry" look | For the reveal, blackout extras and boss fakes only |

Notes:
- Fonts in the renders fell back to system fonts. Intended: Chakra Petch (labels) and JetBrains Mono (numbers).
- New HUD behaviours not drawn here (see the build prompt §4): tracked identifiers that follow objects as they pass, slide-in notifications that hold for a few seconds, and high-priority warning banners with hazard stripes.
