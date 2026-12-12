# Planet Killer

[Windows candidate, release checks and Steam preparation](docs/STEAM_EARLY_ACCESS.md) · [Store copy for review](docs/STEAM_STORE_DRAFT.md)

**Solar Frontier** begins aboard your orbital station, with Vesper in the observation window. Nine destructible worlds share the system. Each new expedition generates its own routes, planet sizes, terrain and mineral deposits. The station stays in orbit as you reclaim the planets beneath it.

Choose **New conveyor trial** on the title screen to start beside a working bore on Vesper. Follow a load around the bend to the stockpile, then open the construction palette with **B** to extend the line. The trial gets its own expedition save. [See the line in motion](docs/fieldworks-industry/ore-in-transit.gif)

![The station deployment console overlooking Vesper](docs/solar/station-home.png)

### Your first expedition

1. Choose **New expedition**, then **Deploy to Vesper**. **Build on station** opens the construction palette. Equip a kit, aim at a surface or socket, use **R** to rotate, and click to place it. **E** reclaims a piece.
2. Mine with the left mouse button. Once you have eight units of ore, open **Tab → Contracts** for the first payout. **Workshop** fabricates items and **Market** buys or sells them. **F1** opens the controls.
3. Select **Skill tree**. Drag to pan and scroll to zoom. Select a skill to read what it does, what it costs and which upgrades it needs. Use the purchase button to spend credits. More nodes appear along the branches as you research.
4. Reach **level 3** to fabricate the **Skimrunner** from 20 basalt, 12 iron, 8 copper and 4 rose quartz, or buy it for **800 credits**. **V** deploys or stows it on the surface. Its light cutter and slow starting speed improve through a dedicated eight-skill branch.
5. Excavate **50% of Vesper** to open Rime. The route runs on through Cinder, Verdance, Aurelia, Ferrum, Canopy, Obsidia and Ilyra. Each outer world has a mineral used in advanced fabrication.
6. To leave a planet, stow the hovercraft and press **F** under open sky to board the shuttle. Open **M → Fly home to the station** to dock. Your construction and mining progress persist between visits.

![Jetpack technology on the expanded skill map](docs/solar/jetpack-research.png)

**Load expedition** shows active and archived voyages with their location, playtime, level, research and last visit. Open **Manage** to rename, archive, restore or delete one, or to resume a manual save point. **F5** makes a point while playing. The game also autosaves every 12 seconds of play. Starting a second expedition keeps the first active. Previous single saves and voyage archives are imported on launch. Loading an older point keeps the newer autosave under **Before checkpoint restore**.

### Campaign and mining equipment

The skill map has 15 disciplines in six departments. Build powered augers, tunneling drills and laser or plasma heads in the workshop. Equip a fabricated head to change the shape of the next cut. Cargo research increases pack space and adds compression and vehicle storage. Open **B → Industry** to build a line from an automatic bore through an intake, conveyor and collector to a central stockpile. Right-click equipment to operate it.

Visit and sample all nine worlds, recover a solar prism and claim the atlas contract. Bore to within four metres of each core, evacuate and confirm breakup from the shuttle. The station survives the final breakup.

## Original quarry

Choose **Original quarry** on the title screen for the previous expedition, its creatures, base machinery and original save slots. Each new quarry starts on a small 44 m world. Walk over the horizon or dig in from the far side.

![The live orbital survey showing the north landing site and an excavated crater](docs/planet-orbit.png)

[Art direction and gameplay screenshots](docs/ART_DIRECTION.md) · [Campaign ideas and the first physics encounter](docs/GAMEPLAY_ROADMAP.md)

| Building a house | Inventory and crafting |
| --- | --- |
| ![Build mode, with a small house](docs/art-pass/shot_build.png) | ![The inventory screen](docs/art-pass/shot_inventory.png) |
| **Monsters in the caves** | **The shop** |
| ![Monsters in a cave](docs/art-pass/shot_cave.png) | ![The shop menu](docs/art-pass/shot_shop.png) |
| **The Drill Tank boring into a hill** | |
| ![The Drill Tank](docs/screenshot_tank.png) | ![The contract board](docs/screenshot_contracts.png) |

## Play it

1. Install **Godot 4.4** or newer 4.x (the standard build, not .NET): https://godotengine.org/download
2. Open Godot, click **Import**, and pick the `project.godot` file in this folder.
3. Press **F5** (or the ▶ button at the top right) to play.

The first open takes a few seconds while Godot imports the project, and each launch shows a
short loading screen while the planet is built.
If your computer's graphics are old and the game won't start, go to
**Project > Project Settings > Rendering > Renderer** and switch to *Compatibility*.

### Original quarry controls

