extends RefCounted
## Player preferences: stored in a small config file, clamped on read, applied to the live view.
const PATH := "user://solar-settings.cfg"
const DEFAULTS := {"mouse_sensitivity": 1.0, "invert_y": false, "fov": 76.0, "fullscreen": false, "vsync": true, "render_scale": 1.0, "shadows": 2, "ambient_occlusion": true, "glow": true, "music": 0.55,
	"quality": 2, "bounce_light": true, "cave_fog": false, "antialiasing": 1, "headlamp_shadows": true}
const RANGES := {"mouse_sensitivity": Vector2(0.2, 3.0), "fov": Vector2(60.0, 100.0), "render_scale": Vector2(0.5, 1.0), "music": Vector2(0.0, 1.0), "shadows": Vector2(0.0, 2.0),
	"quality": Vector2(0.0, 4.0), "antialiasing": Vector2(0.0, 2.0)}
## Graphics presets. Custom (4) keeps whatever the player chose per setting.
const QUALITY_NAMES := ["Low", "Medium", "High", "Ultra", "Custom"]
const CUSTOM := 4
const PRESETS := [
	{"render_scale": 0.75, "shadows": 0, "ambient_occlusion": false, "glow": false, "bounce_light": false, "cave_fog": false, "antialiasing": 1, "headlamp_shadows": false},
	{"render_scale": 1.0, "shadows": 1, "ambient_occlusion": true, "glow": true, "bounce_light": false, "cave_fog": false, "antialiasing": 1, "headlamp_shadows": false},
	{"render_scale": 1.0, "shadows": 2, "ambient_occlusion": true, "glow": true, "bounce_light": true, "cave_fog": false, "antialiasing": 1, "headlamp_shadows": true},
	{"render_scale": 1.0, "shadows": 2, "ambient_occlusion": true, "glow": true, "bounce_light": true, "cave_fog": true, "antialiasing": 2, "headlamp_shadows": true},
]
## Keys a preset controls. Changing one of them switches the preset to Custom.
static func preset_keys() -> Array:
	return PRESETS[0].keys()

## Merges a change into current values, switching to Custom when the player
## overrides a single preset-controlled setting, then sanitizes.
static func change(current: Dictionary, delta: Dictionary) -> Dictionary:
	var merged := current.duplicate()
	merged.merge(delta, true)
	var quality := int(current.get("quality", DEFAULTS["quality"]))
	if not delta.has("quality") and quality < CUSTOM:
		for key: String in delta:
			# Compare with what the preset dictates: the menu may already
			# have written the new value into `current`.
			if key in preset_keys() and str(delta[key]) != str(PRESETS[quality][key]):
				merged["quality"] = CUSTOM
	return sanitize(merged)

## Defaults merged over `values`, each converted to the default's type and clamped.
static func sanitize(values: Dictionary) -> Dictionary:
	var result := {}
	for key: String in DEFAULTS:
		var fallback: Variant = DEFAULTS[key]
		var value: Variant = values.get(key, fallback)
		if typeof(value) not in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT]:
			value = fallback
		match typeof(fallback):
			TYPE_BOOL: value = bool(value)
			TYPE_INT: value = int(value)
			TYPE_FLOAT: value = float(value)
		if RANGES.has(key):
			var span: Vector2 = RANGES[key]
			value = clampi(int(value), int(span.x), int(span.y)) if typeof(fallback) == TYPE_INT else clampf(float(value), span.x, span.y)
		result[key] = value
	var quality: int = result["quality"]
	if quality < CUSTOM:
		for key: String in PRESETS[quality]:
			result[key] = PRESETS[quality][key]
	return result

## Parses the "key=value" text of a setting command; empty when the key is unknown.
static func parse(argument: String) -> Dictionary:
	var at := argument.find("=")
	if at < 0: return {}
	var key := argument.substr(0, at)
	var text := argument.substr(at + 1)
	if not DEFAULTS.has(key): return {}
	var value: Variant = text
	match typeof(DEFAULTS[key]):
		TYPE_BOOL: value = text in ["true", "1", "on"]
		TYPE_INT: value = text.to_int()
		TYPE_FLOAT: value = text.to_float()
	return {key: value}

static func read(path := PATH) -> Dictionary:
	var file := ConfigFile.new()
	var values := {}
	if file.load(path) == OK:
		for key: String in DEFAULTS:
			if file.has_section_key("settings", key):
				values[key] = file.get_value("settings", key)
		# Files written before presets keep the player's own video choices.
		if not values.has("quality"):
			values["quality"] = CUSTOM
	return sanitize(values)

static func write(values: Dictionary, path := PATH) -> bool:
	var file := ConfigFile.new()
	var clean := sanitize(values)
	for key: String in clean:
		file.set_value("settings", key, clean[key])
	return file.save(path) == OK

static func apply(values: Dictionary, viewport: Viewport, environment: Environment, sun: DirectionalLight3D) -> void:
	var v := sanitize(values)
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.window_get_mode()
		var is_full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if bool(v["fullscreen"]) and not is_full:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif not bool(v["fullscreen"]) and is_full:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var wanted := DisplayServer.VSYNC_ENABLED if v["vsync"] else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode() != wanted:
			DisplayServer.window_set_vsync_mode(wanted)
	if viewport != null:
		viewport.scaling_3d_scale = v["render_scale"]
	if viewport != null:
		var aa: int = v["antialiasing"]
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
		viewport.msaa_3d = Viewport.MSAA_2X if aa == 2 else Viewport.MSAA_DISABLED
	if environment != null:
		environment.ssao_enabled = v["ambient_occlusion"]
		environment.glow_enabled = v["glow"]
		if environment.has_meta(&"bounce_supported"):
			environment.ssil_enabled = bool(v["bounce_light"]) and bool(environment.get_meta(&"bounce_supported"))
		environment.set_meta(&"cave_fog", bool(v["cave_fog"]))
		environment.set_meta(&"headlamp_shadows", bool(v["headlamp_shadows"]))
	if sun != null:
		var quality: int = v["shadows"]
		sun.shadow_enabled = quality > 0
		sun.directional_shadow_max_distance = 85.0 if quality >= 2 else 45.0
		if quality > 0:
			RenderingServer.directional_shadow_atlas_set_size(4096 if quality >= 2 else 2048, true)
