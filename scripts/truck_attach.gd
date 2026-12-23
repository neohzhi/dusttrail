extends RefCounted
## Upgrade hardware from res://models/inner_<truck>.glb: engine bay, suspension, nitro bottles and winch, each with tier
## add-ons (Name_Base, Name_T1 ... Name_T5). In the world only the externally visible kit (nitro + winch) is added; the garage
## adds everything and can x-ray the body to show the rest.

const Assets := preload("res://scripts/assets.gd")
const TruckLook := preload("res://scripts/truck_look.gd")

## upgrade index (Profile.UPGRADES order) -> node-name prefix. Tyres have no internal hardware (they live on the wheels).
const GROUPS := {0: "Engine", 2: "Susp", 3: "Nitro", 4: "Winch"}


## Returns a Node3D with meta "groups": {upgrade_idx: {tier: [MeshInstance3D]}} and "hs": {name: Vector3}.
static func build(d: Dictionary, mats: Dictionary, look: Array, only_external: bool) -> Node3D:
	var src: Node3D = Assets.instance("inner_" + String(d["name"]).to_lower())
	if src == null:
		return null
	var root := Node3D.new()
	root.name = "Attach"
	var swap: Dictionary = {}
	for k in ["MAT_Accent", "MAT_Trim", "MAT_Red", "MAT_Glow", "MAT_Core", "MAT_LED"]:
		if mats.has(k):
			swap[k] = mats[k]
	var groups := {}
	var hs := {}
	for c in src.get_children():
		if str(c.name).begins_with("HS_"):
			hs[str(c.name)] = (c as Node3D).position
	var nodes: Array = []
	Assets._walk(src, nodes)
	var by_prefix := {}
	for k in GROUPS.keys():
		by_prefix[GROUPS[k]] = k
	for n in nodes:
		var mi := n as MeshInstance3D
		var nm := str(mi.name)
		var prefix := nm.get_slice("_", 0)
		if not by_prefix.has(prefix):
			continue
		var up: int = by_prefix[prefix]
		if only_external and up != 3 and up != 4:
			continue
		var tier := 0
		var suffix := nm.get_slice("_", 1)
		if suffix.begins_with("T"):
			tier = int(suffix.substr(1))
		var out := MeshInstance3D.new()
		out.mesh = mi.mesh
		out.name = nm
		root.add_child(out)
		if not groups.has(up):
			groups[up] = {}
		if not (groups[up] as Dictionary).has(tier):
			groups[up][tier] = []
		(groups[up][tier] as Array).append(out)
	Assets.dress(root, swap)
	src.free()
	root.set_meta("groups", groups)
	root.set_meta("hs", hs)
	set_levels(root, look)
	return root


## Show every tier up to the level stored in the look.
static func set_levels(root: Node, look: Array) -> void:
	var groups: Dictionary = root.get_meta("groups", {})
	for up in groups.keys():
		var lv := TruckLook.level(look, int(up))
		for tier in (groups[up] as Dictionary).keys():
			for mi in groups[up][tier]:
				(mi as MeshInstance3D).visible = int(tier) <= lv


static func add_external(body: Node3D, d: Dictionary, mats: Dictionary, look: Array) -> Node3D:
	if mats.is_empty():
		return null
	var a := build(d, mats, look, true)
	if a != null:
		body.add_child(a)
	return a
