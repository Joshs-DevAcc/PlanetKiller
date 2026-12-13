# Planet Killer gameplay roadmap

## Living Worlds preview

- Test a fresh expedition and compare the landing, cave route, journal and first salvage with the [playtest checklist](LIVING_WORLDS.md). An existing save retains its terrain.
- Compare the five-seed campaigns with the progression baseline. Keep the 50% flight threshold and look for automation stalls at ruins. Check the physical cut, ore carry, hopper and terrain after a mid-pass reload.
- Next, measure exploration and mining separately with players. Test a visible industrial district on slower hardware and compare discovery rates across presets. Keep 0.50 m cells experimental until generation and collision rebuilds fit the frame budget.

## Progression playtest after 0.1.0-rc.1

- Start on Vesper. Check that the first sale and powered tools still work. Inspect a level-locked skill for current XP. Land on Rime and confirm the first visit gives 258 XP once.
- At **Market → Buy supplies**, compare the pack and hopper preview for **Freight expansion** with an operating auto-bore. Rank one costs 4,000 cr before discounts. Revisit a world, resume a manual save and check the rank and balance stay put.
- Compare a full run with and without the optional ranks. Record sales, credits spent, and when new research becomes available. Ask playtesters whether they prefer freight to gear or additional rigs and whether they can identify the next unlock.
- Run `godot --headless --fixed-fps 60 --path . -s res://tests/campaign_run.gd -- 15731` after import. Repeat with `--invest` and with `--drills --invest`. The bot prioritizes its research route and retains a 2,000 cr reserve when buying freight. The investment check requires all nine ranks after the final reload on these test routes. Normal play has no purchase requirement.

## Early Access candidate

The [release test report](STEAM_EARLY_ACCESS.md) covers five campaign seeds and a second route using picks and powered drills alone. Recheck the atlas, restored progress and all nine breakups before shipping a change to world generation or progression. Keep the automated hour of mixed freight, the 24-rig fleet and the four conveyor-trial mining paths as separate load tests.

Next, measure time to first sale, first conveyor delivery and first landing on Rime with new players. Repeat a late campaign on lower-end hardware with the factory visible. Test upgrades through an installed private Steam branch before a public launch.

## Fieldworks release playtest

1. Cycle the title planets, then start **New expedition**. Check the station route to Vesper and the progress needed for Rime. Open **Star chart** and confirm a locked world shows its requirement.
2. Deploy to Vesper. Tap **N** twice. Press **M**, choose **Cross-section** and right-click a coloured seam. Close the chart and follow the diamond. Save with **F5**, reload, then mine the marked rock. Its marker should disappear and the live section should show the new cut.
3. Watch the sharp tip of each pick as it lands. Change tools mid-swing and confirm the cancelled hit leaves the rock intact. Pause during a planted charge and resume to check its timing.
4. Open **Tab** and try **Ready** and search. Check that the grapple, base pieces and supply items are available alongside the original progression. Start **New conveyor trial** to test a working line in its own save.

## Crownworld expedition playtest

Start **New expedition** and open **Star chart** from the station. Ilyra is the largest world at the center. Inspect an outer world for its orbital period. Fly an approach to Rime after clearing half of Vesper, land, and come back to the same factory after a save and reload. The eight worlds keep moving while the chart is open.

On Vesper, compare the survey and alloy picks against the same face. Follow the point during wind-up, contact and withdrawal. For a powered auger, obtain the alloy pick, reach level 3, research **Powered spindles** for 220 credits, and fabricate two cutting liners. The auger also costs 10 iron, 8 copper and 4 rose quartz. The wider bore drill opens at level 4 after the auger.

Research **Spoil ejector** at level 5 for 480 credits. Fill the pack and cut again with a powered tool. Free some room, then right-click the pile. Repeat at a full automatic bore and watch its discharge. Check that a partial collection leaves the remaining ore at the worksite across a reload.

## Fieldworks industry playtest

Equip a bore with **8**. Its default **Open pit** sweeps concentric benches around a spiral access ramp. Before placement, the rim shows which side of the machine will be excavated. **R** cycles to the straight, zigzag and spiral shaft modes. Sweep boom research increases the width of newly placed pits.