| Key | Action |
| --- | --- |
| W A S D | Move |
| Mouse | Look |
| Space | Jump. Press again in the air and hold to use the jetpack |
| Shift | Sprint |
| Hold left click | Swing your tool. Each dig scoops a round chunk out of the ground |
| Hold right click | Shoot your blaster |
| I or Tab | Inventory and crafting |
| M | On foot, open or close the full planet survey |
| N | Show or hide the live survey while playing. The setting survives a restart |
| E | Open the shop or the contract board (stand next to it), or open and close a door |
| B | Build mode on or off |
| F | Get in or out of the Drill Tank (stand next to it) |
| G | Hammer a Listening Spike into the rock you're aiming at |
| V | Strike the Seam Splitter into the ore you're aiming at |
| H | Send your backpack home with the Hauler Bot |
| C | In the Drill Tank: clear passage mode (throw spoil away) |
| F1 | Show or collapse the controls |
| T | Teleport to your Mine Beacon |
| R | Teleport back to base |
| Esc | Pause menu: settings (volume, mouse speed, field of view, fullscreen), save, quit |

### The loop

Dig to fill your backpack (40 m³ to start). A dashed footprint shows where your next dig
will cut. Harder materials take more hits. Press **R** to return to base and step onto
the green-edged **weighbridge**. It moves items marked **Keep** into base storage and
sells the rest. Spend your earnings at the **assay counter**.

| Upgrade | Levels |
| --- | --- |
| Mining tool | Rusty, Iron and Steel Pickaxe, then Hand Drill and Power Drill |
| Dig size | Radius 1.3, 1.7, 2.2, 2.8, 3.5 blocks |
| Backpack | 40, 80, 160, 320, 640 blocks |
| Weapon | Pebble Blaster, Ion Blaster, Plasma Rifle, Arc Cannon |
| Armor | 100, 150, 225, 350, 500 health |
| Jetpack | Rocket Pack, Jet Pack, Turbo Pack, Sky Pack: more fuel and more push each time |
| Jetpack Recharge | How fast the fuel bar (under your health) refills |
| Base: Refinery | Sell everything for 15%, 35%, then 60% more |
| Base: Med Bay | Heal faster, both at base and out in the field |

Some of the bigger upgrades also need crafted materials (Iron Bars, Gold Bars, Stone Bricks).
The shop shows what's needed and how many you have.

A **goal** at the top right always tells you what to do next, and pays a cash reward when done.

### Excavation survey

The compact survey stays on screen as you mine. Toggle it with **N**. Press **M**
on foot to open the full survey. Drag the globe to orbit it and scroll to zoom.
Switch to the cutaway to inspect a mine from outside, or the section to see the
precise outline of a tunnel. The globe uses the terrain meshes that you mine in game. Teal marks in the section show
cuts made by your mining tool, veins removed with the Seam Splitter, and tunnels
bored by the Drill Tank in either cargo mode. Dark spaces show sky, caves and earlier unrecorded passages. Move the
slider to browse other sections, or choose **My slice** to return to your position.

The survey counts the mineable solid volume still in the world. On a new planet
it also shows the percentage cleared since generation. Worlds saved before the
survey show remaining volume and start highlighting cuts with the next dig.

[Planet survey](docs/planet-survey.png) · [Survey while mining](docs/planet-hud.png)

Existing saves reopen their original rectangular quarry. Press **Esc → Visit round planet**
to start a separate spherical world. **Esc → Return to original quarry** brings back
the original tunnels, buildings and inventory. Each world keeps its own progression.

### Trees, logs and crafting

Swing at a tree trunk and the whole tree comes down, putting its logs in your backpack.
Logs are marked **Keep**, so the sell pad puts them in your **base storage** instead of selling them.
You can mark anything else as Keep in the inventory too (say, stone for bricks).

Press **I** to open the inventory. It shows your backpack, your base storage, and the crafting list.
Crafting takes from storage first, then your backpack, and puts the result in storage.

| Recipe | Makes |
| --- | --- |
| 1 Log | 6 Planks |
| 2 Stone | 1 Stone Brick |
| 2 Iron + 1 Coal | 1 Iron Bar |
| 2 Gold + 1 Coal | 1 Gold Bar |

At the base you can also move your whole backpack into storage, or sell things from storage.

### Building

Press **B** for build mode. Your tools go away and a see-through preview follows where you look
(blue means it fits, red means it doesn't or you can't afford it). Pick a piece with 1 to 9 and 0
or the mouse wheel, press Q to turn it, left click to place it, and right click a piece to remove it
(you get its materials back). B or Esc leaves build mode.

Pieces snap to the piece you aim at, so walls and floors line up without gaps:

