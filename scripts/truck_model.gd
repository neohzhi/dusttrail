extends RefCounted
## Hard-surface truck bodies: lofted, chamfered panels with separate flares, bumpers, glass and lights.
## Front of every truck is +Z, wheel centres sit at y = 0.

const MeshKit := preload("res://scripts/mesh_kit.gd")
const Assets := preload("res://scripts/assets.gd")
const TruckLook := preload("res://scripts/truck_look.gd")


# ------------------------------------------------------------------ geometry helpers
## Rounded ring in local XY (counter-clockwise from the bottom edge). Each corner is a small bezier arc of `segs`
## pieces (segs + 1 points); `ch` is the corner size. Total points = 4 * (segs + 1).
static func ring(wb: float, wt: float, y0: float, y1: float, ch: float, cb: float = -1.0, segs: int = 3) -> PackedVector2Array:
	var h := maxf(y1 - y0, 0.02)
	var c := minf(ch, h * 0.42)
	var cbot := minf(cb if cb >= 0.0 else ch, h * 0.42)
	var wtb := lerpf(wb, wt, (h - c) / h)
	var wbb := lerpf(wb, wt, cbot / h)
	var corners := [
		[Vector2(wb - cbot, y0), Vector2(wb, y0), Vector2(wbb, y0 + cbot)],
		[Vector2(wtb, y1 - c), Vector2(wt, y1), Vector2(wt - c, y1)],
		[Vector2(-wt + c, y1), Vector2(-wt, y1), Vector2(-wtb, y1 - c)],
		[Vector2(-wbb, y0 + cbot), Vector2(-wb, y0), Vector2(-wb + cbot, y0)]]
	var pts := PackedVector2Array()
	for cr in corners:
		for i in segs + 1:
			var t := float(i) / float(segs)
			var p: Vector2 = (cr[0] as Vector2).lerp(cr[1], t).lerp((cr[1] as Vector2).lerp(cr[2], t), t)
			pts.append(p)
	return pts


## Loft rings [Transform3D, PackedVector2Array] into one surface. Rounded corners shade smoothly, flat sides stay flat
## (separate smooth groups), and `dirt` darkens the lower body towards a dusty off-road tone.
static func loft(rings: Array, st: SurfaceTool, col: Color = Color.WHITE, caps: bool = true, dirt: float = 0.0) -> void:
	var n: int = (rings[0][1] as PackedVector2Array).size()
	var per := maxi(n / 4, 1)
	var worlds: Array = []
	var centres: Array = []
	for r in rings:
		var xf: Transform3D = r[0]
		var pts: PackedVector2Array = r[1]
		var wp := PackedVector3Array()
		var cen := Vector3.ZERO
		for p in pts:
			var v: Vector3 = xf * Vector3(p.x, p.y, 0.0)
			wp.append(v)
			cen += v
		worlds.append(wp)
		centres.append(cen / float(pts.size()))
	var dust := Color(0.50, 0.40, 0.30)
	for i in rings.size() - 1:
		var a: PackedVector3Array = worlds[i]
		var b: PackedVector3Array = worlds[i + 1]
		for j in n:
			var j2 := (j + 1) % n
			var mid: Vector3 = (a[j] + a[j2] + b[j] + b[j2]) * 0.25
			var out: Vector3 = mid - ((centres[i] as Vector3) + (centres[i + 1] as Vector3)) * 0.5
			var g := (10 + j / per) if (j % per) == per - 1 else 1
			st.set_smooth_group(g)
			var ca := _dirty(col, a[j].y, dirt, dust)
			var cb := _dirty(col, b[j].y, dirt, dust)
			var ca2 := _dirty(col, a[j2].y, dirt, dust)
			var cb2 := _dirty(col, b[j2].y, dirt, dust)
			MeshKit._tri(st, a[j], b[j], a[j2], ca, cb, ca2, out)
			MeshKit._tri(st, a[j2], b[j], b[j2], ca2, cb, cb2, out)
	st.set_smooth_group(-1)
	if caps:
		for e in [0, rings.size() - 1]:
			var w: PackedVector3Array = worlds[e]
			var cen2: Vector3 = centres[e]
			var dir: Vector3 = ((centres[e] as Vector3) - (centres[1 if e == 0 else rings.size() - 2] as Vector3))
			for j in n:
				MeshKit._tri(st, cen2, w[j], w[(j + 1) % n], col, col, col, dir)


