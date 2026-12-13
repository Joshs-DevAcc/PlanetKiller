# Planet Killer content expansion masterplan

Status: proposal for review by Josh and Codex. Nothing in this document is implemented yet. Numbers are starting points for balancing, not final values.

The campaign stays the spine of the game: nine worlds, eight orbiting the crownworld Ilyra, each ending in a core breakup. Every proposal below has to answer one question first: **does it make the next cut, the next belt or the next world more exciting?** If a system mostly adds upkeep, it is cut or made optional.

## Contents

1. [Design rules](#1-design-rules)
2. [Industrial progression](#2-industrial-progression)
3. [Energy](#3-energy)
4. [Resources, materials and components](#4-resources-materials-and-components)
5. [Recipes](#5-recipes)
6. [Research](#6-research)
7. [Exploration and discovery](#7-exploration-and-discovery)
8. [New celestial bodies](#8-new-celestial-bodies)
9. [Endgame and replayability](#9-endgame-and-replayability)
10. [Roadmap 0.1 to 1.0](#10-roadmap-01-to-10)
11. [Feature register](#11-feature-register)
12. [Open questions for Josh](#12-open-questions-for-josh)

---

## 1. Design rules

1. **Digging stays the verb.** Every machine exists to dig more, move more, or turn dug rock into something that lets you dig faster or further. No machine is a pure money printer that makes digging pointless.
2. **One new idea per tier.** A tier introduces one new mechanic (sorting, then refining, then power, then logistics) and reuses the rest.
3. **Raw ore always sells.** New processing multiplies value; it never makes raw selling a trap. A player who ignores factories can still finish the campaign, just slower.
4. **No maintenance chores.** Machines do not break randomly, need refuelling every minute, or decay. Problems come from the player's own layout (full storage, missing power, broken route) and are shown by the status beacons.
5. **Readable at a glance.** Every new machine uses the status language (operating, idle, full, obstructed, unpowered, disconnected) and shows its input and output on the machine body.
6. **Destruction-compatible.** Anything placed on a planet checks its footing like bores and arches do. Undermined machines stop and show the obstructed state. When a world breaks up, everything on it is salvaged to the station at a loss, as freight already does.
7. **Performance budget.** New machines reuse the fittings pattern: baked static meshes, shared materials, one status beacon, no per-machine `_process`. The simulation runs in the existing machinery clock.

## 2. Industrial progression

The chain the brief asks for, mapped to what exists today:

| Stage | Exists today | Proposed addition |
| --- | --- | --- |
| Excavation | Picks, powered drills, charges, Skimrunner cutter, automatic bores (shaft and open pit) | Mining drones (0.3), bore arrays (0.5) |
| Transportation | Belts, bends, splitters, mergers, filters, inlets, collectors, stockpiles | Vertical lifts, belt bridges, cargo pods on rails (0.2), orbital launcher (0.5) |
| Crushing | — | Jaw crusher (0.2) |
| Sorting | Assay filter gate | Wash plant, magnetic separator (0.2) |
| Refining | Workshop recipes turn ore into parts at the desk | Smelter, crystal kiln, refinery (0.2) |
| Components | Workshop: liners, servos, lenses, waveguides | Assembler (0.3) |
| Advanced assembly | — | Fabricator (0.3), research laboratory (0.4) |
| Interplanetary logistics | Shuttle carries cargo, freight salvage on breakup | Orbital cargo launcher, cargo tugs, station docks (0.5) |
| Megastructures | — | Core tap, orbital mass driver, shell lattice (0.6) |

### 2.1 Machines

Each machine is a placed kit like a stockpile today. Inputs and outputs are belt ports. "Value lift" is how much more the outputs sell for than the inputs when sold raw. It is the main reason the player builds the machine.

| Machine | Purpose | Inputs → outputs | Value lift | Why it helps the loop |
| --- | --- | --- | --- | --- |
| **Jaw crusher** | First processing step. Breaks bulk rock into gravel and frees trapped ore. | 4 basalt → 1 gravel + chance of 1 trace ore (iron/copper by world) | ×1.4 on basalt | Turns the cheapest, most plentiful material into something useful and teaches belts into a machine. |
| **Wash plant** | Rinses crushed ore. Raises grade. | 2 crushed ore + water ice → 2 washed concentrate | ×1.3 | Gives Rime's ice a reason to be carried to other worlds. |
| **Magnetic separator** | Splits a mixed belt by metal content. Needs no filter setup. | mixed belt → metal lane + non-metal lane | — | A friendly alternative to filter gates for new players. |
| **Smelter** | Turns metal concentrate into ingots. Needs heat (fuel or power). | 2 concentrate + 1 fuel → 1 ingot | ×1.8 | First real factory. Makes the Cinder/Obsidia heat theme matter. |
| **Crystal kiln** | Anneals crystals into optical blanks. | 3 crystal + 1 flux → 1 optical blank | ×2.0 | Crystal worlds get their own production line instead of only selling gems. |
| **Refinery** | Separates fluids and rare elements from amber, aether and brine. | amber/brine/aether → resin, salts, aether condensate | ×2.2 | Late-game chemistry, kept to three outputs. |
| **Foundry** | Casts large structural parts. | ingots + gravel → frames, plates, castings | ×1.6 | Feeds base building and megastructures. |
| **Assembler** | Builds components from two or three inputs. | parts → components | ×1.5 | Automates what the workshop desk does by hand today. |
| **Fabricator** | Builds advanced components and kits (bores, belts, drones). | components → kits | — | Closes the loop: the factory builds more factory. |
| **Automated warehouse** | Stockpile that accepts any item, sorts it internally and feeds outputs on request. | any → any | — | Removes filter spaghetti in late game. |
| **Vertical lift** | Moves freight straight up a shaft wall. | — | — | Lets open pits deliver from the bottom without long ramps. |
| **Mining drone bay** | Launches small drones that dig loose ore within 12 m and return it. | power → loose ore | — | Automates cleanup of spoil piles and hard-to-reach seams. |
| **Construction drone bay** | Drones build queued kits from storage. | kits → placed machines | — | Blueprint copying for large factories. |
| **Orbital cargo launcher** | Fires sealed cargo pods to the station or another world. | freight → orbit | — | Interplanetary logistics without flying every load. |
| **Cargo tug** | Automated shuttle between two docks. | — | — | Late-game trade routes. |
| **Research laboratory** | Converts samples and components into research points over time. | samples → research | — | A second research currency so tech is not only bought with credits. |

## 3. Energy

Goal: power is a **planning puzzle when you choose it**, never a timer you have to babysit. Early tools keep their own cells as today.

| Tier | Source | Output | Placement rule | Trade-off |
| --- | --- | --- | --- | --- |
| 0 | Tool cells (exists) | per tool | — | Recharge pause |
| 1 | **Portable battery** | 40 units stored | anywhere | Must be swapped or charged at the station |
| 1 | **Solar panel** | 4 at full sun | open sky | Night side and deep pits get nothing |
| 2 | **Wind turbine** | 2–6, worlds with atmosphere | ridges | Output falls as the atmosphere thins with excavation |
| 2 | **Geothermal tap** | 12 | must be drilled ≥ 8 m deep | Costs a bore shaft; strongest on Cinder and Obsidia |
| 3 | **Fission reactor** | 40 | anywhere | Needs fuel rods from refined thorium |
| 3 | **Wireless relay** | range 24 m | line of sight | Rock blocks it; digging can cut a grid |
| 4 | **Planetary grid** | links relays across a world | — | One outage map per world |
| 4 | **Orbital solar collector** | 60 beamed to a receiver | station research | Receiver must face the station |
| 5 | **Core tap** | 200 | at the core boundary | Speeds that world's breakup; best used on a world you are about to finish |

Rules that keep it light:

- Unpowered machines stop cleanly and show the unpowered beacon. They never lose cargo.
- Power is a simple budget per connected network, not a fluid simulation: sum of sources versus sum of demand, with batteries filling and draining.
- Bores keep their own recharge as today. Power only speeds them up (×1.5 when connected).
- Interesting choices come from geography: solar on the day side, geothermal in deep shafts, wind that weakens as you strip the planet, and the core tap that rewards finishing a world.

## 4. Resources, materials and components

The current game has twelve raw resources. This adds 20, chosen so each world has a signature and every resource has a job.

### 4.1 Raw resources (20)

Rarity: C common, U uncommon, R rare, E exotic. Depth is distance below the local surface.

| # | Resource | Where and how | Rarity | Main use |
| --- | --- | --- | --- | --- |
| 1 | Water ice | Rime surface, cave walls on outer worlds | C | Wash plant, coolant, propellant |
| 2 | Clay | Verdance and Canopy shallow beds | C | Ceramics, kiln bricks |
| 3 | Sulfur | Cinder fissures, glowing crust | U | Flux, explosives |
| 4 | Bauxite | Aurelia buried layers 4–10 m | U | Aluminium |
| 5 | Tin | Ferrum and Vesper veins 6–12 m | U | Solder, bronze |
| 6 | Lithium brine | Underground lakes (see 7.6) | U | Batteries |
| 7 | Graphite | Obsidia seams near glass | U | Electrodes, lubricant |
| 8 | Magnetite | Ferrum magnetic formations | C | Magnets, separator media |
| 9 | Silver | Aurelia ruins and deep veins | R | Contacts, optics |
| 10 | Platinum | Ferrum deep, 14 m+ | R | Catalysts |
| 11 | Thorium | Cinder and Obsidia deep, glows faintly | R | Reactor fuel |
| 12 | Opal | Verdance geodes | R | Optical blanks, decoration |
| 13 | Glowcap spores | Canopy cave fungus, harvested by pick | U | Bioluminescent dye, biopolymer |
| 14 | Fossil resin | Canopy and Verdance roots | U | Resin, amber substitute |
| 15 | Volcanic glass | Obsidia surface | C | Glass fibre, blades |
| 16 | Helium-3 | Gas giant platform (0.7) or Ilyra polar ice | E | Fusion research, orbital collector |
| 17 | Neutronium dust | Only at exposed cores before breakup | E | Megastructures, prestige |
| 18 | Starmetal | Comets and the rogue world (0.7) | E | Top-tier tools |
| 19 | Living crystal | Ilyra reef groves, regrows slowly | R | Research, resonance tools |
| 20 | Relic alloy | Ruins and derelicts only (not mined) | E | Blueprint unlocks |

### 4.2 Refined materials (15)

| Material | Made from | Machine | Used for |
| --- | --- | --- | --- |
| Gravel | basalt | Crusher | Foundry fill, concrete |
| Iron ingot | iron concentrate | Smelter | Frames, plates |
| Copper wire | copper concentrate | Smelter + drawing | Motors, coils |
| Aluminium | bauxite + power | Refinery | Light frames, drone hulls |
| Bronze | copper + tin | Smelter | Bearings, gears |
| Steel | iron + graphite | Smelter (hot) | Heavy frames |
| Silicon | quartz + graphite | Crystal kiln | Chips |
| Optical blank | rose quartz or opal + flux | Crystal kiln | Lenses |
| Glass fibre | volcanic glass | Crystal kiln | Data, light pipes |
| Ceramic | clay + heat | Crystal kiln | Insulators, kiln linings |
| Resin | amber or fossil resin | Refinery | Composites |
| Lithium salt | brine | Refinery | Batteries |
| Fuel rod | thorium + steel | Assembler | Reactor |
| Aether condensate | aether crystal | Refinery | Resonance tech |
| Starmetal ingot | starmetal | Foundry (reactor heat) | Endgame tools |

### 4.3 Advanced components (25)

Existing workshop parts (cutting liners, servos, cryoceramic lenses, nickel alloy, amber vessels, waveguides, capacitors) stay. These are new:

| Component | Recipe sketch | Used in |
| --- | --- | --- |
| Gear set | bronze ×2 | Crushers, lifts |
| Bearing race | bronze + steel | Belts tier 2, bores |
| Electric motor | copper wire ×2 + iron ingot | Most machines |
| Magnet core | magnetite ×3 + copper wire | Separator, generators |
| Circuit board | silicon + copper wire + resin | Drones, assemblers |
| Sensor head | optical blank + circuit board | Drones, survey |
| Battery cell | lithium salt + aluminium | Portable battery, drones |
| Solar cell | silicon ×2 + glass fibre | Solar panel |
| Turbine blade | aluminium + resin | Wind turbine |
| Heat exchanger | copper wire + ceramic + steel | Geothermal, smelter tier 2 |
| Pressure vessel | steel ×2 + ceramic | Refinery |
| Hydraulic ram | steel + resin + gear set | Bores tier 2, foundry |
| Drill crown | steel + platinum | Bore tier 3 |
| Plasma nozzle | ceramic + platinum + magnet core | Plasma tools |
| Light pipe | glass fibre ×2 | Lab, relay |
| Relay emitter | magnet core + optical blank + circuit | Wireless power |
| Drone hull | aluminium ×2 + resin | Drones |
| Control core | circuit ×2 + sensor head | Drone bays, fabricator |
| Fuel assembly | fuel rod ×4 + steel | Reactor |
| Cargo pod | aluminium ×3 + battery | Launcher |
| Mass driver coil | magnet core ×4 + copper wire ×4 | Launcher, megastructures |
| Resonance lattice | aether condensate + living crystal | Resonator tier 2 |
| Starmetal edge | starmetal ingot + drill crown | Final pick and drill |
| Relic interface | relic alloy + control core | Blueprint unlocks |
| Neutronium shell | neutronium dust ×10 + mass driver coil | Megastructures |

## 5. Recipes

Fifty new recipes. Machine shown in brackets; W is the workshop desk. Counts are per craft.

1. 4 basalt → 1 gravel + trace ore [Crusher]
2. 2 iron ore → 2 iron concentrate [Wash]
3. 2 copper ore → 2 copper concentrate [Wash]
4. 2 iron concentrate + 1 coal-equivalent fuel → 1 iron ingot [Smelter]
5. 2 copper concentrate → 2 copper wire [Smelter]
6. 2 bauxite + power → 1 aluminium [Refinery]
7. 1 copper wire + 1 tin → 1 bronze [Smelter]
8. 2 iron ingot + 1 graphite → 1 steel [Smelter]
9. 2 rose quartz + 1 graphite → 1 silicon [Kiln]
10. 1 rose quartz + 1 sulfur flux → 1 optical blank [Kiln]
11. 1 opal + 1 flux → 2 optical blank [Kiln]
12. 3 volcanic glass → 2 glass fibre [Kiln]
13. 3 clay → 2 ceramic [Kiln]
14. 2 amber → 3 resin [Refinery]
15. 2 fossil resin → 2 resin [Refinery]
16. 3 lithium brine → 1 lithium salt [Refinery]
17. 2 thorium + 1 steel → 1 fuel rod [Assembler]
18. 1 aether crystal → 2 aether condensate [Refinery]
19. 2 starmetal → 1 starmetal ingot [Foundry]
20. 2 bronze → 1 gear set [Assembler / W]
21. 1 bronze + 1 steel → 1 bearing race [Assembler]
22. 2 copper wire + 1 iron ingot → 1 electric motor [Assembler / W]
23. 3 magnetite + 1 copper wire → 1 magnet core [Assembler]
24. 1 silicon + 1 copper wire + 1 resin → 1 circuit board [Assembler]
25. 1 optical blank + 1 circuit board → 1 sensor head [Assembler]
26. 1 lithium salt + 1 aluminium → 1 battery cell [Assembler]
27. 2 silicon + 1 glass fibre → 1 solar cell [Assembler]
28. 1 aluminium + 1 resin → 1 turbine blade [Assembler]
29. 1 copper wire + 1 ceramic + 1 steel → 1 heat exchanger [Assembler]
30. 2 steel + 1 ceramic → 1 pressure vessel [Foundry]
31. 1 steel + 1 resin + 1 gear set → 1 hydraulic ram [Assembler]
32. 1 steel + 1 platinum → 1 drill crown [Foundry]
33. 1 ceramic + 1 platinum + 1 magnet core → 1 plasma nozzle [Fabricator]
34. 2 glass fibre → 1 light pipe [Assembler]
35. 1 magnet core + 1 optical blank + 1 circuit → 1 relay emitter [Fabricator]
36. 2 aluminium + 1 resin → 1 drone hull [Foundry]
37. 2 circuit board + 1 sensor head → 1 control core [Fabricator]
38. 4 fuel rod + 1 steel → 1 fuel assembly [Fabricator]
39. 3 aluminium + 1 battery cell → 1 cargo pod [Fabricator]
40. 4 magnet core + 4 copper wire → 1 mass driver coil [Fabricator]
41. 1 aether condensate + 1 living crystal → 1 resonance lattice [Fabricator]
42. 1 starmetal ingot + 1 drill crown → 1 starmetal edge [Fabricator]
43. 1 relic alloy + 1 control core → 1 relic interface [Fabricator]
44. 10 neutronium dust + 1 mass driver coil → 1 neutronium shell [Fabricator]
45. 4 battery cell + 2 steel → portable battery kit [W]
46. 6 solar cell + 2 aluminium → solar panel kit [W]
47. 3 turbine blade + 1 electric motor + 1 steel → wind turbine kit [W]
48. 2 heat exchanger + 1 hydraulic ram + 1 pressure vessel → geothermal tap kit [W]
49. 1 drone hull + 1 control core + 1 battery cell → mining drone [Fabricator]
50. 4 cargo pod + 2 mass driver coil + 1 control core → orbital launcher kit [Fabricator]

Kits for each machine in section 2 use the same parts and are listed with their research in section 6.

## 6. Research

Forty upgrades, grouped in four new disciplines plus extensions to existing ones. Each states its effect in words a new player can read on the research screen, following the current field-guide rule: what it does, why it helps, current → next value, cost, prerequisites.

### Processing (new discipline, 0.2)
1. **Jaw crusher** — unlocks the crusher. Basalt becomes gravel worth 1.4× more.
2. **Wash plant** — unlocks washing. +30% sale value of washed concentrate.
3. **Magnetic separation** — unlocks the separator.
4. **Smelting** — unlocks the smelter and ingots.
5. **Hot blast** — smelters run 40% faster with a heat exchanger fitted.
6. **Crystal kiln** — unlocks kiln products.
7. **Annealing schedule** — kiln yields +1 optical blank every fourth batch.
8. **Refinery** — unlocks resin, salts and condensate.
9. **Fractional columns** — refinery outputs +25%.
10. **Assembler** — unlocks automated component assembly.
11. **Fabricator** — unlocks kits from components.
12. **Bulk recipes** — machines take double batches when both inputs are queued.

### Power (new discipline, 0.3)
13. **Field batteries** — portable battery kits.
14. **Photovoltaics** — solar panels.
15. **Tracking mounts** — solar panels follow the sun, +35% average.
16. **Wind power** — turbines.
17. **Geothermal tapping** — geothermal kits.
18. **Thermal storage** — geothermal taps keep running 60 s after power demand drops.
19. **Wireless relays** — 24 m relays.
20. **Grid synchronisation** — relays link a whole world into one network.
21. **Fission** — reactor kits.
22. **Orbital collectors** — beamed station power.

### Automation (new discipline, 0.3–0.5)
23. **Vertical lifts** — freight lifts up to 12 m.
24. **Belt bridges** — belts cross without junctions.
25. **Mining drones** — drone bays.
26. **Drone swarms** — +2 drones per bay.
27. **Construction drones** — queued kits build themselves.
28. **Blueprint copying** — copy and paste a selected area.
29. **Automated warehouse** — any-item storage with requests.
30. **Cargo launcher** — orbital pods.
31. **Cargo tugs** — automated docks between worlds.
32. **Trade ledger** — sell from any connected warehouse at station prices.

### Expedition science (new discipline, 0.4)
33. **Xenoarchaeology** — ruins show on the chart within 60 m.
34. **Fossil preparation** — fossils sell to the collection and add research points.
35. **Deep sonar** — the cross-section marks underground lakes and chambers.
36. **Signal triangulation** — distress beacons point to derelicts.
37. **Anomaly containment** — anomalies can be carried back to the station lab.

### Extensions to existing branches
38. **Bore hydraulics** (Excavation) — bores with hydraulic rams cut 30% faster.
39. **Drill crowns** (Mining tools) — bore tier 3 visual and +1 pocket per pass.
40. **Starmetal edge** (Mining tools) — final hand tool tier. Cuts any material at full speed.

## 7. Exploration and discovery

Exploration rewards are **things you cannot buy**: blueprints, cosmetic unlocks, research points, collection entries and lore. They are placed procedurally inside the existing density volume so they are still fully destructible.

| Feature | What the player finds | Reward | Placement |
| --- | --- | --- | --- |
| 7.1 Abandoned mining facilities | A half-buried rig, rusted belts, a locked terminal | Blueprint for a variant machine (e.g. twin-head bore), salvage | 1 per world, 6–14 m deep |
| 7.2 Ancient alien ruins | Carved chambers on Aurelia and Ilyra with glowing glyph panels | Relic alloy, lore pages, a cosmetic suit trim | Aurelia ×3, Ilyra ×4 |
| 7.3 Hidden ecosystems | Canopy and Verdance caves with glowcap fungus and harmless drifting fauna | Glowcap spores, photo mode entries | Large caverns |
| 7.4 Fossils | Embedded skeletons revealed by digging, shown in the cross-section after Deep sonar | Collection entries, research points | Sedimentary worlds |
| 7.5 Rare formations | Geode cathedrals, singing crystal columns, magnetic arches on Ferrum | Big one-off ore haul, achievement | 1–2 per world |
| 7.6 Underground lakes | Still brine pools that reflect the headlamp | Lithium brine; a pump kit drains them | Rime, Verdance, Ilyra |
| 7.7 Environmental events | Dust storms on Vesper and Aurelia, ice storms on Rime, ash falls on Cinder, electrical storms on Obsidia | Temporary bonuses (charged air speeds drills) and visibility challenges | Timed, telegraphed |
| 7.8 Distress signals | A beacon on the chart that leads to a derelict | Cargo, a crew log, a rare component | After Signal triangulation |
| 7.9 Derelict spacecraft | Wrecks in orbit or crashed in craters, cut open with tools | Relic alloy, ship parts for shuttle cosmetics | 4 in the system |
| 7.10 Secret moons | Small moons that appear only when their parent world is under 40% intact | Exotic ore pockets | Cinder, Ferrum |
| 7.11 Asteroid field | A belt between Aurelia and Ferrum for shuttle mining | Starmetal traces | 0.7 |
| 7.12 Anomalies | Floating stones, inverted gravity pockets, light that bends | Research points, achievements | Rare, Ilyra-heavy |
| 7.13 Environmental puzzles | Ruin doors opened by routing a belt of the right mineral or powering three pylons | Blueprints | With ruins |
| 7.14 Technology blueprints | Physical data slates found in all of the above | Unlock variant machines and cosmetic skins | — |

## 8. New celestial bodies

A post-campaign expansion (0.7). Each body has one new rule.

| Body | Signature mechanic | Production opportunity | Challenge |
| --- | --- | --- | --- |
| Binary worlds | Two small worlds orbit each other; gravity flips at the midpoint | A belt bridge between them | Machines must handle a changing up vector |
| Hollow planet | Thin crust over a huge open interior lit by an inner sun | Interior surface farms of living crystal | Dig too much and the shell collapses |
| Ocean world | Liquid layer over the rock | Brine, water ice, pumps | Machines need floats; digging floods shafts |
| Gas giant platform | No ground; a floating rig in the clouds | Helium-3 scoops | Storms, platform drift |
| Rogue planet | No star; everything is dark | Starmetal, thorium | Power only from reactors and geothermal |
| Fragmented moon | Already broken into floating chunks | Easy exotic ore, fast cuts | Low gravity, chunks drift apart |
| Artificial planet | A constructed world with machine layers | Relic alloy, intact factories | Security systems guard the core |
| Asteroid belt | Many tiny bodies | Starmetal, quick shuttle hops | Navigation, small cargo per rock |
| Comet | Visits periodically on a long orbit | Volatile ices and starmetal | Leaves after a set time |

## 9. Endgame and replayability

### 9.1 What breaking Ilyra unlocks

Breaking Ilyra ends the campaign as today, then opens **the Expedition Ledger**:

- The player keeps **permanent discoveries**: research marked "permanent" (about one in five), collection entries, blueprints and cosmetics.
- They choose the next **expedition**: a new seeded system with a modifier set and a reward multiplier.
- The station carries over as a home that can be redecorated.

### 9.2 Systems

| System | Summary |
| --- | --- |
| Prestige expeditions | New seeded systems with 5–11 worlds. Reward: Ledger stars that buy permanent perks (starting credits, a free bore, a faster shuttle). |
| Procedural systems | Layout, palette, orbit and resource mix from a seed. The nine-world campaign stays the authored first run. |
| Challenge modifiers | Low gravity, no charges, double hardness, only belts, one world at a time. Each raises the Ledger reward. |
| Industrial milestones | Deliver 10k, 100k and 1M units. Each unlocks a cosmetic and a statistic page. |
| Achievements | Around 60, mapped to Steam later. |
| Cosmetics | Suit trims, tool skins, station decor, beacon colour themes (accessibility-safe). |
| Megastructures | Core tap, orbital mass driver, shell lattice. Built from neutronium shells. They count as a world's "finale" alternative: complete one to break a world faster. |
| Interplanetary trade network | Tugs and launchers move goods between worlds. Each world has demand that shifts slowly. |
| Endless excavation | One very large world, no campaign, leaderboards for depth and volume. |
| Creative mode | All kits, no costs, terrain sculpting. Separate save type. |
| Speedrun challenges | Fixed seed, timer, split for each breakup. |
| Factory statistics | Throughput per line, idle time, bottleneck finder that highlights the full or obstructed beacon. |

## 10. Roadmap 0.1 to 1.0

Milestones can move after playtesting. Owner: **C** Claude (art, animation, UI, content design), **X** Codex (systems, simulation, saves, balance, release), **C+X** both.

| Version | Theme | Headline content | Owner split |
| --- | --- | --- | --- |
| **EA 0.1** | Visual quality, stability, onboarding | This overhaul (mining feel, Vesper benchmark, status beacons, presets), then the same pass on the other eight worlds; first-hour onboarding test | C visuals, X stability |
| **0.2** | Industrial expansion | Crusher, wash plant, separator, smelter, kiln, vertical lift, belt bridge; Processing research 1–9; 8 new raw resources | X machines, C models and recipes |
| **0.3** | Power and automation | Batteries, solar, wind, geothermal, relays; assembler, fabricator; mining drones; Power research | X simulation, C visuals |
| **0.4** | Exploration and discoveries | Facilities, ruins, fossils, lakes, events, distress signals, derelicts; Expedition science research | C content and layouts, X placement and saves |
| **0.5** | Interplanetary logistics | Orbital launcher, tugs, warehouses, trade ledger | X |
| **0.6** | Endgame and prestige | Ilyra unlocks the Ledger; permanent discoveries; megastructures | C+X |
| **0.7** | New celestial bodies | Binary pair, hollow world, ocean world, asteroid belt, comet | C worlds, X physics |
| **0.8** | Customisation | Station decor, cosmetics, creative mode | C |
| **0.9** | Balance and optimisation | Economy pass, performance on minimum hardware, controller support | X |
| **1.0** | Commercial release | Achievements, localisation, trailer, final polish | C+X |

## 11. Feature register

Complexity, effort and performance use S/M/L. Priority: P1 must, P2 should, P3 could.

| Feature | Version | Gameplay purpose | Player benefit | Complexity | Dependencies | Perf impact | Assets | Effort | Priority | Interacts with | Owner |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Visual pass on remaining 8 worlds | 0.1 | Distinct destinations | Worlds worth visiting | M | This PR's dressing and break profiles | S | Rubble palettes, landmark meshes, weather tints | M | P1 | Terrain, flora | C |
| Voxel rock arches and overhangs | 0.1 | Landmarks that are mineable | Arches you can cut through | M | body.gd density | S | none | M | P2 | Terrain, survey | X |
| First-hour onboarding pass | 0.1 | Retention | Knows what to do next | M | First Shift guide | none | UI | M | P1 | Contracts | C+X |
| Jaw crusher | 0.2 | Teaches processing | Basalt is worth hauling | S | Fittings pattern | S | Model, animation | S | P1 | Belts, filters | X/C |
| Wash plant | 0.2 | Ice has a use | Higher grade | S | Crusher | S | Model | S | P2 | Rime trade | X/C |
| Smelter | 0.2 | First factory goal | Big value lift | M | Wash | S | Model, glow | M | P1 | Power (optional) | X/C |
| Crystal kiln | 0.2 | Crystal line | Crystal worlds matter | M | — | S | Model | M | P2 | Research | X/C |
| Vertical lift | 0.2 | Deep pits deliver | Less ramp building | M | Belt rail | S | Model | M | P1 | Open-pit bores | X |
| Batteries and solar | 0.3 | Optional power | Faster machines | M | Network budget | S | Models | M | P1 | All machines | X/C |
| Geothermal tap | 0.3 | Dig for power | Uses bore skills | M | Bores | S | Model | M | P2 | Bores | X/C |
| Assembler / fabricator | 0.3 | Automate desk | Factory builds factory | L | Recipes | M | Models | L | P1 | Workshop | X |
| Mining drones | 0.3 | Clean spoil | Less walking | L | Pathing on spheres | M | Drone model | L | P2 | Spoil piles | X/C |
| Ruins and facilities | 0.4 | Exploration | Blueprints and lore | L | Density stamps | S | Kit-bash set | L | P1 | Survey, chart | C/X |
| Environmental events | 0.4 | Variety | Memorable moments | M | Weather in rig | M | Particles, audio | M | P2 | Lighting | C |
| Underground lakes | 0.4 | Discovery | Brine | M | Water shader | M | Shader | M | P3 | Refinery | C/X |
| Orbital launcher | 0.5 | Logistics | No hand-hauling | L | Freight serialisation | S | Model, VFX | L | P1 | Station | X/C |
| Trade ledger | 0.5 | Economy depth | Remote selling | M | Warehouses | none | UI | M | P2 | Market | X |
| Expedition Ledger / prestige | 0.6 | Replay | Reason to start again | L | Save format | none | UI | L | P1 | Research | X/C |
| Megastructures | 0.6 | Spectacle | Huge goals | L | Neutronium | M | Models, cinematics | L | P2 | Breakup | C/X |
| New bodies | 0.7 | Novelty | New rules | L each | Physics per body | M | World art | L | P2 | Everything | C/X |
| Creative mode | 0.8 | Sandbox | Build freely | M | Kit catalogue | — | UI | M | P3 | Saves | X |
| Controller support | 0.9 | Reach | Couch play | M | UI focus | none | Glyphs | M | P2 | UI | C/X |

## 12. Open questions for Josh

1. Should processing machines need power from day one, or only run faster with it? (Recommendation: faster with it.)
2. How many new raw resources should arrive in 0.2? (Recommendation: eight, two per inner world, then the rest with 0.4 and 0.7.)
3. Should prestige reset research? (Recommendation: keep about one fifth as permanent, reset the rest.)
4. Is a creative mode wanted at all? It is cheap but splits the save list.
