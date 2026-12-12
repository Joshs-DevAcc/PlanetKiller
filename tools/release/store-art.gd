extends SceneTree
## Render the store artwork directly from Cinder, the breakup effect and the title type.
var dest: String
var game
var picture: SubViewport
var camera: Camera3D
var logo: Control
var wash: GradientTexture2D
var face: Font
var mark_width: float
var mark_center: Vector2

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	dest = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(dest)
	load("res://solar/frontier.gd").use_saves = false
	game = load("res://solar/frontier.tscn").instantiate()
	root.add_child(game)
	game.world.regenerate(15731)
	game._title()
	game._open_chart()
	game._command("select","2")
	game.world.fracture(2)
	game._play_breakup(2)
	game.breakup.set_process(false)
	game.breakup._process(2.46)
	picture = SubViewport.new()
	picture.world_3d = game.get_world_3d()
	picture.msaa_3d = Viewport.MSAA_2X
	picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(picture)
	camera = Camera3D.new()
	picture.add_child(camera)
	camera.make_current()
	logo = Control.new()
	picture.add_child(logo)
	logo.draw.connect(draw_logo)
	var type := FontVariation.new()
	type.base_font = game.ui.title_face
	type.spacing_glyph = 3
	face = type
	await shot("header",920,430,.765,.50,.85,.49,.295,.50)
	await shot("small",462,174,.795,.53,1.05,.607,.343,.5)
	await shot("main",1232,706,.742,.49,.79,.475,.284,.495)
	await shot("vertical",748,896,.48,.315,.56,.74,.5,.771)
	await shot("library-capsule",600,900,.49,.315,.55,.84,.5,.769)
	await shot("library-hero",3840,1240,.55,.50,.84,0,0,0)
	picture.disable_3d = true
	picture.transparent_bg = true
	await shot("library-logo",1280,720,.5,.5,1.,.966,.5,.50)
	var icon := Image.new()
	var svg := FileAccess.get_file_as_string("res://art/planet-killer.svg")
	if icon.load_svg_from_string(svg,2.0) != OK:
		quit(1)
		return
	icon.save_png(dest.path_join("shortcut.png"))
	var small := Image.create(184,184,false,Image.FORMAT_RGBA8)
	small.fill(Color("#07151d"))
	icon.resize(184,184,Image.INTERPOLATE_LANCZOS)
	small.blend_rect(icon,Rect2i(0,0,184,184),Vector2i.ZERO)
	small.convert(Image.FORMAT_RGB8)
	small.save_jpg(dest.path_join("community.jpg"),.98)
	game._stop_breakup()
	picture.queue_free()
	game.queue_free()
	await process_frame
	await preload("res://tests/test_audio.gd").drain(root)
	quit()


func shot(title: String, width: int, height: int, x: float, y: float, diameter: float, scale: float, left: float, top: float) -> void:
	picture.size = Vector2i(width,height)
	var size := Vector2(width,height)
	var span: float = game.world.radius_of(2)*2.0/diameter
	var basis := Basis(Vector3.UP,-.19)*Basis(Vector3.RIGHT,-.18)
	camera.fov = 25
	var focus: Vector3 = game.world.center_of(2) - basis.x*span*(x-.5)*size.aspect()+basis.y*span*(y-.5)
	camera.global_transform = Transform3D(basis,focus+basis.z*span*.5/tan(deg_to_rad(camera.fov*.5)))
	mark_width = width*scale
	mark_center = Vector2(left,top)*size
	logo.size = size
	logo.queue_redraw()
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	picture.get_texture().get_image().save_png(dest.path_join(title+".png"))
	print(title, " captured")


func draw_logo() -> void:
	if mark_width == 0: return
	var pt := 240
	var ink := Color("#041017")
	var center := mark_center
	if not picture.transparent_bg:
		var portrait := logo.size.y > logo.size.x
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(ink,.99),Color(ink,.76),Color(ink,0)])
		grad.offsets = PackedFloat32Array([0,.52,1])
		wash = GradientTexture2D.new()
		wash.gradient = grad
		wash.fill_from = Vector2(0,1) if portrait else Vector2.ZERO
		wash.fill_to = Vector2(0,.41) if portrait else Vector2(.69,0)
		logo.draw_texture_rect(wash,Rect2(Vector2.ZERO,logo.size),false)
	for i in 2:
		var word := "PLANET" if i == 0 else "KILLER"
		var color := Color("#fff3d8") if i == 0 else Color("#ff9253")
		var extent := face.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
		var s := mark_width/extent
		var h := mark_width*.249
		var pos := center+Vector2(-.5*mark_width,(-.055 if i==0 else 1.055)*h)
		logo.draw_set_transform(pos,0,Vector2(s,h/(pt*.71)))
		logo.draw_string_outline(face,Vector2.ZERO,word,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,9,Color(ink,.83))
		logo.draw_string(face,Vector2.ZERO,word,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,color)
	logo.draw_set_transform(Vector2.ZERO)
