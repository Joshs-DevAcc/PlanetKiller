# Research tree overhaul and sell-all (design)

## Why
Joshua (2026-12-06): the upgrade tree "is getting too big", buying takes a click on a node and then a trip to a separate button, and selling should be one key: press S with the panel open to sell every material in the backpack. Another thread is adding a gun on key 2 with its own upgrades; the tree must be able to host a Weapons tab.

## Goals
- Sell all cargo from any menu page with S or a visible header button that shows the payout.
- Double-click a node (or press Enter) to research it. One click still only inspects.
- Make 145+ nodes feel small: fewer top-level choices, one place that lists everything you can buy right now, and search.
- A Weapons department that shows every node whose branch is "Weapons" (gun thread) plus the existing destruction nodes.

## Non-goals / anti-goals
- No change to node ids, costs, bonuses or save format. Old saves load unchanged.
- No new currency or respec. Not a rebalance.
- Anti-goal: hiding the tree so deeply that players stop seeing what is next.

## What we borrowed (research)
- Satisfactory / Deep Rock Galactic: a few big categories as tabs, sub-tabs inside them, instead of one long list. 14 disciplines become 6 departments.
- Incremental games (Cookie Clicker store, Antimatter Dimensions "max all"): a "Ready to buy" shelf of every upgrade you can afford now, cheapest first, and a "Buy all I can afford" button.
- Factorio 2.0 tech screen and Path of Exile: a search box across the whole tree; picking a result jumps to the node.
- Game Maker's Toolkit "Building Better Skill Trees": menus must be quick so they do not interrupt play; hence double-click, Enter and S.
- Hades mirror style: purchase on the node itself, state shown by colour (installed / buy now / need credits / locked).

## Approaches considered
1. Keep the map, add double-click, sell-all and search only. Cheapest, but does not fix "too big".
2. Replace the map with a flat list. Simple, but loses the tree shape players use to plan.
3. (Chosen) Two-level tabs (department, then discipline) + the map, plus a Ready-to-buy shelf and search results shown as clickable cards. Keeps the tree, makes it findable and fast.

## Design
- Header: level and credits, a "Sell cargo · N cr (S)" button on every desk page, Controls, Back.
- Row 1 of the skill tree: search box, "Ready to buy (n)" tab, department tabs Weapons, Tools, Suit, Industry, Vehicles, Science. Each department tab shows how many nodes are buyable now.
- Row 2: the department's disciplines with "owned/total" counts. Empty disciplines are hidden.
- Map: as today (pan, zoom, fit, preview later skills) with slightly tighter spacing; affordable nodes get a gold "Buy now" state; double-click or Enter buys.
- Ready shelf / search: a scrolling grid of cards (name, discipline, cost, effect). Double-click buys; single click selects and shows it in the inspector; "Show in tree" jumps.
- S key: frontier sends "sell_cargo" from desk and station screens (not while typing in search). It sells via the existing market "sell_all" path.
- Departments map: Weapons = Weapons, Weapons and Destruction; Tools = Mining Tools, Power Systems, Geology and Prospecting; Suit = Character Mobility, Jetpack Technology, Cargo and Inventory; Industry = Industrial Equipment, Automation and Logistics, Base Construction; Vehicles = Hovercraft, Flight and Space Travel; Science = Advanced Technology, Trade and Commerce.

## Left to the builder
Exact card sizes, colours from field_ink.gd, how the 960x540 layout compresses.
