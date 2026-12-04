extends RefCounted
## Distances are meters inward from the surface of a 22 m radius planet.
## Weight controls the mix in natural seams. Each seed also places a few
## solid pockets with the listed count and approximate radius (in meters).
const BANDS := [
	{"id": Blocks.COAL,     "min_depth": 1.0,  "max_depth": 11.0, "weight": 4.0, "pockets": 10, "pocket_radius": 1.0},
	{"id": Blocks.QUARTZ,   "min_depth": 1.5,  "max_depth": 8.0,  "weight": 2.8, "pockets": 8,  "pocket_radius": 1.0},
	{"id": Blocks.IRON,     "min_depth": 2.5,  "max_depth": 17.0, "weight": 3.4, "pockets": 10, "pocket_radius": 1.2},
	{"id": Blocks.GOLD,     "min_depth": 5.0,  "max_depth": 18.5, "weight": 2.1, "pockets": 6,  "pocket_radius": 1.0},
	{"id": Blocks.AMETHYST, "min_depth": 6.0,  "max_depth": 14.0, "weight": 1.5, "pockets": 5,  "pocket_radius": 0.95},
	{"id": Blocks.SAPPHIRE, "min_depth": 7.0,  "max_depth": 18.5, "weight": 1.4, "pockets": 4,  "pocket_radius": 0.90},
	{"id": Blocks.RUBY,     "min_depth": 9.0,  "max_depth": 19.0, "weight": 1.2, "pockets": 4,  "pocket_radius": 0.90},
	{"id": Blocks.EMERALD,  "min_depth": 11.0, "max_depth": 19.5, "weight": 1.0, "pockets": 3,  "pocket_radius": 0.85},
	{"id": Blocks.DIAMOND,  "min_depth": 13.5, "max_depth": 20.0, "weight": 0.7, "pockets": 3,  "pocket_radius": 0.80},
	{"id": Blocks.HELIODOR, "min_depth": 15.0, "max_depth": 20.0, "weight": 0.4, "pockets": 2,  "pocket_radius": 0.85},
	{"id": Blocks.STARSTONE,"min_depth": 17.0, "max_depth": 20.0, "weight": 0.3, "pockets": 2,  "pocket_radius": 0.80},
]
