extends RefCounted
## Player-facing explanations for every workshop recipe, market lot and research node.
## Numbers come from the live catalog and the pilot's progression. A copy of the
## progression receives the purchase, so current → next values use the same stat
## formulas as play. Entries added to the catalog later get generic coverage from
## their group, bonus keys, costs and unlocks; the texts below only add plain-language
## advice for the items that exist today.
const Catalog = preload("res://solar/economy/catalog.gd")
const Extractor = preload("res://solar/economy/extractor.gd")
const Freight = preload("res://solar/industry/freight.gd")
const Plans = preload("res://solar/industry/blueprints.gd")

## Up to seven 1 m lattice samples fit inside one bore stroke (extractor.gd).
const BORE_STROKE_UNITS := 7
## [label, unit, decimals, lower is better]. The order is the display order.
const METRICS := {
	"radius": ["Cut radius", "m", 2, false],
	"pockets": ["Pockets per cut", "", 0, false],
	"pocket_units": ["Rock per solid pocket (est.)", "units", 0, false],
	"depth": ["Bite into the face", "m", 2, false],
	"reach": ["Reach", "m", 1, false],
	"cooldown": ["Time between cuts", "s", 2, true],
	"strikes": ["Cuts per minute", "", 0, false],
	"energy": ["Energy per cut", "", 1, true],
	"cell": ["Tool cell", "energy", 0, false],
	"recharge": ["Cell recharge", "energy/s", 1, false],
	"cuts_per_cell": ["Cuts per cell before recharge", "", 0, false],
	"recovery": ["Extra concentrate", "%", 0, false],
	"cargo": ["Backpack", "units", 0, false],
	"vehicle": ["Skimrunner pod", "units", 0, false],
	"sale": ["Sale price", "% of base", 0, false],
	"rare_sale": ["Sale price, ores worth 30 cr+", "% of base", 0, false],
	"rare_recovery": ["Extra concentrate, ores worth 30 cr+", "%", 0, false],
	"xp_gain": ["Experience from ore", "% of base", 0, false],
	"stock_price": ["Station stock prices", "% of list", 0, true],
	"contract_pay": ["Commission pay", "% of listed", 0, false],
	"walk": ["Walking speed", "m/s", 1, false],
	"sprint": ["Sprint speed", "m/s", 1, false],
	"jump": ["Takeoff speed", "m/s", 1, false],
	"jet_time": ["Jetpack burn", "s", 1, false],
	"jet_refill": ["Empty to full", "s", 1, true],
	"jet_force": ["Full jet acceleration", "m/s²", 1, false],
	"jet_speed": ["Flight speed limit", "m/s", 1, false],
	"jet_turn": ["Steering response", "", 1, false],
	"jet_brake": ["Coasting brake", "m/s²", 1, false],
	"jet_stability": ["Drift damping", "", 1, false],
	"jet_vector": ["Lateral strafing", "flag", 0, false],
	"jet_hover": ["Hold position (X)", "flag", 0, false],
	"ship_speed": ["Shuttle cruise", "m/s", 0, false],
	"ship_brake": ["Shuttle braking", "m/s²", 0, false],
	"hover_speed": ["Skimrunner speed", "m/s", 1, false],
	"hover_height": ["Ride height", "m", 2, false],
	"hover_accel": ["Skimrunner acceleration", "m/s²", 1, false],
	"hover_radius": ["Skimrunner cutter", "m", 2, false],
	"hover_reach": ["Skimrunner reach", "m", 1, false],
	"hover_cycle": ["Skimrunner cut cycle", "s", 2, true],
	"blast_radius": ["Charge radius", "m", 2, false],
	"blast_depth": ["Charge depth", "m", 2, false],
	"blast_pockets": ["Pockets per charge", "", 0, false],
	"bore_interval": ["Bore stroke timer", "s", 1, true],
	"bore_output": ["Cuts per stroke", "", 0, false],
	"bore_rate": ["Sustained strokes per minute", "", 1, false],
	"bore_ups": ["Bore output, full yield", "units/s", 2, false],
	"bore_capacity": ["Bore hopper", "units", 0, false],
	"bore_charge": ["Accumulator charge", "strokes/s", 2, false],
	"bore_void_limit": ["Empty strokes before a bore stops", "", 0, false],
	"bore_limit": ["Bores you can run", "", 0, false],
	"belt": ["Belt throughput", "units/s", 0, false],
	"travel": ["Ore travel speed on a belt", "m/s", 1, false],
	"suit": ["Suit integrity", "", 0, false],
	"suit_regen": ["Suit repair", "integrity/s", 1, false],
	"suit_regen_delay": ["Repair starts after a hit", "s", 1, true],
	"suit_armor": ["Damage absorbed", "%", 0, false],
	"pistol_damage": ["Arc pistol damage", "per shot", 0, false],
	"pistol_rate": ["Arc pistol fire rate", "shots/s", 1, false],
	"pistol_range": ["Arc pistol range", "m", 0, false],
	"pistol_capacity": ["Arc pistol magazine", "rounds", 0, false],
	"pistol_reload": ["Arc pistol reload", "s", 1, true],
	"pistol_chain": ["Extra creatures each arc jumps to", "", 0, false],
	"pistol_stun": ["Stun per hit", "s", 1, false],
	"pistol_bore": ["Rock pocket per shot", "m", 1, false],
	"pistol_bounty": ["Extra creature bounty", "%", 0, false],
	"grapple_range": ["Grapple line", "m", 0, false],
	"grapple_speed": ["Grapple reel speed", "m/s", 0, false],
	"bores_per_belt": ["Bores one belt keeps up with", "", 0, false],
	"storage": ["Stockpile capacity", "units", 0, false],
}
const TOOL_METRICS := ["radius", "pockets", "pocket_units", "depth", "reach", "cooldown", "strikes", "energy", "cuts_per_cell"]
const BORE_METRICS := ["bore_interval", "bore_rate", "bore_ups", "bore_capacity", "bore_limit"]
const LINE_METRICS := ["belt", "travel", "bores_per_belt", "storage"]

