# Working together on Planet Killer

Planet Killer is built by Joshua with two AI coders: **Claude** (Anthropic) and **Codex** (OpenAI). Joshua decides what goes in and merges. This page says who does what, how work moves through GitHub, and when the game counts as finished. Every AI should read it before starting a task.

## Who is better at what

This is based on what each AI has actually shipped in this repo up to 2026-12-01, not on marketing.

**What Codex has shipped:** the quarry art pass (terrain shader with triplanar rock beds and ore veins, sky shader, ground cover, tool models, chips and dust, a generated stone texture and concept art), the excavation survey cross-section and clearance meter, the round planet with planetary gravity, mineral depth bands with crystal shapes, and a threading fix for overlapping cuts. Its PRs come with many focused test scripts (survey, globe, planet, minerals, save slots) and careful save compatibility. It also wrote the art direction and the campaign roadmap.

**What Claude has shipped:** the first playable prototype and most of the game's systems: smooth voxel digging, tool tiers and the shop, caves, monsters, health and weapons, base building with snapping, the Mine Beacon, base upgrades, saving, the jetpack, tree felling, crafting and inventory, goals, sounds, the pause menu, the Drill Tank, Listening Spike, Hauler Bot, Seam Splitter and the contract board. It also keeps the AI brief up to date.

**Honest read**

- Both are strong general coders. The gap between them is smaller than the gap between a good and a vague task description. Lanes mainly exist so the two never edit the same file at the same time.
- **Codex's real edge is visuals.** It can generate images (concept art, tileable textures), and its shader and art-direction work has been the best-looking part of the game. It also goes deep on hard technical problems (terrain math, threading, save formats) and backs them with tests.
- **Claude's real edge is breadth and game feel.** It turns a loose idea into a working feature that touches several systems (data, UI, save, HUD, smoke test) in one pass, and it has written most of the content, menus, economy and tuning. It cannot make images, so it should not own art.
- **Shared weakness:** neither can watch the game being played. Only Joshua can tell if something is fun, readable or too slow. Playtest notes from Joshua outrank anything either AI believes.

## Lanes

Each lane has an owner. The owner can change files in its lane freely. To change a file in the other lane, keep the edit small and say so in the PR under "Touched outside my lane".

| Lane | Owner | What it covers | Main files |
| --- | --- | --- | --- |
| Look and feel | **Codex** | Shaders, materials, textures, lighting, sky, particles, models, ground cover, the visual style of HUD and menus, screenshots, `ART_DIRECTION.md` | `shaders/`, `scripts/ground_cover.gd`, art assets, `docs/art-pass/` |
| World and terrain tech | **Codex** | Terrain generation, the round planet, gravity frame, meshing and chunk threading, survey map and globe, performance of the voxel world | `scripts/voxel_world.gd`, `scripts/planet_terrain.gd`, `scripts/planet_frame.gd`, `scripts/survey_*.gd`, `scripts/data/world_config.gd`, `scripts/data/minerals.gd` |
| Gameplay systems | **Claude** | Tools, weapons, machines and vehicles, robots and factories, monsters and combat, base building, crafting, contracts and goals | `scripts/drill_tank.gd`, `hauler_bot.gd`, `listening_spike.gd`, `base_builder.gd`, `monster*.gd`, `contract_board.gd`, `scripts/data/` (except world and minerals) |
| Economy, progression and campaign | **Claude** | Prices, upgrade costs, pacing, the three acts, the ending, tutorial flow | `scripts/data/upgrades.gd`, `blocks.gd`, `contracts.gd`, `goals.gd`, `GAMEPLAY_ROADMAP.md` |
| UI behaviour | **Claude** | What menus do: shop, inventory, pause, settings, title screen. Codex styles them | `scripts/shop.gd`, `inventory_menu.gd`, `pause_menu.gd` |
| Audio | **Claude** | Sound effects and their triggers | `scripts/sfx.gd` |
| Shared core | **Both, carefully** | Player, HUD, main scene, game state, saving, the smoke test | `scripts/player.gd`, `hud.gd`, `main.gd`, `game_state.gd`, `save_game.gd`, `tests/smoke_test.gd` |

Rules for the shared core: keep edits small, never reformat or reorder code you did not need to touch, and add new behaviour in a new file where you can. Saves must keep loading old save files.

`docs/GAME_BRIEF_FOR_AI.txt` is shared. Whoever ships a feature adds it there in the same PR.

