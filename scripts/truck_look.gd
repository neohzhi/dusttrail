extends RefCounted
## A truck's "look": seven customisable part colours, a paint finish and the five upgrade levels (so other players see
## your winch and nitro bottles). Stored as a flat Array of ints so it can be saved, sent over the network and compared:
##   [paint, accent, trim, rims, caliper, lamps, glow, finish, engine, tyres, suspension, nitro, winch]
## Colours are 0xRRGGBB.

const TruckDefs := preload("res://scripts/truck_defs.gd")

const PARTS := ["paint", "accent", "trim", "rims", "caliper", "lamps", "glow"]
const PART_LABEL := {"paint": "BODY PAINT", "accent": "STRIPES & TRIM LINES", "trim": "BUMPERS & CLADDING", "rims": "WHEELS", "caliper": "BRAKES & HOOKS", "lamps": "HEADLIGHTS", "glow": "UNDERGLOW & PLASMA"}
const PART_HINT := {
	"paint": "The main colour of the body, doors and roof.",
	"accent": "Racing stripes on the hood and roof, side lines, door roundels and the tyre sidewall ring.",
	"trim": "Bumpers, flares, sills and the plastic cladding.",
	"rims": "Alloy wheels. Hub caps and bolts stay bright.",
	"caliper": "Brake calipers and recovery hooks.",
	"lamps": "Tint of the headlight and light-bar LEDs.",
	"glow": "Underglow strips and the plasma effects of top-tier upgrades.",
}
const DEFAULTS := {"accent": 0xf2f2f2, "trim": 0x0b0b0d, "rims": 0x2a2b2f, "caliper": 0xc41a10, "lamps": 0xfff0c0, "glow": 0x19d9ff}
const FINISHES := ["GLOSS", "METALLIC", "MATTE", "PEARL", "CANDY", "CHROME"]
const FINISH_HINT := ["Deep clear-coat shine", "Fine metal flake", "Flat, modern, no reflections", "Colour-shifting edge glow", "Rich, saturated, wet look", "Mirror finish"]
const N := 13
const LV := 8     # index of the first upgrade level


static func pack(c: Color) -> int:
	return (int(round(c.r * 255.0)) << 16) | (int(round(c.g * 255.0)) << 8) | int(round(c.b * 255.0))


static func unpack(v: int) -> Color:
	return Color(float((v >> 16) & 255) / 255.0, float((v >> 8) & 255) / 255.0, float(v & 255) / 255.0)


static func default_look(color_idx: int = 0) -> Array:
	var ci := clampi(color_idx, 0, TruckDefs.COLORS.size() - 1)
	return [pack(TruckDefs.COLORS[ci]), DEFAULTS["accent"], DEFAULTS["trim"], DEFAULTS["rims"], DEFAULTS["caliper"], DEFAULTS["lamps"], DEFAULTS["glow"], 0, 0, 0, 0, 0, 0]


## Always returns a valid 13-int look (missing / bad data falls back to the preset colour).
static func sanitize(a: Variant, color_idx: int = 0) -> Array:
	var base := default_look(color_idx)
	if not (a is Array) or (a as Array).size() != N:
		return base
	var out: Array = []
	for i in N:
		var v: Variant = (a as Array)[i]
		var iv := int(v) if (v is int or v is float) else int(base[i])
		if i < 7:
			iv = clampi(iv, 0, 0xffffff)
		elif i == 7:
			iv = clampi(iv, 0, FINISHES.size() - 1)
		else:
			iv = clampi(iv, 0, 5)
		out.append(iv)
	return out


static func part_color(look: Array, part: String) -> Color:
	return unpack(int(look[PARTS.find(part)]))


static func set_part(look: Array, part: String, c: Color) -> void:
	look[PARTS.find(part)] = pack(c)


static func level(look: Array, upgrade_idx: int) -> int:
	return int(look[LV + upgrade_idx])


## [truck, colour, look] with a guaranteed look - what every car and every loadout comparison uses.
static func norm_loadout(lo: Array) -> Array:
	var ci := int(lo[1]) if lo.size() > 1 else 0
	var look: Variant = lo[2] if lo.size() > 2 else null
	return [int(lo[0]), ci, sanitize(look, ci)]