const GROUP_USE := {
	"Equipment": "Fabricated once and kept. Tools equip in the workshop; other equipment works as soon as it is built.",
	"Components": "An intermediate part. It waits in your kit locker until a recipe below consumes it.",
	"Construction": "Building kits. Press B, choose the kit, aim at rock or an existing socket, rotate with R and click to place.",
	"Industry": "Freight and base machinery. Press B, choose the kit and point its arrow the way freight should travel.",
	"Charges": "Mining charges. Press 3 and aim at a rock face to blast a wide pocket.",
}
const BRANCH_USE := {
	"Mining Tools": "Applies to the equipped hand tool on every cut.",
	"Weapons and Destruction": "Applies to every flux charge you throw with key 3, and to your suit.",
	"Weapons": "Applies to the arc pistol. Press 2 to draw it, left click (or Q) to fire, R to reload.",
	"Cargo and Inventory": "Applies the moment it is installed. More room means fewer trips to sell.",
	"Character Mobility": "Applies to walking, sprinting and jumping on any world.",
	"Jetpack Technology": "Applies to the jetpack. Jump, then hold Space in the air to burn.",
	"Industrial Equipment": "Applies to every automatic bore, including ones already deployed.",
	"Automation and Logistics": "Applies to every freight line and stockpile you have built.",
	"Base Construction": "Opens new building kits and base services.",
	"Flight and Space Travel": "Applies to the shuttle between worlds and to the station.",
	"Hovercraft": "Applies to the Skimrunner. Press V on a planet to board it.",
	"Advanced Technology": "Opens late refining recipes and tools from outer-world samples.",
	"Trade and Commerce": "Applies at every ship terminal: ore sales, station stock and filed commissions.",
	"Geology and Prospecting": "Applies to every hand-tool cut and to the experience your ore earns. Rare means ores worth 30 cr or more.",
	"Power Systems": "Applies to the tool cell that powered hand tools draw from, on every world.",
}
## Where each ore occurs. Mirrors the depth bands in solar/world/body.gd.
const ORE_SOURCES := {
	"stone": "Host rock on every world.",
	"iron": "Common veins on every world.",
	"copper": "Common veins on every world.",
	"quartz": "Vesper, deeper than about 2.6 m.",
	"cobalt": "Rime and Verdance.",
	"crystal": "Rime below 4 m and Verdance below 3 m. Geodes are lined with it.",
	"gold": "Cinder below 1.8 m and Aurelia below 1 m.",
	"prism": "Cinder below 5 m and Aurelia below 4.5 m.",
	"nickel": "Ferrum, in lodes below about 2.5 m.",
	"amber": "Canopy, in nodules below about 3.4 m.",
	"iridium": "Obsidia, in the roots of the volcanic ridges below about 4.2 m.",
	"aether": "Ilyra, in geodes near the core below about 5 m.",
}