static func _dirty(col: Color, y: float, dirt: float, dust: Color) -> Color:
	if dirt <= 0.0:
		return col
	return col.lerp(dust, dirt * (1.0 - smoothstep(0.20, 0.80, y)))


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color = Color.WHITE) -> void:
	MeshKit._tri(st, a, b, c, col, col, col, out)
	MeshKit._tri(st, a, c, d, col, col, col, out)


static func _st() -> SurfaceTool:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(-1)      # flat shading: crisp panels and chamfers
	return s


static func _fin(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()


static func _zring(z: float, wb: float, wt: float, y0: float, y1: float, ch: float, cb: float = -1.0) -> Array:
	return [Transform3D(Basis.IDENTITY, Vector3(0, 0, z)), ring(wb, wt, y0, y1, ch, cb)]


## Box with chamfered edges, centred at `pos`.
static func cbox(size: Vector3, ch: float = 0.03) -> ArrayMesh:
	var st := _st()
	var h := size * 0.5
	var rg := ring(h.x, h.x, -h.y, h.y, ch, -1.0, 1)
	loft([[Transform3D(Basis.IDENTITY, Vector3(0, 0, -h.z)), rg], [Transform3D(Basis.IDENTITY, Vector3(0, 0, h.z)), rg]], st)
	return _fin(st)


static func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, nm: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if nm != "":
		mi.name = nm
	parent.add_child(mi)
	return mi


static func _mat(c: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _emit(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m


static func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = 0.62
	m.metallic_specular = 0.7
	m.roughness = 0.30
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.06
	m.vertex_color_use_as_albedo = true
	return m


static func _glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.03, 0.05, 0.07, 0.78)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.6
	m.metallic_specular = 1.0
	m.roughness = 0.03
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# ------------------------------------------------------------------ the truck
static func build_procedural(d: Dictionary, color: Color) -> Node3D:
	var root := Node3D.new()
	var body: Vector3 = d["body"]
	var cab: Vector3 = d["cab"]
	var wx: float = d["wx"]
	var wz: float = d["wz"]
	var wr: float = d["wr"]
	var ww: float = d["ww"]
	var style: int = d["style"]
	var cab_z: float = d["cab_z"]

	var paint := _paint(color)
	var accent_col := Color(0.07, 0.07, 0.08)
	var dark := _mat(Color(0.05, 0.05, 0.06), 0.55, 0.3)
	var plastic := _mat(Color(0.10, 0.10, 0.115), 0.82)
	var steel := _mat(Color(0.62, 0.64, 0.68), 0.28, 1.0)
	var glass := _glass()
	var head_mat := _emit(Color(1.0, 0.95, 0.80), 1.4)
	var tail_mat := _emit(Color(1.0, 0.06, 0.04), 0.9)
	var led_mat := _emit(Color(0.85, 0.95, 1.0), 2.2)
	root.set_meta("head_mat", head_mat)
	root.set_meta("tail_mat", tail_mat)
	root.set_meta("paint_mat", paint)

	var hw := wx - ww * 0.5 - 0.035            # tub half width: sits between the tyres
	var yb := wr * 0.58                        # underside
	var ys := yb + body.y * 1.05               # shoulder line
	var bl := body.z
	var zr := -bl * 0.5
	var zf := bl * 0.5
	var ch := 0.13

	# ---- tub (hood, doors, bed)
	var st := _st()
	var bed := style == 1 or style == 2
	var rear_top := ys - (0.10 if bed else 0.0)
	var rings: Array = [
		_zring(zr, hw * 0.96, hw * 0.96, yb + 0.08, rear_top - 0.02, ch),
		_zring(zr + 0.06, hw, hw, yb, rear_top, ch),
		_zring(zf - bl * 0.34, hw, hw, yb, ys, ch),
		_zring(zf - bl * 0.26, hw, hw * 0.99, yb, ys + 0.01, ch),
		_zring(zf - 0.12, hw * 0.96, hw * 0.93, yb + 0.06, ys - body.y * 0.22, ch),
		_zring(zf, hw * 0.88, hw * 0.84, yb + 0.14, ys - body.y * 0.30, ch * 0.8)]
	loft(rings, st, Color.WHITE, true, 0.55)
	_mi(root, _fin(st), paint, Vector3.ZERO, Vector3.ZERO, "Tub")

	# ---- cabin: paint shell with raked windscreen; separate glass panes sit on top of it
	var zc0 := cab_z - cab.z * 0.5
	var zc1 := cab_z + cab.z * 0.5
	var chh := cab.y * 0.98
	var cwb := hw * 0.99
	var cwt := hw * 0.80
	var st2 := _st()
	var crings: Array = [
		_zring(zc0, cwb * 0.98, cwt * 0.9, ys - 0.05, ys + chh * 0.90, 0.11),
		_zring(zc0 + cab.z * 0.07, cwb, cwt, ys - 0.05, ys + chh, 0.13),
		_zring(zc1 - cab.z * 0.30, cwb, cwt, ys - 0.05, ys + chh, 0.13),
		_zring(zc1, cwb, cwt * 1.1, ys - 0.05, ys + chh * 0.30, 0.09)]
	loft(crings, st2, Color.WHITE, true, 0.12)
	_mi(root, _fin(st2), paint, Vector3.ZERO, Vector3.ZERO, "Cab")

	var roof_y := ys + chh
	var gst := _st()
	var gy0 := ys + chh * 0.20
	var gy1 := roof_y - 0.07
	var half_b := cwb
	var half_t := cwt
	# windscreen (raked), seen from the front
	var wsb := Vector3(0, ys + chh * 0.31, zc1 - 0.015)
	var wst := Vector3(0, roof_y - 0.045, zc1 - cab.z * 0.30 + 0.01)
	var wb := lerpf(half_b, half_t, 0.28)
	var wtp := half_t * 0.93
	var ws_out := Vector3(0, 0.55, 1.0)
	quad(gst, wsb + Vector3(-wb * 0.9, 0, 0), wsb + Vector3(wb * 0.9, 0, 0), wst + Vector3(wtp, 0, 0), wst + Vector3(-wtp, 0, 0), ws_out)
	# rear glass
	var rz := zc0 + 0.012
	quad(gst, Vector3(-half_t * 0.8, gy0 + 0.04, rz), Vector3(half_t * 0.8, gy0 + 0.04, rz), Vector3(half_t * 0.78, gy1, rz), Vector3(-half_t * 0.78, gy1, rz), Vector3(0, 0, -1))
	# side windows: door glass + quarter glass, following the tumblehome
	for sx: float in [-1.0, 1.0]:
		var xa := lerpf(cwb, cwt, (gy0 - (ys - 0.05)) / (chh + 0.05)) + 0.012
		var xb := lerpf(cwb, cwt, (gy1 - (ys - 0.05)) / (chh + 0.05)) + 0.012
		var zs0 := zc1 - cab.z * 0.31
		var zs1 := zc0 + cab.z * 0.36
		var zq1 := zs1 - 0.05
		var zq0 := zc0 + cab.z * 0.10
		var o := Vector3(sx, 0.18, 0)
		quad(gst, Vector3(sx * xa, gy0, zs1), Vector3(sx * xa, gy0, zs0 - 0.08), Vector3(sx * xb, gy1, zs0 - 0.20), Vector3(sx * xb, gy1, zs1), o)
		quad(gst, Vector3(sx * xa, gy0 + 0.02, zq0), Vector3(sx * xa, gy0 + 0.02, zq1), Vector3(sx * xb, gy1, zq1), Vector3(sx * xb, gy1, zq0 + 0.06), o)
	var gm := _fin(gst)
	var ws_node := _mi(root, gm, glass, Vector3.ZERO, Vector3.ZERO, "Windscreen")
	ws_node.set_meta("glass", true)

	# ---- fender flares: an arc loft over each wheel
	var fl_mat := plastic
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var fst := _st()
			var R := wr * 1.07 + 0.025
			var frings: Array = []
			var steps := 9
			for i in steps + 1:
				var th := lerpf(PI * 0.12, PI * 0.88, float(i) / steps)
				var cen := Vector3(sx * wx, sin(th) * R, cos(th) * R + sz * wz)
				var tang := Vector3(0, cos(th), -sin(th))
				var radial := Vector3(0, sin(th), cos(th))
				var bz_ := tang.normalized()
				var by_ := radial
				var bx_ := Vector3(1, 0, 0)
				var xf := Transform3D(Basis(bx_, by_, bz_), cen)
				frings.append([xf, ring(ww * 0.5 + 0.045, ww * 0.5 + 0.045, -0.015, 0.06, 0.025)])
			loft(frings, fst)
			_mi(root, _fin(fst), fl_mat, Vector3.ZERO, Vector3.ZERO, "Flare")

	# ---- bumpers, skid plate, grille
	var fw := wx + ww * 0.5
	var bumper := cbox(Vector3(hw * 2.0 + 0.16, 0.19, 0.30), 0.05)
	_mi(root, bumper, plastic, Vector3(0, yb + 0.20, zf + 0.10))
	_mi(root, cbox(Vector3(hw * 2.0 + 0.14, 0.17, 0.26), 0.05), plastic, Vector3(0, yb + 0.20, zr - 0.08))
	_mi(root, cbox(Vector3(hw * 1.3, 0.05, 0.9), 0.02), steel, Vector3(0, yb - 0.02, zf - 0.45))
	_mi(root, cbox(Vector3(hw * 1.2, 0.34, 0.06), 0.02), dark, Vector3(0, ys - body.y * 0.20, zf + 0.0))
	for k in 4:
		_mi(root, cbox(Vector3(hw * 1.14, 0.02, 0.03), 0.008), steel, Vector3(0, ys - body.y * 0.30 + k * 0.075, zf + 0.04))
	# headlights: housing + glowing lens + DRL strip
	for sx: float in [-1.0, 1.0]:
		var hx := sx * hw * 0.74
		var hy := ys - body.y * 0.20
		_mi(root, cbox(Vector3(0.30, 0.14, 0.10), 0.03), dark, Vector3(hx, hy + 0.01, zf - 0.03))
		_mi(root, cbox(Vector3(0.22, 0.08, 0.03), 0.02), head_mat, Vector3(hx, hy, zf + 0.025))
		_mi(root, cbox(Vector3(0.30, 0.018, 0.02), 0.006), led_mat, Vector3(hx, hy + 0.09, zf + 0.03))
		_mi(root, cbox(Vector3(0.22, 0.10, 0.05), 0.02), tail_mat, Vector3(sx * hw * 0.76, rear_top - 0.20, zr - 0.02))
		# door handle + mirror
		_mi(root, cbox(Vector3(0.012, 0.025, 0.14), 0.005), steel, Vector3(sx * (cwb + 0.008), ys + chh * 0.12, zc0 + cab.z * 0.50))
		_mi(root, cbox(Vector3(0.07, 0.13, 0.18), 0.03), plastic, Vector3(sx * (cwb + 0.10), ys + chh * 0.50, zc1 - cab.z * 0.30), Vector3(0, sx * 12, 0))
		# tow hooks
		_mi(root, cbox(Vector3(0.05, 0.05, 0.12), 0.012), _mat(Color(0.8, 0.1, 0.08), 0.4, 0.5), Vector3(sx * hw * 0.5, yb + 0.12, zf + 0.30))
	_mi(root, cbox(Vector3(0.36, 0.1, 0.012), 0.004), _mat(Color(0.93, 0.93, 0.9), 0.5), Vector3(0, rear_top - 0.30, zr - 0.012))
	# exhaust (dual tips)
	for sx: float in [-1.0, 1.0]:
		_mi(root, MeshKit.lathe(PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.05, 0.34), Vector2(0.042, 0.34)]), 10, true), steel, Vector3(sx * hw * 0.55, yb + 0.04, zr - 0.14), Vector3(90, 0, 0))

	# ---- livery: low-gloss stripe down the bonnet and roof
	var strip_mat := _mat(accent_col, 0.5, 0.1)
	_mi(root, cbox(Vector3(hw * 0.22, 0.012, bl * 0.30), 0.004), strip_mat, Vector3(0, ys + 0.007 - body.y * 0.02, zf - bl * 0.14))
	_mi(root, cbox(Vector3(cwt * 0.3, 0.012, cab.z * 0.55), 0.004), strip_mat, Vector3(0, roof_y + 0.006, cab_z - cab.z * 0.05))
	# side sill / door number plate
	for sx: float in [-1.0, 1.0]:
		_mi(root, cbox(Vector3(0.03, 0.06, bl * 0.62), 0.01), plastic, Vector3(sx * (hw + 0.005), yb + 0.05, 0))

	# ---- per-truck gear
	match style:
		0:  # Scout: roll hoops, spare tyre on the back, spotlights
			_roll_bar(root, cwt, zc0 + 0.1, zc1 - 0.2, roof_y, dark, 0.032)
			_spare(root, d, steel, Vector3(0, ys - 0.30, zr - 0.30))
			_mi(root, cbox(Vector3(cwt * 1.5, 0.06, 0.08), 0.02), led_mat, Vector3(0, roof_y + 0.14, zc1 - 0.25))
		1:  # Ranger: bed rails + tonneau, roof rack, light bar
			_mi(root, cbox(Vector3(hw * 1.9, 0.05, zc0 - zr - 0.12), 0.015), dark, Vector3(0, ys - 0.14, (zr + zc0) * 0.5 - 0.02))
			for sx: float in [-1.0, 1.0]:
				_mi(root, cbox(Vector3(0.05, 0.12, zc0 - zr - 0.02), 0.015), plastic, Vector3(sx * (hw - 0.01), rear_top + 0.04, (zr + zc0) * 0.5))
			_mi(root, cbox(Vector3(hw * 1.9, 0.12, 0.05), 0.015), plastic, Vector3(0, rear_top + 0.04, zr + 0.03))
			_rack(root, cwt, zc0 + 0.14, zc1 - 0.36, roof_y + 0.05, dark)
			_mi(root, cbox(Vector3(cwt * 1.5, 0.055, 0.07), 0.02), led_mat, Vector3(0, roof_y + 0.13, zc1 - 0.34))
			for sx: float in [-1.0, 1.0]:
				_mi(root, cbox(Vector3(0.09, 0.09, 0.09), 0.02), head_mat, Vector3(sx * hw * 0.45, yb + 0.35, zf + 0.30))
		2:  # Hauler: flatbed with cargo, headache rack, stacks, beacon
			_mi(root, cbox(Vector3(hw * 2.1, 0.16, zc0 - zr + 0.05), 0.03), paint, Vector3(0, rear_top + 0.05, (zr + zc0) * 0.5))
			for sx: float in [-1.0, 1.0]:
				_mi(root, cbox(Vector3(0.07, 0.34, zc0 - zr + 0.05), 0.02), paint, Vector3(sx * hw * 1.02, rear_top + 0.30, (zr + zc0) * 0.5))
			_mi(root, cbox(Vector3(hw * 2.0, 0.34, 0.07), 0.02), paint, Vector3(0, rear_top + 0.30, zr + 0.04))
			_mi(root, cbox(Vector3(0.9, 0.6, 0.9), 0.05), _mat(Color(0.42, 0.30, 0.17), 0.9), Vector3(0.38, rear_top + 0.66, zr + 1.2), Vector3(0, 10, 0))
			_mi(root, cbox(Vector3(0.7, 0.5, 0.8), 0.05), _mat(Color(0.16, 0.26, 0.42), 0.6), Vector3(-0.42, rear_top + 0.60, zr + 0.8), Vector3(0, -7, 0))
			_mi(root, cbox(Vector3(hw * 2.0, 0.5, 0.08), 0.02), dark, Vector3(0, rear_top + 0.45, zc0 - 0.08))
			for sx: float in [-1.0, 1.0]:
				_mi(root, MeshKit.lathe(PackedVector2Array([Vector2(0.065, 0.0), Vector2(0.065, 1.3), Vector2(0.055, 1.3)]), 10, true), steel, Vector3(sx * (cwb + 0.10), ys, zc0 + 0.1))
			_mi(root, cbox(Vector3(cwt * 1.7, 0.07, 0.09), 0.02), _emit(Color(1.0, 0.72, 0.25), 1.8), Vector3(0, roof_y + 0.09, zc1 - 0.25))
		3:  # Crawler: full cage, winch, snorkel, bar of spotlights
			_roll_bar(root, cwt + 0.05, zc0 + 0.05, zc1 - 0.15, roof_y + 0.02, dark, 0.036)
			_roll_bar(root, cwt + 0.05, zc0 + cab.z * 0.45, zc1 - 0.15, roof_y + 0.02, dark, 0.036)
			_mi(root, cbox(Vector3(cwt * 1.8, 0.07, 0.09), 0.02), led_mat, Vector3(0, roof_y + 0.16, zc1 - 0.3))
			_mi(root, MeshKit.lathe(PackedVector2Array([Vector2(0.10, -0.32), Vector2(0.10, 0.32)]), 14, true), _mat(Color(0.7, 0.45, 0.08), 0.4, 0.8), Vector3(0, yb + 0.22, zf + 0.34), Vector3(0, 0, 90))
			_mi(root, cbox(Vector3(0.06, cab.y + 0.5, 0.06), 0.015), plastic, Vector3(cwb + 0.08, ys + (cab.y + 0.5) * 0.5, zc1 - 0.2))
			_mi(root, cbox(Vector3(hw * 2.0, 0.09, 0.09), 0.025), _mat(Color(0.12, 0.12, 0.13), 0.5, 0.7), Vector3(0, yb + 0.46, zf + 0.22))
			_spare(root, d, steel, Vector3(0, ys - 0.20, zr - 0.30))

	root.set_meta("layout", {"ys": ys, "yb": yb, "roof_y": roof_y, "zc0": zc0, "zc1": zc1, "hw": hw, "cwb": cwb, "cwt": cwt, "chh": chh, "zf": zf})
	# anything above the roofline is tagged so first-person views can hide it
	for ch_n in root.get_children():
		if ch_n is MeshInstance3D and ch_n.name != "Windscreen" and (ch_n as Node3D).position.y >= roof_y - 0.03:
			ch_n.name = "Roof"
	return root


