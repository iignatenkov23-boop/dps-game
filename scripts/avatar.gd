extends RefCounted
# Персонаж Microsoft Rocketbox (MIT): скелет, анимации, позы рук, жилет ДПС.

const DIR := "res://assets/people/"
static var _anims := {}

var root: Node3D          # узел Human
var model: Node3D
var skel: Skeleton3D
var player: AnimationPlayer
var female := false
var hand := -1
var vest_parts := 0
var _bones := {}
var _to_root := Transform3D.IDENTITY
var _current := ""

static func find(n: Node, type: String) -> Node:
	if n.is_class(type):
		return n
	for c in n.get_children():
		var f := find(c, type)
		if f != null:
			return f
	return null

static func rel(node: Node, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var p := node
	while p != top and p is Node3D:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf

func bone(part: String) -> int:
	if _bones.has(part):
		return _bones[part]
	var found := -1
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i).to_lower().replace("_", " ")
		if n.ends_with(part):
			found = i
			break
	_bones[part] = found
	return found

func at(part: String) -> Vector3:
	var i := bone(part)
	return _to_root * skel.get_bone_global_pose(i).origin if i >= 0 else Vector3.ZERO

func setup(owner: Node3D, name: String, cop: bool) -> bool:
	var path := DIR + name + "/Export/" + name + ".fbx"
	if not ResourceLoader.exists(path):
		return false
	root = owner
	female = name.begins_with("Female")
	model = load(path).instantiate()
	root.add_child(model)
	skel = find(model, "Skeleton3D")
	if skel == null:
		model.queue_free()
		return false
	_fit()
	_materials(name, model)
	_animations()
	hand = bone("r hand")
	if cop:
		_vest()
	return true

# рост 1,78 м, ступни на земле, лицом в +Z
func _fit() -> void:
	_to_root = rel(skel, root)
	var head := at("head")
	var foot := at("r foot")
	var toe := at("r toe0")
	var h := absf(head.y - foot.y)
	var k := 1.62 / maxf(h, 0.001)
	var turn := Basis(Vector3.UP, PI if toe.z < foot.z else 0.0)
	model.transform = Transform3D(turn.scaled(Vector3.ONE * k), Vector3.ZERO) * model.transform
	_to_root = rel(skel, root)
	var lift := 0.09 - at("r foot").y
	var centre := at("pelvis")
	model.position += Vector3(-centre.x, lift, -centre.z)
	_to_root = rel(skel, root)

func _tex(name: String, file: String) -> Texture2D:
	var p := DIR + name + "/Textures/" + file
	return load(p) if ResourceLoader.exists(p) else null

func _materials(name: String, n: Node) -> void:
	if n is MeshInstance3D:
		n.visibility_range_end = 75.0
		for i in n.mesh.get_surface_count():
			var src: Material = n.get_active_material(i)
			if src == null:
				continue
			var base := String(src.resource_name).to_lower()
			var color := _tex(name, base + "_color.tga")
			if color == null:
				continue
			var m := StandardMaterial3D.new()
			m.albedo_texture = color
			m.roughness = 0.8
			var nor := _tex(name, base + "_normal.tga")
			if nor != null:
				m.normal_enabled = true
				m.normal_texture = nor
			if base.contains("opacity"):
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
			n.set_surface_override_material(i, m)
	for c in n.get_children():
		_materials(name, c)

static func _load_anim(file: String) -> Animation:
	if _anims.has(file):
		return _anims[file]
	var out: Animation = null
	var path := DIR + "anim/" + file + ".fbx"
	if ResourceLoader.exists(path):
		var scene: Node = load(path).instantiate()
		var ap: AnimationPlayer = find(scene, "AnimationPlayer")
		if ap != null:
			for n in ap.get_animation_list():
				var a := ap.get_animation(n)
				if out == null or a.length > out.length:
					out = a
		scene.free()
	_anims[file] = out
	return out

