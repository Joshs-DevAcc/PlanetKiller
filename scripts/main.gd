class_name Main
extends Node3D
## Builds the whole game at startup: sky and sun, the planet, the base, the player and the HUD.
## Also loads your save on start and saves every minute, when you sell, and when you quit.

## Tests turn this off so they always get a fresh planet and don't touch your save.
static var use_saves := true
## Integration tests can run the real slot flow in their own user-data subfolder.
static var save_root: String = SaveGame.DIR
const AUTOSAVE_SECONDS := 60.0

var world: VoxelWorld
var player: Player
var hud: Hud
var shop: Shop
var board: ContractBoard
var spawner: MonsterSpawner
var env: Environment
var sun: DirectionalLight3D
var builder: BaseBuilder
var inventory: InventoryMenu
var survey_map: SurveyMap
var pause_menu: PauseMenu
var tank: DrillTank
var hauler: HaulerBot
var seed_value := 0
var _autosave := AUTOSAVE_SECONDS
var _save_dir: String = SaveGame.DIR
var _save_blocked := false
var _leaving_world := false


func _ready() -> void:
	_setup_environment()
	# Show a loading screen for a couple of frames, then build the planet.
	var loading := _make_loading_screen()
	await get_tree().process_frame
	await get_tree().process_frame

	world = VoxelWorld.new()
	world.name = "World"
	add_child(world)
	_save_dir = SaveGame.active_directory(save_root) if use_saves else save_root
	var state := SaveGame.load_state(_save_dir) if use_saves else {}
	world.legacy_quarry = SaveGame.is_legacy_quarry(state)
	if use_saves and state.is_empty() and _save_dir == save_root and FileAccess.file_exists(save_root + SaveGame.SLOT_FILE):
		world.legacy_quarry = true # Start over in a paired quarry keeps this slot's world type.
	Game.legacy_quarry = world.legacy_quarry
	Game.building = false
	Game.ui_open = false
	Game.from_save(state.get("game", {}))
	seed_value = int(state.get("seed", randi() if use_saves else WorldConfig.SEED))
	var started := Time.get_ticks_msec()
	var dimensions := WorldConfig.LEGACY_WORLD_SIZE if world.legacy_quarry else WorldConfig.WORLD_SIZE
	var s := dimensions / WorldConfig.VOXEL_SIZE
	var survey_data := {}
	var saved_world := SaveGame.load_world(roundi(s.x) * roundi(s.y) * roundi(s.z), _save_dir, survey_data) if not state.is_empty() else []
	_save_blocked = use_saves and ((state.is_empty() and (SaveGame.has_save(_save_dir) or FileAccess.file_exists(_save_dir + SaveGame.WORLD_FILE))) \
			or (not state.is_empty() and saved_world.is_empty()))
	if saved_world.size() >= 2:
		world.generate(seed_value, saved_world[0], saved_world[1],
			survey_data.get("original_m3", -1.0), survey_data.get("excavated", PackedByteArray()))
		if saved_world.size() == 3:
			world.dug_mask = saved_world[2]
	else:
		world.generate(seed_value)
	print("Planet generated in %d ms (meshing %d ms)" % [Time.get_ticks_msec() - started, world.last_build_ms])

	var pad := SellPad.new()
	pad.name = "SellPad"
	pad.position = world.base_position + Vector3(3.0, 0, 0)
	add_child(pad)

	player = Player.new()
	player.name = "Player"
	player.world = world
	player.spawn_position = world.base_position + Vector3(0, 1.0, 3.0)
	add_child(player)

	shop = Shop.new()
	shop.name = "Shop"
	shop.position = world.base_position + Vector3(-3.0, 0, -1.0)
	shop.player = player
	add_child(shop)

	board = ContractBoard.new()
	board.name = "ContractBoard"
	board.position = world.base_position + Vector3(-0.6, 0, -5.0)
	board.player = player
	add_child(board)

	spawner = MonsterSpawner.new()
	spawner.name = "Monsters"
	spawner.player = player
	spawner.world = world
	add_child(spawner)

	builder = BaseBuilder.new()
	builder.name = "Builds"
	builder.player = player
	add_child(builder)

	tank = DrillTank.new()
	tank.name = "DrillTank"
	tank.world = world
	tank.player = player
	tank.garage = world.base_position + Vector3(6.0, 0.1, -5.0)
	add_child(tank)

	hauler = HaulerBot.new()
	hauler.name = "HaulerBot"
	hauler.player = player
	hauler.world = world
	hauler.home = pad.position
	add_child(hauler)

	inventory = InventoryMenu.new()
	inventory.name = "Inventory"
	inventory.player = player
	add_child(inventory)

	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	pause_menu.save_requested.connect(_pause_save)
	pause_menu.switch_world_requested.connect(switch_world)
	add_child(pause_menu)
	if use_saves and _save_dir != save_root:
		pause_menu.set_world_button("Return to original quarry")
	elif use_saves and world.legacy_quarry:
		pause_menu.set_world_button("Visit round planet")

	hud = Hud.new()
	hud.player = player
	hud.shop = shop
	hud.builder = builder
	hud.tank = tank
	hud.board = board
	add_child(hud)

	survey_map = SurveyMap.new()
	survey_map.name = "SurveyMap"
	survey_map.world = world
	survey_map.player = player
	add_child(survey_map)

	if not state.is_empty():
		builder.from_save(state.get("pieces", []))
	shop.start_over_requested.connect(start_over)
	Game.money_changed.connect(_on_money_changed)

	loading.queue_free()
	if _save_blocked:
		Game.show_toast("This save could not be read completely. Its files have been preserved.")
	elif state.is_empty():
		Game.show_toast("Mine a load, then walk onto the green weighbridge to sell it")
	else:
		Game.show_toast("Welcome back! Your save was loaded")