## The local player's saved look for a truck, with the live upgrade levels filled in.
static func for_player(truck: int, color_idx: int) -> Array:
	var look := sanitize(Profile.looks.get(str(truck), null), color_idx)
	if not Profile.looks.has(str(truck)):
		look = default_look(color_idx)
	for i in 5:
		look[LV + i] = Profile.up_level(truck, i)
	return look


# ------------------------------------------------------------------ materials
static func make_mats(look: Array) -> Dictionary:
	var paint := TruckDefs.paint_mat(unpack(int(look[0])))
	var accent := _plain(0.35, 0.25)
	var trim := _plain(0.78, 0.0)
	var rims := _plain(0.30, 0.9)
	var rim_b := _plain(0.22, 1.0)
	rim_b.albedo_color = Color(0.78, 0.80, 0.85)
	var caliper := _plain(0.4, 0.4)
	var lamp := _emit(1.0)
	var led := _emit(2.0)
	var glow := _emit(2.6)
	var core := _emit(3.2)
	var m := {"MAT_Paint": paint, "MAT_Accent": accent, "MAT_Trim": trim, "MAT_Rim": rims, "MAT_RimBright": rim_b, "MAT_Red": caliper,
		"MAT_Head": lamp, "MAT_LED": led, "MAT_Glow": glow, "MAT_Core": core}
	apply_look(m, look)
	return m


static func _plain(rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.roughness = rough
	m.metallic = metal
	m.vertex_color_use_as_albedo = true
	return m


static func _emit(e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.emission_enabled = true
	m.emission_energy_multiplier = e
	m.vertex_color_use_as_albedo = false
	return m


## Recolour an existing set of materials in place (live preview in the garage; no rebuild).
static func apply_look(m: Dictionary, look: Array) -> void:
	var pc := unpack(int(look[0]))
	set_finish(m["MAT_Paint"], pc, int(look[7]))
	(m["MAT_Accent"] as StandardMaterial3D).albedo_color = unpack(int(look[1]))
	(m["MAT_Trim"] as StandardMaterial3D).albedo_color = unpack(int(look[2]))
	(m["MAT_Rim"] as StandardMaterial3D).albedo_color = unpack(int(look[3]))
	(m["MAT_Red"] as StandardMaterial3D).albedo_color = unpack(int(look[4]))
	var lc := unpack(int(look[5]))
	for k in ["MAT_Head", "MAT_LED"]:
		var e: StandardMaterial3D = m[k]
		e.albedo_color = lc
		e.emission = lc
	var gc := unpack(int(look[6]))
	for k in ["MAT_Glow", "MAT_Core"]:
		var g: StandardMaterial3D = m[k]
		g.albedo_color = gc
		g.emission = gc


static func set_finish(p: StandardMaterial3D, c: Color, finish: int) -> void:
	p.albedo_color = c
	p.rim_enabled = false
	p.clearcoat_enabled = true
	match finish:
		1:   # METALLIC
			p.metallic = 0.88
			p.metallic_specular = 0.8
			p.roughness = 0.30
			p.clearcoat = 0.8
			p.clearcoat_roughness = 0.08
		2:   # MATTE
			p.metallic = 0.12
			p.metallic_specular = 0.3
			p.roughness = 0.86
			p.clearcoat_enabled = false
		3:   # PEARL: colour-shifting rim light
			p.metallic = 0.62
			p.metallic_specular = 0.7
			p.roughness = 0.22
			p.clearcoat = 1.0
			p.clearcoat_roughness = 0.05
			p.rim_enabled = true
			p.rim = 0.9
			p.rim_tint = 0.5
		4:   # CANDY
			p.albedo_color = c.darkened(0.12)
			p.metallic = 0.96
			p.metallic_specular = 1.0
			p.roughness = 0.14
			p.clearcoat = 1.0
			p.clearcoat_roughness = 0.02
		5:   # CHROME
			p.albedo_color = c.lerp(Color(0.92, 0.93, 0.96), 0.72)
			p.metallic = 1.0
			p.metallic_specular = 1.0
			p.roughness = 0.07
			p.clearcoat_enabled = false
		_:   # GLOSS
			p.metallic = 0.62
			p.metallic_specular = 0.7
			p.roughness = 0.30
			p.clearcoat = 1.0
			p.clearcoat_roughness = 0.06