- **Floor on a floor:** the next tile over, on the side you aim at (aim at the middle to extend away from you).
- **Wall on a floor:** stands on the floor edge you aim at, turned to follow it.
- **Wall on a wall:** continues it in a straight line, or stacks on top if you aim at the top. Press Q for a corner.
- **Floor on a wall:** an upper floor resting on the wall top, for a second story.
- **Roof on a wall:** sits on the wall top and slopes up away from you (Q flips it). Aim a second roof at the high edge to make a peak.
- **Ramp on a floor:** leads down from the edge you aim at.
- You can't place a piece where the same piece already is.

| Key | Piece | Cost | What it's for |
| --- | --- | --- | --- |
| 1 | Wood Floor | 4 Planks | Floors, platforms, bridges |
| 2 | Wood Wall | 4 Planks | Walls |
| 3 | Window | 3 Planks | A wall with a glass window |
| 4 | Door | 3 Planks | A wall with a door. Look at it and press E to open or close it |
| 5 | Ramp / Roof | 4 Planks | Walk up slopes, or put two together for a roof |
| 6 | Stone Floor | 3 Stone Bricks | Sturdier-looking floors |
| 7 | Stone Wall | 4 Stone Bricks | Stone walls |
| 8 | Ladder | 3 Planks | Climb out of shafts. Look at a wall to hang it there, then hold W or Space to climb and S to go down |
| 9 | Lamp | 1 Plank, 1 Coal, $10 | Light for dark tunnels and caves |
| 0 | Mine Beacon | 2 Iron Bars, $150 | Press T from anywhere to teleport to it. You only get one; placing it again moves it |

### Saving

The game saves on its own every minute, when you spend money and when you close the window.
It keeps your money, upgrades, backpack, storage, goals, everything you built, and every hole you dug.
You can also save from the pause menu (Esc). Settings are saved separately.
The save lives in Godot's user folder (on Windows: `%APPDATA%\Godot\app_userdata\Planet Killer\`).
To begin a new planet, open the shop and click **Start over** twice.

### Machines

These come from the shop, and the bigger ones need crafted bars.

- **Drill Tank (F).** Walk up to it at the base and press F. W/S drives, A/D turns, the mouse aims the
  drill up and down, and holding left click bores a tunnel big enough for the tank. Aim down to dig a ramp
  into the planet. The rock fills the tank's hopper (200 to 1000 blocks). Drive onto the sell pad to sell
  it, or press R to send the tank home. Press C for **clear passage** mode, which throws the rock away so
  you can keep boring with a full hopper. You earn nothing from it while it's on. Monsters bite much less
  hard while you're inside. Mk II and Mk III bore wider, drill faster and carry more.
- **Hauler Bot (H).** A little drone that follows you. When your backpack is full it takes the load,
  flies home along the path you came by, sells it (kept items go to storage), and comes back. Press H to
  send it early.
- **Listening Spike (G).** Aim at rock and press G. The spike listens and shows a glowing marker, visible
  through the rock, on the nearest natural cave. From Mk II it also marks the richest ore nearby. Your own
  tunnels don't echo.
- **Seam Splitter (V).** Aim at ore and press V. One strike follows the vein into the rock and peels out
  a run of connected ore of that kind, straight into your backpack (8 blocks with Mk I, up to 65 with the
  Vein Ripper). It never takes more than your backpack has room for.

**Contracts.** The board at the base (press E next to it) offers three side jobs: sell some of an ore,
deliver crafted items, explore a natural cave at a certain depth, defeat monsters, or split a big run of
ore in one strike. Take one at a time; the HUD shows your progress under the goal, and it pays when done.

### Underground

Depth runs inward toward the core from whichever side you enter. The headlamp brightens
in the tunnels. On a new planet **Gloomlings** can appear from 4.5 m down,
**Rock Gnashers** from about 7 m, and **Magma Crawlers** from about 13 m.
They drift through caves and burrow through rock toward you. Shoot them with right click for
a cash reward. Your health shows at the top left. It comes back slowly when you avoid damage
and quickly at the base. Long falls hurt too. If you're knocked out you wake up at the base,
but you lose what's in your backpack.

Look for coal bands, metallic seams and colored crystal pockets in exposed rock.
One “block” in the table is one cubic meter.

