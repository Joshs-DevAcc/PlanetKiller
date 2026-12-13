extends SceneTree
## Emit the actual engine's license and bundled component notices for distribution.
func _initialize() -> void:
	var path := OS.get_cmdline_user_args()[0]
	var out := FileAccess.open(path,FileAccess.WRITE)
	if not out or Engine.get_copyright_info().is_empty():
		quit(1)
		return
	out.store_line("Planet Killer uses Godot Engine " + str(Engine.get_version_info().string))
	out.store_line("https://godotengine.org/license/\n")
	out.store_line(Engine.get_license_text())
	for component in Engine.get_copyright_info():
		out.store_line("\n" + component.name)
		for part in component.parts:
			out.store_line("Files: " + ", ".join(part.files))
			for author in part.copyright:
				out.store_line("Copyright (c) " + author)
			out.store_line("License: " + part.license)
	var licenses := Engine.get_license_info()
	for license in licenses:
		out.store_line("\n" + license + "\n" + licenses[license])
	out.flush()
	var err := out.get_error()
	out.close()
	quit(0 if err == OK else 1)
