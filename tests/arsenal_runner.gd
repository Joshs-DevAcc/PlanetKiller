extends SceneTree
## Quick runner for the arc pistol and grapple checks only:
##   godot --headless --path . -s res://tests/arsenal_runner.gd
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	load("res://solar/frontier.gd").settings_path = "user://arsenal-test-settings.cfg"
	var ok = await load("res://solar/fauna/arsenal_checks.gd").run(self, _check)
	_check(ok == true, "arc pistol and grapple checks completed")
	print("\n%s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_failures += 1
