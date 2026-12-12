# Research expansion

The skill tree now has 14 disciplines and 145 upgrades (89 before). The new nodes
live in `solar/economy/research_expansion.gd`, merged into `Catalog.RESEARCH` after
`technology.gd`.

## New disciplines

| Discipline | What it improves | Nodes |
|---|---|---|
| Trade and Commerce | Ore sale value, a premium for rare ores, cheaper station stock, higher commission pay. The starter Trade nodes (Field assayer, Exchange charter, Prospectors' syndicate) moved here from Cargo. | 9 |
| Geology and Prospecting | Experience from ore, extra concentrate from hand-tool cuts, extra concentrate from rare ores. | 7 |
| Power Systems | Tool cell capacity, recharge and energy per cut, plus a jetpack refuel link. | 7 |

"Rare" means an ore worth `Catalog.RARE_PRICE` (30 cr) or more: rime crystal,
gold, solar prism, alien amber, iridium and aether crystal. These upgrades reward
mining deeper strata.

## New bonus keys (progression.gd)

- `xp_bonus`: multiplies the experience from `collect()`.
- `stock_discount`: lowers `stock_price()`; capped at 40%.
- `contract_bonus`: raises `contract_pay()` for filed commissions.
- `rare_recovery`: extra concentrate in `assay_cut()` for rare ores.
- `rare_sale`: extra sale value in `sale_multiplier()` for rare ores.

## New upgrades in existing disciplines

Every original discipline gained 2 to 4 nodes using stats play already reads:
Mining 4, Destruction 3, Cargo 4, Mobility 4, Jetpack 3, Machinery 4, Logistics 3,
Construction 3, Flight 2, Hovercraft 3, Advanced 3.

## Rules for adding more

- Never rename an id. Saves store research by id; new ids load locked.
- A node may only require nodes defined earlier (starter, technology, then this
  file in order) with an equal or lower level. `technology_checks.gd` enforces it.
- Prefer bonus keys that play already reads. A new key needs code in
  `progression.gd` and a metric in `solar/ui/item_facts.gd`.
