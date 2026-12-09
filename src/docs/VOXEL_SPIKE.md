# Voxel spike — findings

Scene: `voxel_spike.tscn` (script `scripts/voxel_spike.gd`, body `scripts/voxel_body.gd`).

```bash
DISPLAY=:0 LIBGL_ALWAYS_SOFTWARE=1 ~/godot/Godot_v4.7.2-stable_linux.arm64 --path . voxel_spike.tscn
```

Click carves, `K` detaches a part, `N` spawns 100 clones, wheel zooms.

## What the spike proves

- **Pseudo-2D works:** `Camera3D` with `PROJECTION_ORTHOGONAL`, a few degrees of pitch,
  gameplay plane at z = 0. Gameplay code stays 2D.
- **Three layers work:** each body part is a voxel grid where the material is derived
  from the distance to the part boundary — depth 0 = skin shell, 1 = bone, 2+ = organs
  (limbs get bone instead of organs). Faces are emitted wherever two different
  materials meet, so a carved hole shows the layer behind it **without any mesh
  rebuild except the hit part**.
- **Carving works:** a sphere removes voxels from every layer, the crater shows skin
  edge → bone → organ core. Cost per carve: one part rebuild (~1.5k triangles).
- **Detaching works:** a part is re-parented, gets velocity and spin, bounces on the
  floor and shrinks out. No ragdoll, no physics body.

## Measured (Pi 5, llvmpipe, 780x493)

| bodies | draw calls | triangles | fps |
| --- | --- | --- | --- |
| 2 (player + zombie) | 18 | 12.992 | 49 |
| +100 clones | 168 | 189.758 | 8 |
| +200 clones | 318 | 366.518 | 5 |

Per body: 6 draw calls (one per part), ~1.800 triangles.

## What that means

Real voxel meshes are **fine for a handful of bodies** (player, boss, the zombie you are
currently butchering) and **wrong for a horde**: draw calls and unique meshes per damaged
body grow linearly, and every carved body holds its own ArrayMesh.

For hundreds of zombies the damage model has to move into a shader: one impostor quad per
zombie, the same depth-derived layer rule baked into a damage mask texture (one tile per
zombie in an atlas), `discard` per voxel, and only a few real chunk meshes flying around
per kill. The spike's grid/depth code is exactly what that mask generator needs.

## Open issues in the spike

- Front faces read as a sunken frame at some angles (interior faces of the 1-voxel skin
  shell are visible through the boundary). Fix: emit only outward faces per layer, or give
  the shell 2 voxels.
- No gore: no blood decals, no voxel debris, no wound darkening.
- No animation: parts are static, no walk cycle, no attack swing.
- Player and zombie share one material — fine for now, but each body needs its own at
  scale (vertex colours are per mesh).

## Game integration (`VOXEL_MODE := true` in `main.gd`)

The main game now renders through `scripts/voxel_view.gd`:

- orthographic `Camera3D` mirrors the 2D camera (same position, size = viewport
  height / zoom) with a ~12 degree downward pitch so top faces show,
- the level is rebuilt as boxes from `world.obstacles` plus a floor slab and a
  parallax backdrop,
- the player is a voxel body following `player.position`, aimed left/right,
- every live horde body is a voxel actor: position from `horde.x_of/y_of`, walk
  swing from `horde.phase_of`, limbs hidden per `horde.limb_mask` (a lost limb
  spawns a debris piece that falls and fades), dead bodies tip over and vanish,
- gameplay, weapons, waves, menus and the HUD are untouched; only the 2D
  world/blood/particle nodes are hidden.

Measured on the Pi with llvmpipe: wave 1 (36 bodies) runs at 12-15 fps with about
170 draw calls, against 50 fps for the flat 2D horde. Software raster is the
limit here - six draw calls per body and full-screen 3D geometry are cheap on a
GPU, brutal on llvmpipe.

Still missing: 3D blood/decals (the 2D ones are hidden), per-voxel carving on
horde bodies (only the spike does that; the horde loses whole limbs), textures,
shadows, and a browser (wasm) measurement.

## Two bugs that made the voxels look flat

1. **Inverted triangle winding.** Godot front-faces are clockwise; `_quad` emitted
   counter-clockwise, so every outward face was culled and you only saw the inside
   of the far wall — a flat silhouette in the part's colour. Fixed by emitting
   `0-2-1 / 0-3-2`. Verify with `face_test.tscn`: it paints each face direction a
   pure colour (`+x` red, `-x` magenta, `+y` green, `-y` yellow, `+z` blue, `-z`
   cyan) and counts pixels per colour. Before the fix the capture was cyan/red/
   yellow (back, side, bottom); after it is blue/magenta/green (front, side, top).