## How and when to use specific items. {tokens} are filled with live numbers after
## the purchase. Every token comes from metrics(), prefixed with now_ for the
## current value; see _tokens().
const ADVICE := {
	"foundation": ["A deep footing for uneven ground. Its top sits at deck height, so floors and walls snap to it like any panel.", "Lay foundations where the rock dips, then continue with deck panels at the same level."],
	"glass_wall": ["A full-height window. Snap it to a deck edge like a wall.", "Glaze the side of a room that faces your bore line so you can watch it work."],
	"archway": ["A wall frame you can walk straight through.", "Use archways between rooms inside a base so you never stop to open doors."],
	"shutter": ["A wide roll-up door. Right-click it to raise or lower it.", "Put a shutter on the hovercraft bay so you can drive straight in."],
	"railing": ["A waist-high rail for deck edges. Nothing snaps on top of it.", "Rail the edge of an upper deck so you do not step off while building."],
	"skylight": ["A glass ceiling deck. It floors the next story like a ceiling deck.", "Roof a workshop with skylights to keep the room bright by day."],
	"ramp": ["A half-story ramp. Place it on a deck or the ground; R turns it.", "Run a ramp up to a service platform so you can walk onto it without jumping."],
	"lamp_post": ["A warm light about 12 m across. Place it on a deck or open ground.", "Plant lamp posts along a cave mouth so the way back is easy to find."],
	"floodlight": ["A tall mast with a wide beam. It points the way you face when you place it.", "Aim a floodlight down into an open pit to light the bore's whole ramp."],
	"beacon": ["A tall pulsing mast that shows up from far away.", "Put a beacon at each base so you can find it again from the air."],
	"locker": ["Right-click to deposit your whole pack or take ore back out. Holds 160 units. Empty it before reclaiming it.", "Drop off ore at a locker before a deep cave run, then come back for it."],
	"medbay": ["Right-click to repair your suit to full.", "Build one beside your cave entrance and top up between creature fights."],
	"jump_pad": ["Walk onto the pad to be thrown about 12 m straight up. It saves jet fuel on cliffs and tall bases.", "Put a jump pad at the foot of a cliff, or under a skylight-free upper deck to reach it without stairs."],
	"turret": ["Fires arc bolts at cave creatures within 18 m. It never shoots through rock or at you.", "Guard a cave entrance or your bore with a sentry so creatures stop wearing down your suit."],
	"crusher": ["Right-click to turn every 10 basalt in your pack into 2 iron. It saves a trip when a recipe is short of iron and you are carrying basalt.", "Crush 40 basalt into 8 iron: the steel for two storage lockers, without leaving the base."],
	"flag": ["Pure decoration. Plant it to mark a world you have claimed.", "Plant one at every landing site."],
	"planter": ["Decoration: a trough of greens under a grow strip.", "Line a base corridor with planters."],
	"crates": ["Decoration: a strapped stack of cargo crates.", "Stack crates in a loading bay."],
	"mess_table": ["Decoration: a crew table with a lamp.", "Pair it with crew benches to furnish a base."],
	"bench": ["Decoration: a steel bench.", "Put two benches beside a mess table."],
	"antenna": ["Decoration: a lattice radio mast with a blinking tip.", "Put a radio mast on the roof of your base."],
	"wall_lamp": ["A small warm light. Aim at a wall, a railing or a steep rock face to hang it.", "Light a cave tunnel without lamp posts in the way."],
	"wall_shelf": ["Decoration that hangs on a wall. Small pieces can sit on top of it.", "Put a lantern and a fern on a shelf above the workbench."],
	"banner": ["Decoration: a cloth banner that hangs on a wall or a rock face.", "Hang one beside the door of every base."],
	"wall_screen": ["Decoration: a glowing status display for a wall.", "Line a control room wall with screens."],
	"potted_fern": ["Decoration: a small plant. Stands on decks, tables, shelves and lockers.", "Put one in each corner of a room."],
	"toolbox": ["Decoration: a red toolbox for a bench, a table or a shelf.", "Leave one beside the workbench."],
	"lantern": ["A small warm light that sits on a table, a shelf or the ground.", "Put lanterns on the mess table for a cosy base."],
	"headlamp": ["Equipment. Switches on by itself whenever you are underground and off again at the surface.", "Caves stop being pitch black: you see ore and creatures about 20 m ahead."],
	"suit_liner": ["Equipment. Raises suit integrity and blocks part of every creature hit.", "A 100-point suit becomes 125, and a 20-damage bite takes 18."],
	"repair_patch": ["Applies itself when your suit falls below 30%, restoring 50 integrity. One patch per emergency.", "Carry a few before a deep cave run instead of retreating to a med station."],
	"fuel_cell": ["Refills the jetpack the moment it runs empty while you are in the air. One cell per refill.", "Climb a tall shaft on jet power without falling when the tank runs dry."],
	"power_cell": ["Refills a powered tool's cell the moment it runs dry. One cell per refill.", "Keep the auger cutting through a long seam without waiting for the recharge."],
	"pick": ["The unpowered starter. It never runs out, so switch back to it when a powered cell is empty.", "Each cut every {cooldown} takes a {radius} pocket {depth} into the face: about {pocket_units} of solid rock. Surface cuts and overlapping strikes yield fewer units. Your pack holds {cargo}."],
	"alloy_pick": ["A wider, longer hand pick. Still unpowered, so it is the tool to carry on long trips.", "Pocket radius {now_radius} → {radius} cuts about {pocket_units} instead of {now_pocket_units} of solid rock per strike."],
	"auger_drill": ["The first powered tool. Push it straight into a face; the deeper bite pulls ore from behind the surface.", "{energy} energy per cut from a full cell ({cell}) gives {cuts_per_cell} cuts in a row. The cell then refills at {recharge}."],
	"bore_drill": ["A broad powered cutter for clearing volume quickly near the surface.", "A {radius} pocket every {cooldown} is about {strikes} cuts a minute while the cell lasts ({cuts_per_cell} cuts)."],
	"prism_drill": ["A fast, wide cutter with longer reach. Its prism core needs a solar prism from Cinder or Aurelia.", "Reach {reach} lets you cut a ceiling or the far wall of a pocket without climbing."],
	"industrial_drill": ["Two cutter heads open successive pockets along the line of the cut. Use it to drive tunnels.", "Each cut opens {pockets} overlapping pockets, each roughly {pocket_units} in solid rock, for {energy} energy."],
	"laser_drill": ["A narrow beam with very long reach. Use it across chambers and to reach seams you cannot stand next to.", "Reach {now_reach} → {reach}. A seam 15 m across a cavern is in range from where you stand."],
	"plasma_drill": ["A wide fan that cuts three pockets side by side across a face. Best for stripping whole walls.", "{pockets} pockets of {radius} each, spread across the face, for {energy} energy per cut."],
	"resonance_drill": ["Four overlapping pulses drive a deep channel. The tool for reaching a core.", "One cut sends {pockets} pulses of {radius} along the cut, {depth} into the rock, for {energy} energy."],
	"dynamite": ["Single use. Press 3 and aim at rock to blast a wide pocket. Ore from the blast goes to cargo like any other cut.", "One charge clears a {blast_radius} pocket, much more than one strike of a {now_radius} pick."],
	"charge_bundle": ["Four charges from one batch, cheaper per charge than buying them.", "One batch gives 4 charges of {blast_radius} radius each."],
	"extractor": ["Press 8, then click solid ground at least 5 m from another bore. By default it digs an open pit behind the rig, in concentric passes, leaving a spiral access ramp (R picks a narrow shaft instead). Sweep boom research widens new pits. Right-click the rig to collect its hopper. Snap an intake beside it or fit a belt to its discharge using one intake kit.", "One stroke timer is {bore_interval}. On solid rock the bore can sustain {bore_rate} cuts per minute. Its hopper holds {bore_capacity}. An intake and a belt can carry this ore to a stockpile."],
	"grapple": ["Press G while aiming at rock or a structure: the hook bites and the winch pulls you straight to that spot, then holds you there. Press G again, or Space, to let go. Use it to reach ledges and climb out of pits without burning jetpack fuel.", "{grapple_range} of line, reeled in at {grapple_speed}. Geared winch and Long line research in Character Mobility add speed and reach."],
	"hovercraft": ["A surface vehicle with its own cutter. Press V on a planet to board, and cross broken ground without the jetpack.", "Starts at {hover_speed} with a {hover_radius} cutter and {hover_height} ride height. Hovercraft research raises each of these."],
	"first_line": ["Press 8 and click solid ground to place the automatic bore. Press B, choose the intake and aim at the rig. Snap the four belts end to end, then attach the stockpile.", "Bore → intake → four belts → stockpile. Dispatch is {belt} shared across the line. Ore travels at {travel}. The bore can supply up to {bore_ups} across sustained full-yield cuts."],
	"inlet": ["Aim at a bore to snap the intake within 3.5 m of its hopper. You can also right-click the intake and choose Load backpack onto belt.", "The intake queues up to {intake_load} hand-mined units with space reserved in a stockpile, taking the highest-value accepted ore first. Both feeds share {belt}."],
	"belt": ["Aim beside an open socket to snap the next conveyor. Press R to cycle straight, left and right segments. The copper arrows show the direction of travel.", "Ore travels at {travel}. The line passes {belt} across all of its feeders. A single bore can supply up to {bore_ups} on solid rock."],
	"junction": ["Turns a line or joins lines on any of its four sides.", "bore → intake → belt → junction → belt runs the line around a corner to a stockpile behind the bore."],
	"splitter": ["One rear input feeds the front and side exits that still have room.", "intake → splitter → two stockpiles. When the front stockpile fills, ore keeps flowing out of the side exit instead of backing up."],
	"merger": ["Three inputs share one forward exit. Use it to bring several bores into one line.", "Two bores → two intakes → merger → belt → stockpile. The shared belt still carries only {belt}, so keep the bores' combined output below that."],
	"filter": ["Right-click the filter to choose one mineral. Other minerals wait in the source hopper unless another branch accepts them.", "After a splitter, put an Iron filter on one branch and a Copper filter on the other. Each mineral reaches its own stockpile. Basalt waits at the source."],
	"outlet": ["Takes freight from its rear and discharges on the front, left or right. Attach stockpiles to the open output sockets.", "A stockpile on each of the three outputs gives {outlet_storage} of total storage. The outlet rotates between branches with room."],
	"depot": ["Snap a belt directly to the stockpile. Right-click to collect its ore or deposit backpack supplies. Incoming parcels reserve space before they leave their source.", "This bin holds {storage}. When the final free space is reserved, the upstream hopper keeps its next load. Parcels already on the line finish their trip."],
	"collector": ["Four-sided fitting that joins freight branches. Snap a belt directly to a stockpile for a simple line.", "Run two belts into a collection unit and a third belt from it to the stockpile. Both branches share the {belt} line capacity."],
	"workbench": ["Opens the workshop at a planetary base. Recipes draw from stockpiles next to it.", "Put the bench beside the stockpile your line fills, and fabricate from that ore without carrying it."],
	"charger": ["Right-click to refill the jetpack and the tool cell at this base.", "An empty tool cell ({cell}) is full again at once, instead of after {cell_refill} of recharge."],
	"teleporter": ["Link two planetary bases. Right-click either pad to choose the destination.", "Install one pad at your Vesper base and one on Rime to travel between them without the shuttle."],
	"frame_pack": ["A framed pack that adds room before stacking and compression bonuses.", "Backpack {now_cargo} → {cargo}."],
	"pod": ["A separate hold on the Skimrunner. Board it to use or sell the pod's ore.", "Overflow from a full backpack goes into the pod ({vehicle}) while you drive."],
	"pack_press": ["Compresses every stack, multiplying the whole backpack.", "Backpack {now_cargo} → {cargo}."],
	"bulk_pack": ["The largest backpack frame. Stacking and compression multiply it too.", "Backpack {now_cargo} → {cargo}."],
	"pod_extender": ["A second pod in tandem with the first.", "Skimrunner pod {now_vehicle} → {vehicle}."],
	"capacitor": ["A larger tool cell that also recharges faster.", "Cuts on a full cell {now_cuts_per_cell} → {cuts_per_cell}; refill {now_cell_refill} → {cell_refill}."],
	"recirc": ["Makes every powered cut cheaper.", "Energy per cut {now_energy} → {energy}: {now_cuts_per_cell} → {cuts_per_cell} cuts on a full cell."],
	"grate": ["Open steel footing. Ore dust and light pass through it.", "Lay grating beside a bore so you can walk around it on broken ground."],
	"stairs": ["Climbs one story. Aim at the upper tread to snap a landing.", "floor → stairs → ceiling deck gives a second story above a stockpile."],
	"platform": ["A raised work deck for machinery.", "Put a stockpile on a platform so the belts feeding it stay level over uneven rock."],
	"ceiling": ["Floors the next story when snapped above a wall.", "Four walls and a ceiling deck make a room you can build on top of."],
	"roof": ["Weather cover with a reinforced crown.", "Cap the top story of a base with canopies."],
	"support": ["Holds up one full story and an upper deck.", "Snap an upright to a floor and a deck to its top. Keep the floor anchored to solid ground."],
	"bulkhead": ["A ribbed industrial wall with a full-height socket.", "Snap an upper deck to the top of a bulkhead, then place machinery on the deck."],
	"mount": ["Centers machinery on a deck with a level socket.", "Place a mounting plate first, then the workbench, so it sits square on the deck."],
	"floor": ["The basic deck for a base. Build on rock or snap to an existing panel.", "Two panels side by side make a 2-bay floor for a stockpile and a workbench."],
	"wall": ["A solid wall panel. Snap it to a floor edge.", "Snap wall panels to the four edges of a floor to enclose a room."],
	"door": ["A hinged entrance for a base.", "Put it in a wall line to walk into the room."],
	"window": ["A framed pane for a view.", "Swap one wall for a window to watch a bore from inside."],
}