Fieldworks is the selected art direction. **New conveyor trial** starts a separate expedition with a working line on Vesper. Watch one load from the bore to the bin, test a right-hand bend, load hand-mined ore at the intake, then open a stockpile while a delivery is approaching. Check whether a new player can explain the difference between faster bearings and a higher dispatch rate. The two original art editions remain available in the [Visual Lab](visual-lab/PLAYTEST.md).

On the Vesper trial’s starting patch, using the same bore, intake and belt line, the straight route delivered 56 mineral units, zigzag delivered 123 and spiral delivered 140. The stockpile held 96. Collecting its contents allowed the wider routes to finish delivery. These figures are specific to this patch and seed.

## Solar Frontier expedition

The first choice happens at home. A pilot can deploy to Vesper or put down a floor in the orbital station. The next destination, Rime, unlocks when mining removes half of Vesper's original material. Charges, hand tools, the Skimrunner and automatic bores all contribute. The same threshold applies along the route through the nine worlds to Ilyra. Each fresh save generates a different layout and geology.

The Skimrunner is a level-3 investment. Its starting cutter is weaker than the pick and its starting speed is below walking speed. A player can invest in lift and speed for broken ground, or in cut radius and spoil discharge for sustained excavation. The branches meet at the Resonance array. Only the shuttle handles station visits and interplanetary flight.

Claim the atlas after visiting and sampling all nine worlds and finding a prism. From the shuttle, confirm breakup of each exposed core. The station and its editable workshop bays survive. Start another expedition at any time. The library keeps each voyage and its manual save points together.

A starter bore holds 16 units and cycles every 3.6 seconds. Research can improve its motor, battery, cutting head and hopper. **B** opens the construction palette. Equip a fabricated kit, aim at rock or an existing socket, rotate with **R**, then click to place. Stairs rise one story and accept a landing at their upper end. Mining away a foundation removes any pieces it supports.

For a first freight line, research **Freight connections** and fabricate **First conveyor line** for 16 stone, 10 iron and 6 copper. It supplies a bore, intake, four belts and a stockpile. Press **8** to place the bore. In **B → Industry**, choose the intake and aim at its discharge. Aim a belt near an open socket. **R** cycles automatic fitting, right, left and straight. The placement ghost shows the shape and travel direction. Amber rings identify the sockets that will join. You can also point a belt at the bore itself, or place the bore against a belt you already laid. Fitting that joint uses one intake kit, which comes back when you reclaim the belt. Snap the stockpile to the final output.

A starter line dispatches two units per second at 2.8 m/s. Bearings speed up an individual load. Overdrive also increases how many units the line accepts each second. Splitters alternate between available branches, mergers share their output and filters pass the selected mineral. Right-click an intake to load up to 16 units from the backpack, highest-value accepted mineral first. Incoming loads reserve storage. A broken line returns mined ore to its source where it fits. Right-click a local intake or stockpile to recover overflow and cargo from lost machinery. Existing pipe sections and spare pipe kits each become a belt.

A charging pedestal refills the suit and equipped tools. After researching phase transit, visit a second planet by shuttle and install a phase pad at each base. Right-click either pad to choose the destination. An obstructed landing blocks the trip, and a destroyed pad drops off the destination list.

## Finishing pass playtest

Press **Escape** in play: the pause page should stop the clock, and Settings changes (fullscreen, field of view, music) should survive a restart. Bore under 3 m or more of rock on Vesper and meet the cave fauna. Check that the reticle rings a creature before **Q** fires, that a mite behind a wall or closed door cannot bite, and that creatures leave within about 2 s of stepping under open sky. Let the suit fail once and read the recovery notice. Listen for the deep-cave music to start and stop without flapping at a cave mouth, and for the field music to carry on while the skill tree is open in the field. Fracture the last core, skip one cinematic with **Escape** (the rumble should fade), and read the **Expedition complete** summary, then reopen it from **Expedition record** in the chart.

