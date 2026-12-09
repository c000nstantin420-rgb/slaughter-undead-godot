# Slaughter Undead — Godot rebuild

The canvas game rebuilt in Godot 4.7 and shipped as WebAssembly, with the rules,
numbers and gore carried over 1:1 from the JavaScript build.

**Play:** https://c000nstantin420-rgb.github.io/slaughter-undead-godot/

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
- **Gore** — blood decals baked onto the floor (1400 cap), gibs with their own
  physics, hitmarks, screen shake, camera kick, corpse piles.
- **Grenades** — 3 at start, +1 per wave, 112 px blast.
- **Zombie AI** — melee at 56 px with 950 ms cooldown, wall climbing when the player
  is on top or on the far side, hopping on one leg, headless stagger.
- **Mobile** — left half of the screen is a move stick, right half is aim + fire.

## Controls

`A/D` or arrows move • `SPACE` / `W` jump • mouse aims • left click fires
`1-6` weapons • `Q/E` or wheel cycles • `R` reload • `G` or right click grenade
`ESC` pause

## Numbers measured on a Raspberry Pi 5 (V3D, 1280×800 browser)

| load | fps |
|------|-----|
| 26 bodies, shotgun, ~110 decals | 51 |
| 43 bodies, touch play, ~300 decals | 60 |
| wave clear + 869 decals | 59 |

The canvas build managed 27 fps at 100 bodies and 9 fps at 400 on the same hardware.

## Build

```bash
godot --headless --path . --import
godot --headless --path . --export-release "Web" build/index.html
```

Web export is single-threaded (`variant/thread_support=false`), so it runs on plain
GitHub Pages without COOP/COEP headers.

## Tests

`godot --headless --path . --script tests/selftest.gd` — 33 assertions over the real
scene: wave maths, ammo, pellet counts, limb severing, hanging limbs, prone crawl,
headless walk, chainsaw reach, ignition, rocket flight and blast, grenade arc,
wave clear, death and retry.

## Layout

- `scripts/main.gd` — run state, waves, weapons, projectiles, gore, camera, touch
- `scripts/zombie.gd` — body, limbs, AI, climbing, burning, corpse
- `scripts/player.gd` — movement, aim, health
- `scripts/world.gd` — level geometry, parallax ruins
- `scripts/hud.gd`, `scripts/menu.gd` — UI
- `tests/selftest.gd` — headless rules test

## Not ported yet

Barbed wire, the demo AI player, the anatomy organ model (wounds track limb damage
only), corpses as climbable platforms.
