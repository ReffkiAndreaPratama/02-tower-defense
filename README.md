# Tower Defense: Wave System

A complete grid-based tower defense built with **Godot 4.7** and GDScript. Hand-authored
lane, data-driven towers and enemies, 20 escalating waves — rendered entirely with
`draw_circle()` / `draw_string()`, so there are no art assets to import.

![screenshot](docs/screenshot.png)

## Features

- **Hand-designed lane** (`scripts/lane_path.gd`) — axis-aligned waypoints, derived
  walkable cells, pixel-space helpers. The lane is validated by the test suite
  (contiguous, no diagonal jumps, only entry/exit off-grid).
- **3 tower types, 3 levels each** — Arrow (fast single target), Cannon (splash),
  Frost (slow). Damage, range, cooldown, splash and slow are all derived from
  `type + level`, so balancing happens in one table.
- **Upgrade tree & economy** — upgrade costs scale with the tower's current level,
  selling refunds 60% of everything invested, early wave starts bank the remaining
  build time as gold.
- **Targeting** — projectiles are homing; the tower picks the enemy furthest along the
  lane that is inside its radius (the classic "first" priority).
- **Projectile resolution** — splash deals 70% falloff to neighbours; frost re-applies
  a slow only if it is stronger, and refreshes the duration otherwise.
- **4 enemy types** — Grunt, Runner, Brute and a Behemoth boss every 10th wave, each
  scaled by a per-wave health multiplier.
- **20-wave campaign** — wave composition, spawn gaps, health scaling and clear bonuses
  are all functions of the wave number (`scripts/wave.gd`).
- **Lives, score, defeat & victory** screens with restart.
- **Save / load** for gold, lives, wave, towers and surviving enemies.
- **96-check headless test suite** including a full 20-wave soak run to an end state.

## Controls

| Input | Action |
|---|---|
| Left click | Place the selected tower, or inspect an existing one |
| Right click / `Esc` | Cancel placement |
| `1` `2` `3` | Select Arrow / Cannon / Frost |
| `Space` or **Start Wave** | Start the wave now and bank the remaining build time |
| **Upgrade** / **Sell** | Act on the inspected tower |

## Running

```powershell
Godot --path .
```

## Tests

```powershell
# 96 logic/economy/soak assertions (headless, exit 0 on success)
Godot --headless --path . res://tests/smoke.tscn

# render check: writes docs/screenshot.png
Godot --path . res://tests/screenshot.tscn
```

## Project layout

```
project.godot            configuration (1280x720, GL Compatibility)
scenes/main.tscn         root scene: Game (Node2D) + UI (CanvasLayer)
scripts/
  lane_path.gd           lane waypoints, walkable cells, coordinate helpers
  tower.gd               tower definitions, derived stats, upgrades, sell value
  enemy.gd               enemy definitions, lane movement, slow effects
  projectile.gd          homing shot with flight status resolution
  wave.gd                wave composition, health scaling, clear bonuses
  game.gd                economy, wave state machine, targeting, drawing, save/load
  ui.gd                  top bar, build panel, tower inspector, overlays
tests/
  smoke.tscn/.gd         96-check headless suite incl. 20-wave soak test
  screenshot.tscn/.gd    builds a base, runs a wave, captures a PNG
docs/screenshot.png      captured gameplay screenshot
```

## Design notes

- **One simulation step, one render pass.** `tick()` advances the world and
  `_draw()` repaints everything from state — nothing is allocated per frame.
  Because `CanvasItem` does not repaint on its own, `_process()` explicitly calls
  `queue_redraw()` and `sync_ui()`; the test suite asserts both keep happening, after
  a real bug where the map was drawn once and never again.
- **Enemies path by waypoint following**, not pathfinding — the lane is fixed, so
  movement is a simple walk along precomputed segment lengths. That also gives
  `traveled`, which doubles as the targeting priority for free.
- **Towers are data tables.** Adding a tower type is one entry in `Tower.TYPES`; the
  build panel, inspector, economy and drawing code all read from it.
