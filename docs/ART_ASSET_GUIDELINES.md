# Art asset guidelines

How to add models, materials, effects and UI to Planet Killer so they match the Fieldworks look and survive a factory of hundreds of machines. Read [ART_DIRECTION.md](ART_DIRECTION.md) for the look and [VISUAL_OVERHAUL.md](VISUAL_OVERHAUL.md) for what changed most recently.

## Identity in one paragraph

Planet Killer is a field survey crew taking worlds apart. Equipment is **instrument-grade industrial**: dark ink housings, ivory and copper paint that chips at the edges, bright steel where metal works against rock, mint and cyan indicator light. Worlds are **stylised geology**: bold strata, clear silhouettes, one signature colour per world, and the most reflective materials only where there is real ore. The UI is **a set of instruments**: translucent ink plates, hairline rules, copper corner ticks and mono readouts.

## Palette

| Role | Colour | Notes |
| --- | --- | --- |
| Ink (housings, plates) | `#33414b`, deep `#182735` | Never pure black |
| Steel (working metal) | `#98a5ac` → polished `#dbddca` at edges | Edges get brighter, not outlines |
| Ivory paint | `#ded3ab` | Chips to steel on bevels |
| Copper paint / primary action | `#e8793c` | One copper accent per object, not more |
| Mint / operating | `#4ff0b8` | Running machines, valid placement |
| Soft white / idle | `#e6eef0` | Healthy and waiting |
| Amber / full | `#ffb648` | Storage full, ore under the reticle |
| Red / obstructed | `#ff5546` | Pulses; reserve for real faults |
| Orange / disconnected | `#ff8a3a` | Pulses more gently than red |

World signature colours live in `solar/world/system.gd` (`TINTS`, `STONE_TINTS`) and `solar/world/surface_dressing.gd` (`RUBBLE`). Keep new world art inside those ranges.

## Building meshes

The game builds its models in code with `SurfaceTool`. Follow the existing builders:

- **Hand tools:** `solar/pilot/fieldworks/tool_model.gd`. Use `_case`, `_tube`, `_collar`, `_beak` and `_block`. Each vertex carries its finish id (colour, metal, roughness and paint flags) so a whole tool is one material and two draw calls (housing and spindle). Local `-Z` faces the rock.
- **Machines:** `solar/industry/field_machinery.gd` and `fittings.gd`. Each fitting kind is baked once into one combined mesh per material and shared by every copy. Only the lamp, beacon, gauge and moving tread are separate.
- **Planet dressing:** `solar/world/surface_dressing.gd` and `landmarks.gd`. Many small objects go into one `MultiMeshInstance3D` per world with a vertex or instance colour.

Rules:

1. **Bevel everything a player can get within 2 m of.** `_block` and `_case` already bevel. The tool shader lights edges where the normal turns, so bevels read as worn metal.
2. **Strong silhouette first.** A tool or machine must be recognisable as a black shape at 64 px.
3. **No more than one new material per system.** Prefer vertex colours, finish ids or instance uniforms.
4. **Moving parts are separate nodes** only when they move (spindles, rotors, beacons). Static detail is baked.
5. **Scale:** metres. Pilot eye height is 1.6 m above the feet; the camera sits 0.59 m above the body origin.

## Materials and shaders

| Shader | Use |
| --- | --- |
| `pilot/fieldworks/tool_finish.gdshader` | All hand tools. Instance uniforms `motor_load` (indicator bars) and `heat` (cutting edge glow). |
| `pilot/fieldworks/cut_debris.gdshader` | Chips. Instance custom data: colour plus gem/gloss in alpha. |
| `industry/status_beacon.gdshader` | Machine state beacons. Instance uniforms `glyph`, `tint`, `pulse`. |
| `industry/belt_tread.gdshader` | Belt surfaces scrolling with the simulation's belt distance. |
| `world/outcrop.gdshader`, `regolith.gdshader` | Rock formations and ground. |

Prefer `instance uniform` over new materials. One shared material with 600 instances costs far less than 600 materials.

## Effects

- **Chips and dust:** `cut_debris.gd` is one `MultiMesh` per strike. Shape the break with a profile in `impact_fx.gd` (`count`, `size`, `slender`, `speed`, `dust`, `gloss`, `sparks`) instead of new particle systems.
- **Sparks, scars:** `impact_fx.gd`. Fracture scars come from a pool of 14 decals; do not create decals elsewhere without a pool.
- **Weather and motes:** `rig.gd` owns one GPU particle system for cave dust and one for surface weather. Change their tint and density per world; do not add more emitters on the camera.
- **Lights:** short-lived `OmniLight3D` flashes are fine (they tween out in under 0.25 s). Persistent lights need a reason: the headlamp, cave crystal bounce, machine lamps that are emissive meshes rather than lights.

## Status language

Every machine shows one of six states with a symbol and a colour, never colour alone:

| State | Symbol | Colour |
| --- | --- | --- |
| Operating | chevron ▶ | mint |
| Idle | dot ● | soft white |
| Storage full | three bars ≡ | amber |
| Obstructed | cross ✕ (pulses) | red |
| Unpowered | bolt ϟ | grey |
| Disconnected | slashed ring ⊘ (pulses) | orange |

Use `StatusBeacon.attach(body, anchor)` on any new machine and `StatusBeacon.show_state(body, state)` from its simulation. Belts pass `always = false`: they only show a beacon when something is wrong.

## UI

- Fonts and sizes come from `solar/console.gd` helpers (`_txt`, `_caption`, `_cmd`). Do not set fonts directly.
- One copper primary action per screen. Secondary actions use the outline button.
- Every upgrade card says: what it does, why it helps, current → next value, cost, prerequisites. `solar/ui/item_facts.gd` generates the numbers; add entries there.
- Leave the centre third of the screen clear during play.

## Performance budget

Measured against the stress fixtures (24 bores, 576 belts, 600 fittings, 1,152 parcels):

- No per-object `_process` or `_physics_process` on machines or dressing. Simulation runs on the machinery clock; visuals use shaders or shared nodes.
- Per-machine node budget: one body, one baked mesh, one lamp, one beacon, plus moving parts.
- Distance culling: set `visibility_range_end` on dressing (60–120 m) and beacons (30 m).
- Shadows: small props cast no shadows unless they are larger than 0.4 m.

## Checklist for a new asset

- [ ] Reads as a silhouette at thumbnail size
- [ ] Uses existing shaders or one new shared material
- [ ] Has bevelled edges near the player
- [ ] Shows state with the status beacon if it is a machine
- [ ] Respects footing (hides, stops or falls when undermined)
- [ ] Added to a check in `solar/world/visual_checks.gd` or the relevant `*_checks.gd`
- [ ] Captured before and after with `tests/visual_benchmark.gd`
