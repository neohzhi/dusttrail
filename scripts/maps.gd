extends RefCounted
## Map presets: terrain shape, palette, sky/fog/sun, props and surface grip.

# surface ids
const GRASS := 0
const MUD := 1
const ICE := 2
const SAND := 3
const ROCK := 4
const SNOW := 5
const GRAVEL := 6
const HARDPACK := 7
const DIRT := 8

const SURF_NAMES := ["Grass", "Mud", "Ice", "Sand", "Rock", "Snow", "Gravel", "Hardpack", "Dirt"]
const SURF_GRIP := [1.0, 0.58, 0.26, 0.78, 1.1, 0.72, 0.85, 1.05, 1.0]

const MAPS := [
	{
		"flora": {"lo": Color(0.035, 0.12, 0.06), "hi": Color(0.16, 0.33, 0.13), "top": Color(0.4, 0.55, 0.2), "bark": Color(0.22, 0.15, 0.10)},
		"rule": 0, "backdrop": "alps", "night": false, "water_kind": "water", "heroes": ["falls", "arch", "balloons"], "tags": "Waterfall  •  Stone arch  •  Mirror lake", "vol": 0.006, "glow": 0.85, "peak": Color(0.96, 0.97, 1.0), "mount": Color(0.20, 0.27, 0.27), "name": "Highlands", "weather": "motes", "desc": "Misty pine hills, mud bogs and ponds. Fast gravel-dirt road, forgiving grip.",
		"freq": 0.006, "oct": 4, "amp": 24.0, "ridge": 8.0, "terrace": 0.0, "water": -9.0,
		"sky_top": Color("1f66cf"), "sky_hor": Color("c4e6fb"), "fog": Color("b9d8ee"), "fog_d": 0.00085,
		"sun": Color("fff0d4"), "sun_e": 0.85, "sun_rot": Vector3(-48, 35, 0), "exposure": 0.85,
		"props": "pine", "rocks": 224, "trees": 544, "rock_col": Color(0.45, 0.43, 0.41),
		"detail": Color(0.18, 0.32, 0.10), "detail_n": 1536, "rock_top": Color(0.50, 0.62, 0.36), "clouds": 0.5,
		"grass_n": 48000, "grass_base": Color(0.07, 0.20, 0.05), "grass_tip": Color(0.44, 0.68, 0.20), "grass_ok": [0],
		"pal": {0: Color(0.20, 0.31, 0.14), 1: Color(0.20, 0.14, 0.09), 3: Color(0.50, 0.43, 0.29), 4: Color(0.40, 0.37, 0.34), 5: Color(0.86, 0.88, 0.92), 8: Color(0.46, 0.35, 0.24), 6: Color(0.50, 0.45, 0.39)},
	},
	{
		"flora": {"lo": Color(0.12, 0.26, 0.11), "hi": Color(0.40, 0.56, 0.26), "top": Color(0.7, 0.75, 0.3), "bark": Color(0.30, 0.2, 0.12)},
		"rule": 1, "backdrop": "dunes", "night": false, "water_kind": "water", "heroes": ["pyramids", "obelisks", "balloons"], "tags": "Pyramids  •  Lost obelisks  •  Endless sand", "vol": 0.005, "glow": 0.9, "peak": Color(0.92, 0.74, 0.50), "mount": Color(0.66, 0.46, 0.30), "name": "Dunes", "weather": "dust", "desc": "Endless sand dunes, cacti and hard-pack flats. Soft sand saps your grip.",
		"freq": 0.005, "oct": 3, "amp": 20.0, "ridge": -15.0, "terrace": 0.0, "water": -999.0,
		"sky_top": Color("1457b8"), "sky_hor": Color("ffd796"), "fog": Color("eec58a"), "fog_d": 0.0007,
		"sun": Color("ffd08a"), "sun_e": 0.95, "sun_rot": Vector3(-23, 50, 0), "exposure": 0.76,
		"props": "cactus", "rocks": 144, "trees": 384, "rock_col": Color(0.52, 0.42, 0.33),
		"detail": Color(0.50, 0.42, 0.22), "detail_n": 1600, "rock_top": Color(0.75, 0.62, 0.45), "clouds": 0.22,
		"grass_n": 14400, "grass_base": Color(0.40, 0.33, 0.14), "grass_tip": Color(0.80, 0.70, 0.38), "grass_ok": [3, 6, 7],
		"pal": {3: Color(0.66, 0.52, 0.33), 7: Color(0.60, 0.47, 0.32), 4: Color(0.46, 0.34, 0.26), 6: Color(0.62, 0.52, 0.40), 8: Color(0.58, 0.44, 0.30)},
	},
	{
		"flora": {"lo": Color(0.04, 0.15, 0.11), "hi": Color(0.15, 0.31, 0.25), "top": Color(0.94, 0.96, 1.0), "bark": Color(0.22, 0.16, 0.12)},
		"rule": 2, "backdrop": "alps", "night": false, "water_kind": "water", "heroes": ["crystals", "arch", "lanterns"], "tags": "Ice spires  •  Frozen arch  •  Black ice", "vol": 0.006, "glow": 0.5, "peak": Color(0.95, 0.97, 1.0), "mount": Color(0.30, 0.38, 0.52), "name": "Snow Peaks", "weather": "snow", "desc": "Frozen valleys and drifts. The icy lakes have almost no grip at all.",
		"freq": 0.0055, "oct": 4, "amp": 28.0, "ridge": 10.0, "terrace": 0.0, "water": -999.0,
		"sky_top": Color("2f6cc0"), "sky_hor": Color("dcecfb"), "fog": Color("d3e0ee"), "fog_d": 0.0013,
		"sun": Color("f3f7ff"), "sun_e": 0.62, "sun_rot": Vector3(-35, 20, 0), "exposure": 0.6,
		"props": "snowpine", "rocks": 192, "trees": 480, "rock_col": Color(0.40, 0.42, 0.46),
		"detail": Color(0.78, 0.83, 0.90), "detail_n": 1440, "rock_top": Color(0.95, 0.97, 1.0), "clouds": 0.58,
		"grass_n": 10240, "grass_base": Color(0.30, 0.24, 0.10), "grass_tip": Color(0.72, 0.62, 0.34), "grass_ok": [5],
		"pal": {5: Color(0.80, 0.85, 0.92), 2: Color(0.46, 0.64, 0.80), 4: Color(0.36, 0.38, 0.42), 1: Color(0.40, 0.34, 0.29), 6: Color(0.34, 0.35, 0.38), 7: Color(0.55, 0.60, 0.68)},
	},
	{
		"flora": {"lo": Color(0.20, 0.17, 0.08), "hi": Color(0.42, 0.40, 0.20), "top": Color(0.6, 0.5, 0.3), "bark": Color(0.30, 0.20, 0.12)},
		"rule": 3, "backdrop": "mesa", "night": false, "water_kind": "water", "heroes": ["arch", "hoodoos", "balloons"], "tags": "Giant arches  •  Red mesas  •  Balloons", "vol": 0.005, "glow": 0.85, "peak": Color(0.80, 0.52, 0.34), "mount": Color(0.50, 0.22, 0.14), "name": "Badlands", "weather": "embers", "desc": "Red mesas and canyon floors, rock pillars and loose gravel.",
		"freq": 0.0045, "oct": 3, "amp": 30.0, "ridge": 4.0, "terrace": 9.0, "water": -999.0,
		"sky_top": Color("3a76c0"), "sky_hor": Color("f1cba4"), "fog": Color("e4b996"), "fog_d": 0.00105,
		"sun": Color("ffd8a4"), "sun_e": 0.95, "sun_rot": Vector3(-30, 60, 0), "exposure": 0.82,
		"props": "pillar", "rocks": 288, "trees": 176, "rock_col": Color(0.55, 0.30, 0.20),
		"detail": Color(0.50, 0.25, 0.14), "detail_n": 1600, "rock_top": Color(0.75, 0.50, 0.36), "clouds": 0.3,
		"grass_n": 17600, "grass_base": Color(0.34, 0.17, 0.08), "grass_tip": Color(0.70, 0.42, 0.20), "grass_ok": [8, 6, 3],
		"pal": {8: Color(0.56, 0.29, 0.17), 6: Color(0.64, 0.48, 0.36), 3: Color(0.78, 0.60, 0.39), 4: Color(0.42, 0.21, 0.14), 5: Color(0.85, 0.80, 0.74), 7: Color(0.58, 0.40, 0.30)},
	},
	{
		"rule": 0, "backdrop": "fuji", "night": false, "water_kind": "water", "heroes": ["sakura", "torii", "lanterns"], "tags": "Cherry blossom  •  Torii gates  •  Snow cone peak", "vol": 0.008, "glow": 1.0, "peak": Color(0.98, 0.95, 0.97), "mount": Color(0.34, 0.36, 0.55),
		"flora": {"lo": Color(0.06, 0.16, 0.09), "hi": Color(0.20, 0.36, 0.16), "top": Color(1.0, 0.72, 0.84), "bark": Color(0.34, 0.20, 0.15)},
		"name": "Sakura Valley", "rainbow": 0.8, "weather": "petals", "desc": "Blossom groves and torii gates around a mirror lake under a snow-capped cone.",
		"freq": 0.0052, "oct": 3, "amp": 17.0, "ridge": 4.0, "terrace": 0.0, "water": -5.0,
		"sky_top": Color("3470d6"), "sky_hor": Color("ffd9e2"), "fog": Color("e9c6d6"), "fog_d": 0.0009,
		"sun": Color("fff0e4"), "sun_e": 0.95, "sun_rot": Vector3(-30, -48, 0), "exposure": 0.76,
		"props": "sakura", "rocks": 170, "trees": 520, "rock_col": Color(0.42, 0.40, 0.44),
		"detail": Color(0.30, 0.40, 0.16), "detail_n": 1300, "rock_top": Color(0.52, 0.62, 0.34), "clouds": 0.42,
		"grass_n": 46000, "grass_base": Color(0.10, 0.24, 0.07), "grass_tip": Color(0.62, 0.76, 0.30), "grass_ok": [0],
		"pal": {0: Color(0.27, 0.38, 0.17), 1: Color(0.27, 0.18, 0.13), 3: Color(0.62, 0.50, 0.40), 4: Color(0.40, 0.37, 0.40), 5: Color(0.92, 0.90, 0.95), 8: Color(0.56, 0.38, 0.32), 6: Color(0.58, 0.48, 0.46)},
	},
	{
		"rule": 2, "backdrop": "fjord", "night": true, "water_kind": "water", "heroes": ["lighthouse", "bergs", "lanterns"], "tags": "Aurora  •  Lighthouse  •  Sky lanterns", "vol": 0.008, "glow": 1.25, "peak": Color(0.62, 0.74, 0.92), "mount": Color(0.05, 0.09, 0.17),
		"flora": {"lo": Color(0.03, 0.12, 0.12), "hi": Color(0.10, 0.26, 0.25), "top": Color(0.82, 0.90, 1.0), "bark": Color(0.14, 0.11, 0.10)},
		"name": "Aurora Fjord", "weather": "snow", "desc": "A polar night of green curtains, black mirror water and one turning lighthouse.",
		"freq": 0.0055, "oct": 4, "amp": 25.0, "ridge": 9.0, "terrace": 0.0, "water": -5.5,
		"sky_top": Color("040a1e"), "sky_hor": Color("163152"), "fog": Color("12263f"), "fog_d": 0.0010,
		"sun": Color("9db8ff"), "sun_e": 0.55, "sun_rot": Vector3(-34, -140, 0), "exposure": 1.05,
		"props": "snowpine", "rocks": 200, "trees": 440, "rock_col": Color(0.22, 0.26, 0.34),
		"detail": Color(0.50, 0.60, 0.72), "detail_n": 1100, "rock_top": Color(0.80, 0.88, 1.0), "clouds": 0.18,
		"grass_n": 9000, "grass_base": Color(0.16, 0.18, 0.16), "grass_tip": Color(0.42, 0.52, 0.50), "grass_ok": [5],
		"pal": {5: Color(0.62, 0.72, 0.88), 2: Color(0.30, 0.52, 0.70), 4: Color(0.17, 0.21, 0.29), 1: Color(0.22, 0.21, 0.22), 6: Color(0.26, 0.29, 0.36), 7: Color(0.40, 0.48, 0.62)},
	},
	{
		"rule": 3, "backdrop": "volcano", "night": false, "water_kind": "lava", "heroes": ["volcano", "obsidian", "arch"], "tags": "Live volcano  •  Lava lakes  •  Obsidian", "vol": 0.010, "glow": 1.3, "peak": Color(0.20, 0.12, 0.11), "mount": Color(0.09, 0.055, 0.06),
		"flora": {"lo": Color(0.10, 0.07, 0.06), "hi": Color(0.22, 0.14, 0.10), "top": Color(0.9, 0.35, 0.1), "bark": Color(0.08, 0.06, 0.055)},
		"name": "Ember Caldera", "weather": "ash", "desc": "Glowing lava lakes, black basalt and an erupting cone on the horizon.",
		"freq": 0.0048, "oct": 3, "amp": 26.0, "ridge": 6.0, "terrace": 7.0, "water": -10.0,
		"sky_top": Color("150a18"), "sky_hor": Color("a8361a"), "fog": Color("4a1a16"), "fog_d": 0.0012,
		"sun": Color("ffa874"), "sun_e": 0.8, "sun_rot": Vector3(-28, 130, 0), "exposure": 1.1,
		"props": "volcanic", "rocks": 320, "trees": 200, "rock_col": Color(0.15, 0.12, 0.12),
		"detail": Color(0.12, 0.09, 0.08), "detail_n": 800, "rock_top": Color(0.30, 0.18, 0.14), "clouds": 0.62,
		"grass_n": 5000, "grass_base": Color(0.10, 0.06, 0.04), "grass_tip": Color(0.62, 0.30, 0.12), "grass_ok": [8, 6],
		"pal": {8: Color(0.17, 0.11, 0.10), 6: Color(0.25, 0.20, 0.19), 3: Color(0.30, 0.21, 0.16), 4: Color(0.11, 0.09, 0.095), 5: Color(0.5, 0.45, 0.44), 7: Color(0.20, 0.15, 0.14)},
	},
	{
		"rule": 1, "backdrop": "karst", "night": false, "water_kind": "water", "heroes": ["falls", "seastacks", "balloons"], "tags": "Turquoise caustics  •  Palms  •  Waterfall", "vol": 0.004, "glow": 0.9, "peak": Color(0.36, 0.62, 0.30), "mount": Color(0.17, 0.32, 0.30),
		"flora": {"lo": Color(0.04, 0.22, 0.10), "hi": Color(0.26, 0.52, 0.16), "top": Color(0.8, 0.85, 0.3), "bark": Color(0.36, 0.25, 0.14)},
		"name": "Azure Lagoon", "rainbow": 1.0, "weather": "motes", "desc": "White sand, shallow turquoise water full of dancing light, palms and sea stacks.",
		"freq": 0.0058, "oct": 3, "amp": 15.0, "ridge": 3.0, "terrace": 0.0, "water": -2.2,
		"sky_top": Color("0f55c4"), "sky_hor": Color("a9e2f8"), "fog": Color("bfe6f0"), "fog_d": 0.0006,
		"sun": Color("fff0d0"), "sun_e": 1.0, "sun_rot": Vector3(-46, -30, 0), "exposure": 0.72,
		"props": "palm", "rocks": 150, "trees": 440, "rock_col": Color(0.56, 0.50, 0.42),
		"detail": Color(0.18, 0.40, 0.14), "detail_n": 1300, "rock_top": Color(0.42, 0.62, 0.30), "clouds": 0.34,
		"grass_n": 26000, "grass_base": Color(0.14, 0.34, 0.10), "grass_tip": Color(0.62, 0.80, 0.28), "grass_ok": [7],
		"pal": {3: Color(0.86, 0.74, 0.52), 7: Color(0.33, 0.46, 0.18), 4: Color(0.50, 0.45, 0.38), 6: Color(0.76, 0.68, 0.52), 8: Color(0.66, 0.50, 0.32)},
	},
]


static func get_map(i: int) -> Dictionary:
	return MAPS[clampi(i, 0, MAPS.size() - 1)]