2. **The 2D horde kept drawing on top.** `horde_gd` renders its own MultiMesh of
   limb quads; with a 3D presenter the flat quads covered the voxel bodies. Use
   `horde.set_rendering(false)` when `VOXEL_MODE` is on.

Camera pitch matters as much as the geometry: at 0 degrees the top faces collapse
to zero height and even correct cubes read as rectangles. About 25-35 degrees down
is what sells the depth while staying a side view.

## The three follow-up steps

1. **3D blood.** Two MultiMeshes (floor and backdrop), ring buffers of flat quads
   with per-instance colour, so the whole blood layer is two draw calls. Bullet and
   melee hits call `hit_fx()`, deaths call `pool_from_2d()`. The decals are
   unshaded, culled both sides and must not cast shadows; the material needs
   `vertex_color_use_as_albedo` or every decal renders white.
2. **Voxel carving on the horde, budgeted.** `voxel_view` promotes at most 24
   zombies (`CARVE_BUDGET`) to a real `VoxelBody`: the grids are cloned from the
   template, so carving only rebuilds that body's parts. Older unique bodies drop
   back to the shared template mesh when the budget is exceeded. Verified: torso
   vertices 28.620 -> 28.332 after one hit, bone visible in the crater.
3. **Shadows and a browser number.** `SHADOWS := true` in `voxel_view.gd`; on
   llvmpipe it costs nothing measurable (10 fps with, 9 without - the frame is
   fill-bound either way), on a GPU it is the difference between flat and grounded.
   The web export (no threads) runs in Chromium on the Pi at **34 fps with 36 voxel
   zombies** (wasm, software WebGL) against 10-13 fps for the native llvmpipe build.

## Camera flavours

`voxel_view.gd` exposes `pitch_deg`, `char_yaw`, `use_perspective`, `fov_deg` and
`set_view()`, so the presentation can be compared without editing code:

| pitch | body yaw | projection | feel |
|---|---|---|---|
| 12 | 1.30 rad (~75 deg) | ortho | clean side profile, classic 2D look, block tops barely visible |
| **18** | **1.05 rad (~60 deg)** | **ortho** | **default: side view with visible top faces, gameplay plane stays pixel-exact** |
| 12 | 1.30 rad | perspective, fov 20 | cinematic vanishing lines, level boxes show side faces that can mislead about collision |
| 34 | 0.62 rad | ortho | too top-down, characters look like they lean away |

Orthographic keeps 2D positions 1:1 with the gameplay plane; perspective shifts
anything off the z=0 plane, so a crate can appear to overlap a zombie that is
actually beside it.

## Presentation pass (five fixes)

1. **Player readability.** Inverted-hull outline with `grow = true, grow_amount = 1.6`
   and `cull_mode = CULL_FRONT` in a cream tint - a percentage scale is sub-pixel on
   a 12 px head, `grow` is measured in pixels. The pistol hangs off its own
   `gun_root` node that counter-rotates against the body yaw, so the barrel points
   along the aim instead of into the camera.
2. **Depth spread.** Every zombie gets `_z_jitter(index)` of +-6 on z; a crowd on a
   single z plane reads as one sprite.
3. **Crates.** One static `SurfaceTool` mesh for all obstacles plus the skyline:
   voxel cells of 11 px, 7 percent of the edge cells chipped away, surface and
   interior colours, grime on the bottom row. Rust palette, because purple crates
   on a purple floor disappeared. One draw call for the whole level dressing.
4. **Skyline pillars.** Same voxel builder with a per-pillar yaw, so they show a top
   and a side face instead of reading as flat cutouts.
5. **Contact shadows.** One MultiMesh of quads with a generated radial-falloff
   texture (no asset), one slot per zombie plus one for the player, written in
   `sync()`. Scale has to be applied in the quad's own plane
   (`Basis(rot) * Basis.from_scale(w, d, 1)`), world-axis `scaled()` flattens it to a
   line. Zombie body meshes no longer cast sun shadows - six shadow-pass draws per
   body bought nothing once the blobs were there (draw calls 423 -> 146).

Measured after the pass: 146-189 draw calls, 6-10 fps native llvmpipe at 16-21
zombies, 35 fps in Chromium on the same 41 MB wasm build.
