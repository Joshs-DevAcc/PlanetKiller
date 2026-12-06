# Base Building Expansion Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add ~25 buildable/craftable items with real geometry and behaviour, and a better build palette.

**Architecture:** A new `solar/industry/base_kits.gd` (static data + geometry) and `solar/industry/base_services.gd` (a Node under Outposts that ticks fixtures and supplies). Existing industry files receive only small hooks. Checks live in `solar/industry/kit_checks.gd`, called from `tests/smoke_test.gd`.

**Tech Stack:** Godot 4.4+ GDScript, headless smoke suite.

**Spec:** `docs/superpowers/specs/2026-12-06-base-building-expansion-design.md`

## Global Constraints

- New save keys are optional; old saves load unchanged.
- No new research nodes; gates use existing tech ids (`construction_frames`, `base_power`, `arc_capacitor`, `powered_spindles`) and `level`.
- Codex-lane files get hooks only: `blueprints.gd`, `fittings.gd`, `outposts.gd`, `operations.gd`.
- Run: `godot --headless --path . -s res://tests/smoke_test.gd` must exit 0.

## Review Focus

- Reclaiming a locker that still holds ore must be refused (same rule as stockpiles) so ore is never deleted.
- A jump pad must not relaunch every frame while the player stands on it (cooldown).
- Auto supplies must fire once per emergency, not drain the whole stack in one frame.
- The sentry turret must not fire through rock or at the player.
- A base save written by this branch must still restore when loaded by code that lacks the new kinds (unknown kinds are skipped by `restore`, which already filters on KITS).

---

### Task 1: Kit catalog and hooks

**Files:** Create `solar/industry/base_kits.gd`, `solar/industry/kit_checks.gd`. Modify `solar/economy/catalog.gd` (merge `BaseKits.RECIPES`, add STOCK rows), `solar/industry/blueprints.gd` (append kinds to PANELS/WALLS/KITS/STRUCTURES, new `FIXTURES`, `DECOR`), `solar/industry/fittings.gd` (`dimensions` lookup), `solar/frontier.gd` (append to SLOTS), `solar/console.gd` (workshop toolbar groups), `solar/ui/item_facts.gd` (ADVICE).

**Interfaces — Produces:** `BaseKits.RECIPES: Dictionary`, `BaseKits.SIZES: Dictionary[String, Vector3]`, `BaseKits.CONSTRUCTION/UTILITY/DECOR/SUPPLIES: Array`, `Plans.FIXTURES` (utility + decor kinds), `Plans.free_standing(kind) -> bool`.

- [ ] Test `_catalog`: every BaseKits id is in Catalog.RECIPES with name/desc/cost/group; every placeable is in Plans.KITS and frontier SLOTS; `Fittings.dimensions` returns `BaseKits.SIZES[kind]`; every new id has ADVICE.
- [ ] Implement, run, commit.

### Task 2: Geometry, placement and saving

**Files:** `base_kits.gd` (`furnish(builder, body, kind)`, `decorate(builder, body, kind)`), `fittings.gd` (`_furnish` branch), `outposts.gd` (place branch, decorate, operate shutter, layout uses `free_standing`, railing hosts nothing, locker in reclaim_hint and serialize keys `locker`).

- [ ] Test `_placement`: each placeable places on a floor or ground with ≥1 collision shape; lamp/floodlight/beacon carry a Light3D; shutter toggles `open`; serialize→restore round trip equal incl. locker contents; reclaim of a non-empty locker refused.
- [ ] Implement, run, commit.

### Task 3: Services

**Files:** Create `solar/industry/base_services.gd`. Modify `operations.gd` (open/command for locker, medbay, crusher), `outposts.gd` (adds services child).

**Interfaces:** `BaseServices.crush(economy) -> int` (10 stone → 2 iron per batch, all full batches that fit), `locker_move(part, economy, deposit: bool) -> String` (capacity 160), `supply_tick(game, delta)`, `launch_speed := 13.0`, turret `range 18, damage 16, interval 1.1`.

- [ ] Test `_services`: crush math; locker capacity; patch fires once at <30% and adds 50; fuel cell refills at 0 fuel only once; turret ignores a creature behind rock (via fauna.fire contract).
- [ ] Implement, run, commit.

### Task 4: Build UX

**Files:** `operations.gd` palette (tabs Construction/Utility/Decor/Industry, cost line, Fabricate button), `outposts.gd` `show_preview` real-shape ghost, `frontier.gd` wheel cycling + kit label.

- [ ] Test `_palette`: `Operations.GROUPS` maps to non-empty lists; `outposts.ghost_mesh(kind)` returns a non-BoxMesh for a fitting kind.
- [ ] Implement, run, commit.

### Task 5: Docs, smoke wiring, screenshots

- [ ] Wire `kit_checks` into `tests/smoke_test.gd`; full suite green; update `docs/FIELD_GUIDE.md`/GAME_BRIEF build section; screenshots to `/mnt/project-files/planet-killer/base-building/`; PR into `claude/project-thread-kofxqi`.
