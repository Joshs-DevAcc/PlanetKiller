# Planet Killer art direction

## Living Worlds preview

A world should be recognizable from the silhouette on the horizon, the stone under the pick and the species that live there. Vesper pairs copper plateaus with split sandstone ridges. Follow the pale horns of the grazers to open ground. Look for a blue signal light on a ruined archive. The weathered panel edges, painted rails and instrument strip distinguish a site from the orange equipment a player can build.

Use planetary coordinates for terrain shading, vegetation roots and wildlife motion. Match the regional masks in the shader and the density generator. Retain clear ore colours across climate transitions. Leave the central reticle clear of particles. When land disappears, remove the plants and collapse the unsupported modules. The five stages of habitat loss should read from both orbit and ground level.

The preview integrates the [art collection](LIVING_ART.md) at cb16511. Vesper uses its articulated grazer, dust runner and first frontier settlement. All nine worlds use its regional vegetation and terrain detail. The remaining worlds use the species in `solar/living/wildlife_model.gd` and modular sites in `solar/living/sites.gd` until the collection has distinct models for them. Keep each new module attached to a supported anchor and match its collision to the visible mesh.

Use the [rendered test](LIVING_WORLDS.md) to compare the Vesper landing, wildlife, ruins, journal and Ilyra. Low reduces draw distance, vegetation density, animals and weather. Keep the same terrain and discovery opportunities across presets.

## Windows playtest and store artwork

The desktop icon uses the same copper orbit, split globe and dark background as the title. The small build number at the bottom left identifies playtest reports. Steam capsules frame Cinder just before the core breaks through its surface. The library hero leaves the title out so Steam can position the transparent logo separately.