static func clone(eco) -> RefCounted:
	var copy: RefCounted = eco.get_script().new()
	copy.set_world_count(int(eco._world_count))
	copy.set_layout(eco.layout)
	copy.restore(eco.serialize())
	return copy

## Every number the inspector compares, computed from the same stats play uses.
static func metrics(eco) -> Dictionary:
	var out := {}
	var tool_id: String = eco.tool_id()
	var tool: Dictionary = Catalog.TOOLS.get(tool_id, {})
	var radius: float = eco.stat("radius")
	out.radius = radius
	out.pockets = float(int(tool.get("pockets", 1)))
	out.pocket_units = float(roundi(4.0 / 3.0 * PI * pow(radius, 3)))
	out.depth = 0.3 + eco.stat("penetration")
	out.reach = eco.stat("reach")
	out.cooldown = maxf(0.07, eco.stat("cooldown"))
	out.strikes = 60.0 / out.cooldown
	out.energy = eco.tool_energy_cost()
	out.cell = eco.stat("tool_capacity")
	out.recharge = eco.stat("tool_recharge")
	# Unpowered tools never drain the cell; -1 reads as "Unlimited".
	out.cuts_per_cell = float(floori(out.cell / out.energy)) if out.energy > 0.0 else -1.0
	out.cell_refill = out.cell / maxf(0.01, out.recharge)
	out.recovery = eco.stat("recovery") * 100.0
	out.cargo = eco.stat("cargo_capacity")
	out.vehicle = eco.stat("vehicle_capacity")
	out.sale = (1.0 + eco.stat("sale_bonus")) * 100.0
	out.rare_sale = (1.0 + eco.stat("sale_bonus") + eco.stat("rare_sale")) * 100.0
	out.rare_recovery = (eco.stat("recovery") + eco.stat("rare_recovery")) * 100.0
	out.xp_gain = (1.0 + eco.stat("xp_bonus")) * 100.0
	out.stock_price = (1.0 - clampf(eco.stat("stock_discount"), 0.0, 0.4)) * 100.0
	out.contract_pay = (1.0 + maxf(0.0, eco.stat("contract_bonus"))) * 100.0
	out.walk = eco.stat("walk_speed")
	out.sprint = eco.stat("walk_speed") * 1.52 + eco.stat("sprint_bonus")
	out.jump = 4.6 + eco.stat("jump_bonus")
	out.jet_time = maxf(1.0, eco.stat("jet_capacity") * eco.stat("jet_efficiency"))
	out.jet_refill = maxf(1.0, eco.stat("jet_capacity")) / maxf(0.01, eco.stat("jet_recharge"))
	out.jet_force = maxf(3.0, eco.stat("jet_force") * .60)
	for key in ["jet_speed", "jet_stability", "ship_speed", "hover_speed", "hover_height", "hover_accel", "hover_radius", "hover_reach", "hover_cycle", "blast_radius"]:
		out[key] = eco.stat(key)
	out.jet_turn = 7.0 + eco.stat("jet_turn")
	out.jet_brake = 4.0 + eco.stat("jet_brake")
	out.ship_brake = out.ship_speed * 1.25 + eco.stat("ship_brake")
	out.jet_vector = 1.0 if eco.stat("jet_vector") > 0.0 else 0.0
	out.jet_hover = 1.0 if eco.stat("jet_hover") > 0.0 else 0.0
	out.blast_depth = 0.3 + eco.stat("blast_depth")
	out.blast_pockets = 1.0 + float(int(eco.stat("blast_stages")))
	out.bore_interval = eco.stat("bore_interval")
	out.bore_output = float(maxi(1, int(eco.stat("bore_output"))))
	var timed: float = 60.0 / maxf(0.1, out.bore_interval) * out.bore_output
	out.bore_charge = eco.stat("bore_recharge") * maxf(1.0, eco.stat("bore_efficiency"))
	var charged: float = 60.0 * out.bore_charge
	out.bore_rate = minf(timed, charged)
	out.bore_ups = out.bore_rate * BORE_STROKE_UNITS / 60.0
	out.bore_capacity = eco.stat("bore_capacity")
	out.bore_void_limit = float(int(eco.stat("bore_void_limit")))
	out.bore_limit = float(bore_limit(eco))
	var rate: float = maxf(1.0, eco.stat("freight_rate"))
	out.belt = rate / Freight.PITCH
	out.travel = Freight.BASE_SPEED * rate * maxf(1.0, eco.stat("freight_velocity"))
	out.bores_per_belt = float(floori(out.belt / maxf(0.01, out.bore_ups)))
	out.storage = float(maxi(1, roundi(eco.stat("storage_capacity"))))
	out.suit = eco.stat("suit_integrity")
	out.suit_regen = eco.stat("suit_regen")
	out.suit_regen_delay = maxf(0.0, eco.stat("suit_regen_delay"))
	out.suit_armor = clampf(eco.stat("suit_armor"), 0.0, 0.9) * 100.0
	out.pistol_damage = eco.stat("pistol_damage")
	out.pistol_rate = eco.stat("pistol_rate")
	out.pistol_range = eco.stat("pistol_range")
	out.pistol_capacity = eco.stat("pistol_capacity")
	out.pistol_reload = maxf(0.2, eco.stat("pistol_reload"))
	out.pistol_chain = eco.stat("pistol_chain")
	out.pistol_stun = eco.stat("pistol_stun")
	out.pistol_bore = eco.stat("pistol_bore")
	out.pistol_bounty = eco.stat("pistol_bounty") * 100.0
	out.grapple_range = eco.stat("grapple_range")
	out.grapple_speed = eco.stat("grapple_speed")
	# Any other stat in the catalog still appears, under its own name, so a new
	# bonus is never invisible in the inspector.
	for key in raw_stats():
		out["stat:" + key] = eco.stat(key)
	return out

## Raw stat keys that the metrics above already present in player terms.
const COVERED := ["radius", "reach", "cooldown", "penetration", "tool_capacity", "tool_recharge", "tool_efficiency", "recovery",
	"cargo_capacity", "vehicle_capacity", "sale_bonus", "walk_speed", "sprint_bonus", "jump_bonus", "jet_efficiency",
	"jet_speed", "jet_turn", "jet_brake", "jet_stability", "jet_vector", "jet_hover", "jet_force", "jet_capacity",
	"jet_recharge", "ship_speed", "ship_brake", "hover_speed", "hover_height", "hover_accel", "hover_radius",
	"hover_reach", "hover_cycle", "blast_radius", "blast_depth", "blast_stages", "bore_interval", "bore_output",
	"bore_efficiency", "bore_capacity", "bore_recharge", "bore_void_limit", "freight_rate", "freight_velocity",
	"storage_capacity", "stack_bonus", "compression", "xp_bonus", "stock_discount", "contract_bonus",
	"rare_recovery", "rare_sale", "suit_integrity", "suit_regen", "suit_regen_delay", "suit_armor",
	"pistol_damage", "pistol_rate", "pistol_range", "pistol_capacity", "pistol_reload", "pistol_chain",
	"pistol_stun", "pistol_bore", "pistol_bounty", "grapple_range", "grapple_speed"]

