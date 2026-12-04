# Night Observatory visual candidate

Night Observatory imagines the expedition was built by astronomers. Menus are deep indigo enamel with silver plates. Violet light is used sparingly. An eclipsed planet hangs in the sky, and the instruments are lit by starlight. The candidate starts from the industrial-expeditions build at `ee354b0ad4edbb0e53499876f02e965b3461ce37`. Gameplay, saves, controls, economy, collision and terrain data are unchanged.

[layers.json](layers.json) lists the commits for each category: one each for the interface, tool models and tool motion, and three for the world. Each category applies by itself on the baseline. The smoke suite passes for each layer alone and for all four together. All sixteen Codex/Claude category mixes apply without a Git conflict.

![Night Observatory title](../visual-observatory/title.png)

## Interface (`ui`)

- The primary action is the only bright silver plate on each screen, for example **New expedition**, **Deploy to Vesper** or the selected tab. Other buttons are indigo keys with a darker lower lip. Keyboard and controller focus draws a brass outline, and the First Shift guide still rings its button in brass.
- Headings use an engraved serif (Palatino Linotype on Windows). Credits and status readouts use tabular figures (Cascadia Mono or Consolas).
- In the field, the location card sits top left with the First Shift card under it. The status card stays top right, so the two no longer overlap at 960×540. The cargo bar is silver, turns brass near capacity and red when full.
- The reticle is a telescope finder: fine ticks around a faint circle. It is silver over rock. Over ore, it turns brass, adds a graduated ring and shows the ore name and price. Over anything usable or buildable, it is pale cyan. Pickups float up in their ore colour.
- The research graph is a star atlas: a coordinate grid with faint stars that pan with the map. Owned plates carry a four-point star and silver links. Plates you can research now have violet accents. The branch origin is an eclipsed disc.
- The workshop marks tool tiers with a violet spine. The expedition library carries an **Expedition log** caption, and each card uses the same plates.
- Menus fade up from a cool tint over 0.22 s. The field HUD still appears at once.

Files: `solar/console.gd`, `solar/ui/hud_fx.gd`, `solar/ui/skill_map.gd`, `solar/ui/observatory_chrome.gd`, `solar/saves/browser.gd`.

![Research as a star atlas](../visual-observatory/research.png)

## Tool models (`models`)

Every tier has its own outline, grip, working head and finish in indigo enamel, silver, brass and violet light.

| Tool | Night Observatory model |
| --- | --- |
| Survey pick | A slim geologist's pick: silver haft, plum leather grip with brass ferrules, square hammer face and a long curved point |
| Alloy pickaxe | A heavier mattock: violet cord wrap, brass sighting ring, wide chisel adze and a straight four-sided spike |
| Powered auger | An eyepiece-sized body with brass focus bands and a long helical flight |
| Bore drill | A dew-shielded tube with a carry loop and a crown of eight teeth |
| Prism drill | A slotted silver hex housing around a violet prism core, with a faceted crown |
| Industrial tunnel drill | A squared indigo housing on side rails with a three-cone roller head |
| Collimated laser | A graduated refractor with a finder scope and a violet objective |
| Plasma excavator | Radiator fins and three containment rings around a pink-violet core |
| Planetary resonator | An armillary sphere of nested rings around a glowing orb, carried on twin prongs |

Powered tools sit slightly further out and turn their working end toward the reticle. The models are built in `solar/pilot/observatory/tool_models.gd` on first equip. `rig.gd` changes only in tool construction and `equip()`. The original meshes stay as the fallback for any unknown tool id.

![All nine tools at rest](../visual-observatory/tool-tiers.png)

## Tool motion (`motion`)

- **Hand tools** draw back while the button is held and tremble slightly at full draw. The chop accelerates into the rock, the head rebounds once, and the tool settles on a spring.
- **Drills** brace in under the arm and hum as the charge builds. On contact they thrust into the face, chatter while cutting and back out. The bit spins up and coasts down.
- **Energy tools** are held level, closer to the line of sight. A shot kicks back with some muzzle climb. Their glow breathes with the charge and flashes on release.
- Every tool rises into the frame when it is equipped.

`solar/pilot/observatory/tool_motion.gd` returns the pose. Only the animate section of `rig.gd` calls it. It works with the original meshes. Glow parts and the trigger are optional, so a model without them still moves correctly.

![The plasma excavator in use on Vesper](../visual-observatory/powered-tool.png)

## World (`world`)

- The sky is an indigo dome with a violet galactic band and a dark dust lane. Faint stars cluster in the band. The sun is pale with a restrained corona. Opposite it, a black eclipsed planet hides the stars behind a thin silver corona.
- Lighting uses a cool starlit fill and a pale sun, with slightly firmer contact shadows and soft bloom on lamps, ore glints and exhaust.
- The station is finished in indigo enamel, silver plate and brass, and its light strips are violet. The amber aisle still leads to the deployment console.
- Each world keeps its geology, with a stronger treatment. Cinder's cooling rifts glow against black glass. Rime is frosted and glossy, Ferrum's beds have a metal sheen and Obsidia is obsidian black with red fissures. Ilyra's reefs carry faint luminous filaments.
- Mineral seams use the mined mineral id. Metal seams lighten toward their ore colour with a polished streak. Crystal seams glint as the view moves, and the glints fade with distance. Plain rock never shines like ore. Crystal outcrops glow a little more, so a mineral exit reads from across a valley.
- No surface dressing was added. Density, brush geometry, ore ids, seeds and gravity are unchanged.

Files: `solar/world/deep_space.gdshader`, `solar/world/regolith.gdshader`, `solar/world/halo.gdshader`, `solar/world/system.gd` (environment and outcrop materials only), `solar/station/station.gd` (finishes and lamp colours only).

![The nine worlds from low orbit](../visual-observatory/worlds.png)

![Mining on Vesper](../visual-observatory/vesper-mining.png)

## Comparable captures

All captures use seed 15731 in the Forward+ renderer at 1280×720 with a fixed 60 fps clock. `tests/visual_compare.gd` takes the same views on any edition and never opens player saves. The library view uses a temporary shelf that it deletes afterwards.

```
godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tests/visual_compare.gd -- <output folder>
```

It writes the title, station console, station deck, research, workshop, Vesper mining (the third pick strike as it lands), a powered tool in use (the plasma excavator mid-shot), a sheet of all nine tools at rest, a sheet of the nine worlds and the expedition library.

[Station console](../visual-observatory/station.png) · [Station deck](../visual-observatory/station-deck.png) · [Workshop](../visual-observatory/workshop.png) · [Expedition library](../visual-observatory/library.png) · [Title at 960×540](../visual-observatory/title-960.png) · [Station at 960×540](../visual-observatory/station-960.png)
