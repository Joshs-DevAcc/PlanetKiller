# Finish the Game Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give Solar Frontier the pieces a finished game needs: pause and settings, underground danger, a campaign ending, music, a bug sweep and a Fieldworks UI/visual pass.

**Architecture:** Each feature is a new folder or file under `solar/` with a narrow API, wired into `solar/frontier.gd` (integration) and `solar/console.gd` (menus/HUD) with small edits. Each feature ships its own `*_checks.gd` run from `tests/smoke_test.gd`.

**Tech Stack:** Godot 4.7.2 (must also parse on 4.3), typed GDScript, no plugins, all built in code, procedural audio.

**Spec:** `docs/superpowers/specs/2026-12-06-finish-the-game-design.md`

## Global Constraints

- Typed GDScript; inferred-Variant warnings are errors: write `var x: float = d["k"]`, never `var x := d["k"]`.
- Scripts loaded by tests must compile without autoloads (`Sfx`, `Game`); reach autoloads with `get_node_or_null("/root/Sfx")`.
- Every new save key is optional; `restore()` uses defaults so pre-existing saves load unchanged.
- Never rename existing research/recipe/ore ids. New research nodes go in `solar/economy/research_expansion.gd` after their prerequisites.
- Fieldworks look: use `solar/ui/field_ink.gd` colours (`Ink.COPPER` actions, `Ink.ICE` readouts, `Ink.PAPER` text, `Ink.PLATE` panels, `Ink.LINE` rules) and console helpers (`_panel`, `_txt`, `_cmd`, `_act`, `_row`, `_stack`).
- Creatures exist only underground on planets, never on the surface, in the station or in the shuttle.
- Verification: `godot --headless --path . -s res://tests/smoke_test.gd` prints `PASS (0 failures)` (about 2 minutes).

## Review Focus

- Pausing while a flux charge fuse is burning or a transfer is in flight: resume continues it; quitting to title cancels it like today.
- Loading a save made before this work: no suit/settings/finale keys; game loads at full integrity with default settings.
- Being knocked out while in the hovercraft or with a full Skimrunner pod: pilot returns to the station on foot, keeps the vehicle, loses only the stated cargo share.
- Fracturing the world the pilot's shuttle is orbiting while creatures exist there: all creatures on that body are freed, no errors.
- Headless runs (`DisplayServer.get_name() == "headless"`): settings must not call window APIs that fail; music must not allocate audio when no audio driver.

---

### Task 1: Pause menu and settings

**Files:**
- Create: `solar/ui/settings.gd`, `solar/ui/settings_checks.gd`
- Modify: `solar/frontier.gd` (`_input` Esc in play, `_close_menu`, `_ready` applies settings), `solar/console.gd` (new `pause()` and `settings(tab)` pages, help header button), `solar/pilot/pilot.gd` (`LOOK_SPEED` → instance sensitivity, invert, base FOV), `tests/smoke_test.gd` (run checks)

**Interfaces:**
- Produces `solar/ui/settings.gd` (`extends RefCounted`):
  - `const PATH := "user://solar-settings.cfg"`
  - `const DEFAULTS := {"mouse_sensitivity": 1.0, "invert_y": false, "fov": 76.0, "fullscreen": false, "vsync": true, "render_scale": 1.0, "shadows": 2, "ambient_occlusion": true, "glow": true, "music": 0.55}` (`shadows`: 0 off, 1 low, 2 high)
  - `static func read(path := PATH) -> Dictionary` (defaults merged, values clamped)
  - `static func write(values: Dictionary, path := PATH) -> bool`
  - `static func apply(values: Dictionary, viewport: Viewport, environment: Environment, sun: DirectionalLight3D) -> void` (skips window calls when headless)
- Produces on pilot: `func configure_view(sensitivity: float, invert_y: bool, base_fov: float) -> void`
- Produces on console: `func pause() -> void` (screen `"pause"`), `func settings(tab := "controls") -> void` (screen `"settings"`); commands `"resume"`, `"settings"`, `"settings_tab"`, `"setting"` (argument `"key=value"`).
- Frontier keeps `var settings: Dictionary`.

