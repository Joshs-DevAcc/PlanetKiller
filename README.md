# Planet Killer

An incremental voxel mining game. Start with a pickaxe and a backpack, follow ore seams
into the rock, and sell what you dig to build a better-equipped quarry. The long-term
goal is to strip the planet down to its core.

![The surface base with its assay counter and weighbridge](docs/art-pass/shot_base.png)

[Art direction and gameplay screenshots](docs/ART_DIRECTION.md) · [Campaign ideas and the first physics encounter](docs/GAMEPLAY_ROADMAP.md)

| Building a house | Inventory and crafting |
| --- | --- |
| ![Build mode, with a small house](docs/art-pass/shot_build.png) | ![The inventory screen](docs/art-pass/shot_inventory.png) |
| **Monsters in the caves** | **The shop** |
| ![Monsters in a cave](docs/art-pass/shot_cave.png) | ![The shop menu](docs/art-pass/shot_shop.png) |
| **The Drill Tank boring into a hill** | |
| ![The Drill Tank](docs/screenshot_tank.png) | ![The contract board](docs/screenshot_contracts.png) |

## Play it

1. Install **Godot 4.3** or newer 4.x (the standard build, not .NET): https://godotengine.org/download
2. Open Godot, click **Import**, and pick the `project.godot` file in this folder.
3. Press **F5** (or the ▶ button at the top right) to play.

The first open takes a few seconds while Godot imports the project, and each launch shows a
short loading screen while the planet is built.
If your computer's graphics are old and the game won't start, go to
**Project > Project Settings > Rendering > Renderer** and switch to *Compatibility*.

### Controls

| Key | Action |
| --- | --- |
| W A S D | Move |
| Mouse | Look |
| Space | Jump. Press again in the air and hold to use the jetpack |
| Shift | Sprint |
| Hold left click | Swing your tool. Each dig scoops a round chunk out of the ground |
| Hold right click | Shoot your blaster |
| I or Tab | Inventory and crafting |
| M | On foot, open or close the excavation survey |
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

Press **M** on foot to inspect a vertical section through your position. Teal marks
cuts made by your mining tool, veins removed with the Seam Splitter, and tunnels
bored by the Drill Tank in either cargo mode. Dark spaces show sky, caves and earlier unrecorded passages. Move the
slider to browse other sections, or choose **My slice** to return to your position.

The survey counts the mineable solid volume still in the world. On a new planet
it also shows the percentage cleared since generation. Worlds saved before the
survey show remaining volume and start highlighting cuts with the next dig.

[See the survey after digging a shaft](docs/excavation-map.png)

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

Below about 7m the rock is full of winding tunnels and big caverns, and it gets darker
the deeper you go (your headlamp brightens to help). From 10m down, monsters come out of
the dark: **Gloomlings** first, then **Rock Gnashers** from 25m and **Magma Crawlers** from 46m.
They drift through caves and burrow through rock toward you. Shoot them with right click for
a cash reward. Your health shows at the top left. It comes back slowly when you avoid damage
and quickly at the base. Long falls hurt too. If you're knocked out you wake up at the base,
but you lose what's in your backpack.

Look for coal bands, metallic seams and colored crystal pockets in exposed rock.
One “block” in the table is one cubic meter.

| Layer | Found | Value per block |
| --- | --- | --- |
| Grass, leaves | Surface | $0 (not kept) |
| Dirt | Top 3m | $1 |
| Wood | Trees | $2 |
| Stone | Down to 21m | $4 |
| Basalt | 21m to 48m, harder | $6 |
| Magma Rock | Below 48m, harder still | $10 |
| Coal | 2m to 30m | $8 |
| Iron | 8m and deeper | $15 |
| Gold | 18m and deeper | $30 |
| Sapphire | 27m and deeper | $60 |
| Ruby | 34m and deeper | $100 |
| Emerald | 44m and deeper | $160 |
| Diamond | 54m and deeper | $300 |
| Starstone | 66m and deeper | $600 |
| Core | Bottom of the world | Unbreakable (for now) |

## Tuning the game

Most numbers live in two files, so you can change them without touching game code:

- `scripts/data/blocks.gd`: every material's name, sell value, hardness and color.
- `scripts/data/upgrades.gd`: shop prices and what each tool, dig size, backpack, weapon and armor level gives you.
- `scripts/data/buildables.gd`: build pieces, their prices and sizes, and the refund when you remove one.
- `scripts/data/recipes.gd`: crafting recipes.
- `scripts/data/goals.gd`: the goal list, in order, with rewards.
- `scripts/data/monsters.gd`: monster kinds, their depths, health, speed, damage and rewards, and how often they spawn.
- `scripts/data/world_config.gd`: world size, voxel size, seed, hills, layer depths, which ores appear at which depths and how rare they are, trees and boulders.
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
The world is 80×96×80 meters (160×192×160 voxels) for now. Going much bigger (a real planet with caves) will
mean moving the terrain to the Voxel Tools engine module or threaded chunk loading, which
is planned for a later step.

## Tests

A headless smoke test generates the world, checks every layer and ore exists, mines a
column of blocks, sells them, buys upgrades, fights a monster, builds and climbs a ladder,
fells a tree, crafts, flies the jetpack, and saves and reloads the game:

```
godot --headless --path . -s res://tests/smoke_test.gd
```

`tests/screenshot.gd` saves screenshots without a person at the keyboard (needs a display or `xvfb-run`).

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