static func _roll_bar(root: Node3D, half_w: float, z0: float, z1: float, y: float, mat: Material, r: float) -> void:
	var tube := MeshKit.lathe(PackedVector2Array([Vector2(r, 0.0), Vector2(r, 1.0)]), 8, true)
	for z: float in [z0, z1]:
		for sx: float in [-1.0, 1.0]:
			var m := _mi(root, tube, mat, Vector3(sx * half_w, y - 0.5, z))
			m.scale = Vector3(1, 0.55, 1)
		var cross := _mi(root, tube, mat, Vector3(-half_w, y + 0.05, z), Vector3(0, 0, -90))
		cross.scale = Vector3(1, half_w * 2.0, 1)
	for sx: float in [-1.0, 1.0]:
		var lon := _mi(root, tube, mat, Vector3(sx * half_w, y + 0.05, z0), Vector3(90, 0, 0))
		lon.scale = Vector3(1, z1 - z0, 1)


static func _rack(root: Node3D, half_w: float, z0: float, z1: float, y: float, mat: Material) -> void:
	for k in 6:
		_mi(root, cbox(Vector3(half_w * 1.9, 0.02, 0.025), 0.006), mat, Vector3(0, y, lerpf(z0, z1, k / 5.0)))
	for sx: float in [-1.0, 1.0]:
		_mi(root, cbox(Vector3(0.025, 0.035, z1 - z0), 0.006), mat, Vector3(sx * half_w * 0.95, y + 0.02, (z0 + z1) * 0.5))