## Expansion checklist and playtest notes

- [x] Add independent active expeditions, legacy imports, browsable previews, checkpoints and confirmed deletion.
- [x] Balance sustained equipment audio, add category controls, stabilize the skimmer and give the jetpack directional thrust and braking.
- [x] Connect eleven research branches to field equipment, cargo, vehicle storage, energy, fabrication and base services.
- [x] Build stacked bases, working freight networks and two-ended interplanetary travel. Cover congestion, terrain loss and saved installations.
- [x] Give specialists six optional commissions. Deliver ore over a real freight line, work with different cutter profiles, complete a return trip between pads and unlock rewards for outer-world fieldwork.
- [x] Append four worlds with regional ore and terrain-backed vegetation. Preserve the original five worlds' IDs and density generation on old seeds.
- [ ] Measure time to each milestone with first-time players over complete campaigns. The dozens-of-hours target needs long-session playtests.

On the earlier stationary layout of seed 32918, opening Rime took 6,942 removed solid samples. Opening Ilyra took 98,726 across the preceding worlds. Sixteen cuts on fresh faces averaged roughly 10 samples with the pick, 58 with the industrial drill and 108 with plasma. Record travel, prospecting, selling and building time separately when tuning the campaign.

### Verification

The Windows builds of Godot 4.3 and 4.7.2 each passed 584 headless smoke checks. A separate process-restart test saved a working line with two units on the belt and four in the bore, then received all six after reopening the expedition on each engine. The Workshop and research inspectors were also exercised at 960×540 and 1280×720.

The logistics scale check runs eight 40-belt lines and compares delivered stock with actual source debits. The trial also checks individual moving loads, saturation, filters, broken lines, manual loading and interrupted saves.

## Features to develop after this expedition

- **A hanging iron shelf on Vesper.** Let players identify two load-bearing feet, cut them in either order and watch the shelf fall into an open chamber. The exposed seam gives a reason to plan a cut. Start with one authored shelf and verify a save made while it is falling.
- **Freight routes and an orbital foundry.** Give the hovercraft a cargo socket, let players mark a pickup bay, and have a hauler deliver mined material to a real stockpile. A refinery could turn low-value basalt into window glass while the pilot drills on Rime. Show input, output and storage limits on the machine.
- **A different mining problem on each world.** On Rime, tether ice slabs before cutting them free in weak gravity. On Cinder, scan for a cooling vent and park the hovercraft inside its shadow before starting a long bore. Telegraph the hazard with blue fractures or glowing vents.
- **Salvage after breakup.** Fly through the debris to tow a rare core fragment home. Make a heavier fragment harder to brake with. Let the player mount their best specimen at their next base alongside a record of the old planet.
- **Expedition prestige with a meaningful choice.** Let a returning pilot keep one tool schematic, one specimen or one surveyed landing coordinate. Pair the choice with a new body modifier and a different starting route.
- **A second ship class with a job.** A gantry barge could deploy a surface drill from orbit and lift a loaded rover. Give it a third-person approach camera and a timed cooling cycle so the light shuttle continues to be the better scouting craft.

A first-time pilot is walked through one loop by the optional **First Shift** guide: deploy, mine 8 ore, claim the first contract, spend the earnings on a skill or a recipe, and fly the shuttle home. Docking ends the shift with the Skimrunner's live shortfall as the next goal. Press H to hide it; the handbook (F1) brings it back.

For the first human playtest, watch whether a new player can identify the deploy button, return to their station, and explain which node will improve the Skimrunner. Time the first vehicle purchase and the 50% Vesper permit across several seeds. Use those observations to tune the unlock cost and pace.

## Original quarry campaign

You start with a rusty pickaxe and a 40 m³ backpack on a planet about 44 m across. Walk around to choose a landing site for a new shaft, or dig inward from the north base. Quartz is shallow, amethyst appears farther in, and heliodor rewards a trip toward the protected core. Seed 1337 starts with 42,655.5 m³ of mineable material. Reaching the core region is a goal. A core-break sequence and win screen are future work.

