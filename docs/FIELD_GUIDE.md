# Field guide inspector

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

## Where the numbers come from

`solar/ui/item_facts.gd` copies the pilot's progression and applies the purchase to the copy. Then it reads the same `stat()` values that play uses. The derived figures follow the formulas in the game code:

| Figure | Formula | Source |
| --- | --- | --- |
| Rock per pocket (max) | 4/3 π r³ on the 1 m lattice | `excavation_head.gd` cut radius |
| Bite into the face | 0.3 m + penetration | `excavation_head.gd` |
| Energy per cut | tool energy ÷ tool efficiency | `progression.gd` `tool_energy_cost()` |
| Jetpack burn | capacity × efficiency | `pilot.gd` |
| Sustained bore strokes | the lower of 60 ÷ interval × cuts per stroke and 60 × 0.22 × bore efficiency | `extractor.gd` |
| Bore output, full yield | strokes × 7 units ÷ 60 | `extractor.gd` (7 samples per 1.13 m stroke) |
| Belt throughput | 2 × freight rate per second | `freight.gd` |
| Bores one belt keeps up with | belt ÷ bore output | both of the above |
| Bores you can run | 6, +6 with Freight connections, +12 with Sortation gates | `extractor.gd` `max_rigs()` |

If the equipped tool is unpowered, energy upgrades are measured on the best powered tool you own, or on the powered auger. The inspector says when it does this.

## New catalog entries

New entries need no inspector code.

- A research node or equipment lists every stat its bonus changes. A stat without a player-facing name appears under its own key, so it is never hidden.
- A recipe with an `outputs` table lists one stock row for each kit.
- `freight_velocity`, `bore_void_limit` and `bore_recharge` show as ore travel speed (2.8 m/s × velocity), empty strokes before a bore stops, and accumulator charge, once the catalog defines them.
- The example is built from the first stat that changes. Freight, bore, storage, sale, cut-radius and energy changes each get a specific sentence.

To give an item its own advice, add an entry to `ADVICE` in `item_facts.gd`: `[how to use it, example]`. `{key}` inserts a value after the purchase and `{now_key}` the current value. Keys are the names in `METRICS`. `solar/ui/facts_checks.gd` fails if any selectable entry lacks a use or an example, or leaves a `{token}` unfilled.

Set `COLLECTOR_REQUIRED` to `false` when freight no longer passes through a collection unit. The stockpile and collector notes then disappear.
