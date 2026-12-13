# Varied world sizes, free decor placement and the foundation fix

Three requests from Josh (2026-12-13), built by Claude on top of `codex/living-worlds`.

## 1. Varied world sizes

New expeditions use **size scheme 1** (`System.CURRENT_SIZES`). Each seed shuffles
seven size classes across the worlds between Vesper and Ilyra:

| Class    | Radius   | Per expedition |
|----------|----------|----------------|
| Giant    | 33-39 m  | 2              |
| Large    | 26-31 m  | 2              |
| Standard | 19-23.5 m| 2              |
| Dwarf    | 12-14.5 m| 1              |

- Vesper keeps its tutorial size (First Shift and the landing ridge are tuned for it).
- Rime, the first route, is never a giant.
- Ilyra is always the largest body (41-44.5 m) because it anchors the orbits.
- The old band was 15-26 m with Ilyra at 31 m.

**Save compatibility.** The scheme is saved as `world.sizes`. Saves without the key load
with scheme 0, so every existing expedition keeps its exact planets, orbits and terrain
bytes. `System.valid_volumes` reads the key too, so the save library still validates the
fine-grid payload size for both schemes.

**Orbits.** `Orbits.configure(seed, radii)` pushes each lane out until neighbouring
worlds clear each other at conjunction (surface + 7.5 m atmosphere, Cinder's rings at
2.15 r, plus a 12 m margin). Pushed lanes keep the classic orbital speed by lengthening
their period (`orbits.periods`). The chart and its camera use `orbits.outer_radius()`.
The outer lane moves from 578 m to about 700-750 m.

**Route gates.** `System.route_threshold(i)` replaces the flat 50% for scheme 1: the
share scales with (21.6 / r)^2, clamped to 25-100% of 50%. A 36 m giant opens the next
route at 18%, which is still about 1.7 times the ore of an average world at 50%. Dwarfs
and standard worlds stay at 50%. The port HUD and the chart's unlock hint show the real
number. The chart also shows a size line ("Giant world · 37 m radius").

**Cost.** Measured with `tests/world_sizes.gd` in the 4-core cloud container (Godot 4.7.2):

| Scheme | Voxels in system | Build time |
|--------|------------------|------------|
| 0      | 3.0-3.7 M        | 6.4-9.3 s  |
| 1      | 7.1-7.5 M        | 11.8-13.0 s|

Generation is parallel per world, so on a desktop with more cores the wait is shorter.
Single worlds: 18 m 0.55 s, 30 m 1.5 s, 42 m 4.4 s. Mining, meshing and collision are
local to the edited chunks, so digging costs the same on a giant. Memory is 2 bytes per
voxel (about 4 MB for a 42 m world).

**For Codex to review (gameplay lane):** the route gate curve, contract targets that
count absolute excavation (`hemisphere`), and flight times to the pushed-out lanes.

## 2. Free decor placement

`solar/industry/decor_snap.gd` runs before the default rules in `outposts.layout()` for
every fixture (`Plans.FIXTURES`). It returns `null` to fall through to the old rules.

- **On a deck:** any fixture stands where you aim, on a 0.35 m grid, kept 0.13 m inside
  the deck edge so it fits in corners and against walls. R rotates it. Previously
  fixtures always snapped to the deck centre.
- **Wall mounts** (`Kits.WALL_MOUNTS`: wall sconce, wall shelf, banner, status screen)
  hang on either face of a wall, bulkhead, support or railing at the aimed height, or on
  bare rock steeper than 57°. A rock mount needs rock behind it (`DecorSnap.supported`,
  used by `validate_supports`).
- **Tabletop** (`Kits.TABLETOP`: potted fern, toolbox, field lantern, planter) sit on a
  mess table, bench, wall shelf, locker or crate stack (`Kits.SURFACES`).
- Fixtures cannot overlap each other (0.3 m), but they can stand next to walls and
  mounts can hang back to back on the two faces of one wall.

Seven new Decor kits, no research needed: wall sconce (light), wall shelf, expedition
banner, status screen, potted fern, toolbox and field lantern (light). They are in the B
palette's Decor tab, the hotbar `SLOTS` and the field guide.

## 3. Floor texture glitch

The **Rock foundation** drew its steel deck plate with its top face exactly on the top
face of the footing block (both at y = 0.18), so the two z-fought into flickering dark
stripes. The block now stops 3 cm lower; collision is unchanged. The **Skylight** also
had a full opaque slab under its glass, so it never let the sky in; it is now an open
frame. Service platform, grated flooring, mounting plate, ceiling and roof were rendered
up close and are clean.

## Tests

- `solar/industry/decor_checks.gd` (runs inside `kit_checks.gd`, so in the smoke test).
- `world_checks.gd` adds size-scheme checks; `orbit_checks.gd` uses per-lane periods.
- `tests/base_gallery.gd -- <dir>`: close-ups of every deck kit and a furnished room
  (xvfb + lavapipe).
- `tests/world_sizes.gd [seed ...]`: radii, lanes, gates and build time per seed.