## Every stat named by BASE_STATS or a bonus anywhere in the catalog, minus COVERED.
static func raw_stats() -> Array:
	var keys := {}
	for key in Catalog.BASE_STATS:
		keys[key] = true
	for table in [Catalog.RESEARCH, Catalog.RECIPES, Catalog.TOOLS, Catalog.CONTRACTS]:
		for id in table:
			for key in table[id].get("bonus", {}):
				keys[key] = true
	var result: Array = []
	for key in keys:
		if not key in COVERED:
			result.append(key)
	result.sort()
	return result

## Mirrors Extractor.max_rigs(), which needs a live scene node.
static func bore_limit(eco) -> int:
	return Extractor.MAX_RIGS + (6 if eco.installed("freight_network") else 0) + (12 if eco.installed("sortation") else 0)

static func format(key: String, value: float) -> String:
	if key.begins_with("stat:"):
		return String.num(value, 2)
	var spec: Array = METRICS.get(key, ["", "", 2, false])
	var unit: String = spec[1]
	if unit == "flag":
		return "On" if value > 0.0 else "Off"
	if key == "cuts_per_cell" and value < 0.0:
		return "Unlimited"
	if key == "energy" and value <= 0.0:
		return "None"
	var text := String.num(value, int(spec[2])) if int(spec[2]) > 0 else str(roundi(value))
	if unit.is_empty():
		return text
	if unit == "%" or unit.begins_with("% "):
		return text + unit
	return "%s %s" % [text, unit]

## Rows of [label, current, next, improved] for keys whose value differs, or all keys when forced.
static func compare(before: Dictionary, after: Dictionary, keys: Array, include_same := false) -> Array:
	var rows: Array = []
	var order: Array = keys if not keys.is_empty() else METRICS.keys() + raw_stats().map(func(k): return "stat:" + k)
	for key in order:
		var generic: bool = key.begins_with("stat:")
		if not (METRICS.has(key) or generic) or not before.has(key) or not after.has(key):
			continue
		var a: float = before[key]
		var b: float = after[key]
		var same := absf(a - b) < 0.0005
		if same and not include_same:
			continue
		var lower: bool = false if generic else METRICS[key][3]
		var better: bool = (b < a) == lower
		if key == "cuts_per_cell" and (a < 0.0 or b < 0.0):
			better = b < 0.0
		var label: String = key.trim_prefix("stat:").capitalize() if generic else METRICS[key][0]
		rows.append({"key": key, "label": label, "now": format(key, a), "next": format(key, b), "same": same, "better": better and not same})
	return rows

static func _tokens(before: Dictionary, after: Dictionary) -> Dictionary:
	var vals := {}
	for key in after:
		if not before.has(key):
			continue
		var spec_key: String = key if METRICS.has(key) else ""
		vals[key] = format(spec_key, after[key]) if spec_key != "" else _plain(key, float(after[key]))
		vals["now_" + key] = format(spec_key, before[key]) if spec_key != "" else _plain(key, float(before[key]))
	vals.intake_load = Freight.INTAKE_CAPACITY
	vals.outlet_storage = format("storage", 3.0 * float(after.storage))
	return vals

static func _plain(key: String, value: float) -> String:
	if key == "cell_refill":
		return "%s s" % String.num(value, 1)
	return String.num(value, 1)

static func _advice(id: String, before: Dictionary, after: Dictionary) -> Array:
	if not ADVICE.has(id):
		return ["", ""]
	var pair: Array = ADVICE[id]
	var vals := _tokens(before, after)
	return [str(pair[0]).format(vals), str(pair[1]).format(vals)]

static func _cost_rows(eco, cost: Dictionary, parts: Dictionary) -> Array:
	var rows: Array = []
	for ore in cost:
		var have: int = eco.amount_of(ore)
		rows.append({"label": str(Catalog.ORES[ore].name), "have": have, "need": int(cost[ore]), "ok": have >= int(cost[ore])})
	for part in parts:
		var have: int = int(eco.items.get(part, 0))
		rows.append({"label": str(Catalog.RECIPES[part].name), "have": have, "need": int(parts[part]), "ok": have >= int(parts[part])})
	return rows

static func _names(table: Dictionary, ids: Array, most := 6) -> String:
	var names := PackedStringArray()
	for id in ids.slice(0, most):
		names.append(str(table[id].name))
	var text := ", ".join(names)
	if ids.size() > most:
		text += " and %d more" % (ids.size() - most)
	return text

static func used_in(component: String) -> Array:
	var ids: Array = []
	for id in Catalog.RECIPES:
		if Catalog.RECIPES[id].get("parts", {}).has(component) or Catalog.RECIPES[id].get("cost", {}).has(component):
			ids.append(id)
	return ids

static func _empty(kind: String, title: String) -> Dictionary:
	return {"kind": kind, "title": title, "what": "", "use": "", "example": "", "stats": [], "costs": [], "unlocks": [], "requires": [], "notes": []}

## Describe a workshop recipe, a market lot ("sell_*" or "buy_*") or a research node.
static func describe(eco, tab: String, id: String) -> Dictionary:
	match tab:
		"craft":
			if Catalog.RECIPES.has(id):
				return _recipe(eco, id)
			if Catalog.TOOLS.has(id):
				return _tool(eco, id)
		"market":
			if id.begins_with("buy_freight_"):
				return _freight(eco)
			if id == "sell_all":
				return _sell_all(eco)
			if id.begins_with("sell_") and Catalog.ORES.has(id.trim_prefix("sell_")):
				return _ore(eco, id.trim_prefix("sell_"))
			if id.begins_with("buy_") and Catalog.STOCK.has(id.trim_prefix("buy_")):
				return _stock(eco, id.trim_prefix("buy_"))
		"research":
			if Catalog.RESEARCH.has(id):
				return _research(eco, id)
	return {}

## Metrics after a change to a copy of the progression. With a reference tool the copy
## equips it first, so energy upgrades show a real effect while the pick is equipped.
static func _with(eco, change: Callable, reference := "") -> Dictionary:
	var copy := clone(eco)
	if reference != "":
		copy._equipment[reference] = true
		copy.equip(reference)
	change.call(copy)
	copy._stats.clear()
	return metrics(copy)

const ENERGY_KEYS := ["tool_capacity", "tool_recharge", "tool_efficiency"]

## A powered tool to measure energy upgrades with, or "" when one is already equipped.
static func reference_tool(eco, bonus: Dictionary) -> String:
	var touches := false
	for key in ENERGY_KEYS:
		touches = touches or bonus.has(key)
	if not touches or Catalog.TOOLS[eco.tool_id()].has("energy"):
		return ""
	for i in range(Catalog.TOOL_ORDER.size() - 1, -1, -1):
		var id: String = Catalog.TOOL_ORDER[i]
		if Catalog.TOOLS[id].has("energy") and eco.owns_tool(id):
			return id
	return "auger_drill"

