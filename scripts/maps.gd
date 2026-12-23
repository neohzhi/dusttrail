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
		"name": "Highlands", "weather": "motes", "desc": "Misty pine hills, mud bogs and ponds. Fast gravel-dirt road, forgiving grip.",
		"freq": 0.006, "oct": 4, "amp": 24.0, "ridge": 8.0, "terrace": 0.0, "water": -9.0,
		"sky_top": Color("4a82c4"), "sky_hor": Color("b9d3ea"), "fog": Color("b4cade"), "fog_d": 0.00085,
		"sun": Color("fff0d4"), "sun_e": 0.85, "sun_rot": Vector3(-48, 35, 0), "exposure": 0.85,
		"props": "pine", "rocks": 224, "trees": 544, "rock_col": Color(0.45, 0.43, 0.41),
		"detail": Color(0.18, 0.32, 0.10), "detail_n": 1536, "rock_top": Color(0.50, 0.62, 0.36), "clouds": 0.5,
		"grass_n": 48000, "grass_base": Color(0.07, 0.20, 0.05), "grass_tip": Color(0.44, 0.68, 0.20), "grass_ok": [0],
		"pal": {0: Color(0.20, 0.31, 0.14), 1: Color(0.20, 0.14, 0.09), 3: Color(0.50, 0.43, 0.29), 4: Color(0.40, 0.37, 0.34), 5: Color(0.86, 0.88, 0.92), 8: Color(0.46, 0.35, 0.24), 6: Color(0.50, 0.45, 0.39)},
	},
	{
		"flora": {"lo": Color(0.12, 0.26, 0.11), "hi": Color(0.40, 0.56, 0.26), "top": Color(0.7, 0.75, 0.3), "bark": Color(0.30, 0.2, 0.12)},
		"name": "Dunes", "weather": "dust", "desc": "Endless sand dunes, cacti and hard-pack flats. Soft sand saps your grip.",
		"freq": 0.005, "oct": 3, "amp": 20.0, "ridge": -15.0, "terrace": 0.0, "water": -999.0,
		"sky_top": Color("3b7ccf"), "sky_hor": Color("f3dcb4"), "fog": Color("e9d2a8"), "fog_d": 0.0011,
		"sun": Color("ffe3b4"), "sun_e": 0.8, "sun_rot": Vector3(-38, 50, 0), "exposure": 0.78,
		"props": "cactus", "rocks": 144, "trees": 384, "rock_col": Color(0.52, 0.42, 0.33),
		"detail": Color(0.50, 0.42, 0.22), "detail_n": 1600, "rock_top": Color(0.75, 0.62, 0.45), "clouds": 0.22,
		"grass_n": 14400, "grass_base": Color(0.40, 0.33, 0.14), "grass_tip": Color(0.80, 0.70, 0.38), "grass_ok": [3, 6, 7],
		"pal": {3: Color(0.66, 0.52, 0.33), 7: Color(0.60, 0.47, 0.32), 4: Color(0.46, 0.34, 0.26), 6: Color(0.62, 0.52, 0.40), 8: Color(0.58, 0.44, 0.30)},
	},
	{
		"flora": {"lo": Color(0.04, 0.15, 0.11), "hi": Color(0.15, 0.31, 0.25), "top": Color(0.94, 0.96, 1.0), "bark": Color(0.22, 0.16, 0.12)},
		"name": "Snow Peaks", "weather": "snow", "desc": "Frozen valleys and drifts. The icy lakes have almost no grip at all.",
		"freq": 0.0055, "oct": 4, "amp": 28.0, "ridge": 10.0, "terrace": 0.0, "water": -999.0,
		"sky_top": Color("5683b6"), "sky_hor": Color("e0ebf6"), "fog": Color("d3e0ee"), "fog_d": 0.0013,
		"sun": Color("f3f7ff"), "sun_e": 0.62, "sun_rot": Vector3(-35, 20, 0), "exposure": 0.6,
		"props": "snowpine", "rocks": 192, "trees": 480, "rock_col": Color(0.40, 0.42, 0.46),
		"detail": Color(0.78, 0.83, 0.90), "detail_n": 1440, "rock_top": Color(0.95, 0.97, 1.0), "clouds": 0.58,
		"grass_n": 10240, "grass_base": Color(0.30, 0.24, 0.10), "grass_tip": Color(0.72, 0.62, 0.34), "grass_ok": [5],
		"pal": {5: Color(0.80, 0.85, 0.92), 2: Color(0.46, 0.64, 0.80), 4: Color(0.36, 0.38, 0.42), 1: Color(0.40, 0.34, 0.29), 6: Color(0.34, 0.35, 0.38), 7: Color(0.55, 0.60, 0.68)},
	},
	{
		"flora": {"lo": Color(0.20, 0.17, 0.08), "hi": Color(0.42, 0.40, 0.20), "top": Color(0.6, 0.5, 0.3), "bark": Color(0.30, 0.20, 0.12)},
		"name": "Badlands", "weather": "embers", "desc": "Red mesas and canyon floors, rock pillars and loose gravel.",
		"freq": 0.0045, "oct": 3, "amp": 30.0, "ridge": 4.0, "terrace": 9.0, "water": -999.0,
		"sky_top": Color("3a76c0"), "sky_hor": Color("f1cba4"), "fog": Color("e4b996"), "fog_d": 0.00105,
		"sun": Color("ffd8a4"), "sun_e": 0.95, "sun_rot": Vector3(-30, 60, 0), "exposure": 0.82,
		"props": "pillar", "rocks": 288, "trees": 176, "rock_col": Color(0.55, 0.30, 0.20),
		"detail": Color(0.50, 0.25, 0.14), "detail_n": 1600, "rock_top": Color(0.75, 0.50, 0.36), "clouds": 0.3,
		"grass_n": 17600, "grass_base": Color(0.34, 0.17, 0.08), "grass_tip": Color(0.70, 0.42, 0.20), "grass_ok": [8, 6, 3],
		"pal": {8: Color(0.56, 0.29, 0.17), 6: Color(0.64, 0.48, 0.36), 3: Color(0.78, 0.60, 0.39), 4: Color(0.42, 0.21, 0.14), 5: Color(0.85, 0.80, 0.74), 7: Color(0.58, 0.40, 0.30)},
	},
]


static func get_map(i: int) -> Dictionary:
	return MAPS[clampi(i, 0, MAPS.size() - 1)]