- [ ] Write `settings_checks.gd`: read from a temp path returns DEFAULTS; write `{"fov": 200}` then read clamps fov to 100; write/read round-trips `invert_y=true`; Esc in play gives `ui.screen == "pause"` and `pilot.active == false`; `"resume"` returns to `"play"` with `pilot.active`; `"setting","mouse_sensitivity=2"` changes the pilot's look speed; `"setting","fov=90"` changes base FOV; pause → `"title"` command still saves and reaches title.
- [ ] Run smoke test, see the new checks fail.
- [ ] Implement settings.gd, pause and settings pages, pilot view config. Pause page buttons: Resume, Settings, Pilot handbook, Save point (F5), Expeditions, Main menu, Quit (desktop only). Settings tabs Controls / Video / Audio (Audio tab reuses the category sliders from `show_audio_settings` plus Music).
- [ ] Smoke test PASS, commit "Add a pause menu and controls, video and audio settings".

### Task 2: Suit integrity, cave fauna and the arc pistol

**Files:**
- Create: `solar/fauna/suit.gd`, `solar/fauna/creature.gd`, `solar/fauna/fauna.gd`, `solar/fauna/fauna_checks.gd`
- Modify: `solar/economy/catalog.gd` (BASE_STATS), `solar/economy/research_expansion.gd` (Defense nodes), `solar/frontier.gd`, `solar/console.gd` (HUD integrity bar, damage vignette), `tests/smoke_test.gd`

**Interfaces:**
- New BASE_STATS: `"suit_integrity": 100.0, "suit_regen": 6.0, "suit_regen_delay": 5.0, "suit_armor": 0.0, "pistol_damage": 14.0, "pistol_rate": 3.0, "pistol_range": 22.0`.
- New research (branch `"Weapons and Destruction"`): `arc_pistol_tuning` (L2, 120 cr, pistol_damage +8), `suit_plating` (L3, 200 cr, suit_integrity +40), `capacitor_bank` (L5, 520, pistol_rate +1.5, requires arc_pistol_tuning), `medical_weave` (L6, 700, suit_regen +6, suit_regen_delay -2, requires suit_plating), `ceramic_carapace` (L9, 1600, suit_integrity +80, suit_armor 0.25, requires medical_weave), `arc_lance` (L11, 2400, pistol_damage +26, pistol_range +10, requires capacitor_bank).
- `suit.gd` (`extends RefCounted`): `var integrity: float`, `func max_integrity(eco) -> float`, `func hurt(amount: float, eco) -> float` (applies armor, returns damage taken), `func tick(delta: float, eco) -> void`, `func is_down() -> bool`, `func serialize() -> Dictionary`, `func restore(d: Dictionary) -> void`.
- `creature.gd` (`extends CharacterBody3D`, layer 8 bit value 128 → use collision layer 8 i.e. value `1 << 7`): `var kind: String`, `var health: float`, `func setup(kind: String, body_id: int, system) -> void`, `func damage(amount: float) -> bool` (true when killed). Kinds table `const KINDS` in fauna.gd: `mite` (hp 20, speed 5.5, bite 6, bounty 6), `lurker` (hp 70, speed 3.2, lunge 18, bounty 22), `wisp` (hp 35, speed 4.0, spit 9 at range 10, bounty 40, only body >= 3 or depth >= 8 m).
- `fauna.gd` (`extends Node3D`): `signal pilot_hurt(amount: float)`, `signal creature_killed(kind: String, bounty: int)`; `func setup(system, pilot) -> void`; `func set_active(on: bool) -> void`; `func underground_depth() -> float` (metres of rock above the pilot: cast outward ray from pilot, 0 when open sky or not on foot on a planet); `func threat() -> float` (0..1 nearest-creature closeness for music); `func fire(origin: Vector3, direction: Vector3, damage: float, reach: float) -> Dictionary` (`{hit: bool, killed: bool, kind: String, position: Vector3}`); `func clear_body(body_id: int) -> void`; `func clear_all() -> void`; `func living() -> int`. Spawns only when `underground_depth() >= 3.0`, in open space 5–10 m from the pilot, cap 4 (+1 per 4 m depth, max 7), cooldown 6 s.
- Frontier: `Q` in play on foot fires (rate `pistol_rate`), tracer + `_sound("zap")`. On knockout: fade, `pilot.dock_station()`, `_home()`, cargo loses 35% (floor per ore), notice "Suit failure. Recovery drone returned you to the station. Lost N ore." Kill bounty: credits + XP 2×bounty, notice "+N cr". Save key `"suit"`.
- Console HUD: `func vitals(integrity: float, maximum: float, depth: float) -> void`; red edge vignette on hurt via `hud_fx` or a ColorRect.