## Advice keyed on which numbers change, so new catalog entries get a useful line too.
const KEY_USE := [
	["sale", "Applies to every ore sale at a market terminal, including lots already in cargo."],
	["energy", "Applies to powered tools from the auger up. The survey and alloy picks use no energy."],
	["cell", "Applies to powered tools from the auger up. The survey and alloy picks use no energy."],
	["recharge", "Applies to powered tools from the auger up. The survey and alloy picks use no energy."],
	["recovery", "Adds ore to successful hand-tool cuts, including the survey pick. The rock removed stays the same."],
	["bore_rate", "Applies to every automatic bore, including ones already deployed."],
	["bore_interval", "Applies to every automatic bore, including ones already deployed."],
	["bore_capacity", "Applies to every automatic bore, including ones already deployed."],
	["belt", "Applies to every freight line you have built."],
	["travel", "Applies to every freight line you have built."],
	["bore_charge", "Applies to every automatic bore, including ones already deployed."],
	["bore_void_limit", "Applies to every automatic bore, including ones already deployed."],
	["storage", "Applies to every stockpile you have built."],
	["cargo", "Applies the moment it is installed. More room means fewer trips to sell."],
	["pistol_damage", "Applies to the arc pistol. Press 2 to draw it and left click to fire at cave creatures."],
	["pistol_rate", "Applies to the arc pistol. Hold the left button (or Q) to keep firing."],
	["pistol_capacity", "Applies to the arc pistol's magazine. An empty magazine reloads by itself; R reloads early."],
	["pistol_reload", "Applies to the arc pistol's magazine. An empty magazine reloads by itself; R reloads early."],
	["pistol_chain", "Applies to every arc pistol hit: the arc jumps on to nearby creatures through open air."],
	["pistol_stun", "Applies to every arc pistol hit. A stunned creature cannot move or bite."],
	["pistol_bore", "Applies to arc pistol shots that strike rock. The ore from the pocket goes to cargo."],
	["pistol_bounty", "Applies to every creature you repel."],
	["grapple_range", "Applies to the grapple launcher. Press G to fire it."],
	["grapple_speed", "Applies to the grapple launcher. Press G to fire it."],
	["suit", "Applies to your suit on every world. Integrity repairs itself a few seconds after the last hit."],
	["suit_regen", "Applies to your suit on every world. Integrity repairs itself a few seconds after the last hit."],
	["suit_armor", "Applies to every hit from cave creatures."],
]

static func _key_use(rows: Array) -> String:
	for pair in KEY_USE:
		for row in rows:
			if row.key == pair[0] and not row.same:
				return pair[1]
	return ""

static func _changed(before: Dictionary, after: Dictionary, key: String) -> bool:
	return before.has(key) and absf(float(before[key]) - float(after[key])) >= 0.0005

## A concrete before/after line for whichever numbers move.
static func change_example(before: Dictionary, after: Dictionary, title: String) -> String:
	var vals := _tokens(before, after)
	if _changed(before, after, "belt"):
		return "The line dispatches {now_belt} → {belt}. Ore travels at {now_travel} → {travel}. Every feeder on a shared stretch uses that capacity.".format(vals)
	if _changed(before, after, "storage"):
		return "Every stockpile holds {now_storage} → {storage}, so a line runs longer before a full stockpile stops it.".format(vals)
	if _changed(before, after, "travel"):
		return "Ore moves along a belt at {now_travel} → {travel}, so it reaches a distant stockpile sooner. Each belt still carries {belt}.".format(vals)
	if _changed(before, after, "bore_void_limit"):
		return "A bore that breaks into a cave keeps cutting for {now_bore_void_limit} → {bore_void_limit} empty strokes before it stops, so it can bore through to the rock below.".format(vals)
	if _changed(before, after, "bore_rate"):
		return "Sustained strokes per minute {now_bore_rate} → {bore_rate}: up to {now_bore_ups} → {bore_ups} of ore from each bore.".format(vals)
	if _changed(before, after, "bore_interval") or _changed(before, after, "bore_output"):
		return "A rested bore can spend its eight stored charges faster. The accumulator still limits sustained output to {bore_rate} cuts per minute, or up to {bore_ups} on solid rock.".format(vals)
	if _changed(before, after, "bore_capacity"):
		vals.fill = "%d s" % roundi(float(after.bore_capacity) / maxf(0.01, float(after.bore_ups)))
		return "A bore holds {bore_capacity} before it stops, up from {now_bore_capacity}. At full yield that takes about {fill} to fill.".format(vals)
	if _changed(before, after, "pistol_damage") or _changed(before, after, "pistol_rate"):
		# A Shale lurker has 70 integrity (solar/fauna/fauna.gd).
		var shots_now := ceili(70.0 / maxf(1.0, float(before.pistol_damage)))
		var shots := ceili(70.0 / maxf(1.0, float(after.pistol_damage)))
		return "A Shale lurker falls in %d shots instead of %d, about %s s of fire instead of %s s." % [shots, shots_now, String.num(float(shots - 1) / maxf(0.2, float(after.pistol_rate)), 1), String.num(float(shots_now - 1) / maxf(0.2, float(before.pistol_rate)), 1)]
	if _changed(before, after, "suit") or _changed(before, after, "suit_armor"):
		# A lurker lunge deals 18 before armor.
		var lunges_now := ceili(float(before.suit) / (18.0 * (1.0 - float(before.suit_armor) / 100.0)))
		var lunges := ceili(float(after.suit) / (18.0 * (1.0 - float(after.suit_armor) / 100.0)))
		return "Suit integrity {now_suit} → {suit}: the suit holds through %d lurker lunges instead of %d.".format(vals) % [lunges, lunges_now]
	if _changed(before, after, "suit_regen"):
		return "After a hit the suit starts repairing in {suit_regen_delay} and restores {suit_regen}, instead of {now_suit_regen} after {now_suit_regen_delay}.".format(vals)
	if _changed(before, after, "sale"):
		var iron := int(Catalog.ORES.iron.price)
		return "A lot of 20 Iron sells for %d cr instead of %d cr." % [roundi(20 * iron * float(after.sale) / 100.0), roundi(20 * iron * float(before.sale) / 100.0)]
	if _changed(before, after, "radius"):
		return "Pocket radius {now_radius} → {radius}: roughly {now_pocket_units} → {pocket_units} per pocket in solid rock.".format(vals)
	if _changed(before, after, "energy") or _changed(before, after, "cell"):
		return "Energy per cut {now_energy} → {energy}, so a full cell gives {now_cuts_per_cell} → {cuts_per_cell} cuts in a row.".format(vals)
	if _changed(before, after, "recharge"):
		return "An empty cell refills in {now_cell_refill} → {cell_refill}.".format(vals)
	if _changed(before, after, "recovery"):
		return "A hand-tool cut that removes 50 units of one ore returns about %d instead of %d." % [50 + floori(50 * float(after.recovery) / 100.0), 50 + floori(50 * float(before.recovery) / 100.0)]
	return _generic_example(compare(before, after, []), title)

