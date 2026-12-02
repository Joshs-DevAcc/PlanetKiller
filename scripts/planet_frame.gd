class_name PlanetFrame
extends RefCounted
## Transport a local coordinate system to the next surface normal without losing heading.

static func align(frame: Basis, up: Vector3) -> Basis:
	var old_up := frame.y.normalized()
	if old_up.dot(up) < -0.99999:
		return frame.rotated(frame.x.normalized(), PI).orthonormalized()
	return (Basis(Quaternion(old_up, up)) * frame).orthonormalized()


static func heading(frame: Basis, up: Vector3) -> float:
	var back := align(Basis.IDENTITY, up).inverse() * frame.z
	return atan2(back.x, back.z)
