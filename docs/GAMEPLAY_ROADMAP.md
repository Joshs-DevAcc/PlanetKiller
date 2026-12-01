# Planet Killer gameplay roadmap

## What you can play today

You start with a rusty pickaxe and a 40 m³ backpack. Deeper layers introduce better ore, caves and monsters. You can sell a load, keep materials for crafting, build a base, buy a drill and use a jetpack to get back up a shaft. Excavations survive a reload. The current world is an 80 × 96 × 80 m volume with a protected base and core. Reaching the core is a goal. Breaking it and winning are proposed additions.

The first piece of the endgame survey is playable now. Press **M** to see a vertical
slice of the current terrain, browse neighboring sections, and check the mineable
volume remaining. Recorded cuts are highlighted. A new planet also tracks the
percentage cleared from its starting volume.

## The opening 15 minutes

These are targets for a first-time playtest. Time real players before setting prices or promising a campaign length.

- **Minutes 0–3.** From spawn, the player spots a rusty seam beside the assay station. One pick strike knocks off chips. A second exposes a bright face that continues into the bank. When the player sells the first load, the shop shows how much more they need for the $80 iron pick. They can see a reason to follow the seam.
- **Minutes 3–8.** The seam leads to a slanted rock shelf. Two narrow feet carry its weight. Strike the shelf and hear a hollow clank. Cut the first foot and grit falls from the second. The player can step clear, cut again and watch daylight reach a pocket behind the shelf.
- **Minutes 8–15.** The player mines the iron inside, sells or keeps a load, and chooses a first substantial upgrade. A wider bite strips the seam faster. A larger pack brings more of it home. On the return trip, the fallen shelf and the cut faces make the site recognizable.

## A three-act campaign

**Act I · Learn to read the ground.** Give stone, ore and hollow rock distinct responses to the same pick. A listening spike returns a rough bearing to a cavity when driven into a wall. A seam splitter peels a short run of connected ore, rewarding players who uncover its direction. Early contracts can ask for a particular discovery, such as exposing daylight in a cave, alongside the existing purchase goals.

**Act II · Build a working quarry.** Give the drill tank a cutter that opens a passage wide enough for a hauler. Let players mark a stockpile, then watch a robot collect loose spoil while they explore. The first factory could sift common spoil for traces of ore. Base recall is already free, and the mine beacon can take players back underground. Hauling should pay for itself through work done while the player is elsewhere. A full backpack currently stops digging. Offer a deliberate “clear passage” mode that discards spoil, previews what will be lost and grants no sale proceeds.

**Act III · Take the planet apart.** Reaching the core reveals three fracture sites around it. Players can bore a route with the tank, hollow a chamber from below, or strip overburden from the ship. A cross-section records how much of the originally mineable terrain remains. Protect the base as an evacuation platform. Once the three sites are exposed, board the ship and choose when to break the core. Show exactly how much rock the final breakup will clear. Finish with a view of the player's scarred quarry coming apart and a summary of what they mined versus what the breakup consumed. This gives the finite map a finish before you commit to a spherical world.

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
