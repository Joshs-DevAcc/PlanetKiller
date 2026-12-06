extends SceneTree
## Quick runner for the base-building checks alone:
##   godot --headless --path . -s res://tests/kit_runner.gd
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await load("res://solar/industry/kit_checks.gd").run(self, _check)
	print("KIT CHECKS: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures else 0)

func _check(ok: bool, label: String) -> void:
	if ok: print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)
