# Field guide inspector

## Living Worlds

Choose **New expedition** in the preview. Approach a herd in clear view or walk up to a fossil, crystal fan or ruin. Open **M → Journal** to see the places and animals you have found. The selected world appears first. Coordinates are relative to the centre of that planet.

Right-click any standing ruin module on foot. The first recovery adds two deck panels, a belt and the **Field shelter** blueprint. Future ruins each provide another set of salvage. The journal can turn three stone and two iron from your backpack into two decks, one wall and a window. Finding a fossil gives the journal amber trim. All discoveries are optional. Collect the archive before mining its foundations.


The Workshop, Market and research tree each explain the selected entry in a panel beside the list. Click a row, or move focus to its action button, and the panel shows:

- what the item changes
- how and when to use it
- a worked example with live numbers
- the current value and the value after the purchase, for every stat that changes
- costs, with what you carry against what you need
- requirements, and what the item unlocks or leads to

![Workshop inspector at 1280×720](field-guide/workshop-tool-1280.png)

The research tree keeps its purchase button above the facts so it stays in view at 960×540.

![Research inspector at 960×540](field-guide/research-960.png)

[Belt at 960×540](field-guide/workshop-belt-960.png) · [Bore stock at 1280×720](field-guide/market-bore-1280.png) · [Ore lot at 960×540](field-guide/market-ore-960.png) · [Research at 1280×720](field-guide/research-1280.png)

The build palette opens the guide for each kit. At a field workbench, the cost display includes material available in nearby stockpiles.

[First conveyor line recipe and placement guide](fieldworks-industry/first-line-workshop.png) · [Precision belt bearings before and after research](fieldworks-industry/belt-bearings-research.png)

## Finding a seam

Press **N** on the surface to toggle the survey. The copper dot shows your position. Ahead is to the right. The white line follows your aim. Dark gaps show open space, and the gold ring marks the inner four metres.

Open **M** and choose **Cross-section** on a world. Drag to turn the slice and scroll to zoom. Hover over solid rock to read its mineral, price and distance from the core. Right-click to mark one site per planet. Close the chart and follow the diamond. Mine the rock to clear the marker or use **Clear dig site**. Your marks stay with the expedition.

## First powered drill

On Vesper, fabricate the alloy pick and research **Carbide edge**. At level 3, **Powered spindles** costs 220 credits and opens two recipes. Fabricate one pair of cutting liners, then use both liners with 10 iron, 8 copper and 4 rose quartz to build the **Powered auger**. The wider **Bore drill** follows at level 4.

At level 5, **Spoil ejector** costs 480 credits in the Mining Tools branch. It keeps a powered drill working when your pack fills. Automatic bores use the same upgrade when their hopper fills. The most valuable fragments fill the remaining space first. Excess ore forms a pile near your feet or beside the rig. Sell or unload your cargo, then aim at the pile and right-click to collect it. The pile stays with the expedition when you leave.

## Where the numbers come from

`solar/ui/item_facts.gd` copies the pilot's progression and applies the purchase to the copy. Then it reads the same `stat()` values that play uses. The derived figures follow the formulas in the game code:

| Figure | Formula | Source |
| --- | --- | --- |
| Rock per solid pocket (estimate) | 4/3 π r³; discrete samples and exposed surfaces change the yield | `excavation_head.gd` cut radius |
| Bite into the face | 0.3 m + penetration | `excavation_head.gd` |
| Energy per cut | tool energy ÷ tool efficiency | `progression.gd` `tool_energy_cost()` |
| Jetpack burn | capacity × efficiency | `pilot.gd` |
| Sustained bore strokes | the lower of 60 ÷ interval × cuts per stroke and 60 × accumulator recharge × bore efficiency | `extractor.gd` |
| Bore output, full yield | strokes × 7 units ÷ 60 | `extractor.gd` (7 samples per 1.13 m stroke) |
| Belt throughput | 2 × freight rate per second | `freight.gd` |
| Ore travel speed | 2.8 m/s × freight rate × bearing multiplier | `freight.gd` |
| Bores one belt keeps up with | whole number of sustained full-yield bores covered by the belt’s dispatch rate | both of the above |
| Bores you can run | 6, +6 with Freight connections, +12 with Sortation gates | `extractor.gd` `max_rigs()` |

If the equipped tool is unpowered, energy upgrades are measured on the best powered tool you own, or on the powered auger. The inspector says when it does this.

## New catalog entries

New entries need no inspector code.

- A research node or equipment lists every stat its bonus changes. A stat without a player-facing name appears under its own key, so it is never hidden.
- A recipe with an `outputs` table lists one stock row for each kit.
- Bearings increase travel speed. Overdrive raises dispatch and travel speed together. With both installed, one line carries four ore units per second at 8.4 m/s. Cavity guides increase the number of empty cuts a bore can cross. The fast-charge stator raises accumulator recharge, which the torque regulator multiplies.
- The example is built from the first stat that changes. Freight, bore, storage, sale, cut-radius and energy changes each get a specific sentence.

To give an item its own advice, add an entry to `ADVICE` in `item_facts.gd`: `[how to use it, example]`. `{key}` inserts a value after the purchase and `{now_key}` the current value. Keys are the names in `METRICS`. `solar/ui/facts_checks.gd` fails if any selectable entry lacks a use or an example, or leaves a `{token}` unfilled.

Press **8** to place a bore from a first-line kit. Press **B** for the intake, belts and stockpile. Snap the final belt directly to a stockpile. Right-click the intake and choose **Load backpack onto belt** to put hand-mined ore on the same line. Its 16-unit hopper accepts the highest-value eligible ore first and reserves storage space for every parcel.
