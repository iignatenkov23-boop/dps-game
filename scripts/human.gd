extends Node3D
# Человек из частей с суставами; шаг, жезл, прицеливание, поднятые руки.

var hips: Array[Node3D] = []
var knees: Array[Node3D] = []
var arms: Array[Node3D] = []
var elbows: Array[Node3D] = []
var baton: Node3D
var gun: Node3D
var pose := ""
var avatar: RefCounted = null
var _cop := false
var _gun_hand := false
const Avatar := preload("res://scripts/avatar.gd")
const CIVIL := ["Male_Adult_01", "Female_Adult_01", "Male_Adult_05", "Female_Adult_05", "Male_Adult_08", "Female_Adult_09", "Male_Adult_12"]
static var _next := 0
var _ph := 0.0
var _mats := {}

func _m(col: Color, emit := 0.0) -> StandardMaterial3D:
	var key := str(col) + str(emit)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.85
		if emit > 0.0:
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = emit
		_mats[key] = m
	return _mats[key]

func _part(parent: Node3D, mesh: Mesh, col: Color, pos: Vector3, scl := Vector3.ONE, emit := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _m(col, emit)
	mi.position = pos
	mi.scale = scl
	mi.visibility_range_end = 75.0
	parent.add_child(mi)
	return mi

func _cap(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 3
	return c

func _ball(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 7
	return s

func _bx(v: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = v
	return b

func _joint(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

func build(shirt: Color, pants: Color, cop := false, hair := Color(0.1, 0.07, 0.05)) -> void:
	_cop = cop
	var a := Avatar.new()
	var who: String = "Police_Male_03" if cop else CIVIL[_next % CIVIL.size()]
	if not cop:
		_next += 1
	if a.setup(self, who, cop):
		avatar = a
		if cop:
			baton = Node3D.new()
			add_child(baton)
			for i in 6:
				_part(baton, _cap(0.022, 0.09), Color.WHITE if i % 2 == 0 else Color(0.02, 0.02, 0.02), Vector3(0, 0, i * 0.068), Vector3.ONE, 0.3 if i % 2 == 0 else 0.0).rotation.x = PI * 0.5
			baton.visible = false
			arm_gun()
		return
	var skin := Color(0.68, 0.49, 0.39)
	var shoe := Color(0.03, 0.03, 0.035)
	_part(self, _cap(0.17, 0.4), pants, Vector3(0, 0.98, 0), Vector3(1.05, 0.8, 0.75))
	_part(self, _cap(0.19, 0.66), shirt, Vector3(0, 1.27, 0), Vector3(1.1, 1.0, 0.68))
	_part(self, _cap(0.055, 0.16), skin, Vector3(0, 1.6, 0))
	_part(self, _ball(0.12), skin, Vector3(0, 1.73, 0), Vector3(0.95, 1.12, 1.0))
	_part(self, _ball(0.125), hair, Vector3(0, 1.79, -0.035), Vector3(1.0, 0.8, 0.95))
	for side in [-1.0, 1.0]:
		_part(self, _ball(0.016), Color(0.05, 0.04, 0.04), Vector3(side * 0.042, 1.745, 0.112))
		var hip := _joint(self, Vector3(side * 0.1, 0.94, 0))
		_part(hip, _cap(0.085, 0.52), pants, Vector3(0, -0.22, 0))
		var knee := _joint(hip, Vector3(0, -0.45, 0))
		_part(knee, _cap(0.066, 0.5), pants, Vector3(0, -0.2, 0))
		_part(knee, _bx(Vector3(0.12, 0.09, 0.26)), shoe, Vector3(0, -0.44, 0.05))
		hips.append(hip)
		knees.append(knee)
		var sh := _joint(self, Vector3(side * 0.27, 1.47, 0))
		_part(sh, _cap(0.062, 0.36), shirt, Vector3(0, -0.15, 0))
		var el := _joint(sh, Vector3(0, -0.31, 0))
		_part(el, _cap(0.048, 0.32), shirt, Vector3(0, -0.13, 0))
		_part(el, _ball(0.048), skin, Vector3(0, -0.31, 0))
		arms.append(sh)
		elbows.append(el)
	if cop:
		var vest := Color(0.75, 0.95, 0.05)
		_part(self, _cap(0.2, 0.52), vest, Vector3(0, 1.3, 0), Vector3(1.12, 0.92, 0.72), 0.12)
		for y in [1.18, 1.36]:
			_part(self, _bx(Vector3(0.43, 0.035, 0.285)), Color(0.85, 0.87, 0.9), Vector3(0, y, 0), Vector3.ONE, 0.2)
		for z in [0.148, -0.148]:
			var l := Label3D.new()
			l.text = "ДПС"
			l.font_size = 48
			l.pixel_size = 0.0016
			l.modulate = Color(0.02, 0.05, 0.25)
			l.position = Vector3(0, 1.27, z)
			l.rotation.y = 0.0 if z > 0 else PI
			add_child(l)
		var navy := Color(0.03, 0.05, 0.14)
		_part(self, _ball(0.14), navy, Vector3(0, 1.83, 0), Vector3(1.0, 0.45, 1.0))
		_part(self, _bx(Vector3(0.2, 0.02, 0.1)), shoe, Vector3(0, 1.81, 0.13))
		_part(self, _bx(Vector3(0.09, 0.16, 0.1)), shoe, Vector3(-0.21, 0.92, 0))
		# правая рука — с отрицательной стороны X, когда человек смотрит в +Z
		baton = _joint(elbows[0], Vector3(0, -0.33, 0))
		for i in 6:
			_part(baton, _cap(0.025, 0.1), Color.WHITE if i % 2 == 0 else Color(0.02, 0.02, 0.02), Vector3(0, -0.04 - i * 0.075, 0), Vector3.ONE, 0.3 if i % 2 == 0 else 0.0)
		baton.visible = false
		arm_gun()

func arm_gun() -> void:
	if avatar != null:
		if gun != null:
			return
		gun = _joint(self, Vector3.ZERO)
		_part(gun, _bx(Vector3(0.033, 0.055, 0.19)), Color(0.05, 0.05, 0.055), Vector3(0, 0.03, 0.06))
		_part(gun, _bx(Vector3(0.03, 0.1, 0.045)), Color(0.04, 0.035, 0.03), Vector3(0, -0.035, -0.005))
		gun.visible = false
		return
	gun = _joint(elbows[0], Vector3(0, -0.34, 0))
	_part(gun, _bx(Vector3(0.035, 0.19, 0.055)), Color(0.05, 0.05, 0.055), Vector3(0, -0.07, 0.02))
	_part(gun, _bx(Vector3(0.033, 0.05, 0.11)), Color(0.04, 0.035, 0.03), Vector3(0, -0.01, -0.03))
	gun.visible = false

func animate(d: float, speed: float) -> void:
	if avatar != null:
		avatar.animate(d, speed, pose)
		if avatar.hand >= 0:
			var h: Vector3 = avatar.at("r hand")
			var fwd := Vector3(0, 0, 1) if pose == "aim" else Vector3(0, -1, 0.15).normalized()
			if gun != null:
				gun.position = h + fwd * 0.07
				gun.basis = Basis.looking_at(-fwd, Vector3.UP if pose == "aim" else Vector3.FORWARD)
			if baton != null:
				var out: Vector3 = (h - avatar.at("r forearm")).normalized()
				baton.position = h + out * 0.05
				baton.basis = Basis.looking_at(-out, Vector3.UP if absf(out.y) < 0.95 else Vector3.FORWARD)
		rotation.x = -PI * 0.5 if pose == "down" else 0.0
		position.y = 0.18 if pose == "down" else 0.0
		return
	_ph += d * speed * 2.5
	var k := clampf(absf(speed) / 2.0, 0.0, 1.0) * (1.0 + maxf(0.0, absf(speed) - 3.0) * 0.15)
	for i in 2:
		var p := _ph + i * PI
		hips[i].rotation.x = sin(p) * 0.55 * k
		knees[i].rotation.x = maxf(0.0, cos(p)) * 0.9 * k
		arms[i].rotation = Vector3(-sin(p) * 0.45 * k, 0, 0.06 if i == 1 else -0.06)
		elbows[i].rotation.x = -0.2 - 0.3 * k
	match pose:
		"aim":
			for i in 2:
				arms[i].rotation = Vector3(-1.52, 0, 0.3 if i == 0 else -0.3)
				elbows[i].rotation.x = 0.0
		"surrender":
			for i in 2:
				arms[i].rotation = Vector3(-0.2, 0, -2.6 if i == 0 else 2.6)
				elbows[i].rotation.x = -0.5
		"wave":
			var t := Time.get_ticks_msec() / 1000.0
			arms[0].rotation = Vector3(-1.45 + sin(t * 7.0) * 0.45, 0, -0.35)
			elbows[0].rotation.x = -0.15
	rotation.x = -PI * 0.5 if pose == "down" else 0.0
	position.y = 0.18 if pose == "down" else 0.0
