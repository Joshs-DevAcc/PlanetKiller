extends RefCounted
## A playable plant on untouched terrain. The first cut runs after the pilot lands.
const Layout = preload("res://solar/industry/trial_layout.gd")

static func expedition() -> Dictionary:
	var pose: Transform3D = Layout.PILOT_POSE
	var p := pose.origin
	var q := pose.basis.get_rotation_quaternion()
	return {
		"version": 3, "world": {"layout": 1, "seed": Layout.SEED},
		"pilot": {"mode":"foot", "body":Layout.BODY, "station":false, "position":[p.x,p.y,p.z],
			"rotation":[q.x,q.y,q.z,q.w], "pitch":Layout.PILOT_PITCH, "fuel":100.0},
		"economy": {"level":6, "credits":750,
			"research":{"pannier":true,"chutes":true,"freight_network":true,"sortation":true},
			"items":{"extractor":1,"inlet":2,"belt":12,"depot":2,"filter":2,"splitter":2,"merger":1,"junction":2}},
		"structures": Layout.PIECES.duplicate(true),
		"extractors": [{"pos":Layout.BORE_POSITION,"body":Layout.BODY,"depth":0.65,"route":3,"width":8.0,"sweep_version":1,"timer":0.35,"hopper":{}}],
		"freight":{}, "slot_kind":"tool", "survey":false
	}