| Layer | Found | Value per block |
| --- | --- | --- |
| Grass, leaves | Surface | $0 (not kept) |
| Dirt | Top 1.45 m, below the turf | $1 |
| Wood | Trees | $2 |
| Stone | Down to about 6.5 m | $4 |
| Basalt | About 6.5–14 m | $6 |
| Magma Rock | Below about 14 m | $10 |
| Coal | 1–11 m | $8 |
| Quartz | 1.5–8 m | $12 |
| Iron | 2.5–17 m | $15 |
| Gold | 5–18.5 m | $30 |
| Amethyst | 6–14 m | $48 |
| Sapphire | 7–18.5 m | $60 |
| Ruby | 9–19 m | $100 |
| Emerald | 11–19.5 m | $160 |
| Diamond | 13.5–20 m | $300 |
| Heliodor | 15–20 m | $420 |
| Starstone | 17–20 m | $600 |
| Core | Protected center, 1.55 m radius | Unbreakable |

## Tuning the game

Most numbers live in two files, so you can change them without touching game code:

- `scripts/data/blocks.gd`: every material's name, sell value, hardness and color.
- `scripts/data/upgrades.gd`: shop prices and what each tool, dig size, backpack, weapon and armor level gives you.
- `scripts/data/buildables.gd`: build pieces, their prices and sizes, and the refund when you remove one.
- `scripts/data/recipes.gd`: crafting recipes.
- `scripts/data/goals.gd`: the goal list, in order, with rewards.
- `scripts/data/monsters.gd`: monster kinds, their depths, health, speed, damage and rewards, and how often they spawn.
- `scripts/data/world_config.gd` sets world size, sampling and layer depths. `scripts/data/minerals.gd` sets the ore bands, weights and pocket sizes.
- `scripts/game_state.gd`: money, backpack and upgrade levels, plus how far you can reach.

## How it's built

- `scripts/voxel_world.gd` stores a density and a material for every grid point (every 0.5m by
  default) and draws the surface with *surface nets*, which gives smooth, rounded terrain instead of
  cubes. It is split into 16×16×16 chunks. Chunks are built on background threads, at startup and
  after every dig, so digging doesn't stutter.
- `scripts/monster.gd` is one creature and `scripts/monster_spawner.gd` decides when and where they appear.
- `shaders/terrain.gdshader` draws rock layers, soil, metal seams and crystal inclusions from the terrain mesh's material IDs.
- `scripts/ground_cover.gd` places grass on intact turf and updates it when a dig removes the supporting surface.
- `scripts/player.gd` is the first-person miner: movement, the tool models, swing and drill
  animations, camera bob and shake, and digging.
- `scripts/base_builder.gd` is build mode and the pieces, `scripts/save_game.gd` saving and loading.
- `scripts/inventory_menu.gd` is the inventory and crafting screen, `scripts/pause_menu.gd` the Esc menu.
- `scripts/sfx.gd` makes every sound effect from code when the game starts (no audio files).
- `scripts/shop.gd` is the shop counter and menu, `scripts/sell_pad.gd` the sell zone,
  `scripts/hud.gd` the on-screen text, `scripts/main.gd` builds the scene.

Everything is plain GDScript with no plugins, so the project opens in a stock Godot install.
The planet has a nominal radius of 22 m inside a 64 m sampling grid. The seed controls
surface relief, trees, caves and mineral locations. The protected landing apron at
the north pole holds the shop, contract board, garage and weighbridge.

## Tests

A headless smoke test generates the world, checks every layer and ore exists, mines a
column of blocks, sells them, buys upgrades, fights a monster, builds and climbs a ladder,
fells a tree, crafts, flies the jetpack, and saves and reloads the game:

```
godot --headless --path . -s res://tests/smoke_test.gd
```

`tests/screenshot.gd` captures gameplay. Run `godot --path . -s res://tests/planet_screenshot.gd -- <output_directory>`
to capture the compact HUD, orbit view and cutaway after the same excavation. Both scripts need a display.

To check travel between an old quarry and a new planet, run these two processes in order.
They create fixtures under `user://tests/world_slots/`.

```
godot --headless --path . -s res://tests/world_slots.gd
godot --headless --path . -s res://tests/world_slots.gd -- restart
```

## Roadmap

1. **Core loop:** walk, dig smooth terrain, fill the backpack, sell at base. Done.
2. **Economy:** shop for tool, dig size and backpack upgrades. Started; values still need tuning.
3. **Underground:** caves, monsters, weapons, health. Done (first pass).
4. **Base building:** build pieces, ladders, Mine Beacon, base upgrades, saving. Done (first pass).
5. **Crafting and gear:** logs, planks, bricks, bars, jetpack, inventory, goals, sounds, settings. Done (first pass).
6. **Vehicles:** Drill Tank done (first pass). A ship for carving big chunks is next.
7. **Automation:** Hauler Bot done (first pass). Factories that refine spoil are next.
8. **Act I tools:** Listening Spike, Seam Splitter and contracts done (first pass).

There is also a plain-text brief for other AI assistants in `docs/GAME_BRIEF_FOR_AI.txt`.