## How work moves

1. **One feature, one branch, one PR.** Claude uses `claude/<name>`, Codex uses `codex/<name>`. Branch from the latest dev branch, `origin/claude/project-thread-98ws02`, and open the PR into that branch (not `main`).
2. **Before starting,** fetch and check the open PRs. If another open PR touches the same files, build on top of it or wait, and say which in the PR.
3. **Small commits** with plain messages that say what the player gets.
4. **Tests.** `godot --headless --path . -s res://tests/smoke_test.gd` must pass. Add checks for anything new. Godot 4.3, plain GDScript, no plugins.
5. **PR notes** use the template below.
6. **Joshua merges.** Neither AI merges its own PR, force-pushes, or rewrites someone else's branch. If the dev branch moved, merge it into your branch instead of rebasing.
7. **Plain words.** Joshua is learning Git. When a step needs him, tell him exactly what to click or type and why.

### PR note template

```
What the player gets: <one or two sentences>
How to try it: <keys, where to go>
Lane: <lane name>
Touched outside my lane: <files, or "none">
Tests: <smoke test result and new checks>
Screenshots: <if it changes what you see>
Known gaps: <anything unfinished>
```

## Definition of done: when Planet Killer is a finished game

Joshua can call the game done when all of these are true. Each item should be checked off by playing, not by reading code.

**Length and shape**

- [ ] A first-time player takes **5 to 8 hours** to finish the campaign, and a player who goes for 100% takes about 10.
- [ ] The three acts from `GAMEPLAY_ROADMAP.md` are playable start to finish: Act I learn to read the ground, Act II build a working quarry, Act III break the core.
- [ ] The game has an ending: break the core, watch the planet come apart, and see a summary of what you mined.

**The loop is fun**

- [ ] The first 15 minutes match the roadmap's opening: a new player finds a seam, sells, and wants a specific upgrade without being told.
- [ ] There is always a next upgrade within about 10 minutes of play, and no stretch where the player has to grind the same thing for more than 15 minutes.
- [ ] At least **10 materials** worth mining, spread over at least **6 depth layers**, each layer looking and sounding different.
- [ ] At least **25 upgrades** across tools, backpack, weapons, armour, jetpack and base.
- [ ] At least **4 machines or vehicles** (Drill Tank, Hauler Bot and two more, such as a stockpile robot and the ship) and **2 factories** that earn while you are away.
- [ ] At least **5 monster types**, including one tougher creature near the core, with fights that are fair.
- [ ] Destruction matters: rock falls when you cut its supports, and at least 3 set pieces use that, like the rock shelf.

**It feels like a real game**

- [ ] Title screen, new game, continue, settings (volume, mouse sensitivity, graphics quality, key rebinding) and quit.
- [ ] A short tutorial or guided first goals, and a controls screen.
- [ ] Sound on every action and music for surface, caves and the core.
- [ ] One consistent art style that follows `ART_DIRECTION.md`, with no placeholder boxes left.
- [ ] Saving and loading work everywhere, and older saves still open.

**It holds up**

- [ ] 60 FPS on Joshua's PC on medium settings, including while digging fast and with machines running.
- [ ] No crashes and no way to get stuck (falling through the world, trapped in a hole with no way out) across three full playthroughs.
- [ ] A Windows export that runs from a zip without Godot installed.
- [ ] **Three people other than Joshua** play it, and at least two finish it and say they would keep playing.

### After done (optional stretch)

A second planet with a different rule (low gravity, brittle shell or living reef), carrying over a blueprint and a specimen, as described in the roadmap.

## Who builds what next

These follow the roadmap and the definition of done. Each line is a separate PR. Owners can swap if Joshua asks.

| Next up | Owner |
| --- | --- |
| Rock shelf breakthrough (first physics set piece) | Claude |
| Stockpile robot and ore sifter factory | Claude |
| Title screen, settings with key rebinding, controls screen (behaviour) | Claude |
| Style pass on title screen, menus and HUD | Codex |
| Distinct look per depth layer, cave lighting, core visuals | Codex |
| Terrain performance pass to hold 60 FPS on Joshua's PC | Codex |
| Monster roster to 5 types with a near-core creature | Claude (behaviour), Codex (models) |
| Spaceship and Act III core breakup | Claude (gameplay), Codex (breakup visuals) |
| Music and remaining sounds | Claude |
| Windows export and playtest checklist | Claude |