# дорожки переносятся на скелет персонажа, перемещение вперёд вырезается
func _retarget(src: Animation) -> Animation:
	var a: Animation = src.duplicate(true)
	var to_skel := String(model.get_path_to(skel))
	for t in range(a.get_track_count() - 1, -1, -1):
		var p := a.track_get_path(t)
		if p.get_subname_count() == 0:
			a.remove_track(t)
			continue
		var b := String(p.get_subname(0))
		var low := b.to_lower().replace("_", " ")
		var is_root := low.ends_with("bip01") or low.ends_with("pelvis")
		var type := a.track_get_type(t)
		if skel.find_bone(b) < 0 or type == Animation.TYPE_SCALE_3D or (type == Animation.TYPE_POSITION_3D and not is_root):
			a.remove_track(t)
			continue
		if type == Animation.TYPE_POSITION_3D and a.track_get_key_count(t) > 1:
			var last := a.track_get_key_count(t) - 1
			var drift: Vector3 = a.track_get_key_value(t, last) - a.track_get_key_value(t, 0)
			for k in last + 1:
				var v: Vector3 = a.track_get_key_value(t, k)
				a.track_set_key_value(t, k, v - drift * (a.track_get_key_time(t, k) / a.length))
		a.track_set_path(t, NodePath(to_skel + ":" + b))
	a.loop_mode = Animation.LOOP_LINEAR
	return a

func _animations() -> void:
	player = AnimationPlayer.new()
	model.add_child(player)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var lib := AnimationLibrary.new()
	var sex := "f" if female else "m"
	for k in ["idle", "walk", "run"]:
		var src := _load_anim(sex + "_" + k)
		if src != null:
			lib.add_animation(k, _retarget(src))
	player.add_animation_library("", lib)

func _point(upper: String, lower: String, dir: Vector3) -> void:
	var i := bone(upper)
	var j := bone(lower)
	if i < 0 or j < 0:
		return
	var d := (_to_root.basis.inverse() * dir).normalized()
	var g := skel.get_bone_global_pose(i)
	var cur := (skel.get_bone_global_pose(j).origin - g.origin).normalized()
	var want := Basis(Quaternion(cur, d)) * g.basis
	var parent := skel.get_bone_parent(i)
	var local := skel.get_bone_global_pose(parent).basis.inverse() * want if parent >= 0 else want
	skel.set_bone_pose_rotation(i, local.orthonormalized().get_rotation_quaternion())

func animate(d: float, speed: float, pose: String) -> void:
	var v := absf(speed)
	var clip := "idle" if v < 0.2 else ("run" if v > 3.5 and player.has_animation("run") else "walk")
	if player.has_animation(clip):
		if clip != _current:
			_current = clip
			player.play(clip, 0.2)
			player.seek(randf() * player.current_animation_length, false)
		var rate := 1.0 if clip == "idle" else signf(speed) * v / (4.0 if clip == "run" else 1.35)
		player.advance(d * rate)
	match pose:
		"aim":
			for s in [["r", 1.0], ["l", -1.0]]:
				_point(s[0] + " upperarm", s[0] + " forearm", Vector3(s[1] * 0.2, -0.08, 1.0))
				_point(s[0] + " forearm", s[0] + " hand", Vector3(s[1] * 0.28, 0.02, 1.0))
		"surrender":
			for s in [["r", -1.0], ["l", 1.0]]:
				_point(s[0] + " upperarm", s[0] + " forearm", Vector3(s[1], 0.35, 0.1))
				_point(s[0] + " forearm", s[0] + " hand", Vector3(s[1] * 0.15, 1.0, 0.1))
		"wave":
			var t := Time.get_ticks_msec() / 1000.0
			_point("r upperarm", "r forearm", Vector3(-0.7, -0.05, 0.7))
			_point("r forearm", "r hand", Vector3(-0.3, 0.35 + sin(t * 7.0) * 0.6, 0.8))