Use the [release capture instructions](STEAM_EARLY_ACCESS.md#recreate-the-media) to reproduce the artwork, gameplay screenshots and trailer. The title and breakup belong in the video. Keep the screenshots focused on play.

## Fieldworks release

The title frames a live world on the right. The primary copper action and expedition details share a column on the left. The arrows browse the nine worlds. Boarding the station brings the deck and the next available destination into view.

![Title showing the crownworld](fieldworks-industry/release-title.png)

Cloud bands drift above the rock. Rime and Ilyra have polar light, and Cinder casts a shadow across its rings. The atmosphere fades as excavation advances. At ground level the pick tip lands on the reticle, pauses briefly and pulls free. Stone chips and dust take their colour from the cut. Watch the [quarter-speed contact test](fieldworks-industry/mining-quarter-speed.mp4) to check alignment.

The heading section uses a copper pilot, a white sight line and a gold core ring. The full chart samples the same volume. A pale blue ring marks a selected site on its cutting plane. In the field a matching diamond points the pilot toward the deposit.

![Vesper cross-section with a marked seam](fieldworks-industry/release-section.png)

## Earlier Fieldworks studies

Fieldworks treats the station as a geological survey vessel. Copper controls mark actions; pale numerals and ruled panels carry instrument readings. The workshop and research graph use the same marks as the field HUD. In first person, each tool has its own working head and settles differently after a cut. The world pass adds raking light, visible rock beds and a copper-trimmed orbital survey dish.

![Fieldworks title and orbital station](visual-fieldworks/title.png)

![Fieldworks research screen](visual-fieldworks/skill-map.png)

![The Fieldworks station and survey dish](visual-fieldworks/station-exterior.png)

![Canopy from the geological survey](visual-fieldworks/canopy.png)

The image below combines the Fieldworks tool and motion with the original HUD and environment. You can play this particular combination in the Visual Lab.

![Fieldworks resonator with the original HUD on Vesper](visual-fieldworks/resonator-mix.png)

[Play and compare visual editions](visual-lab/PLAYTEST.md)

### December overhaul

The field HUD is now laid out like a set of instruments. Each card sits on a translucent ink plate with a hairline rule and copper corner ticks, which repeat the title frame, so the world shows through. Where the pilot is and which tool they hold sit top left. A compass tape at top centre gives the heading from the world's north pole. Top right is the status card: captioned mono readouts for level, credits, cargo and jet, then the hold gauge and the suit gauge. The suit gauge turns amber below 60% and red below 30%, and pulses while it is red. A copper depth line appears underground. The prompt card and its keycaps are bottom left, with notices on a dark strip above them. The guide card is bottom right, marked by a copper left rule.

Pause shares the title and station layout: a left column over the field gradient with an insignia, a spaced eyebrow and a copper Resume button. Settings has the workshop header and a ruled sheet of segmented choices with mono value readouts. On the title screen, the tertiary actions sit in a captioned two-column grid. Every button uses the same hover and press states, and a copper rule opens under a secondary button when the cursor reaches it.

The survey pick now rests lower and further from the eye, below the reticle. It still drives its tip onto the reticle at contact. Lighting uses AgX tone mapping with a firmer sun, softer shadow edges, slightly lower ambient fill and wider occlusion in cuts. Underground, a few warm dust motes drift around the pilot.

![The unified field HUD on Vesper](visual-fieldworks/overhaul-field-hud.jpg)

![Cave depth, a failing suit and drifting dust](visual-fieldworks/overhaul-cave.jpg)

![The field pause column](visual-fieldworks/overhaul-pause.jpg)

## Crownworld and hand tools

The camera follows the point of each pick as it lifts toward the pilot, drives into the aiming mark and comes free. The shoulder of the head and the glove stay visible behind the point. An auger turns slowly in its bearings at rest. Under load, the exposed flights accelerate and feed forward while the housing stays in the pilot’s grip.

On the Skimrunner, the lift pods tilt and compress in a turn. Dust wash follows the rangefinder and fades over shafts. Shuttle wing tabs deflect in opposite directions while the engine plume grows and decays at the nozzle. Suit jets spool down when thrust is released.

The folded ridges have real openings on both sides. A pilot can walk through the crystal chamber or excavate its roof. Low sun picks out cuts across the bedding. Cool ambient light keeps cave edges legible, and Forward+ adds a short bounce from nearby surfaces. Ilyra’s ice highlands, reef groves and volcanic barrens have distinct ground colors and vegetation or rock silhouettes.

[Watch both pickaxes and the powered auger on Vesper](fieldworks-industry/tool-strokes.mp4)

[See Vesper’s crystal gallery](fieldworks-industry/vesper-gallery.png) · [Ilyra’s biomes from orbit](fieldworks-industry/ilyra-biomes.png) · [The live star chart](fieldworks-industry/crownworld-chart.png)

## Factory floor

The pick’s tapered end reaches the reticle as the rock breaks. The grip stays below the cutting head through recovery. Powered drills feed along the spindle axis. The held and planted flux charge share a red casing and dark clamps. Its amber indicator pulses during the short fuse, then the flash lights the chips and dust.

[Watch the pick, auger, charge and downward Skimrunner cut in game](fieldworks-industry/mining-playtest.mp4)

The copper outriggers and moving chuck identify the bore even when the hopper is empty. Chevron treads and an open-sided bend show where ore is headed. Each visible stone follows its actual shipment position. The receipt and stockpile fill follow deliveries. Installation lights distinguish movement, standby and a blocked line. The green placement outline joins the two sockets before the player spends a kit.

The amber boom follows the cutting head above each open-pit bench. A vertical cable lowers the teeth onto the rock and short bursts of chips mark actual ore removal. The belt ghost marks coupled ends with amber rings. A bore preview shows the housing and the perimeter of a planned open pit.

[Two-ended belt preview on Vesper](fieldworks-industry/bridge-preview.png)

[Watch the Vesper pit open, including a pass at normal cutter speed](fieldworks-industry/open-pit-sweep.mp4)

![The working bore, conveyor bend and stockpile on Vesper](fieldworks-industry/conveyor-trial.png)

[Watch ore travel from the bore to storage](fieldworks-industry/ore-in-transit.gif)

## Solar Frontier

The station frames Vesper through the forward observation window. The amber center aisle leads from the berth to the deployment console. Workshop bays on either side take player-built rooms. Labels on the physical terminals match their menu actions. On the station screen, the first large button names the actual destination.

![Standing on the station deck](solar/station-deck.png)

Vesper has red sediment towers, Rime has bright ice fields, Cinder has tilted rings, Verdance has folded green ridges, and Aurelia has gold dunes. The outer route adds Ferrum’s stepped nickel escarpments, Canopy’s forest floor, Obsidia’s volcanic ridges and Ilyra’s fluted aether reefs. Canopy and Verdance share clumps of grass and branching crowns. Each clump follows a terrain sample, so mining away its roots clears it from both the ground view and the orbital survey.

![Tree canopy above the mineral ridges on Canopy](solar/canopy-surface.png)

The Skimrunner's four ducted lift fans leave open space beneath the hull. Its shadow shows the gap to the ground. Progression preserves the vehicle silhouette while changing clearance, handling and cutter reach.

Industrial lines use amber arrows to show flow. A cyan lamp marks a connected line at rest, mint marks a transfer, and orange marks full or disconnected equipment. Right-click a fitting to read the same status in words. The construction preview carries a direction marker for stairs and machinery.

![Skimrunner hovering on Vesper](solar/surface-hovercraft.png)

The skill screen puts prerequisites and effects beside the selected node. Connected paths reveal the next upgrades after a purchase. The zoom controls and **Fit** button stay in place when the player pans between branches. The flight HUD shows a local prompt and a short navigation strip.

![Jetpack research in the expanded skill map](solar/jetpack-research.png)

The expedition browser shows the last location, playtime and technology count on each card. **Manage** opens the actions and manual save points for that expedition.

![Three active expeditions in the save browser](solar/expedition-library.png)

### Feel and feedback

Every click should answer "what will this do?" before it happens and "what did I get?" right after.

- The reticle changes with the target: white ticks over plain rock, amber with a ring and the ore name and price over a deposit, mint over a terminal, hopper, door or valid build spot, and faded when nothing is in reach.
- A strike slams the tool forward and lets it settle back with a small overshoot. Holding the button raises the tool between strikes. The camera kicks a little on each hit and harder for a charge.
- Chips take the colour of what was cut. Ore chips glint, and a slow puff of rock dust hangs after each strike. Pickups float up from the reticle as "+3 Iron" in the ore's colour, and the cargo bar under the status card pulses and fills. It turns amber near capacity and red when full.
- On foot the view bobs gently, rolls slightly when strafing and dips when landing from a jump. A thin arc left of the reticle shows jet fuel while it is in use or refilling.
- The Skimrunner floats on its fans, leans into acceleration and banks into turns, and kicks up grit while it moves. The shuttle banks into turns and strafes.
- Landing, launching, docking and deploying fade in from black. Menus ease in, buttons lift slightly under the cursor and notices settle in and fade out.
- Light: soft bloom on emissive lamps, ore and exhaust; ambient occlusion in cuts and crevices (Forward+ only); slightly firmer sun and softer shadow edges.

## Original quarry

The player should be able to point at a wall and say where they want to hit it. At a distance, the shape of the cut and the color of the rock carry that information. Up close, a coal bed, an iron fissure and a pocket of gems each have their own shape. Keep the most reflective material inside real ore-bearing areas so the picture gives trustworthy mining advice.

[Illustrated art target](quarry-art-target.png) · [Playable surface](art-pass/shot_base.png) · [Excavation in the game](art-pass/shot_quarry.png) · [Deep rock](art-pass/shot_deep.png)

## What you can see in the game

- The mesh passes the host and ore IDs to the terrain shader. Rock beds, veins and the stone texture use world coordinates. Digging opens another section of the same geological pattern. The texture projects from three directions so it covers vertical walls and ceilings. The existing grid spacing and ore yields still control mining.
- Flattened, wind-pruned crowns and grass break up the horizon. The grass attaches to intact upward-facing grass triangles and rebuilds along with the chunk. Cutting a patch away removes its blades. A weathered sky and a pale banded planet give the surface a landmark.
- A wrapped pick, drills with visible cutters and a lowered idle blaster leave room to see the work. Mining brings up the excavation footprint. Impacts throw material-colored chips and completed cuts release dust.
- The assay counter, weighbridge and caged work lamps share dark metal and ochre paint. Green marks the sell zone. Each cave creature has its own profile. F1 expands the controls.
- Quartz forms pale needles, amethyst has violet points, and heliodor has amber bands. These patterns appear where the sampled rock contains the mineral. Surface grass follows the outward normal across both hemispheres. [Terrain shader samples, from quartz on the left to heliodor on the right](crystal-swatches.png)
- The small survey stays at the lower right while the player works. The orbit view uses the live terrain silhouette. A cutaway exposes the shaft behind a crater, with recorded cuts in teal, natural openings in dark blue, and the protected core in gold. [In-game survey](planet-survey.png) · [Compact survey](planet-hud.png)

## A cut to try next

The concept illustrates a possible destination. The playable build still uses round excavation brushes. After testing the first shelf encounter, try a shallow chisel cut on one pick tier. Compare a wall opened with three such strikes against three round bites. Let the returned material volume from the actual terrain edit determine the payout.

[First physics encounter and campaign roadmap](GAMEPLAY_ROADMAP.md)

## Image generation

The concept and the cleaved stone texture were created with the built-in ImageGen tool. Only the stone texture is loaded by the game.

<details>
<summary>Concept prompt</summary>

Use case: stylized-concept. A single landscape first-person gameplay art-direction mockup for an original indie mining game called Planet Killer. Eye height in a freshly worked open quarry 3 metres below a lush and windswept alien moon's surface; foreground at right is a clearly visible humble iron pickaxe with worn ochre handle held by a gloved hand. The crosshair is aiming near a branching seam of native coppery-gold iron ore in warm grey layered stone at close middle distance, a recent pale matte chipped strike scar, a few angular chips caught falling. The rock wall fills half the frame. Across the opposite half there is a genuinely walkable descending path to a cool shadowy cave, a hand-built little wooden ladder and warm work lamp for scale. Above the cut, a low rim with sparse asymmetrical wind-bent pines, rust-ochre subsoil, distant washed-blue sky. Sculpted, eroded ledges and beautifully art-directed broad planes of sediment, bold silhouettes, locally smooth geometry and matte hand-painted materials that feel achievable in a small 3D Godot game. Warm afternoon side light against cool skylight and a focused warm lamp. Medium level of detail; readable at thumbnail scale, inviting enough to spend hours digging. A restrained pale aiming dot only. No writing, captions, numbers, panels, collage, grids, cubes, blocks, neon outlines, glossy pebbled noise, faceted low-poly mosaics or movie-poster composition. The game should look tactile and playable.

</details>

<details>
<summary>Stone material prompt</summary>

Use case: stylized-concept. Asset type: a production texture for tiling on the rock walls of a first person quarry mining game. Create ONE square, seamless edge-to-edge tileable orthographic albedo texture sample of naturally cleaved grey sedimentary stone. Entire frame is rock material evenly lit from all directions. The reference area is about 1.8 metres across. Interlocking irregular finger- to hand-sized flaked faces, discontinuous short hairline dark fissures, fine matte granular chalk in the cleavage, unevenly split rock layers running mostly horizontally, art-directed simplified detail that feels hand-sculpted and tactile. Middle neutral gray palette with mild warm/cool gray mottling. Medium-low contrast, preserve some readable edges. No loose gravel objects, outlines, engraved grid, cube faces, boulders, giant cracks, pictorial composition, shiny spots, sun shadows, directional light gradient, moss, foliage, gems, metals, tools, text, sample labels or borders. All four edges must wrap naturally to their opposite side. Full bleed material only, no other content.

</details>
