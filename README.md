# Slaughter Undead — Godot rebuild

The canvas game rebuilt in Godot 4.7 and shipped as WebAssembly, now with a
pseudo-2D 3D presentation: the level and the bodies are real 3D, the gameplay
and the hitboxes are still flat.

**Play:** https://c000nstantin420-rgb.github.io/slaughter-undead-godot/

## v0.3.0 — the voxel pass

- **Pseudo-2D 3D.** An orthographic `Camera3D` mirrors the 2D camera (18° pitch,
  no yaw), so the play plane stays pixel-exact while the scene reads as depth.
  The level is rebuilt from `world.obstacles` as one static voxel mesh.
- **Voxel bodies.** Characters are built from 1.5 px voxel cells in three layers
  (skin, bone, organs). Hits carve real holes: the closest 24 zombies get their
  own voxel grids, the rest lose whole limbs.
- **Horde rendering.** One GDScript backend (`horde_gd.gd`) owns the whole crowd;
  a native Rust/GDExtension twin exists (`RUST_HORDE`) but cannot ship to wasm, so
  the web build runs the GDScript path.
- **Depth cues.** Contact shadows under every body, a cream rim on the player, a
  pistol that follows the aim, blood decals on floor and backdrop, corpses that
  fall and fade.

## What is in it

- **Waves** — `total = 6 + wave * 3`, bodies trickle in every 110 ms in groups of
  4–6 from the left, 70 alive cap, 2.2 s breather between waves, +1 grenade per wave.
- **Bodies are anatomical** — head, torso, two arms, two legs, each with its own
  HP pool (`30 / 50 / 20 / 20 / 25 / 25` scaled by variant). Limbs sever, weak
  finishing hits leave them hanging for a moment first, heads and torsos never hang.
- **Getting shot means something** — a severed torso kills instantly, a severed head
  keeps the body walking for 780 ms, one leg turns it into a hopper, no legs means
  it drags itself, nothing left but the torso means it bleeds out in 3.2 s.
- **Four variants** — normal, sprint (0.8 hp / 2.5 speed), tank (1.6 hp / 1.18 scale),
  crawler (born without legs, drags itself at 1.9).
- **Six weapons** — pistol, shotgun (5 pellets), SMG (full auto), rocket launcher
  (unlocks at wave 5, 1.5 s cycle), chainsaw (56 px reach, up to 4 bodies, 3 parts
  each), flamethrower (cone ignition, 9 s burn).
- **Gore** — blood decals on the floor and the backdrop, gibs with their own
  physics, hitmarks, screen shake, camera kick, corpse piles.
- **Grenades** — 3 at start, +1 per wave, 112 px blast.
- **Zombie AI** — melee at 56 px with 950 ms cooldown, wall climbing when the player
  is on top or on the far side, hopping on one leg, headless stagger.
- **Mobile** — left half of the screen is a move stick, right half is aim + fire.

## Controls

`A/D` or arrows move • `SPACE` / `W` jump • mouse aims • left click fires
`1-6` weapons • `Q/E` or wheel cycles • `R` reload • `G` or right click grenade
`ESC` pause

## Numbers measured on a Raspberry Pi 5

| build | load | fps |
|-------|------|-----|
| web (Chromium, wasm, software GL) | wave 1, 36 voxel bodies | 35–40 |
| native, llvmpipe | wave 1, 36 voxel bodies | 6–10 |
| native, llvmpipe | 4000-body horde benchmark, logic only | 2.9 ms/frame |

The browser build beats the native software renderer here — SwiftShader is not
llvmpipe. Neither number represents a real GPU.

## Build

```bash
godot --headless --path . --import
godot --headless --path . --export-release "Web" build/index.html
```

Web export is single-threaded (`variant/thread_support=false`), so it runs on plain
GitHub Pages without COOP/COEP headers. The export excludes `addons/` (dev bridge),
`rust/` and the benchmark scenes; strip the `[autoload]` bridge entry too or the
packed project keeps pointing at a script that is not shipped.

## Tests

`godot --headless --path . --script tests/selftest.gd` — rules over the real scene:
wave maths, ammo, pellet counts, limb severing, hanging limbs, prone crawl,
headless walk, chainsaw reach, ignition, rocket flight and blast, grenade arc,
wave clear, death and retry.

## Layout

- `scripts/main.gd` — run state, waves, weapons, projectiles, gore, camera, touch
- `scripts/horde_gd.gd` — the horde backend (spawning, separation, damage, MultiMesh)
- `scripts/voxel_view.gd` — the 3D presentation layer (camera, level, bodies, blood)
- `scripts/voxel_body.gd` — layered voxel body, carving, detaching chunks
- `scripts/zombie.gd` — the per-limb reference body used by the spike scenes
- `scripts/player.gd` — movement, aim, health
- `scripts/world.gd` — level geometry, parallax ruins
- `scripts/hud.gd`, `scripts/menu.gd`, `scripts/menu_art.gd` — UI
- `docs/VOXEL_SPIKE.md` — the camera/mesh/performance findings behind this pass
- `tests/selftest.gd` — headless rules test

## Not ported yet

Barbed wire is in; still missing: the demo AI player, corpses as climbable
platforms, and per-voxel carving beyond the 24-body budget.