# сигнальный жилет: копия треугольников туловища, чуть снаружи формы
func _vest() -> void:
	var low := at("pelvis").y
	var high := at("neck").y
	var y0 := low + (high - low) * 0.22
	var y1 := high - (high - low) * 0.04
	var half := absf(at("r upperarm").x - at("l upperarm").x) * 0.47
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color(0.72, 0.92, 0.03)
	yellow.emission_enabled = true
	yellow.emission = Color(0.72, 0.92, 0.03)
	yellow.emission_energy_multiplier = 0.12
	yellow.cull_mode = BaseMaterial3D.CULL_DISABLED
	var silver := yellow.duplicate()
	silver.albedo_color = Color(0.85, 0.87, 0.9)
	silver.emission = silver.albedo_color
	var meshes: Array = []
	_meshes(model, meshes)
	var front := 0.0
	var back := 0.0
	for mi in meshes:
		var bind_bone: int = mi.skin.get_bind_bone(0)
		if bind_bone < 0:
			bind_bone = skel.find_bone(mi.skin.get_bind_name(0))
		var xf: Transform3D = _to_root * skel.get_bone_global_rest(bind_bone) * mi.skin.get_bind_pose(0)
		var inv := xf.basis.inverse()
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(s)
			if mat != null and not String(mat.resource_name).to_lower().contains("body"):
				continue
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			var stripe := PackedInt32Array()
			var pos := PackedVector3Array()
			pos.resize(verts.size())
			for v in verts.size():
				pos[v] = xf * verts[v]
			for t in range(0, idx.size(), 3):
				var c := (pos[idx[t]] + pos[idx[t + 1]] + pos[idx[t + 2]]) / 3.0
				if c.y < y0 or c.y > y1 or absf(c.x) > half:
					continue
				var band := fposmod((c.y - y0) / (y1 - y0), 0.34) < 0.07 and c.y < y0 + (y1 - y0) * 0.6
				for j in 3:
					if band:
						stripe.push_back(idx[t + j])
					else:
						keep.push_back(idx[t + j])
				if absf(c.y - (y0 + y1) * 0.56) < 0.08 and absf(c.x) < 0.08:
					front = maxf(front, c.z)
					back = minf(back, c.z)
			for v in verts.size():
				verts[v] += (inv * ((xf.basis * norms[v]).normalized() * 0.014))
			arr[Mesh.ARRAY_VERTEX] = verts
			var flags := 0
			if arr[Mesh.ARRAY_BONES] != null and arr[Mesh.ARRAY_BONES].size() == verts.size() * 8:
				flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
			for set_ in [[keep, yellow], [stripe, silver]]:
				if set_[0].is_empty():
					continue
				arr[Mesh.ARRAY_INDEX] = set_[0]
				var am := ArrayMesh.new()
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
				var out := MeshInstance3D.new()
				out.mesh = am
				out.material_override = set_[1]
				out.skin = mi.skin
				out.transform = mi.transform
				mi.get_parent().add_child(out)
				out.skeleton = out.get_path_to(skel)
				vest_parts += 1
	var spine := bone("spine2")
	if spine < 0 or front == 0.0:
		return
	var holder := BoneAttachment3D.new()
	skel.add_child(holder)
	holder.bone_idx = spine
	var rest := _to_root * skel.get_bone_global_pose(spine)
	for side in [[front + 0.03, 0.0], [back - 0.03, PI]]:
		var l := Label3D.new()
		l.text = "ДПС"
		l.font_size = 48
		l.pixel_size = 0.0017
		l.modulate = Color(0.02, 0.05, 0.25)
		l.outline_modulate = Color(0.72, 0.92, 0.03)
		holder.add_child(l)
		var want := Transform3D(Basis(Vector3.UP, side[1]), Vector3(0, (y0 + y1) * 0.56, side[0]))
		l.transform = rest.affine_inverse() * want

func _meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D and n.skin != null:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)