static func _recipe(eco, id: String) -> Dictionary:
	var rec: Dictionary = Catalog.RECIPES[id]
	var group := _group(id)
	var facts := _empty("Tool" if Catalog.TOOLS.has(id) else group, str(rec.name))
	facts.what = str(rec.desc)
	var before := metrics(eco)
	var after := before
	var keys: Array = []
	var reference := "" if Catalog.TOOLS.has(id) else reference_tool(eco, rec.get("bonus", {}))
	if reference != "":
		before = _with(eco, func(_copy): pass, reference)
		facts.notes.append("Figures assume the %s is equipped." % Catalog.TOOLS[reference].name)
	if rec.get("equipment", false):
		after = _with(eco, func(copy):
			copy._equipment[id] = true
			if Catalog.TOOLS.has(id):
				copy.equip(id), reference)
		if Catalog.TOOLS.has(id):
			keys = TOOL_METRICS
			facts.compare_label = "Equipped %s → %s" % [eco.tool_name(), rec.name]
	if id == "hovercraft":
		keys = ["hover_speed", "hover_height", "hover_accel", "hover_radius", "hover_reach", "hover_cycle"]
	elif outputs(id).has("extractor") and outputs(id).size() > 1:
		keys = BORE_METRICS + LINE_METRICS
	elif id == "extractor":
		keys = BORE_METRICS
	elif rec.get("group", "") == "Industry" and _carries_freight(id):
		keys = LINE_METRICS
	var forced: bool = not keys.is_empty() and (not rec.get("equipment", false) or id == "hovercraft")
	facts.stats = compare(before, after, keys, forced or Catalog.TOOLS.has(id))
	if not rec.get("equipment", false):
		var made := outputs(id)
		var index := 0
		for product in made:
			var held := int(eco.items.get(product, 0))
			var name := "Kits on hand" if made.size() == 1 else "%s on hand" % Catalog.RECIPES.get(product, {"name": str(product).capitalize()}).name
			facts.stats.insert(index, {"key": "stock", "label": name, "now": str(held), "next": str(held + int(made[product])), "same": false, "better": true})
			index += 1
	var made_ids: Array = outputs(id).keys()
	var advice := _advice(id if ADVICE.has(id) or made_ids.size() != 1 else str(made_ids[0]), before, after)
	var keyed := _key_use(facts.stats)
	if made_ids.size() > 1 and advice[0] == "":
		advice = ["This batch makes %s. Open the construction palette with B to equip building kits." % _bundle_text(outputs(id)), "Fabricate it once and the whole set is in your kit locker, ready to place."]
	facts.use = advice[0] if advice[0] != "" else (keyed if keyed != "" else str(GROUP_USE.get(group, GROUP_USE.Equipment)))
	facts.example = advice[1] if advice[1] != "" else change_example(before, after, facts.title)
	if group == "Components":
		var users := used_in(id)
		if not users.is_empty():
			facts.unlocks.append("Used in: " + _names(Catalog.RECIPES, users))
			if facts.example == "":
				var first: Dictionary = Catalog.RECIPES[users[0]]
				facts.example = "%s needs %d × %s." % [first.name, int(first.get("parts", {}).get(id, first.get("cost", {}).get(id, 1))), rec.name]
	var leads: Array = []
	for other in Catalog.RECIPES:
		if str(Catalog.RECIPES[other].get("requires", "")) == id:
			leads.append(other)
	if not leads.is_empty():
		facts.unlocks.append("Leads to: " + _names(Catalog.RECIPES, leads))
	if id == "extractor":
		facts.notes.append("You can run %d bores at once." % bore_limit(eco))
	facts.costs = _cost_rows(eco, rec.get("cost", {}), rec.get("parts", {}))
	if int(rec.get("level", 1)) > 1:
		facts.requires.append("Level %d (you are level %d)" % [int(rec.level), eco.level])
	var tech: String = rec.get("tech", "")
	if tech != "":
		facts.requires.append(("✓ " if eco.installed(tech) else "Research ") + str(Catalog.RESEARCH[tech].name))
	var needs: String = rec.get("requires", "")
	if needs != "":
		facts.requires.append(("✓ " if eco._equipment.has(needs) else "Fabricate ") + str(Catalog.RECIPES[needs].name))
	return facts

## What one batch of a recipe adds to the kit locker. Recipes may name a single
## product and count, or an "outputs" table of several kits.
static func outputs(id: String) -> Dictionary:
	var rec: Dictionary = Catalog.RECIPES.get(id, {})
	if rec.get("outputs") is Dictionary and not rec.outputs.is_empty():
		var made := {}
		for product in rec.outputs:
			made[str(product)] = maxi(1, int(rec.outputs[product]))
		return made
	return {str(rec.get("product", id)): maxi(1, int(rec.get("count", 1)))}

static func _carries_freight(id: String) -> bool:
	for product in outputs(id):
		if product in Plans.LINKS:
			return true
	return false

static func _bundle_text(made: Dictionary) -> String:
	var parts := PackedStringArray()
	for product in made:
		parts.append("%d × %s" % [int(made[product]), Catalog.RECIPES.get(product, {"name": str(product).capitalize()}).name])
	return ", ".join(parts)

static func _group(id: String) -> String:
	var rec: Dictionary = Catalog.RECIPES.get(id, {})
	if rec.has("group"):
		return str(rec.group)
	if id in ["floor", "wall", "door", "window"]:
		return "Construction"
	if id == "dynamite":
		return "Charges"
	return "Equipment"

static func _generic_example(stats: Array, title: String) -> String:
	for row in stats:
		if not row.same and row.key != "stock":
			return "%s: %s → %s with %s." % [row.label, row.now, row.next, title]
	return ""

static func _research(eco, id: String) -> Dictionary:
	var item: Dictionary = Catalog.RESEARCH[id]
	var owned: bool = eco.installed(id)
	var branch: String = preload("res://solar/ui/skill_map.gd").group_for(id)
	var facts := _empty(branch, str(item.name))
	facts.what = str(item.desc)
	var reference := reference_tool(eco, item.get("bonus", {}))
	if reference != "":
		facts.notes.append("Figures assume the %s is equipped." % Catalog.TOOLS[reference].name)
	var with_it := _with(eco, func(copy): copy._research[id] = true, reference)
	var without := _with(eco, func(copy): copy._research.erase(id), reference)
	facts.compare_label = "Installed: without → with" if owned else "Now → after research"
	facts.stats = compare(without, with_it, [])
	var recipes: Array = []
	for rid in Catalog.RECIPES:
		if str(Catalog.RECIPES[rid].get("tech", "")) == id:
			recipes.append(rid)
	var keyed := _key_use(facts.stats)
	if keyed != "":
		facts.use = keyed
	elif facts.stats.is_empty() and not recipes.is_empty():
		facts.use = "Opens new workshop recipes. Research it, then fabricate them from ore in the workshop."
	else:
		facts.use = str(BRANCH_USE.get(branch, "Applies as soon as it is installed."))
	if id == "spoil_ejector":
		facts.use = "Right-click a loose ore pile with room in your pack to collect it. Bores discharge beside the rig."
		facts.unlocks.append("Powered drill and bore overflow recovery")
	if not recipes.is_empty():
		facts.unlocks.append("Fabricate: " + _names(Catalog.RECIPES, recipes))
	var children: Array = []
	for rid in Catalog.RESEARCH:
		if id in Catalog.RESEARCH[rid].get("requires", []):
			children.append(rid)
	if not children.is_empty():
		facts.unlocks.append("Leads to: " + _names(Catalog.RESEARCH, children))
	facts.example = _research_example(id, without, with_it, recipes, str(item.name))
	if item.has("sample"):
		facts.requires.append(("✓ " if eco.metric(item.sample) > 0 else "Recover ") + str(Catalog.ORES[item.sample].name) + " · " + str(ORE_SOURCES.get(item.sample, "")))
	return facts

