# Living Worlds art

Stage 2 of the visual overhaul gives every world animals, plants, a ruin, weather and a lighting mood. Claude drew them as standalone procedural assets. Codex places them, simulates the wildlife, writes the journal and saves.

All the art lives in `solar/living/art/`. Gameplay preloads one file:

```gdscript
const LivingArt := preload("res://solar/living/art/collection.gd")

var grazer := LivingArt.specimen(0, 0, "High")   # Vesper ledgeback grazer
var clump := LivingArt.vegetation(0, 2, 1234)     # Vesper highland plant
var ruin := LivingArt.relic(0, 99)                # Vesper frontier settlement
```

## Conventions

- +Y is up, -Z is forward, and the unit is the metre. An animal's origin is between its feet. A plant's origin is its root. A ruin's origin is the middle of its footprint at ground level, and its foundations extend 0.6 m below that so it settles into uneven ground.
- Nothing collides. Add shapes in gameplay if something should block the pilot.
- Meshes are pooled. Every animal, plant and ruin module of a kind shares one `ArrayMesh`. All of them use one of two shader materials: `living_art.gdshader` for solid parts and `living_thin.gdshader` for wings, sails and leaves. Decay, frost, tint and glow pulse are per-instance shader parameters, so pooling survives them.
- World ids follow `solar/world/system.gd` `NAMES`: 0 Vesper, 1 Rime, 2 Cinder, 3 Verdance, 4 Aurelia, 5 Ferrum, 6 Canopy, 7 Obsidia, 8 Ilyra. Each world has species 0 and 1. Biomes run 0–2, or 0–4 on Ilyra.
- Quality is a Settings preset name: `"Low"`, `"Medium"`, `"High"` or `"Ultra"`. `"Custom"` and unknown names use Medium.

## API

| Call | Returns |
| --- | --- |
| `specimen(world_id, species, quality)` | A `CreatureRig` (`Node3D`) standing in its rest pose |
| `vegetation(world_id, biome, seed_value, quality := "Medium")` | A `Node3D` holding one plant clump. The same seed always gives the same clump |
| `relic(world_id, seed_value, quality := "Medium")` | A `Node3D` ruin set piece. Its meta `footprint` gives the radius in metres |
| `vegetation_kinds(world_id, biome)` | Each kind's pooled meshes, weight, scale range, sway, footprint and visibility distance, ready for MultiMesh placement |
| `distant_mesh(world_id, species)` | One merged static mesh in standing pose, for herds past the far distance |
| `info(world_id, species)` | Suggested name, role, herd size, habitat and a journal note |
| `degrade(node, progress)` | Planet degradation from 0 to 1. Colours drain to ash, soot and dust settle on upper faces, glows dim and plants droop |
| `frost(node, amount)`, `tint(node, color)`, `pulse(node, amount)` | Per-instance frost on upper faces, colour variation within a herd, breathing glow |
| `weather(world_id, biome, quality := "Medium")` | One or two world-space `GPUParticles3D` layers. Parent them to the camera |
| `mood(world_id, biome, progress := 0.0)` | Sun, ambient and fog colours, fog density and saturation, as suggestions for the WorldEnvironment |
| `journal_plate(world_id, species)` | A 1024×576 ink-and-wash field plate (`Texture2D`) with a scale bar and no text, so the journal can caption it in any language. `info()` gives its path in `plate` and the scale bar's length in `plate_scale_m` |
| `prewarm(world_id, quality)` | Builds a world's meshes up front so the first herd does not cause a hitch |

### Animating an animal

```gdscript
rig.phase = rig.advance(rig.phase, delta, speed)   # or keep your own float
rig.pose(rig.phase, "walk", speed)
```

- `pose(phase, state, speed)` accepts `walk`, `rest`, `graze`, `fly` and `flee`. It also takes `idle` and `run` as aliases. An unknown state is treated as rest.
- `phase` counts gait cycles: one unit is one full stride. `advance()` adds `speed / stride`. While the animal stands still, phase keeps moving slowly so breathing, chewing and hovering continue.
- A change of state blends over about 0.2 s at 60 fps. Set `rig.instant = true` for repeatable poses.
- `pose()` never moves or turns the root. Gameplay owns the position, heading, terrain alignment and flight height.
- Movement hints on the rig: `walk_speed`, `run_speed`, `stride`, `flier`, `cruise_height`, `height`, `length`, `radius`, `plan`, `display_name`, `species_key`.

### Levels of detail

Each animal's torso, head, neck, legs and tail has a full mesh and a coarse mesh. They swap at the **detail** distance. Eyes, fringes, antennae and other small parts disappear at that distance. Everything is culled at the **far** distance. Both distances depend on the preset and grow with the size of the animal:

| Preset | Segments | Detail swap | Far cull (1.2 m animal) |
| --- | --- | --- | --- |
| Low | 6 | 16 m | 90 m |
| Medium | 8 | 26 m | 150 m |
| High | 10 | 40 m | 220 m |
| Ultra | 14 | 60 m | 320 m |