static func _spare(root: Node3D, d: Dictionary, steel: Material, pos: Vector3) -> void:
	var TD = load("res://scripts/truck_defs.gd")
	var sp := _mi(root, TD.wheel_mesh(d), null, pos, Vector3(90, 0, 0))
	sp.set_surface_override_material(0, TD.tyre_mat())
	sp.set_surface_override_material(1, TD.rim_mat())
	sp.scale = Vector3.ONE * 0.86


## Blender-authored truck (res://models/truck_<name>.glb) dressed with the live look: paint / stripes / trim / lamps / underglow follow
## the player's colours and finish, lamps expose emissive materials the car toggles. Falls back to the procedural body when the model
## is missing. Node names matter to the cockpit view: "Windscreen" and everything named "Roof*" are hidden in first person.
static func build(d: Dictionary, color: Color, look: Array = []) -> Node3D:
	var src: Node3D = Assets.instance("truck_" + String(d["name"]).to_lower())
	if src == null:
		return build_procedural(d, color)
	var lk: Array = look
	if lk.size() != TruckLook.N:
		lk = TruckLook.default_look(0)
		lk[0] = TruckLook.pack(color)
	var root := Node3D.new()
	var mats := TruckLook.make_mats(lk)
	var tail_mat := _emit(Color(1.0, 0.06, 0.04), 0.9)
	var amber_mat := _emit(Color(1.0, 0.62, 0.14), 1.6)
	var swap: Dictionary = mats.duplicate()
	swap["MAT_Tail"] = tail_mat
	swap["MAT_Amber"] = amber_mat
	swap["MAT_Glass"] = _glass()
	swap["MAT_RoofPaint"] = mats["MAT_Paint"]
	if mats.has("MAT_Accent"):
		swap["MAT_RoofAccent"] = mats["MAT_Accent"]
	root.set_meta("head_mat", mats["MAT_Head"])
	root.set_meta("tail_mat", tail_mat)
	root.set_meta("paint_mat", mats["MAT_Paint"])
	root.set_meta("mats", mats)
	var nodes: Array = []
	Assets._walk(src, nodes)
	for n in nodes:
		var mi := n as MeshInstance3D
		var out := MeshInstance3D.new()
		out.mesh = mi.mesh
		out.name = "Windscreen" if mi.name == "Windscreen" else (str(mi.name) if str(mi.name).begins_with("Roof") else "Body")
		for s in mi.mesh.get_surface_count():
			var sm: Material = mi.mesh.surface_get_material(s)
			var key := sm.resource_name if sm != null else ""
			if swap.has(key):
				out.set_surface_override_material(s, swap[key])
			elif sm is BaseMaterial3D:
				var c := (sm as BaseMaterial3D).duplicate() as BaseMaterial3D
				c.vertex_color_use_as_albedo = true
				out.set_surface_override_material(s, c)
		root.add_child(out)
	# the detailed interior: harnesses and trim follow the truck's own colours
	var cab_int := Assets.make("cockpit_" + str(d["name"]).to_lower(), {"MAT_CPaint": mats["MAT_Paint"], "MAT_CStitch": mats.get("MAT_Accent", mats["MAT_Paint"])})
	if cab_int != null:
		cab_int.name = "Cockpit"
		var parts: Array = []
		Assets._walk(cab_int, parts)
		for part in parts:
			(part as GeometryInstance3D).visibility_range_end = 70.0      # nobody can see dashboard knobs from afar
		# the driver's hands exist only for the view from the seat (car.gd shows them there)
		for limb in cab_int.find_children("Hand*", "Node3D", true, false) + cab_int.find_children("Forearm*", "Node3D", true, false):
			(limb as Node3D).visible = false
		root.add_child(cab_int)
	src.free()
	var body: Vector3 = d["body"]
	var cab: Vector3 = d["cab"]
	var hw: float = float(d["wx"]) - float(d["ww"]) * 0.5 - 0.035
	var yb: float = float(d["wr"]) * 0.58
	var ys: float = yb + body.y * 1.05
	var chh: float = cab.y * 0.98
	root.set_meta("layout", {"ys": ys, "yb": yb, "roof_y": ys + chh, "zc0": float(d["cab_z"]) - cab.z * 0.5, "zc1": float(d["cab_z"]) + cab.z * 0.5,
		"hw": hw, "cwb": hw * 0.99, "cwt": hw * 0.80, "chh": chh, "zf": body.z * 0.5})
	return root
