extends RefCounted
## Actual controls, connected dependencies, view persistence and route affordances.
const Console = preload("res://solar/console.gd")
const Progress = preload("res://solar/economy/progression.gd")

class RouteFixture extends RefCounted:
	var excavation := 0.25
	func body_count() -> int: return 5
	func body_name(i: int) -> String: return ["Vesper","Rime","Cinder","Lumen","Morrow"][i]
	func is_fractured(_i: int) -> bool: return false
	func can_land(i: int) -> bool: return i==0 or (i==1 and excavation>=0.50)
	func geology(_i: int) -> String: return "Copper shelves"
	func unlock_hint(_i: int) -> String: return "Excavate 50%% of Vesper. Current excavation %d%%." % roundi(excavation*100.0)
	func progress(i: int) -> float: return excavation if i==0 else 0.0
	func route_threshold(_i: int) -> float: return 0.5

static func run(tree: SceneTree, check: Callable) -> bool:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1120,680)
	tree.root.add_child(viewport)
	var ui := Console.new()
	viewport.add_child(ui)
	var eco := Progress.new()
	eco.credits = 400
	var planets := RouteFixture.new()
	ui.configure(eco,planets)
	var actions: Array = []
	ui.command.connect(func(action: String,arg: String):
		actions.append([action,arg])
		if action == "perform":
			eco.perform(ui.tab,arg)
			ui.desk(ui.tab,true)
	)
	ui.station_home()
	var launch := _button(ui,"Deploy to Vesper")
	var build := _button(ui,"Build on station")
	if build: build.pressed.emit()
	check.call(launch != null and actions.has(["build",""]), "the station separates planet deployment from equipping construction")
	if launch:
		launch.pressed.emit()
	check.call(actions.has(["deploy","0"]), "the prominent station action deploys to the first world")
	ui.chart(1,false,false,"",false,false,false,true)
	check.call(_button(ui,"Deploy to Rime") == null and _label_contains(ui,"25%"),"a locked chart destination explains actual excavation and hides deployment")
	planets.excavation=0.50
	ui.chart(1,false,false,"",false,false,false,true)
	check.call(_button(ui,"Deploy to Rime") != null,"the chart enables the route at exactly half excavation")
	ui.desk("research")
	await tree.process_frame
	await tree.process_frame
	var graph = ui.tree_map
	check.call(graph.centers.has("edge") and graph.centers.has("handle") and not graph.centers.has("harmonics"),"the initial skill graph shows the first fork and keeps later tiers folded")
	var initial: int = eco.credits
	_click_graph(graph,"handle")
	var locked := _button(ui,"Research for %d cr" % ui.Catalog.RESEARCH.handle.cost)
	check.call(ui.chosen_skill=="handle" and eco.credits==initial and locked != null and locked.disabled,"clicking a skill inspects its cost and unmet requirements without spending")
	var point: Vector2 = graph.size * Vector2(0.32,0.78)
	var map_point: Vector2 = (point-graph.translation)/graph.scale_factor
	graph.zoom_at(point,1.3)
	check.call(((point-graph.translation)/graph.scale_factor).is_equal_approx(map_point),"skill-map zoom keeps the point under the cursor stationary")
	var old: Vector2 = graph.translation
	_mouse(graph,Vector2(12,12),true)
	var motion := InputEventMouseMotion.new()
	motion.position=Vector2(32,24)
	motion.relative=Vector2(20,12)
	graph._gui_input(motion)
	_mouse(graph,motion.position,false)
	check.call(graph.translation.is_equal_approx(old+motion.relative),"dragging the skill map pans its connected nodes")
	_click_graph(graph,"edge")
	var view: Dictionary = graph.get_view_state()
	var price: int = ui.Catalog.RESEARCH.edge.cost
	var purchase := _button(ui,"Research for %d cr" % price)
	if purchase: purchase.pressed.emit()
	await tree.process_frame
	check.call(eco.credits==initial-price and ui.tree_map.rows["edge"].action=="Installed" and ui.tree_map.centers.has("harmonics"),"explicit research purchase pays once and unfolds the next fork")
	check.call(ui.chosen_skill=="edge" and is_equal_approx(ui.tree_map.scale_factor, view.scale) and ui.tree_map.translation.is_equal_approx(view.translation),"purchasing retains the selected skill and viewing position")
	ui._choose_department("Vehicles")
	for node in ui.find_children("*","Button",true,false):
		if node.text.begins_with("Hovercraft"):
			node.pressed.emit()
	check.call(ui.tree_map.group=="Hovercraft" and ui.tree_map.centers.has("hover_skirt"),"the hovercraft has a directly selectable dedicated skill graph")
	ui.tree_map.show_all(true)
	check.call(ui.tree_map.centers.size()>=5,"preview reveals the later hovercraft skills before purchase")
	ui.desk("contracts")
	var specialist := _button(ui,"Specialist contracts")
	if specialist:
		specialist.pressed.emit()
	check.call(specialist != null and _label_contains(ui,"Commission the freight line") and _button(ui,"Prior commission") != null,"specialist commissions have a dedicated page with clear chain prerequisites")
	var survey := _button(ui,"Survey contracts")
	if survey:
		survey.pressed.emit()
	check.call(survey != null and _label_contains(ui,"First core sample") and not _label_contains(ui,"Comparative cutting lab"),"original survey and atlas contracts remain independently accessible")
	ui.desk("market")
	check.call(_button(ui,"Buy supplies")!=null and _button(ui,"Sell cargo")!=null,"the market separates selling cargo from purchasing stock")
	ui.play()
	ui.metrics("Vesper   ·   12.5% cleared","Survey pick","Level 12   ·   123456 cr   ·   Cargo 160/160   ·   Jet 100%","Mine")
	ui.gauges(1.0,.4,true)
	await tree.process_frame
	await tree.process_frame
	var status: Control = ui.hud_status
	check.call(status.get_global_rect().end.x <= viewport.size.x and status.get_global_rect().position.x >= 0,"long status readouts grow the HUD card inward instead of off screen")
	ui.set_guide({"active":true,"hidden":false,"steps":[["Mine 8 ore",false]],"step":1,"total":6,"label":"FIRST SHIFT  ·  2 / 6","title":"Mine 8 ore","text":"Left-click rock to cut it. Ore lands in your cargo.\n0\u00a0/\u00a08\u00a0ore\nRight-click a rock face to scan what it is worth.","buttons":[],"rows":[]})
	ui.message("Skimrunner online. Space rises, Ctrl or C descends, F dismounts and Q fires the arc pistol at anything that moves.")
	await tree.process_frame
	await tree.process_frame
	var notice_rect: Rect2 = ui.toast_label.get_global_rect()
	var card_rect: Rect2 = ui.guide_card.get_global_rect()
	var prompt_rect: Rect2 = ui.hud_use.get_parent().get_parent().get_global_rect()
	check.call(ui.guide_card.visible and not notice_rect.intersects(card_rect) and not notice_rect.intersects(prompt_rect) and notice_rect.position.y >= 0, "field notices stack clear of the guide card and prompt panel (%s vs %s)" % [notice_rect, card_rect])
	ui.station_home()
	ui.message("Docked. Cargo kept in the hold.")
	await tree.process_frame
	await tree.process_frame
	check.call(not ui.toast_label.get_global_rect().intersects(ui.guide_card.get_global_rect()), "station notices stay clear of the guide card")
	ui.desk("research")
	ui.message("Research complete.")
	await tree.process_frame
	await tree.process_frame
	await tree.process_frame
	var side_panel: Control = ui.inspector.get_parent().get_parent()
	var side_rect: Rect2 = side_panel.get_global_rect()
	check.call(not side_rect.intersects(ui.guide_card.get_global_rect()) and side_rect.end.y > viewport.size.y - 60 and not ui.toast_label.get_global_rect().intersects(ui.guide_card.get_global_rect()), "the research inspector keeps the full page height beside the guide card (%s)" % side_rect)
	var shown: Dictionary = ui.guide.duplicate()
	var hidden_guide: Dictionary = ui.guide.duplicate()
	hidden_guide.hidden = true
	ui.set_guide(hidden_guide)
	ui.desk("research")
	await tree.process_frame
	ui.set_guide(shown)
	await tree.process_frame
	await tree.process_frame
	var map_rect: Rect2 = ui.tree_map.get_global_rect()
	check.call(ui.guide_card.visible and not map_rect.intersects(ui.guide_card.get_global_rect()), "showing the guide again on the skill tree keeps the card clear of the map (%s)" % map_rect)
	ui.play()
	ui.gauges(1.0,.4,true)
	ui.aim("ore","Iron  ·  5 cr")
	ui.strike_feedback([{"text":"+2 Iron","color":Color.ORANGE},{"text":"+1 Basalt","color":Color.GRAY}])
	check.call(ui.hud_fx.aim=="ore" and ui.hud_fx._pickups.size()==2 and is_equal_approx(ui.hud_cargo.value,1.0),"the reticle names ore in reach and strikes float their pickups")
	ui.help()
	check.call(_label_contains(ui,"hovercraft") and _button(ui,"Back")!=null,"the pilot handbook explains vehicle controls and offers a return action")
	viewport.queue_free()
	await tree.process_frame
	return true

static func _mouse(graph: Control, at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=at
	e.pressed=down
	graph._gui_input(e)

static func _click_graph(graph, id: String) -> void:
	var pos: Vector2 = graph.translation + Vector2(graph.centers[id])*graph.scale_factor
	_mouse(graph,pos,true)
	_mouse(graph,pos,false)

static func _button(parent: Node, caption: String) -> Button:
	for node in parent.find_children("*","Button",true,false):
		if node.text==caption:
			return node
	return null

static func _label_contains(parent: Node, fragment: String) -> bool:
	for node in parent.find_children("*","Label",true,false):
		if fragment in node.text:
			return true
	return false
