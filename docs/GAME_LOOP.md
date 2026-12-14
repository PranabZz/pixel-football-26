# Game Loop & Scene Lifecycle

## LÖVE Callbacks (`main.lua`)
1. **`love.load()`**:
   - Initializes pixel-art default filter (`nearest`), virtual canvases (`canvas` = 640×360 for live matches, `uiCanvas` = 426×240 for menus), `Touch.init()`, `Audio.init()`, and queues initial title assets.
2. **`love.update(dt)`**:
   - Clamps `dt = math.min(dt, 1/30)` so frame spikes never cause physics tunneling.
   - Updates UI animations (`MenuUI.update`) and audio (`Audio.update`).
   - Dispatches based on `state`:
     - `boot` / `loading`: steps incremental sprite-baking jobs (`runJobs(dt)`).
     - `training_play`: samples keyboard + touch input, updates `Training.update(session, dt, input)`, drains audio, tracks camera.
     - `match`: if `replay.active`, plays back recorded snapshots; otherwise builds the shared `input` table, merges `Touch.consumeInput`, runs `match:update(dt, input)`, updates commentary/crowd/camera, records replay frames, and transitions to `finishMatch()` when `match.phase == "over"`.
3. **`love.draw()`**:
   - Renders the active scene to its virtual canvas (`uiCanvas` or `canvas`) and blits to the physical screen:
     - **Desktop**: exact integer scaling (`canvasRect`) for crisp pixel alignment.
     - **Mobile**: aspect-preserving full-screen fit; high-res broadcast backdrops use `Brand.drawCover` so images are cropped cleanly without stretching across 16:9, 19.5:9, or 21:9 screens.
   - Overlays touch controls (`Touch.draw`) at native screen resolution so touch targets match physical finger positions.

## Scene State Machine
```text
boot ─► title
          ├──► worldcup_setup ─► worldcup ─► kitselect ─► envselect ─► powerpicker ─► loading ─► match ─► champion
          ├──► league_setup   ─► league   ─► kitselect ─► envselect ─► playmode    ─► loading ─► match ─► champion
          ├──► kickoff        ─► powerpicker ─► loading ─► match ─► kickoff_result
          ├──► training_menu  ─► training_lessons ─► loading ─► training_play ─► training_done
          └──► settings
```

## Match Internal Phases (`match.phase`)
- `intro`: 15-second pre-match broadcast sequence (competition card, tunnel walkout, starting XIs; skippable).
- `kickoff` → `setpiece`: kickoff restart (player must pass to a teammate before dribbling).
- `play`: active open-play simulation.
- `out_of_play`: minimum 2.0-second broadcast reaction window (frozen clock, natural player reactions) before optional close-chance replay and restart setup.
- `setpiece`: free kicks (2-segment aim + power), corners, throw-ins, goal kicks, penalties.
- `goal`: scorer runs to corner flag + random celebration (SIUUU, knee slide, airplane, backflip, ice cold) + goal replay.
- `break`: halftime / extra-time interval.
- `shootout`: 5-kick alternating penalty shootout with early unbeatable-lead detection and sudden death.
- `over`: full-time on-pitch celebration followed by match result card.
