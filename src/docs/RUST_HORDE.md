# Horde backends

Two backends share one API, chosen by `const RUST_HORDE` in `main.gd`:

| | GDScript (`scripts/horde_gd.gd`) | Rust (`rust/`, `HordeRenderer`) |
| --- | --- | --- |
| Web export | **yes** | no (native only) |
| Desktop speed | logic 2.1 ms at 700 | logic 0.5 ms at 700 |
| Same public API | `spawn_at/spawn_burst`, `set_target`, `set_ground`, `set_obstacles`, `set_avoid`, `damage_segment`, `damage_radius`, `ignite_near`, `enemies_near`, `alive_count`, `take_kills`, `last_hit`, `drawn`, `step_ms` | identical |

The GDScript backend is the shipping one (`RUST_HORDE := false`): flat Packed
arrays instead of nodes, one MultiMesh (one draw call), centroid-based crowd
spacing (O(n), no pair tests) and a per-rect grid walk for obstacles.

## Rust backend (desktop only)

The horde can run in Rust instead of one `Node2D` per zombie. One node owns the
whole crowd: positions, limb damage and rendering live in flat Rust memory, and
every visible limb is an instance of a single `MultiMesh` — the entire horde is
one draw call.

## Build

```bash
cd rust && cargo build --release
```

The game loads `rust/target/release/libslaughter_horde.so` through
`slaughter_horde.gdextension`. Restart the editor (or the game) after a rebuild;
`reloadable = true` lets the editor pick up a new build without a restart in most
cases.

Requirements: Rust ≥ 1.94 (rustup), Godot 4.2+ (built against the 4.7 API).
The extension registers the class `HordeRenderer` (`Node2D`).

## Measured (Pi 5, 780x493, llvmpipe software GL)

| zombies | fps | step (GDScript) | sync | nodes |
| --- | --- | --- | --- | --- |
| 33 (wave 1) | 50 | 0.49 ms | 0.28 ms | 123 |
| 300 | 33 | 1.17 ms | 2.40 ms | 123 |
| 500 | 23 | 1.59 ms | 4.00 ms | 123 |
| 700 | 17 | 2.13 ms | 5.58 ms | 123 |

`sync` is the per-limb instance write (6 per zombie); `step` is movement,
spacing, obstacles and damage. On software GL the frame is fill-bound and the
fps number says nothing about a GPU build; in a browser the fill cost drops and
`step + sync` (about 7.7 ms at 700) is the budget.

## Scenes

| Scene | What it does |
| --- | --- |
| `rust_horde_bench.tscn` | escalates 500 → 4000 zombies and prints `RESULT` JSON per step, quits itself |
| `rust_horde_demo.tscn` | playable: WASD, mouse aim, auto-fire, zombies chase and die by limb damage |

```bash
# numbers on this machine (software rendering if llvmpipe is active)
DISPLAY=:0 LIBGL_ALWAYS_SOFTWARE=1 ~/godot/Godot_v4.7.2-stable_linux.arm64 --path . rust_horde_bench.tscn
```

## API (from GDScript)

```gdscript
var horde := HordeRenderer.new()          # or ClassDB.instantiate("HordeRenderer")
add_child(horde)
horde.configure(2000)                     # pre-allocate (count × 6 instances)
horde.spawn_burst(500, Rect2(0, 0, 640, 200))
horde.set_target(player.position)         # the horde walks toward this point
horde.set_cull_rect(Rect2(0, 0, 640, 360))# optional: skip off-screen zombies

horde.damage_segment(from, to, 3.0, 14.0) # bullet: returns zombie index or -1
horde.damage_radius(pos, 48.0, 120.0)     # explosion: returns kills
horde.ignite_near(pos, 60.0, 3.0)         # fire
horde.enemies_near(player.position, 18.0) # contact/melee query
horde.alive_count()
horde.stats()                             # {count, alive, drawn, step_ms}
```

`set_active(false)` freezes the horde without removing it (pause, cutscenes).
`set_speed_scale(0.5)` slows everything down (slow-motion, barbed wire zones).

## What is ported

- Chase movement with per-variant speed and scale (normal/sprint/tank/crawler).
- Separation through a spatial hash (neighbour cells only).
- Limb-accurate damage: six limbs with the same sizes, offsets, hp and damage
  multipliers as `zombie.gd`; head or torso loss kills, leg loss slows, two lost
  legs switch to crawling.
- Burning (damage over time to torso and head).
- Rendering: rectangular limbs with the same palette as `zombie.gd`, one
  `MultiMesh`, one draw call, optional culling.

## The campaign uses it

`main.gd` runs the horde when `RUST_HORDE := true` (top of the file):
`spawn_zombie()` feeds it, waves scale ×8, the HUD and `_push_state` read
`alive_count()`, bullets use `damage_segment`, rockets `damage_radius`, the
chainsaw a swept segment, the flamethrower `ignite_near`, contact damage uses
`enemies_near`, and `take_kills()` drains death positions for blood and money.
Ground and crates are handed over once in `_ready` (`set_ground`, `set_obstacles`).
Set the flag to `false` to get the old per-node path back.

## What is NOT ported yet

- Terrain: platforms, ladders, step-up, gravity — the horde walks the ground line
  and slides around crates horizontally.
- Dismemberment FX (particles, stumps, blood decals) and the attack animation.
- Per-zombie health bars and state labels (deliberately: they are 2 draw calls
  per zombie and destroy the batching).
- The campaign loop itself: `main.gd` still spawns `zombie.gd` nodes. A flag to
  switch `spawn_zombie()` to the horde is the next step, and it has to move the
  bullet/melee code from "iterate nodes" to the `damage_segment`/
  `damage_radius`/`enemies_near` API.

## Exports

A GDExtension is a native library: the current `.gdextension` lists Linux arm64
paths only. A web export (GitHub Pages) needs a `wasm32-unknown-unknown` build of
the same crate plus `experimental-wasm` features of `godot-rust`, and an HTML5
template that loads it. Until that exists, keep the web build on the GDScript
path — or keep the Rust horde desktop-only.
