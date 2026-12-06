# Research tree overhaul and sell-all Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One-key sell-all, double-click research, a department/discipline tab layout, a Ready-to-buy shelf and search for the skill tree.

**Architecture:** Pure data helpers (departments, ready list, search, buy-all) live in a new `solar/ui/skill_index.gd` (static, testable without UI). `skill_map.gd` gains double-click/Enter purchase signals and a "buy now" node state. `console.gd` rebuilds `_research` around the new tabs and card grid. `frontier.gd` gets a `sell_cargo` command, an S key and a `research` command used by double-click.

**Tech Stack:** Godot 4.4+ GDScript, headless smoke suite.

**Spec:** docs/superpowers/specs/2026-12-06-research-tree-overhaul-design.md

## Global Constraints
- Never rename research ids; save format unchanged.
- Smoke suite `godot --headless --path . -s res://tests/smoke_test.gd` stays green (apart from known pre-existing failures).
- 960x540 and 1280x720 layouts keep the purchase button and the map on screen.
- S must not sell while a LineEdit (search) has focus.

## Review Focus
- S pressed with empty cargo: no sale, notice "Nothing to sell", no sound spam.
- Double-click on a locked or unaffordable node: nothing is spent, inspector explains why.
- Search with no matches or blank text: shows a hint, not an empty void; blank returns to the previous view.
- Buy all affordable with credits for only some: buys cheapest first, stops when broke, and newly unlocked children are considered in the same pass.
- A discipline with zero nodes (Weapons before the gun branch lands) is hidden, and its department still opens.

---

### Task 1: Skill index helpers
**Files:** Create `solar/ui/skill_index.gd`, `solar/ui/skill_index_checks.gd`; Modify `tests/smoke_test.gd` (run the checks).
**Produces:**
- `const DEPARTMENTS: Array` of `{name:String, groups:Array[String]}` in order Weapons, Tools, Suit, Industry, Vehicles, Science (groups per spec; Weapons department lists "Weapons" then "Weapons and Destruction").
- `static func department_of(group: String) -> String`
- `static func groups_in(department: String) -> Array` (only groups with ≥1 node)
- `static func ready(eco) -> Array[String]` ids with row.enabled, sorted by cost then name.
- `static func search(eco, text: String) -> Array[String]` case-insensitive match on name, desc, discipline; blank → [].
- `static func buy_all(eco) -> Array[String]` repeatedly perform("research") on the cheapest ready id until none; returns bought ids.
- `static func counts(eco, group: String) -> Vector3i` (owned, total, ready).
- [ ] Checks: every Catalog group maps to exactly one department; ready() on a fresh save contains "edge" and not "harmonics"; search("cargo") contains "pannier"; search("") empty; buy_all with 300 cr spends ≤300 and buys "edge" before anything costlier; credits never negative.
- [ ] Implement, run smoke, commit.

### Task 2: Sell-all command and S key
**Files:** Modify `solar/frontier.gd` (_command, _input), `solar/console.gd` (desk header button); checks in `solar/ui/interface_checks.gd`.
- [ ] Check: with cargo, `_command("sell_cargo","")` empties cargo and adds the predicted credits; with empty cargo credits unchanged. S key event on desk sells; S while a LineEdit has focus does not.
- [ ] `"sell_cargo"`: if cargo_used()==0 → notice "Nothing to sell"; else economy.perform("market","sell_all"), refresh current screen (desk keeps tab), sound "buy", save.
- [ ] Header button text "Sell cargo · %d cr  (S)" disabled when nothing to sell, on every desk tab.
- [ ] Commit.

### Task 3: Map double-click, Enter and buy-now state
**Files:** Modify `solar/ui/skill_map.gd`.
- [ ] Add `signal research(id: String)`; emit on left double-click on a node and on Enter/Space/KP_Enter with a selection. Do not emit when row.enabled is false (still select it).
- [ ] Node colour: enabled and affordable → gold left bar + "Buy now · double-click" status; tighter STEP (205,82).
- [ ] Console connects `research` → `command.emit("perform", id)`; check in interface_checks: double-click "edge" buys it; double-click "harmonics" spends nothing.
- [ ] Commit.

### Task 4: Tabs, Ready shelf and search in the console
**Files:** Modify `solar/console.gd` `_research`; `skill_map.gd` GROUPS gains "Weapons" first.
- [ ] Row 1: LineEdit search (placeholder "Search skills"), "Ready (n)" toggle, six department buttons with ready counts. Row 2: discipline buttons "Mining 2/11". Rail removed.
- [ ] View state `research_view` in {"tree","ready","search"}; tree view = map; other two = scrolling card grid (HFlowContainer) of skill cards; single click inspects, double-click buys, "Show in tree" in inspector jumps.
- [ ] Ready view has "Buy all I can afford (n)" calling SkillIndex.buy_all via a `buy_all_research` command in frontier.
- [ ] Update interface_checks (Hovercraft button still exists as discipline), technology_checks group count (15 groups incl. Weapons; 14 originals populated), facts_checks 960x540 purchase visibility.
- [ ] Screenshots 1280x720 and 960x540 via tests/research_screenshots.gd; commit.

### Task 5: Docs and PR
- [ ] Update docs/GAMEPLAY_ROADMAP or controls help (S, double-click, Enter), README controls if listed.
- [ ] Full smoke suite, push, PR into claude/project-thread-kofxqi.