Press **N** to toggle the live survey while mining. Press **M** on foot to orbit the globe, zoom in on a cut, or browse a cross-section and check how much terrain remains.
The survey highlights hand-tool cuts, veins extracted with the Seam Splitter, and Drill Tank tunnels, including cuts made in clear passage mode.
New planets also track the percentage cleared. Worlds saved before the survey begin recording cuts with the next dig.

## The opening 15 minutes

These are targets for a first-time playtest. Time real players before setting prices or promising a campaign length.

- **Minutes 0–3.** From spawn, the player spots a rusty seam beside the assay station. One pick strike knocks off chips. A second exposes a bright face that continues into the bank. When the player sells the first load, the shop shows how much more they need for the $80 iron pick. They can see a reason to follow the seam.
- **Minutes 3–8.** The seam leads to a slanted rock shelf. Two narrow feet carry its weight. Strike the shelf and hear a hollow clank. Cut the first foot and grit falls from the second. The player can step clear, cut again and watch daylight reach a pocket behind the shelf.
- **Minutes 8–15.** The player mines the iron inside, sells or keeps a load, and chooses a first substantial upgrade. A wider bite strips the seam faster. A larger pack brings more of it home. On the return trip, the fallen shelf and the cut faces make the site recognizable.

## A three-act campaign

**Act I · Learn to read the ground.** The Listening Spike marks nearby natural caves, and its upgraded models locate ore. The Seam Splitter already follows a vein, and the board offers contracts for cave exploration and splitting ore. Give stone, ore and hollow rock distinct responses to the same pick. A new contract could ask the player to open a natural cave to daylight.

**Act II · Build a working quarry.** The Drill Tank can already discard spoil to keep boring with a full hopper. Add a preview of what the next cut would discard. The Hauler Bot already ferries backpack loads to base. Give it a marked stockpile to service while the player explores. A first factory could sift common spoil from that stockpile for traces of ore.

**Act III · Take the planet apart.** Reaching the core could reveal three fracture sites around it. Players could bore a route with the tank, hollow a chamber from below, or strip overburden from the proposed ship. Use the live survey to mark each fracture as it is exposed and show how much rock the final breakup would clear. The north base can serve as the evacuation platform. Finish with a view of the player's own planet coming apart and a summary of what they mined versus what the breakup consumed.

## Give the next planet a different problem

Let the player carry one blueprint, one mineral specimen and a cutaway of the world they finished. On a low-gravity moon, loose slabs hang in the air long enough to reel them into a collector. On a brittle shell world, the same cut can open a shortcut or drop the ledge carrying your machines. A living reef world could grow bridges toward work lamps. Each gives familiar tools a new use. A planet selector could preview one rule and show a sample rock before the player commits.

## First build prompt for Claude

> Build one repeatable rock-shelf breakthrough in stock Godot 4.3. Use typed GDScript and the existing single-player mining path. Put a small authored shelf across a shallow side pocket. Anchor it to two named points in mineable rock. Verify both points start solid and that clearing the shelf will actually reveal the pocket. Add one visual or sound cue when the first support gives way.
>
> On a successful terrain dig near the shelf, check the affected support points against the resulting terrain density. Release the shelf only after both supports have been mined away. Represent it as one rigid body with a simple convex collider, cap the encounter at one active body, then settle or retire it clear of the passage. The ore behind the shelf is the reward. Only ordinary mining credits it to the backpack. The shelf and its debris pay nothing.
>
> Give the encounter a stable ID. Persist its released state, reconcile partial support removal against the loaded terrain, and restore a released shelf in its finished pose even after a mid-fall save. Old saves must open safely and a new planet must reset the encounter. Test an unrelated dig, each support in turn, reloads before and after release, and starting over in a temporary save location. Run the existing smoke suite. Keep the prototype local to this encounter.

## Watch three things in playtests

1. Can a new player point to the remaining support after cutting the first, without a marker telling them where to hit?
2. After the shelf falls, do they step into the pocket to inspect what they uncovered?
3. After their second sale, can they explain which upgrade they want and what it will let them do on the next trip?
