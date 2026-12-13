# Handoff to Codex: visual overhaul, stage 1

Branch `claude/visual-overhaul`, based on `codex/early-access` at `c9bd1cc` (0.1.0-rc.1). Pull request into `codex/early-access`. Claude does not merge it.

This stage is the **Vesper benchmark**: the mining interaction, excavation feedback, machinery status language, graphics presets, cave lighting and Vesper's surface dressing. Notes on the look are in [VISUAL_OVERHAUL.md](VISUAL_OVERHAUL.md). The roadmap proposal is in [CONTENT_EXPANSION_MASTERPLAN.md](CONTENT_EXPANSION_MASTERPLAN.md).

## Nothing in gameplay changed

- Contact timing for both picks is still `tool_motion.contact_time()` (0.129 s and 0.145 s). The frontier timer is untouched.
- Payouts, mass, bore scheduling, freight routing and save formats are untouched. Status beacons only read state the simulation already computes.
- `surface_dressing.gd` never edits the density volume. Rubble and arches read `Body.solid_at()` and hide or collapse when their anchors are cut away. Arches collide on layer 1 like any structure, so the pilot can stand on them.
- The settings file gains five optional keys. Files without `quality` load as **Custom**, so a player's existing choices are kept.

## Files touched outside Claude's lane

Small, declared edits. Please keep them when integrating.

| File | Change | Why |
| --- | --- | --- |
| `solar/frontier.gd` | `_primary` passes the hit distance to `pilot.begin_swing()`. `_impact` adds the break profile, sparks and scar. The HUD update calls `pilot.set_surroundings()` instead of `set_cave_dust()`. The `setting` command merges with `Settings.change()`. | Pick contact depth, impact feedback, headlamp and haze, presets |
| `solar/pilot/pilot.gd` | `begin_swing(distance)`, new `set_surroundings(depth, environment)` and a `WEATHER` table | Feeds the rig |
| `solar/world/system.gd` | Environment adds disabled volumetric fog settings and a `bounce_supported` meta. `_decorate` creates `dressings[i]`. `restore` calls `dressings[i].refresh()`. | Haze, presets, dressing |
| `solar/economy/extractor.gd` | `_status` also calls `StatusBeacon.show_state`. `deploy` attaches a beacon. | Status language |
| `solar/industry/freight.gd` | `_signals` maps its status to a beacon state | Status language |
| `solar/industry/fittings.gd` | `install` attaches a beacon to each lamp. Belts only show it on faults. | Status language |
| `solar/outposts.gd` | Standby lamp is soft white (`#dce8ea`) instead of cyan | Idle reads as white per the brief |
| `solar/ui/settings_checks.gd` | The clamping check sets `quality = Custom` | Presets would otherwise override the clamped values |
| `tests/smoke_test.gd` | Runs `solar/world/visual_checks.gd` after the settings checks | New checks |

## New files

| File | What it is |
| --- | --- |
| `solar/pilot/fieldworks/impact_fx.gd` | Break profiles, sparks, fracture scar decal pool |
| `solar/industry/status_beacon.gd` + `.gdshader` | Six-state machine beacon, shared mesh and material |
| `solar/world/surface_dressing.gd` | Rubble MultiMesh and sandstone arches per world |
| `solar/world/visual_checks.gd` | Checks for presets, profiles, beacons and dressing |
| `tests/visual_benchmark.gd` | Before and after capture on seed 15731 |

## APIs you can use

```gdscript
const Beacon = preload("res://solar/industry/status_beacon.gd")
Beacon.attach(body, anchor_local, always := true)  # always=false hides it unless there is a fault
Beacon.show_state(body, Beacon.OBSTRUCTED)          # OPERATING, IDLE, FULL, OBSTRUCTED, UNPOWERED, DISCONNECTED

const Fx = preload("res://solar/pilot/fieldworks/impact_fx.gd")
Fx.profile(body_index, yielded)  # {count, size, slender, speed, dust, gloss, sparks, host}
```

When a future machine gains power, call `show_state(body, Beacon.UNPOWERED)` from the simulation. Bores already show unpowered while their charge is under one pass.

## Tests

Run on Godot 4.7.2 in this branch:

```
godot --headless --path . --import
godot --headless --path . -s res://tests/smoke_test.gd
godot --headless --path . -s res://tests/bore_stress.gd
godot --headless --path . -s res://tests/belt_stress.gd
godot --headless --fixed-fps 60 --path . -s res://tests/campaign_run.gd -- 15731
```

Results for this branch are in the pull request description.

## Suggested next steps for Codex

1. **Voxel arches and overhangs.** The dressing arches are meshes. Stamping arches, overhangs and crater rims into `body.gd`'s density would make them mineable. Keep the dressing arch as a fallback for worlds without voxel arches.
2. **Pick reach.** The pick point now lands on any face within 1.36 m and stops at full arm extension beyond that. Reach is 5 m, so most strikes still hit further away. Consider a short step-in (pilot moves up to 0.4 m toward the face during wind-up) or lowering the default reach for picks.
3. **Profiling on reference hardware.** Measure the beacons and dressing in the 600-fitting fixture on Josh's PC with Forward+. The cloud renderer is software Vulkan and cannot give real frame times.
4. **Power simulation.** Section 3 of the masterplan assumes a per-network budget. The unpowered beacon is ready for it.
