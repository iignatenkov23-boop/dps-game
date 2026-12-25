extends SceneTree
func _dump(n: Node, depth: int) -> void:
	var info := ""
	if n is Node3D:
		info = " pos=%s rot=%s" % [n.position, n.rotation_degrees]
	if n is MeshInstance3D:
		var mats := []
		for i in n.mesh.get_surface_count():
			var m = n.get_active_material(i)
			mats.append(m.resource_name if m else "-")
		info += " aabb=%s mats=%s" % [n.get_aabb(), mats]
	print("  ".repeat(depth), n.name, info)
	for c in n.get_children():
		_dump(c, depth + 1)
func _init() -> void:
	_dump(load("res://assets/car.glb").instantiate(), 0)
	quit()
