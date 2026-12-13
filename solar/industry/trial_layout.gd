extends RefCounted
## A short sunlit factory on Vesper. Poses were surveyed using the build tool
## on the virgin seed. The bore draws copper, quartz and iron from the terrain.
const SEED := 15731
const BODY := 0
const BORE_POSITION := Vector3(-7.463685, -3.1566818, 15.552471)
const PILOT_POSE := Transform3D(
	Basis(Vector3(0.7550493, -0.3124211, 0.5764493), Vector3(-0.6526457, -0.4424356, 0.6150645), Vector3(0.0628826, -0.8406211, -0.5379609)),
	Vector3(-12.709444, -8.615870, 11.977597))
const PILOT_PITCH := -0.545376
const PIECES := [
	{"kind":"inlet", "site":1, "body":BODY, "anchored":true, "port_version":1,
		"pose":Transform3D(
			Basis(Vector3(-0.3895323, 0.9210129, -1e-7), Vector3(-0.4923881, -0.20825, 0.8450952), Vector3(0.7783434, 0.3291919, 0.5346159)),
			Vector3(-9.067061, -3.834812, 14.514887))},
	{"kind":"belt", "site":2, "body":BODY, "anchored":true, "port_version":1,
		"pose":Transform3D(
			Basis(Vector3(-0.3895324, 0.9210128, -2e-7), Vector3(-0.6408869, -0.271056, 0.7181871), Vector3(0.6614594, 0.2797572, 0.6958501)),
			Vector3(-11.026356, -4.663474, 12.84046))},
	{"kind":"belt", "site":3, "body":BODY, "anchored":true, "port_version":1, "bend":1,
		"pose":Transform3D(
			Basis(Vector3(-0.3895323, 0.9210128, -2e-7), Vector3(-0.7234913, -0.3059926, 0.6188125), Vector3(0.5699342, 0.2410477, 0.7855388)),
			Vector3(-12.718918, -5.379325, 10.804278))},
	{"kind":"depot", "site":4, "body":BODY, "anchored":true, "port_version":1,
		"pose":Transform3D(
			Basis(Vector3(-0.5672823, -0.2408668, -0.7875113), Vector3(-0.5006201, -0.6584286, 0.5620066), Vector3(-0.6538886, 0.7130603, 0.2529322)),
			Vector3(-14.264399, -2.9576972, 11.17997))}
]
