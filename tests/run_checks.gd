extends SceneTree
## Runs one checks file quickly: godot --headless --path . -s res://tests/run_checks.gd -- res://path/to_checks.gd
var failures := 0
func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var path: String = OS.get_cmdline_user_args()[0]
	var script = load(path)
	if script == null or not script.can_instantiate():
		print("could not load ", path)
		quit(2)
		return
	var arguments: int = 0
	for method in script.get_script_method_list():
		if method.name == "run":
			arguments = method.args.size()
	if arguments == 1:
		script.run(_check)
	else:
		await script.run(self, _check)
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1
