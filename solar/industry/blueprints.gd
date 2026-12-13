extends RefCounted
## Shared between the workshop, construction palette, snap solver and freight graph.
const PANELS := ["floor", "grate", "platform", "ceiling", "roof", "mount", "foundation", "skylight"]
const WALLS := ["wall", "door", "window", "bulkhead", "support", "glass_wall", "archway", "shutter", "railing"]
const LINKS := ["inlet", "belt", "splitter", "merger", "junction", "filter", "outlet", "collector", "depot"]
const MACHINES := ["inlet","belt","splitter","merger","junction","filter","outlet","collector","depot","workbench","charger","teleporter"]
const KITS := ["floor","grate","platform","ceiling","roof","mount","wall","door","window","bulkhead","support","stairs","inlet","belt","splitter","merger","junction","filter","outlet","collector","depot","workbench","charger","teleporter","foundation","glass_wall","archway","shutter","railing","skylight","ramp","lamp_post","floodlight","beacon","locker","medbay","jump_pad","turret","crusher","flag","planter","crates","mess_table","bench","antenna","wall_lamp","wall_shelf","banner","wall_screen","potted_fern","toolbox","lantern"]
## Base-building fixtures (base_kits.gd): stand anywhere on a deck or open ground,
## hang on walls or sit on tables (decor_snap.gd).
const FIXTURES := ["lamp_post","floodlight","beacon","locker","medbay","jump_pad","turret","crusher","flag","planter","crates","mess_table","bench","antenna","wall_lamp","wall_shelf","banner","wall_screen","potted_fern","toolbox","lantern"]
## Fixtures you right-click to use.
const SERVICES := ["locker","medbay","crusher"]
const STRUCTURES := ["floor","wall","window","door","grate","platform","stairs","support","ceiling","roof","bulkhead","mount","foundation","glass_wall","archway","shutter","railing","skylight","ramp"]
const RECIPES := {
	"first_line":{"name":"First conveyor line","desc":"Build one complete line. Place the bore with 8, then use B to connect an intake, up to four belts and a stockpile.","group":"Industry","cost":{"stone":16,"iron":10,"copper":6},"outputs":{"extractor":1,"inlet":1,"belt":4,"depot":1},"tech":"freight_network"},
	"grate":{"name":"Grated flooring","desc":"Open steel footing for industrial decks","group":"Construction","cost":{"stone":2,"iron":1},"count":2},
	"stairs":{"name":"Switchback stairs","desc":"Climb one story. Aim at the upper tread to snap a landing.","group":"Construction","cost":{"stone":3,"iron":2},"count":1,"tech":"construction_frames"},
	"platform":{"name":"Service platform","desc":"Raised work deck with edge markings","group":"Construction","cost":{"iron":2,"copper":1},"count":2,"tech":"construction_frames"},
	"ceiling":{"name":"Ceiling deck","desc":"Floors the next story when snapped above a wall","group":"Construction","cost":{"stone":3,"iron":1},"count":2,"tech":"construction_frames"},
	"roof":{"name":"Ribbed canopy","desc":"Weather cover with a reinforced crown","group":"Construction","cost":{"iron":2,"stone":3},"count":1,"tech":"construction_frames"},
	"support":{"name":"Structural upright","desc":"Supports one full story and an upper deck","group":"Construction","cost":{"iron":2},"count":2,"tech":"construction_frames"},
	"bulkhead":{"name":"Reinforced bulkhead","desc":"Ribbed industrial wall with a full-height grid socket","group":"Construction","cost":{"iron":3,"stone":2},"count":1,"tech":"construction_frames"},
	"mount":{"name":"Equipment mounting plate","desc":"Centers machinery on a deck with a level socket","group":"Construction","cost":{"iron":2,"copper":1},"count":2,"tech":"construction_frames"},
	"inlet":{"name":"Drill intake","desc":"Aim at a bore to snap its intake in place. Its front socket feeds freshly cut ore onto the first belt.","group":"Industry","cost":{"iron":2,"copper":2},"count":1,"tech":"freight_network"},
	"belt":{"name":"Conveyor belt","desc":"A pack of four segments. Aim near an open socket to join it. Press R for a straight, left or right run.","group":"Industry","cost":{"stone":2,"iron":1},"count":4,"tech":"freight_network"},
	"splitter":{"name":"Freight splitter","desc":"One rear input feeds front and side exits with free capacity.","group":"Industry","cost":{"iron":3,"copper":2},"count":1,"tech":"sortation"},
	"merger":{"name":"Freight merger","desc":"Three inputs share a single forward exit.","group":"Industry","cost":{"iron":3,"copper":2},"count":1,"tech":"sortation"},
	"junction":{"name":"Four-way junction","desc":"Connects and turns freight lines on all four sides.","group":"Industry","cost":{"iron":2,"copper":1},"count":2,"tech":"freight_network"},
	"filter":{"name":"Assay filter","desc":"Right-click to select the only mineral allowed through.","group":"Industry","cost":{"iron":2,"quartz":2},"count":1,"tech":"sortation"},
	"outlet":{"name":"Output connector","desc":"Accepts freight from the rear and discharges on three sides.","group":"Industry","cost":{"iron":1,"copper":1},"count":2,"tech":"freight_network"},
	"collector":{"name":"Base collection unit","desc":"A four-sided transfer fitting. Use it to gather several branches on their way to a stockpile.","group":"Industry","cost":{"stone":4,"copper":3,"iron":2},"count":1,"tech":"freight_network"},
	"depot":{"name":"Central stockpile","desc":"Receives ore directly from incoming belts. Right-click to collect it or deposit cargo. A nearby workbench can spend the contents.","group":"Industry","cost":{"stone":6,"iron":2},"count":1,"tech":"freight_network"},
	"workbench":{"name":"Field workbench","desc":"Opens the workshop at your base. Adjacent stockpiles supply fabrication.","group":"Industry","cost":{"iron":3,"copper":2},"count":1,"tech":"construction_frames"},
	"charger":{"name":"Suit charging pedestal","desc":"Right-click to refill jetpack energy at this base.","group":"Industry","cost":{"copper":4,"crystal":1},"count":1,"tech":"base_power"},
	"teleporter":{"name":"Phase relay pad","desc":"Link two established planetary bases. Right-click for destinations.","group":"Industry","cost":{"cobalt":4,"gold":3,"prism":1},"count":1,"tech":"phase_transit"}
}

static func label(kind: String) -> String:
	if not RECIPES.has(kind):
		var kit: Dictionary = preload("res://solar/industry/base_kits.gd").RECIPES.get(kind,{})
		if kit.has("name"): return str(kit.name)
	return str(RECIPES.get(kind,{}).get("name",kind.capitalize()))

## Pieces that sit on a deck centre or open ground instead of an edge socket.
static func free_standing(kind: String) -> bool:
	return kind in MACHINES or kind in FIXTURES or kind == "ramp"
