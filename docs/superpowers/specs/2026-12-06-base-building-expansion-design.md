# Base building expansion — design

Date: 2026-12-06 · Requested by Joshua · Branch `claude/project-thread-hao8tu` (from PR #19)

## Intent

Joshua: "The building needs to be a lot better. There needs to be a lot more items
to build and craft." Today the construction palette has 12 structural pieces and
12 industry fittings, and almost nothing a player builds *does* anything except
hold up other pieces or move ore. A base should feel like a home that helps you
mine: it lights the dark, stores loot, heals you, defends you, and launches you up
cliffs. Crafting should offer gear and supplies that matter in the caves.

Success: a player opening the B menu sees four clear categories with many more
items, can fabricate a kit right from that menu, sees the actual shape of the piece
as a ghost before placing it, and most new pieces have a visible effect in play.

## Goals

- ~25 new items across four placeable categories and one supplies category.
- Every new placeable has real geometry (Fieldworks look: steel, dark trim, amber
  signal paint), collision, and saves/reloads with the base.
- Functional fixtures, not just decoration: lights, locker, med station, jump pad,
  sentry turret, basalt crusher.
- Supplies that trigger themselves (no new key to learn): suit patch, jet fuel cell,
  tool power cell. A helmet headlamp that switches on underground.
- Build UX: category tabs in the B palette, Fabricate button beside Equip, cost
  shown per row, real-shape ghost preview, mouse wheel cycles owned kits.
- Field guide entries for every new item.

## Non-goals

- The grappling hook (another thread), the gun on key 2 and its upgrade tree
  (another thread), the skill tree overhaul (another thread).
- Rewriting belts, freight, bores or the snap solver (Codex's industry lane).
- New research nodes. Unlocks use existing research and player level so the skill
  tree overhaul can move them without merge pain.

## Anti-goals

- Items that exist only as names in a list with a box for a model.
- New keys the player must memorise to use basic supplies.
- Breaking old saves: every new save key is optional.

## Approaches considered

1. **Data-only expansion** — add recipes and reuse box geometry. Fast, but fails
   the anti-goal: lots of items that do nothing.
2. **Separate kit module beside the industry code (chosen)** — a new
   `solar/industry/base_kits.gd` owns recipes, sizes, geometry and behaviour for
   the new pieces; a `base_services.gd` node ticks the functional ones. Codex's
   files only get small hooks (a list append, a size lookup, a furnish branch).
   Low merge risk, everything testable headlessly.
3. **Generic component system** (each piece declares light/storage/heal
   components). Most flexible, but a rewrite of outposts placement, too large for
   one pass and squarely inside Codex's lane.

## Item list (my calls, tune freely)

Construction (snap like existing panels/walls): rock foundation, glazed wall, open
archway, roll-up shutter (opens like a door), safety railing (low edge wall),
skylight panel, loading ramp.

Utility (stand on a deck or the ground): lamp post, floodlight mast, survey beacon,
storage locker (160 units, right-click deposit/withdraw), med station (right-click
full suit repair), jump pad (step on it to launch ~12 m up), sentry turret (shoots
cave creatures within 18 m), basalt crusher (right-click: 10 basalt → 2 iron).

Decor: expedition flag, hydroponic planter, supply crates, mess table.

Supplies (Workshop only, not placed): suit repair patch (auto-use under 30%
integrity, +50), jet fuel cell (auto-refill when the jetpack empties), tool power
cell (auto-refill an empty powered tool), helmet headlamp (equipment, auto-on
underground), plated suit liner (equipment, +25 integrity, +10% armor).

Unlocks: decor, foundation, railing, archway, lamp, headlamp from level 1; locker,
beacon, patch and fuel cell at level 2; glazed wall, shutter, skylight, ramp need
Modular framing; floodlight, med station, jump pad and crusher need Base services;
sentry turret needs the arc pistol capacitor research; power cell needs Powered
spindles; suit liner at level 4.

## Constraints

- Godot 4.4+ GDScript, headless smoke suite must stay green (`tests/smoke_test.gd`).
- Shared/Codex files touched only with small, declared hooks: `blueprints.gd`,
  `fittings.gd`, `outposts.gd`, `frontier.gd`, `operations.gd`, `console.gd`.

## Left to the builder

Exact geometry, colours within the Fieldworks palette, light energies, balance
numbers. New checks live in `solar/industry/kit_checks.gd`, wired into the smoke test.
