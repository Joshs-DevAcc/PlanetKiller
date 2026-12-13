# Visual overhaul

Stage 1 sets the benchmark on Vesper: a complete mining interaction, excavation feedback, a working conveyor factory with readable machine states, cave lighting and graphics presets. Later stages carry the same language to the other eight worlds. Handoff notes for Codex are in [CODEX_HANDOFF.md](CODEX_HANDOFF.md), asset rules in [ART_ASSET_GUIDELINES.md](ART_ASSET_GUIDELINES.md) and the roadmap proposal in [CONTENT_EXPANSION_MASTERPLAN.md](CONTENT_EXPANSION_MASTERPLAN.md).

All images come from `tests/visual_benchmark.gd` on seed 15731 at 1280 × 720 with Forward+ on a software Vulkan renderer. They show the look, not real frame rates.

## Mining interaction

**The point lands on the rock.** Before, the pick tip always stopped 1.10 m in front of the eye. It sat on the reticle but hung in the air when the face was closer or further away. The stroke now takes the distance to the struck face when it starts and drives the point to that depth, from 0.62 m up to full arm extension at 1.36 m. The lift and drive arcs shorten for a close face so the swing never passes through the rock.

**Anticipation, contact, recovery.** The wrist cocks back and up before the drive, accelerates through the stroke, and then the point bites about 2 cm past the surface (3 cm on a heavy strike). The rock holds it briefly with a short tremor before it pulls free and the wrist settles. Gameplay contact timing is unchanged: 0.129 s for the survey pick and 0.145 s for the alloy pick.

**Sprinting** carries the tool low and across the body so the view stays clear. It returns to the ready pose as soon as the pilot slows or strikes.

**Material wear.** The tool shader brightens bevelled edges where paint has chipped back to steel and polishes bare metal edges. Powered cutters heat up under sustained load. The glow runs back from the cutting edge and fades when the drill rests.

![Pick contact, before (left) and after (right)](visual-overhaul/pick-contact.jpg)

## Excavation feedback

Every cut now breaks according to its host rock and what it yields:

| Host | Worlds | Break |
| --- | --- | --- |
| Sediment | Vesper, Aurelia, Ilyra | Chunky crumbs, a heavy dust cloud |
| Ice | Rime | Many small bright chips that glint, fast spray |
| Basalt | Cinder | Large blocky clinker, sparks against the pick |
| Loam | Verdance, Canopy | Slow soft crumbs, the biggest dust cloud |
| Metal | Ferrum | Sparks on every pick strike |
| Glass | Obsidia | Long dark slivers that flash in the light |
| Crystal | any cut that is at least a third crystal | Shattering needles |

A cut rich in metal ore sparks on any world. Each strike leaves a fracture scar: a dark crushed core with forked cracks, projected onto the fresh face. It fades after about seven seconds. Scars come from a pool of 14 decals, so continuous mining never adds more.

## Machinery status language

Every machine carries a small upright beacon that shows its state by **symbol and colour**:

| State | Symbol | Colour |
| --- | --- | --- |
| Operating | chevron ▶ | mint |
| Idle | dot ● | soft white |
| Storage full | three bars ≡ | amber |
| Obstructed | cross ✕, pulsing | red |
| Unpowered | bolt ϟ | grey |
| Disconnected | slashed ring ⊘, pulsing | orange |

Belts stay clean while they are healthy and only show a beacon when they are full or disconnected, so a 500-belt factory does not turn into a field of icons. Bores show unpowered while their charge is under one pass, and finished shafts and pits read as idle. Each bore also has a revolving amber warning lamp that sweeps while it cuts. Beacons and lamps share one mesh and one material each. They animate in the shader, so there are no per-machine scripts. Beacons are culled beyond 30 m.

![Conveyor factory, before (left) and after (right)](visual-overhaul/conveyor.jpg)

## Vesper surface

- **Rubble.** About 900 sandstone stones in small clusters, in one MultiMesh. Each stone is anchored to the rock beneath it and disappears when that rock is cut away. Other worlds have their own rubble palette: ice scree on Rime, clinker on Cinder, glass chips on Obsidia and so on.
- **Sandstone arches.** Three free-standing arches with layered copper bands stand on two feet. Cutting away either foot brings the arch down in a shower of blocks. Reloading a save restores arches whose feet are intact. Aurelia has two.
- **Wind-borne dust.** Golden motes drift across the surface of Vesper and Aurelia. Rime has snow, Cinder ash and Obsidia faint violet sparks.

![Vesper surface and a sandstone arch](visual-overhaul/vesper.jpg)

## Underground

A helmet lamp fades in once the pilot is about a quarter of a metre under rock and reaches full strength by two metres. On High and Ultra it casts shadows. **Cave haze** (Ultra, or on in Custom) adds volumetric fog under rock. It is lit only by real lights, so the headlamp and cave mouths draw beams through it. It is off on the surface and in space, so stars and planets stay sharp.

![Vesper's crystal gallery](visual-overhaul/cave.jpg)

## Graphics presets

Settings → Video now starts with **Graphics quality**:

| Setting | Low | Medium | High (default) | Ultra |
| --- | --- | --- | --- | --- |
| Render scale | 75% | 100% | 100% | 100% |
| Shadows | Off | Low | High | High |
| Ambient occlusion | Off | On | On | On |
| Bounce light (SSIL, Forward+) | Off | Off | On | On |
| Glow | Off | On | On | On |
| Cave haze | Off | Off | Off | On |
| Headlamp shadows | Off | Off | On | On |
| Anti-aliasing | FXAA | FXAA | FXAA | MSAA 2× |

Changing any single option switches the preset to **Custom**. Picking a preset again overrides those choices. Settings files saved before presets existed load as Custom, so nobody loses their choices. High matches the previous default look.

## Performance notes

- Rubble: one MultiMesh per world (≈ 450–900 instances), one draw call.
- Status beacons: one shared quad and material, no scripts, distance-culled.
- Debris: unchanged single MultiMesh per strike. Profiles change counts by at most 1.6×.
- Fracture scars: at most 14 decals alive.
- Headlamp: one spotlight on the camera, shadowed only on High and Ultra.
- Cave haze: volumetric fog is enabled only underground with the setting on.

The cloud renderer is software Vulkan, so it cannot measure frame times. Codex should profile the 600-fitting fixture on reference hardware (see the handoff).

## Capturing

```
godot --path . --fixed-fps 60 --resolution 1280x720 -s res://tests/visual_benchmark.gd -- <output_dir> [title vesper arch pick cave drill skimmer bore belts station flight ilyra breakup] [seq]
```

`seq` also writes every frame of the pick and drill strokes for recordings.

## Next stages

1. Carry the dressing and weather to every world with signature landmarks (Rime ice spires and blue caverns, Cinder fissure glow, Verdance moss caves, Ferrum magnetic fins, Obsidia storms, Ilyra's biomes).
2. Tool models: gloved hands and forearms, distinct tier finishes for the alloy pick and the drills.
3. Machinery: telescoping bore legs and dust extraction, belt roller detail, curved junction geometry.
4. Vehicles and station: Skimrunner thruster detail and ground disturbance, shuttle landing gear and docking, station interior props.
5. UI: research node animations and upgrade comparison cards.
