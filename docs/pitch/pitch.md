# Last Signal: pitch

## 60 seconds, spoken

> Last Signal is a game about being too late.
>
> You are mission control on Earth, and you are driving a rover on Mars. Every order you give takes time to get there. By the time your rover turns left, the rock you were avoiding is somewhere else. So you do not react. You predict.
>
> You launch from Earth, cross an asteroid field, land in a dust storm and drive out to collect ore, and the delay is with you the whole way. Each command is shown on its way: sent, received, then confirmed. Deep underground the radio cannot reach at all, so you stop steering and write a program, upload it, and wait to find out what happened.
>
> And Mars is not empty. Something out there has noticed that we are always a few seconds behind.
>
> That is our take on Out of Sync: you and your machine never share the same moment.

## The theme

- **Your orders and the world are out of step.** A command takes effect after the delay, so you act on where things will be.
- **What you know can be old.** Underground you see only what sonar last sent. In a blackout the picture freezes and its age counts up.
- **The enemy uses it.** The Mirror and the Echoes fake telemetry. (Story and The Mirror's arena; not in today's demo path.)

The video is **live** by default (`Tuning.FEED_DELAY = 0`); only commands are late. The splash still reads "You see the past. You control the future.", which describes the old delayed video. If asked, say it plainly: "you see now, but you act later". F9 turns the video delay on.

## What is technically interesting

**The Link delay engine** (`autoload/Link.gd`). Every command, telemetry snapshot and radio line goes through one queue with arrival times. Missions draw from the delayed telemetry, not from the true craft. It keeps two clocks, mission time and link time; a blackout stops link time, so every queue holds without being touched. Delay ramps, faster and slower transmitters (link, relay, Earth, tachyon) and program upload time (delay plus size ÷ bandwidth) all live there, and it is tested headless.

**Command states.** Each command is *sent*, then *received*, then *confirmed*. Confirmed is not a timer: it turns green only when the newest telemetry Earth has was taken after the craft received the command. So it stays correct when the delay changes or the link drops.

**Fair hazards under delay.** A warning is useless if your answer cannot get there in time. Timed hazards in mining and the Echo Hurler give at least delay + video delay + 2 s of warning. Rocks and lava bombs on the run trigger 6 s before the rover would reach them. Stream glitches are suppressed when a hazard is close, so the effects cannot cause an unfair hit.

**The programmable dig.** A drag-and-drop block program (loops, conditions, consumables) is sent to the drill as one packet. Below the 80 m radio shadow it gets no further commands. "Simulate on mapped area" runs it against only what sonar has revealed, so the preview never tells you more than you know.

**How it is built.** Godot 4.7.2, GDScript only, with headless tests and an autoplay run of the whole demo in CI.

## What is next

- **The base** (CB-003): build on Mars, gate upgrades on buildings, make water and propellant from polar ice, and have Earth ship what Mars cannot make. Parts exist now behind the globe's BASE, UPGRADES and LOGISTICS tabs.
- **Bosses**: places where telemetry goes dark. The Mirror, which fakes copies of itself, comes first; The Silence is the last. The Mirror's arena runs on its own today; The Silence is not started.
- **Fighting robots you program** (CB-004 §6): full battles against the hostile martians using the dig's block editor, and the rescue of the Solkin. Not started.