Beyond the far distance, draw `distant_mesh()` in a MultiMesh or nothing. Plants use their kind's `visible_to` distance, scaled by quality (Low ×0.55, Medium ×0.8, High ×1, Ultra ×1.35). Ruin details disappear at 70 m and whole ruins at 360 m, with the same scaling.

## What each world has

| World | Species 0 | Species 1 | Biomes | Ruin theme |
| --- | --- | --- | --- | --- |
| Vesper | Ledgeback grazer | Dust runner | mesa scrub, canyon reeds, wind-cut highland pines | Frontier settlement |
| Rime | Frost crawler | Snow glider | fern meadow, crystal field, sheltered moss and spruce | Frozen lab |
| Cinder | Ember beetle | Cinder lizard | ash grass, ember shrubs, basalt cups | Geothermal plant |
| Verdance | Mossback herd grazer | Lantern pollinator | flowering meadow, ridge forest, wetland | Botanical lab |
| Aurelia | Dune burrower | Sailback | dune grass, ribbed pillars, oasis palms | Buried temple |
| Ferrum | Iron scavenger | Compass beetle | rust mats, wire shrubs, lodestone reeds | Refinery |
| Canopy | Bough climber | Luminous moth | fern floor, giant trunks, glow understory | Collapsed dome |
| Obsidia | Glass crawler | Ash glider | ash ferns, glass spines, vent tubeworms | Underground city |
| Ilyra | Crown titan | Reef leviathan | ice highlands, reef groves, volcanic barrens, crown meadows, aether shallows | Lost civilization |

## Ruins

Each ruin is a set piece of about 8 to 16 m, assembled from pooled modules. The seed varies the placement, the lean and the scattered debris, not the modules themselves.

- **Vesper, frontier settlement:** a prefab cabin with its ribbed copper roof sliding off, a water tower on a buckled leg, a fence line, a faded survey sign and crates.
- **Rime, frozen lab:** two capsule pods, one tipped into a drift, a rimed mast with a dish and a red light, and a pipe run under ice.
- **Cinder, geothermal plant:** a split cooling tower, a steam manifold over a glowing vent and a roofless turbine hall.
- **Verdance, botanical lab:** glasshouse ribs with a few panes left, overgrown planters, a sealed seed vault with a green status lamp and potted plants.
- **Aurelia, buried temple:** stepped sandstone sunk in dunes, gold-banded columns (one may have fallen), a glyph lintel and an obelisk.
- **Ferrum, refinery:** a smelter stack, an ore hopper on legs, a gantry with a snapped conveyor, a crane frozen mid-swing and spilled ingots.
- **Canopy, collapsed dome:** a broken geodesic shell with a giant tree grown through it, scattered ring beams and a vine-hung airlock.
- **Obsidia, underground city:** carved basalt terraces with lit doorways, lantern pillars and a stair that drops into the dark.
- **Ilyra, lost civilization:** fluted lilac spires capped with aether crystal, a charged ring gate, fallen glyph slabs and a glowing plinth.

## Journal plates

`solar/living/art/journal/` holds one plate per species. To redraw them after a model change, run these two commands:

```
godot --path . --fixed-fps 60 --resolution 1280x720 -s res://tests/living_art_gallery.gd -- /tmp/journal journal:0:0 journal:0:1 ...
python3 solar/living/art/preview/journal_plates.py /tmp/journal solar/living/art/journal
```

The second command also rewrites `scale_bars.json`. Copy any changed values into `PLATE_SCALE` in `collection.gd`.

## Testing

```
godot --headless --path . -s res://tests/living_art_checks.gd
godot --path . --fixed-fps 60 --resolution 1280x720 -s res://tests/living_art_gallery.gd -- <dir> all:0
```

`living_art_checks.gd` builds every animal at every preset and in every state, plus every biome, ruin, weather layer and mood. It checks the foot origin, that nothing collides, mesh pooling, distance scaling, seed determinism and degradation. The gallery renders model sheets (`species:W:S`), close-ups (`hero:W:S`), plant beds (`flora:W`), ruins (`relic:W`), composed views (`vista:W`), degradation strips (`decay:W`) and detail levels (`lod:W:S`), terrain detail layers (`terrain:W`) and raw journal plates (`journal:W:S`).

## Integration notes for Codex

- Nothing outside `solar/living/art/`, this document and the two test scripts was changed. The smoke suite does not run the art checks, so add `living_art_checks.gd` to it when you integrate, if you want them there.
- The regional surface shader can include `res://solar/living/art/terrain_detail.gdshaderinc` for per-biome detail layers. See that file's header.
- Herds: use `info().herd` for group size and `radius` for spacing. Use `tint()` with small colour changes so a herd does not look cloned.
- Wilting only applies to nodes that `vegetation()` returned, because `degrade()` recognises a plant by its `kind` meta.