- [ ] Write `fauna_checks.gd`: suit hurt with armor 0.25 takes 75%; regen waits for delay; restore({}) gives full integrity; spawn is refused at depth 0 and on station; forcing depth (test hook `force_depth`) spawns ≤ cap creatures; `fire` at a creature reduces health and killing emits bounty; `clear_body` frees all; knockout through frontier docks pilot at station with 35% cargo lost and credits unchanged; research nodes appear in Catalog.RESEARCH with branch Weapons and Destruction.
- [ ] Run, fail. Implement. Run, PASS. Commit "Add cave fauna, suit integrity and the arc pistol".

### Task 3: Core breakup finale and expedition summary

**Files:**
- Create: `solar/world/breakup.gd`, `solar/world/breakup_checks.gd`
- Modify: `solar/frontier.gd` (`"fracture"` command), `solar/console.gd` (`expedition_complete(stats)` page), `tests/smoke_test.gd`

**Interfaces:**
- `breakup.gd` (`extends Node3D`): `signal finished`; `func play(system, body_id: int, camera: Camera3D, duration := 7.0) -> void` builds glowing crack seams, a core flash, 10–16 drifting chunk meshes and dust; the camera frames the world from outside; frees itself after `finished`. Headless: completes on the next frame.
- Frontier: after `world.fracture(selected)` succeeds, play breakup, then redraw chart. When `_fractured_count() == world.body_count()`, show `ui.expedition_complete(stats)` with keys `play_seconds`, `worlds`, `terrain_removed` (sum of `world.progress(i)` as a % average), `credits_earned` (lifetime from economy if present, else current credits), `research` (`economy.research_count()`), `creatures` (fauna kills saved under `"fauna_kills"`), `level`. Buttons: "New expedition" (`restart` path that works outside title) and "Keep exploring" (closes to play). Save key `"finale_seen"` so it shows once.

- [ ] Checks: breakup node emits finished headless; after fracturing all bodies via the command path the screen is `"complete"` and stats keys exist; "Keep exploring" returns to play; reload with finale_seen does not show it again.
- [ ] Fail, implement, PASS, commit "Play a core breakup sequence and end the campaign with a summary".

### Task 4: Procedural soundtrack

**Files:**
- Create: `solar/audio/score.gd`, `solar/audio/score_checks.gd`
- Modify: `solar/frontier.gd` (create, set context), `tests/smoke_test.gd`

**Interfaces:**
- `score.gd` (`extends Node`): `func set_context(place: String) -> void` with places `"title"`, `"station"`, `"surface"`, `"deep"`, `"flight"`, `"finale"`; `func set_threat(level: float) -> void`; `func set_world(body_id: int) -> void` (changes key/mode); `func set_volume(v: float) -> void`; `func current() -> String`. Synthesizes short looping stems (pads, plucks, drone, pulse, percussion) into `AudioStreamWAV` at 22050 Hz on a background-safe path (generate lazily, cache), plays them on an own bus `"Music"` with cross-fades of 2–3 s. No audio work when `AudioServer.get_bus_count()` unavailable or headless (still tracks state).
- Frontier sets: title→`title`, station screens→`station`, shuttle→`flight`, on foot/hovercraft with `fauna.underground_depth() > 3`→`deep` else `surface`, finale→`finale`; threat from `fauna.threat()`. Volume from `settings.music`.

- [ ] Checks: context transitions; unknown place ignored; set_volume clamps 0..1; stems are generated deterministically (same length twice) when not headless, skipped when headless.
- [ ] Fail, implement, PASS, commit "Add a procedural soundtrack that follows the expedition".

### Task 5: Bug sweep

- [ ] Read `solar/` systems for defects (save/restore gaps, input left disabled after a menu, freed nodes referenced after breakup, division by zero, wrong text). Fix each with a check in the nearest `*_checks.gd`. Known from screenshots: notices overlap the First Shift card; card wraps the "0 / 8 ore" counter; research inspector clips. Commit per fix group.

### Task 6: Fieldworks HUD and visual pass

- [ ] HUD: integrity bar and depth in the status card; notice stack anchored above the prompt panel that shifts left of the guide card; guide card text measured to avoid orphan counters; low-integrity pulse.
- [ ] Visual: tune `system.gd` `_environment()` (tonemap, exposure, glow, fog/atmosphere rim) within ART_DIRECTION rules; cave dust motes near the pilot underground. Capture before/after with `tests/solar_screenshots.gd` under xvfb + lavapipe.
- [ ] Smoke PASS, commit, update `docs/GAME_BRIEF_FOR_AI.txt`, `docs/GAMEPLAY_ROADMAP.md`.