static func _research_example(id: String, before: Dictionary, after: Dictionary, recipes: Array, title: String) -> String:
	var vals := _tokens(before, after)
	match id:
		"spoil_ejector":
			return "With room for two units, a six-unit cut stores the two most valuable units and drops the other four. A full pack drops all six."
		"freight_network":
			return "Connect a bore → intake → belt → stockpile. The intake dispatches {belt} and the bore can supply up to {bore_ups} on solid rock. Your bore limit rises from {now_bore_limit} to {bore_limit}.".format(vals)
		"sortation":
			return "Fit an Iron filter on the branch to stockpile A and a Copper filter on the branch to B. Each ore takes its matching branch. Your bore limit rises from {now_bore_limit} to {bore_limit}.".format(vals)
	var line := change_example(before, after, title)
	if line != "":
		return line
	if not recipes.is_empty():
		return "Afterwards the workshop can fabricate %s." % _names(Catalog.RECIPES, recipes)
	return ""

static func _ore(eco, ore: String) -> Dictionary:
	var info: Dictionary = Catalog.ORES[ore]
	var facts := _empty("Ore", str(info.name))
	var amount: int = eco.amount_of(ore)
	var unit: float = float(info.price) * eco.sale_multiplier(ore)
	var lot: int = eco._sale_value(ore)
	facts.what = "%d cr per unit." % int(info.price)
	if eco.sale_multiplier(ore) > 1.0:
		facts.what = "%d cr per unit at base price, %s cr with your trade bonus." % [int(info.price), String.num(unit, 2)]
	facts.use = "Sell it for credits, or keep it for the recipes listed below. Found: %s" % ORE_SOURCES.get(ore, "everywhere it is listed in the survey.")
	facts.example = "Your %d %s sell for %d cr." % [amount, info.name, lot] if amount > 0 else "Twenty units sell for %d cr." % roundi(20 * unit)
	facts.compare_label = "Now → after selling this lot"
	facts.stats = [
		{"key": "lot", "label": "In cargo", "now": str(amount), "next": "0", "same": amount == 0, "better": false},
		{"key": "credits", "label": "Credits", "now": str(eco.credits), "next": str(eco.credits + lot), "same": lot == 0, "better": true},
	]
	var users := used_in(ore)
	if not users.is_empty():
		facts.unlocks.append("Keep for: " + _names(Catalog.RECIPES, users))
	return facts

static func _sell_all(eco) -> Dictionary:
	var facts := _empty("Ore", "Sell entire cargo")
	var total: int = eco.cargo_value()
	facts.what = "Sells every ore in your backpack%s at once." % (" and pod" if eco._vehicle_accessible() else "")
	facts.use = "Sell before a long trip so the full hold is free. Selling never touches kits or equipment."
	var best := ""
	var best_value := 0
	for ore in Catalog.ORES:
		var value: int = eco._sale_value(ore)
		if value > best_value:
			best = ore
			best_value = value
	facts.example = "%s is the most valuable lot at %d of the %d cr." % [Catalog.ORES[best].name, best_value, total] if best != "" else "Mine some ore, then sell it here."
	facts.compare_label = "Now → after selling"
	facts.stats = [
		{"key": "cargo", "label": "Cargo used", "now": "%d/%d" % [eco.cargo_used(), eco.hold_capacity()], "next": "0/%d" % eco.hold_capacity(), "same": eco.cargo_used() == 0, "better": true},
		{"key": "credits", "label": "Credits", "now": str(eco.credits), "next": str(eco.credits + total), "same": total == 0, "better": true},
	]
	return facts

static func _freight(eco) -> Dictionary:
	var offer: Dictionary = eco.freight_offer()
	var facts := _empty("Logistics", offer.title)
	facts.what = "Permanent backpack and hopper space for this expedition. Includes deployed auto-bores."
	facts.use = "Land on a different world to unlock each rank. Buy unlocked ranks here whenever you can afford them."
	if eco.next_landing_xp() > 0:
		facts.notes.append("Next new world · +%d XP and one more rank available." % eco.next_landing_xp())
	if not offer.has("price"):
		facts.example = "All ranks installed. " + offer.detail
		return facts
	var before := metrics(eco)
	var after := _with(eco, func(copy): copy.freight_rank += 1)
	facts.example = "With three bores, this rank buffers %d extra ore across their hoppers." % (3 * eco.HOPPER_PER_RANK)
	facts.compare_label = "Now → after buying"
	facts.stats = compare(before, after, ["cargo", "bore_capacity"])
	if eco.metric("visited") <= eco.freight_rank:
		facts.requires.append("Distinct landings · %d/%d" % [eco.metric("visited"), eco.freight_rank + 1])
	if eco.credits < offer.price:
		facts.requires.append("Earn %d more credits." % (offer.price - eco.credits))
	else:
		facts.notes.append("%d cr left after purchase." % (eco.credits - offer.price))
	return facts

static func _stock(eco, item: String) -> Dictionary:
	var article: Dictionary = Catalog.STOCK[item]
	var facts := _empty("Supplies", str(article.name))
	var price: int = eco.stock_price(item)
	var before := metrics(eco)
	var after := before
	var keys: Array = []
	if item == "hovercraft":
		after = _with(eco, func(copy): copy._equipment["hovercraft"] = true)
		keys = ["hover_speed", "hover_height", "hover_radius", "hover_reach", "hover_cycle"]
	elif item == "extractor":
		keys = BORE_METRICS
	elif item == "dynamite":
		keys = ["blast_radius", "blast_depth", "blast_pockets"]
	var rec: Dictionary = Catalog.RECIPES.get(item, {})
	facts.what = str(rec.get("desc", "Ready-made supplies, delivered to your kit locker."))
	var advice := _advice(item, before, after)
	facts.use = advice[0] if advice[0] != "" else str(GROUP_USE.get(_group(item), GROUP_USE.Construction))
	facts.example = advice[1]
	facts.compare_label = "Now → after buying"
	facts.stats = compare(before, after, keys, true)
	if item != "hovercraft":
		var held := int(eco.items.get(item, 0))
		facts.stats.push_front({"key": "stock", "label": "On hand", "now": str(held), "next": str(held + 1), "same": false, "better": true})
	facts.stats.push_front({"key": "credits", "label": "Credits", "now": str(eco.credits), "next": str(eco.credits - price), "same": false, "better": false})
	if not rec.is_empty():
		var ore_value := 0
		for ore in rec.cost:
			ore_value += int(rec.cost[ore]) * int(Catalog.ORES[ore].price)
		var batch := 0
		for product in outputs(item):
			batch += int(outputs(item)[product])
		facts.notes.append("Fabricating it instead costs ore worth about %d cr per unit at base prices." % roundi(float(ore_value) / batch))
	if int(article.get("level", 1)) > 1:
		facts.requires.append("Level %d (you are level %d)" % [int(article.level), eco.level])
	if item == "extractor":
		facts.notes.append("You can run %d bores at once." % bore_limit(eco))
	return facts

## A tool with no recipe, such as the survey pick every pilot starts with.
static func _tool(eco, id: String) -> Dictionary:
	var facts := _empty("Tool", str(Catalog.TOOLS[id].name))
	var before := metrics(eco)
	var after := _with(eco, func(copy): copy.equip(id))
	facts.what = "The starting hand tool. Every pilot owns one."
	facts.compare_label = "Equipped %s → %s" % [eco.tool_name(), Catalog.TOOLS[id].name]
	facts.stats = compare(before, after, TOOL_METRICS, true)
	var advice := _advice(id, before, after)
	facts.use = advice[0]
	facts.example = advice[1]
	return facts
