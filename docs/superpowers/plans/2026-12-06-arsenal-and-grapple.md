# Arc pistol on key 2, Weapons tree and grappling hook — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the arc pistol a drawn weapon on key 2 with a magazine and a Weapons upgrade tree, and add an early, craftable grappling hook on G.

**Architecture:** Weapon data lives in a new catalog table (`solar/economy/arsenal.gd`) merged into `Catalog.RESEARCH`/`RECIPES`. Magazine state is a small RefCounted (`solar/fauna/magazine.gd`). The grapple is a Node3D child of the pilot (`solar/pilot/grapple.gd`) that owns reel physics and the rope visual; pilot.gd hands it the physics step while attached. frontier.gd only routes keys and HUD text.

**Tech Stack:** Godot 4.7.2, GDScript, headless smoke suite.

**Spec:** `docs/superpowers/specs/2026-12-06-arsenal-and-grapple-design.md`

## Global Constraints

- Research ids must never be renamed (saves store them). Moving `arc_pistol_tuning`, `arc_capacitor`, `arc_lance` to branch "Weapons" keeps ids.
- New branch name is exactly `"Weapons"` (contract with the research-tree thread).
- `SkillMap.GROUPS` stays at 14 entries; "Weapons" maps to "Weapons and Destruction" via `DEPARTMENTS` until the new tree UI lands.
- Base stats: `pistol_capacity` 10, `pistol_reload` 1.4, `grapple_range` 0, `grapple_speed` 0.
- Grapple recipe: `grapple`, level 1, cost `{"stone": 8, "iron": 4, "copper": 2}`, equipment, bonus `{"grapple_range": 26, "grapple_speed": 15}`.
- Keys: 1 pick, 2 pistol, 3 charge, 4–7 starter panels, 8 bore, G grapple, R reload while drawn, Q quick-fire.
- Smoke suite must stay green: `godot --headless --path . -s res://tests/smoke_test.gd`.

## Review Focus

1. Saved games from before this change: old `slot_kind` loads, `armed` defaults false, no grapple owned. Test: snapshot round trip in arsenal checks.
2. Grappling while the world orbits: the anchor must follow the body. Test: move the body centre during a reel and assert the player still arrives at the moved point.
3. Grapple into a wall/obstacle mid-reel: player stops and hangs instead of jittering. Test: stall detection with a slab in the path.
4. Pressing 2 in the hovercraft/shuttle or on the station: no gun use on the station deck, no crash. Test: `_fire_pistol` on deck leaves magazine untouched.
5. Firing with an empty magazine and during reload: no shot, auto reload completes. Test in magazine checks.

---

### Task 1: Weapons catalog and magazine

**Files:** Create `solar/economy/arsenal.gd`, `solar/fauna/magazine.gd`, `solar/fauna/arsenal_checks.gd`. Modify `solar/economy/catalog.gd` (merge tables, base stats), `solar/economy/research_expansion.gd` (branch of three nodes), `solar/ui/skill_map.gd` (one DEPARTMENTS entry), `solar/fauna/fauna_checks.gd` (branch assertion), `tests/smoke_test.gd` (run arsenal checks).

**Interfaces — produces:**
- `Arsenal.RESEARCH: Dictionary`, `Arsenal.RECIPES: Dictionary` (grapple), `Arsenal.STATS: Dictionary` (base stats).
- `Magazine.new()`; `rounds: int`; `reload_left: float`; `fire(eco) -> bool`; `tick(delta, eco) -> void`; `reload(eco) -> bool`; `capacity(eco) -> int`.

- [ ] Write failing checks: every Arsenal node has branch "Weapons" or "Character Mobility", resolves its requires, and maps to a GROUPS entry; buying extended_cell+drum_cell gives capacity 28 and reload 0.7 s after quick_cradle; magazine of 10 fires 10 then refuses, reloads after `pistol_reload` seconds; crafting grapple at level 1 with its ore sets `grapple_range` 26.
- [ ] Run smoke; expect failures (missing files).
- [ ] Implement tables and Magazine.
- [ ] Run smoke; expect green.
- [ ] Commit.

### Task 2: Pistol on key 2 with chain, stun, rock-splitter and bounty

**Files:** Modify `solar/frontier.gd` (armed flag, keys, `_fire_pistol`, `_update_instruments`, `_creature_killed`), `solar/fauna/fauna.gd` (`fire(origin, direction, damage, reach, chain := 0, stun := 0.0) -> Dictionary` adds `"chained": Array[Vector3]`), `solar/fauna/creature.gd` (`stunned: float`, step returns 0 and holds still while stunned), `solar/pilot/rig.gd` + new `solar/pilot/fieldworks/pistol_model.gd` (`show_pistol(on: bool)`, `kick()`), `solar/console.gd` help text, `solar/ui/item_facts.gd` slot wording.

- [ ] Write failing checks: key 2 sets `armed` and HUD tool reads "Arc pistol · 10/10"; key 3 selects the charge (`slot == 1`, `armed == false`); left-click `_primary()` with pistol drawn spends one round; firing on the station deck spends nothing; chain 1 damages a second mite within 6 m; stun 0.7 holds a mite in place; rock_splitter shot at ground returns ore; bounty doubles with pistol_bounty 1.0.
- [ ] Run, expect failures. Implement. Run, expect pass. Commit.

### Task 3: Grappling hook

**Files:** Create `solar/pilot/grapple.gd`. Modify `solar/pilot/pilot.gd` (child + physics hand-off + release on mode change), `solar/frontier.gd` (KEY_G, cue), `solar/ui/item_facts.gd` (field guide entry), `solar/console.gd` help.

**Interfaces — produces:** `Grapple.fire(range: float) -> String` ("" on attach, otherwise a notice); `release(hop := false)`; `attached: bool`; `hanging: bool`; `step(delta: float, speed: float) -> void`.

- [ ] Write failing checks: without the launcher G gives "Fabricate a grapple launcher"; with it, aiming at a slab 12 m away attaches, reeling for ≤2 s reaches within 0.6 m of the anchor and hangs (velocity ~0, no fall for 1 s); G again releases and gravity resumes; a target beyond range does not attach; moving the body centre mid-reel moves the anchor; a slab in the path stalls into a hang; G on the station deck refuses.
- [ ] Run, fail, implement, pass, commit.

### Task 4: Verify, document, PR

- [ ] Full smoke suite green; screenshot the pistol and rope in the field.
- [ ] Update docs/GAMEPLAY_ROADMAP.md controls if listed there; push; open PR into `claude/project-thread-kofxqi`.
