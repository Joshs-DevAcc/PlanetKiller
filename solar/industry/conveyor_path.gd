extends RefCounted
## Centre of the carrying surface in fitting-local XZ. The rear socket is +Z.
const HALF_LENGTH := 1.4
const SURFACE_Y := 0.38
const ORE_Y := 0.49

static func point(bend: int, progress: float) -> Vector3:
	var t := clampf(progress, 0.0, 1.0)
	if bend == 0:
		return Vector3(0.0, 0.0, HALF_LENGTH * (1.0 - 2.0 * t))
	var angle := t * PI * 0.5
	return Vector3(signi(bend) * HALF_LENGTH * (1.0 - cos(angle)), 0.0, HALF_LENGTH * (1.0 - sin(angle)))

static func tangent(bend: int, progress: float) -> Vector3:
	if bend == 0:
		return Vector3.FORWARD
	var angle := clampf(progress, 0.0, 1.0) * PI * 0.5
	return Vector3(signi(bend) * sin(angle), 0.0, -cos(angle))