func _on_money_changed(_money: int) -> void:
	_autosave = minf(_autosave, 2.0)


func save_now() -> bool:
	return use_saves and not _save_blocked and not _leaving_world and world != null and builder != null \
			and SaveGame.save(world, builder, seed_value, _save_dir)


func _pause_save(quit_after: bool) -> void:
	if not save_now():
		pause_menu.show_status("Could not save this world. Check the save folder and try again.")
		return
	pause_menu.show_status("Saved")
	if quit_after:
		Game.save_settings()
		get_tree().quit()


func switch_world() -> bool:
	if not use_saves or _leaving_world:
		return false
	var visiting_round := _save_dir == save_root
	if visiting_round and not world.legacy_quarry:
		return false
	if not save_now():
		pause_menu.show_status("Could not save this world. You are still here.")
		return false
	var target := save_root + SaveGame.ROUND_SLOT if visiting_round else save_root
	if not SaveGame.can_visit(target, not visiting_round):
		pause_menu.show_status("The other save could not be opened. You are still here.")
		return false
	if not SaveGame.select_slot(visiting_round, save_root):
		pause_menu.show_status("Could not remember the selected world. You are still here.")
		return false
	if not _reload_world():
		SaveGame.select_slot(not visiting_round, save_root)
		pause_menu.show_status("Could not open the other world.")
		return false
	return true


## The shop's confirmed Start over clears the active world's files only.
func start_over() -> void:
	if _leaving_world:
		return
	if use_saves:
		if world.legacy_quarry and not SaveGame.select_slot(false, save_root):
			Game.show_toast("Could not reset the quarry. Check the save folder.")
			return
		if not SaveGame.delete(_save_dir):
			Game.show_toast("Could not clear this world's save.")
			return
	_reload_world()


func _reload_world() -> bool:
	var tree := get_tree()
	if tree.reload_current_scene() != OK:
		return false
	_leaving_world = true
	Sfx.stop_loop("engine")
	Sfx.stop_loop("drill")
	Sfx.stop_loop("jet")
	Game.ui_open = false
	Game.building = false
	tree.paused = false
	Game.save_settings()
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_now()


func _setup_environment() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/quarry_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	# Screen-space effects. These only show in the default Forward+ renderer.
	var forward_plus: bool = RenderingServer.get_rendering_device() != null and ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method") == "forward_plus"
	env.ssao_enabled = forward_plus
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.5
	env.ssao_power = 1.3
	env.ssil_enabled = forward_plus
	env.ssil_intensity = 0.8
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_bloom = 0.0
	# Distance haze that takes on the sky's color.
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.76, 0.69)
	env.fog_density = 0.006
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.15
	env.fog_aerial_perspective = 0.5
	# A touch more color and contrast.
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.03
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, -52, 0)
	sun.light_color = Color(1.0, 0.89, 0.72)
	sun.light_energy = 1.12
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 110.0
	add_child(sun)


func _make_loading_screen() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 20
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var label := Label.new()
	label.text = "PLANET KILLER\n\nGenerating planet..."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 32)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(label)
	add_child(layer)
	return layer


## Underground gets darker and hazier the deeper you go, and the headlamp brightens.
func _process(delta: float) -> void:
	if player == null:
		return
	_autosave -= delta
	if _autosave <= 0.0:
		_autosave = AUTOSAVE_SECONDS
		save_now()
	var depth := world.depth_at(player.camera.global_position)
	var u := clampf((depth - 3.0) / (12.0 if world.legacy_quarry else 6.0), 0.0, 1.0)
	env.ambient_light_energy = lerpf(0.55, 0.09, u)
	env.fog_light_color = Color(0.78, 0.76, 0.69).lerp(Color(0.095, 0.13, 0.17), u)
	env.fog_density = lerpf(0.006, 0.024, u)
	env.fog_aerial_perspective = lerpf(0.5, 0.0, u)
	player.lamp.light_energy = lerpf(0.45, 1.2, u)
	player.lamp.spot_range = lerpf(18.0, 24.0, u)
