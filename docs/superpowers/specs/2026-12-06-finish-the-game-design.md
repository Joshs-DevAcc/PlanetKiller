# Finish Planet Killer: design (2026-12-06)

## Intent

Joshua asked Claude to "just try and finish this game": find the weird bugs, add the things a
complete game should have, and overhaul the graphics, design and UI. He opted out of a
question round ("go crazy with this one"), so every call below is Claude's, stated so he can
correct it.

The game that ships is **Solar Frontier** (`solar/frontier.tscn`): an orbital station, nine
destructible worlds, research, a workshop, freight lines, the Skimrunner and a core-breakup
campaign. The original quarry stays reachable from the title and is not the focus.

## What a finished game needs that Solar Frontier lacks today

Found by reading `solar/` on top of PR #18 (`codex/orbital-fieldworks`, which contains every
open PR) and by running the smoke suite (666 checks, PASS on Godot 4.7.2) and the screenshot
script.

1. **No pause.** Esc during play jumps straight to the title screen. There is no pause menu,
   and the only settings are audio sliders. Mouse sensitivity, field of view, invert-Y,
   fullscreen and graphics quality are missing.
2. **No danger.** Joshua's founding pillars include "caves with monsters underground only"
   and "weapon upgrades". The original quarry has them; Solar Frontier has neither health
   nor creatures.
3. **No ending.** Confirming the last core breakup shows a one-line notice. There is no
   breakup spectacle and no end-of-expedition summary.
4. **No music.** Sound effects only.
5. **UI bugs seen in screenshots.** Notices overlap the First Shift card; the card wraps
   "0 / 8 ore" across lines; the research inspector clips its own content.

## Goals

- A pilot can pause, change controls/video settings and resume without losing their place.
- Caves below the surface hold creatures that threaten the pilot. The suit has integrity
  that regenerates, a sidearm and research upgrades for both. Being knocked out is a setback,
  not a save wipe.
- Each core breakup is a visible event, and the last one ends the campaign with a summary
  screen and a way forward (new expedition).
- A procedural soundtrack that follows place: station, surface, deep cave, combat, finale.
- A Fieldworks-consistent HUD pass (integrity bar, cleaner status cards, notice stack that
  never collides with the guide card) and visual polish that follows `docs/ART_DIRECTION.md`.
- Every bug found is fixed with a smoke check that would have caught it.

## Non-goals

- Rewriting terrain, meshing, orbits or freight (Codex's lane and working).
- New worlds, new resources or a second campaign.
- Multiplayer, Steam, achievements.

## Anti-goals (failure even if it "works")

- Creatures on the surface or in the station. Underground only, as Joshua asked.
- Breaking existing saves. Every new save key is optional with a default.
- Combat that blocks the mining loop: creatures are a pressure, never a wall. A pilot who
  ignores them should still be able to mine, at a cost.
- A visual change that departs from Fieldworks (copper actions, pale numerals, ruled panels).

## Constraints

- Godot 4.3+ (Joshua runs 4.7.2), typed GDScript, no plugins, everything built in code.
- Inferred-Variant warnings are errors: `var x: float = d["k"]`.
- Scripts loaded by tests must compile without autoloads.
- Smoke test must PASS before every push; each new system gets its own checks file wired into
  `tests/smoke_test.gd`.
- Git: one working branch `claude/project-thread-kofxqi`, based on `codex/orbital-fieldworks`
  (PR #18). One PR into that branch so it stacks like #15/#16 did; GitHub retargets it to the
  dev branch when #18 merges. Commits are grouped per feature so the history reads like
  several small PRs. Joshua's desktop shortcut runs the most recently pushed branch, so he
  gets everything at once.

## Approaches considered

1. **One stacked branch, feature-grouped commits (chosen).** Matches the session's single
   branch, keeps Joshua's "run the newest branch" shortcut working, and avoids five PRs that
   each conflict in `frontier.gd`.
2. Five independent PRs off #18. Cleaner review, but they all touch `frontier.gd` and
   `console.gd`, so they would conflict with each other and the shortcut would run only one.
3. Rebuild the game on a fresh branch from the dev branch. Throws away #5–#18.

## Design by feature

### F1 Pause and settings
- Esc in play opens a **pause overlay** (Resume, Settings, Handbook, Save point, Expeditions,
  Main menu, Quit). The world keeps simulating orbits but pilot input stops; Esc again resumes.
- **Settings** page with tabs Controls (mouse sensitivity, invert Y, FOV), Video (fullscreen,
  vsync, render scale, shadow quality, ambient occlusion/glow toggles) and Audio (existing
  sliders, plus Music). Stored in `user://solar-settings.cfg`, applied on boot.
- Code: `solar/ui/settings.gd` (pure data + apply), console pages in `console.gd`.

### F2 Cave fauna, suit integrity and a sidearm
- `solar/fauna/` owns creatures. A spawner runs on the current planet only while the pilot is
  on foot and at least ~3 m below the local surface (radius from body center vs. terrain).
  Spawns in open space 5–10 m away, capped per body, more and tougher deeper and on outer
  worlds. Three kinds with distinct silhouettes: **Burrow mites** (small, fast, weak),
  **Shale lurkers** (tanky, lunge), **Ember wisps** (ranged spit, outer worlds/deep).
- **Suit integrity** (100 base) regenerates after a delay. Damage flashes the screen edge.
  At 0 the pilot is evacuated to the station and loses a share of carried cargo (not
  credits, not tools).
- **Sidearm**: right-click is taken (scan/interact) and F boards the shuttle, so **Q**
  fires the arc pistol (free key, next to WASD). The reticle shows a target ring when a
  creature is under it.
- Creatures drop **chitin** credits on death via the existing market (sold value) and count
  toward a new contract series. Research discipline **Defense**: suit plating, regen,
  pistol damage, fire rate, a stun field.
- Persist: suit integrity only. Creatures are not saved.

### F3 Core breakup finale
- Confirming breakup plays a 6–8 s sequence from orbit: the world cracks along glowing seams,
  splits into drifting chunks with light from the core, debris and a deep rumble, then the
  existing debris field.
- When the last world fractures, an **Expedition complete** screen lists play time, worlds
  reclaimed, terrain removed, credits earned, research owned, creatures repelled, with
  "Start a new expedition" and "Keep exploring the debris" buttons.

### F4 Music
- `solar/audio/score.gd`: a procedural, sequenced soundtrack synthesized at runtime (no audio
  files), with layers that cross-fade by context: station (warm pads), surface (sparse
  plucks over a drone, key per world), deep (low drone, sub pulse), threat (percussion layer
  when a creature is near), finale (swelling chord). Own volume slider.

### F5 UI and visual overhaul (Fieldworks)
- HUD: status card gains a suit-integrity bar and depth readout; notices move to a stack
  above the prompt panel and never collide with the guide card; First Shift card measures its
  text; research inspector scrolls fully; damage vignette and low-integrity pulse.
- Visual polish within the Fieldworks rules: planet atmosphere rims, sun glare, better tone
  mapping/exposure defaults, cave dust motes, subtle film grain off by default. Checked in
  Forward+ screenshots under lavapipe.

### F6 Bug hunt
- Read every `solar/` system for state bugs (save/load gaps, menus leaving input dead,
  division by zero, stale nodes after breakup), fix with checks.

## Left to the builder
- Exact numbers (damage, spawn rates, prices) live in data constants and can be tuned later.
- Music note choices.
