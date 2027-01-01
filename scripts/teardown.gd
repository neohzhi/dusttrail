extends RefCounted
## Godot 4.3 frees a node's override materials before it frees the node's render instance. A mesh that carries both a
## whole-mesh override (ghost lap, hologram) and per-surface materials then prints four
## `Parameter "material" is null` errors per surface. Detaching the mesh first prevents it.
## Only call this on nodes that are about to be deleted: they stop being drawn.


static func release(root: Node) -> void:
	if root is GeometryInstance3D:
		RenderingServer.instance_set_base((root as GeometryInstance3D).get_instance(), RID())
	for child in root.get_children(true):
		release(child)
