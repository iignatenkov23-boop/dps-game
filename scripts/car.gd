extends Node3D
# Кузов строится по сечениям вдоль оси (+Z — нос), с вырезами колёсных арок.

var wheels: Array[Node3D] = []
var steer_pivots: Array[Node3D] = []
var spinners := []
var _spin := 0.0
var lamps := []
var brake_mat: StandardMaterial3D
var head_mat: StandardMaterial3D

const PAINT := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 color : source_color;
uniform vec3 stripe : source_color;
uniform float police = 0.0;
varying float h;
varying float len;
void vertex() { h = VERTEX.y; len = VERTEX.z; }
void fragment() {
	float s = police * step(0.6, h) * step(h, 0.82);
	ALBEDO = mix(color, stripe, s);
	METALLIC = 0.45;
	ROUGHNESS = 0.28;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.04;
}
"""

# z, полуширина, верх
const BODY := [[-2.34, 0.66, 0.82], [-2.28, 0.82, 0.98], [-2.0, 0.89, 1.05], [-1.45, 0.91, 1.07],
	[-0.6, 0.91, 1.02], [0.4, 0.91, 0.99], [1.05, 0.9, 0.98], [1.55, 0.89, 0.91], [2.0, 0.86, 0.82],
	[2.24, 0.78, 0.72], [2.34, 0.62, 0.6]]
# z, полуширина низа, полуширина крыши, высота
const CABIN := [[-1.72, 0.84, 0.7, 1.08], [-1.2, 0.85, 0.66, 1.4], [-0.6, 0.86, 0.65, 1.52],
	[0.05, 0.86, 0.65, 1.5], [0.5, 0.85, 0.66, 1.34], [1.12, 0.82, 0.7, 0.99]]
const AXLE := 1.45
const RADIUS := 0.36

func _m(col: Color, rough := 0.6, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m

func _add(mesh: Mesh, m: Material, pos: Vector3, parent: Node3D = null, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	(parent if parent else self).add_child(mi)
	return mi

func _box(s: Vector3, m: Material, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = s
	return _add(b, m, pos, parent)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)

func _commit(st: SurfaceTool, m: Material) -> void:
	st.index()
	st.generate_normals()
	_add(st.commit(), m, Vector3.ZERO)

func _bottom(z: float) -> float:
	var y := 0.3
	for a in [-AXLE, AXLE]:
		var d: float = absf(z - a)
		var r := RADIUS + 0.09
		if d < r:
			y = maxf(y, RADIUS + sqrt(r * r - d * d))
	return y

func _section(z: float) -> Array:
	var i := 0
	while i < BODY.size() - 2 and z > BODY[i + 1][0]:
		i += 1
	var k := clampf((z - BODY[i][0]) / (BODY[i + 1][0] - BODY[i][0]), 0.0, 1.0)
	var w := lerpf(BODY[i][1], BODY[i + 1][1], k)
	var top := lerpf(BODY[i][2], BODY[i + 1][2], k)
	var lo := minf(_bottom(z), top - 0.1)
	var pts := []
	var half := [Vector2(w * 0.9, lo), Vector2(w * 0.99, lo + (top - lo) * 0.25), Vector2(w, lo + (top - lo) * 0.62),
		Vector2(w * 0.95, top - 0.06), Vector2(w * 0.8, top), Vector2(0, top + 0.035)]
	for p in half:
		pts.append(Vector3(p.x, p.y, z))
	for j in range(half.size() - 2, -1, -1):
		pts.append(Vector3(-half[j].x, half[j].y, z))
	return pts

const MODEL := "res://assets/car.glb"

func build(color: Color, police := false, plate := "") -> void:
	if police and ResourceLoader.exists(MODEL):
		_build_model(plate)
		return
	var shader := Shader.new()
	shader.code = PAINT
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("color", color)
	paint.set_shader_parameter("stripe", Color(0.02, 0.1, 0.5))
	paint.set_shader_parameter("police", 1.0 if police else 0.0)
	var glass := _m(Color(0.03, 0.05, 0.08), 0.04, 0.85)
	var black := _m(Color(0.015, 0.015, 0.017), 0.8)
	var chrome := _m(Color(0.78, 0.8, 0.83), 0.18, 1.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 56
	var prev := _section(-2.34)
	for i in range(1, n + 1):
		var cur := _section(lerpf(-2.34, 2.34, float(i) / n))
		for j in cur.size() - 1:
			_quad(st, prev[j], cur[j], cur[j + 1], prev[j + 1])
		prev = cur
	for z in [-2.34, 2.34]:
		var s := _section(z)
		for j in s.size() - 1:
			if z < 0:
				_quad(st, s[j], s[j + 1], Vector3(0, 0.55, z), Vector3(0, 0.55, z))
			else:
				_quad(st, s[j + 1], s[j], Vector3(0, 0.55, z), Vector3(0, 0.55, z))
	_commit(st, paint)

	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var win := SurfaceTool.new()
	win.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in CABIN.size() - 1:
		var a: Array = CABIN[i]
		var b: Array = CABIN[i + 1]
		var at := func(s: Array, side: float, top: bool) -> Vector3:
			return Vector3(side * (s[2] if top else s[1]), s[3] if top else 0.97, s[0])
		for side in [-1.0, 1.0]:
			if side > 0:
				_quad(win, at.call(a, side, false), at.call(b, side, false), at.call(b, side, true), at.call(a, side, true))
			else:
				_quad(win, at.call(b, side, false), at.call(a, side, false), at.call(a, side, true), at.call(b, side, true))
		var sloped := i == 0 or i == CABIN.size() - 2
		_quad(win if sloped else roof, at.call(a, 1.0, true), at.call(b, 1.0, true), at.call(b, -1.0, true), at.call(a, -1.0, true))
	_commit(win, glass)
	_commit(roof, paint)
	# стойки и рамки стёкол
	for side in [-1.0, 1.0]:
		for i in CABIN.size() - 1:
			_bar(Vector3(side * CABIN[i][2], CABIN[i][3], CABIN[i][0]), Vector3(side * CABIN[i + 1][2], CABIN[i + 1][3], CABIN[i + 1][0]), 0.075, paint)
		_bar(Vector3(side * 0.855, 0.98, -0.3), Vector3(side * 0.65, 1.52, -0.3), 0.085, black)
		_box(Vector3(0.22, 0.13, 0.12), paint if not police else black, Vector3(side * 0.99, 1.07, 0.92))
		for z in [-0.75, 0.35]:
			_box(Vector3(0.02, 0.035, 0.17), chrome, Vector3(side * 0.915, 0.9, z))
		_box(Vector3(0.008, 0.6, 0.012), black, Vector3(side * 0.912, 0.68, -0.3))
		_box(Vector3(0.008, 0.55, 0.012), black, Vector3(side * 0.912, 0.68, 0.82))
		_box(Vector3(0.06, 0.12, 1.9), black, Vector3(side * 0.85, 0.34, 0))
	# днище и арки
	_box(Vector3(1.5, 0.12, 4.3), black, Vector3(0, 0.36, 0))
	head_mat = _m(Color(0.9, 0.93, 1.0), 0.08, 0.6, 0.6)
	brake_mat = _m(Color(0.6, 0.01, 0.01), 0.15, 0.2, 0.6)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.42, 0.11, 0.1), head_mat, Vector3(side * 0.52, 0.66, 2.3))
		_box(Vector3(0.44, 0.15, 0.08), brake_mat, Vector3(side * 0.54, 0.84, -2.32))
	_box(Vector3(0.62, 0.17, 0.08), black, Vector3(0, 0.64, 2.33))
	for i in 3:
		_box(Vector3(0.6, 0.012, 0.02), chrome, Vector3(0, 0.59 + i * 0.05, 2.375))
	_box(Vector3(1.3, 0.14, 0.08), black, Vector3(0, 0.42, 2.3))
	_box(Vector3(1.4, 0.14, 0.08), black, Vector3(0, 0.45, -2.31))
	for z in [2.385, -2.38]:
		_box(Vector3(0.52, 0.11, 0.012), _m(Color(0.92, 0.92, 0.9), 0.4), Vector3(0, 0.48 if z > 0 else 0.68, z))
		var l := Label3D.new()
		l.text = plate
		l.font_size = 40
		l.pixel_size = 0.0021
		l.modulate = Color.BLACK
		l.outline_size = 0
		l.position = Vector3(0, 0.48 if z > 0 else 0.68, z + 0.009 * signf(z))
		l.rotation.y = 0.0 if z > 0 else PI
		add_child(l)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_wheel(Vector3(sx * 0.82, RADIUS, sz * AXLE), sx, sz > 0, black, chrome)
	if police:
		_police(black)

func _bar(a: Vector3, b: Vector3, th: float, m: Material) -> void:
	var mi := _box(Vector3(th, th, a.distance_to(b) + 0.03), m, (a + b) * 0.5)
	mi.basis = Basis.looking_at(b - a, Vector3.UP)

func _wheel(pos: Vector3, side: float, front: bool, black: Material, chrome: Material) -> void:
	var pivot := Node3D.new()
	pivot.position = pos
	add_child(pivot)
	var spin := Node3D.new()
	pivot.add_child(spin)
	var tyre := TorusMesh.new()
	tyre.inner_radius = 0.22
	tyre.outer_radius = RADIUS
	tyre.rings = 28
	_add(tyre, black, Vector3.ZERO, spin, Vector3(0, 0, PI * 0.5)).scale = Vector3(1, 1.75, 1)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.24
	disc.bottom_radius = 0.24
	disc.height = 0.12
	_add(disc, black, Vector3(side * 0.02, 0, 0), spin, Vector3(0, 0, PI * 0.5))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.205
	rim.outer_radius = 0.245
	_add(rim, chrome, Vector3(side * 0.1, 0, 0), spin, Vector3(0, 0, PI * 0.5))
	for i in 5:
		var spoke := _box(Vector3(0.035, 0.22, 0.055), chrome, Vector3.ZERO, spin)
		spoke.rotation.x = i * TAU / 5.0
		spoke.position = Vector3(side * 0.095, 0, 0) + Vector3(0, 0.11, 0).rotated(Vector3.RIGHT, i * TAU / 5.0)
	var cap := SphereMesh.new()
	cap.radius = 0.055
	cap.height = 0.07
	_add(cap, chrome, Vector3(side * 0.11, 0, 0), spin)
	wheels.append(spin)
	if front:
		steer_pivots.append(pivot)

func _police(black: Material) -> void:
	for side in [-1.0, 1.0]:
		var t := Label3D.new()
		t.text = "ДПС  ПОЛИЦИЯ"
		t.font_size = 72
		t.pixel_size = 0.0022
		t.position = Vector3(side * 0.93, 0.71, 0.15)
		t.rotation.y = side * PI * 0.5
		add_child(t)
	_police_bar(black, 1.555, -0.3)

func _police_bar(black: Material, y: float, z: float) -> void:
	_box(Vector3(1.3, 0.05, 0.32), black, Vector3(0, y, z))
	for side in [-1.0, 1.0]:
		var col := Color(1.0, 0.03, 0.03) if side > 0 else Color(0.03, 0.15, 1.0)
		for dz in [0.08, -0.08]:
			var m := _m(col.darkened(0.55), 0.08, 0.3)
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = 0.0
			_box(Vector3(0.56, 0.12, 0.14), m, Vector3(side * 0.33, y + 0.085, z + dz))
			var l := OmniLight3D.new()
			l.position = Vector3(side * 0.5, y + 0.4, z + dz * 4.0)
			l.light_color = col
			l.light_energy = 0.0
			l.omni_range = 13.0
			add_child(l)
			lamps.append({"m": m, "l": l, "side": side, "front": dz > 0})

func flash(mode: int) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var strobe := fmod(t * 14.0, 2.0) < 1.0
	var turn := fmod(t * 2.6, 1.0) < 0.5
	for x in lamps:
		var left: bool = x.side < 0
		var on := false
		match mode:
			1: on = strobe and left == turn
			2: on = x.front and strobe and left == turn
			3: on = not x.front and strobe and left == turn
			4: on = fmod(t, 1.0) < 0.15
		x.m.emission_energy_multiplier = 5.0 if on else 0.0
		x.l.light_energy = 4.0 if on else 0.0

func animate(speed: float, steer: float, braking: bool, night: bool, d: float) -> void:
	for w in wheels:
		w.rotation.x += speed / RADIUS * d
	for p in steer_pivots:
		p.rotation.y = steer
	_spin = fmod(_spin + speed / RADIUS * d, TAU)
	for w in spinners:
		var turn := Basis(w.up, steer) if w.front else Basis.IDENTITY
		w.n.basis = turn * w.base * Basis(Vector3.RIGHT, _spin)
	brake_mat.emission_energy_multiplier = 3.5 if braking else (0.9 if night else 0.2)
	head_mat.emission_energy_multiplier = 3.0 if night else 0.3

# патрульная машина из готовой модели
func _build_model(plate: String) -> void:
	var model: Node3D = load(MODEL).instantiate()
	add_child(model)
	var box := _aabb(model)
	var along_x := box.size.x > box.size.z
	var k := 4.7 / maxf(box.size.x, box.size.z)
	var holder := Basis(Vector3.UP, PI * 0.5 if along_x else 0.0).scaled(Vector3.ONE * k)
	var c := holder * box.get_center()
	var low := box.position.y * k
	model.transform = Transform3D(holder, Vector3(-c.x, -low, -c.z))
	_repaint(model)
	for n in _all(model):
		var low_name := String(n.name).to_lower()
		if n is Node3D and low_name.contains("wheel") and not String(n.get_parent().name).to_lower().contains("wheel"):
			if not low_name.contains("steer"):
				var parent_basis := Basis.IDENTITY
				var up_node: Node = n.get_parent()
				while up_node != model:
					parent_basis = up_node.basis * parent_basis
					up_node = up_node.get_parent()
				spinners.append({"n": n, "base": n.basis, "up": (parent_basis.inverse() * Vector3.UP).normalized(),
					"front": low_name.contains("front")})
	var top := box.size.y * k
	var black := _m(Color(0.015, 0.015, 0.017), 0.8)
	head_mat = _m(Color(0.9, 0.93, 1.0), 0.1, 0.5, 0.3)
	brake_mat = _m(Color(0.6, 0.01, 0.01), 0.2, 0.2, 0.3)
	_police_bar(black, top + 0.06, -0.25)
	var half := (box.size.z if along_x else box.size.x) * k * 0.5
	for side in [-1.0, 1.0]:
		var t := Label3D.new()
		t.text = "ДПС  ПОЛИЦИЯ"
		t.font_size = 72
		t.pixel_size = 0.0022
		t.modulate = Color(0.03, 0.12, 0.55)
		t.outline_modulate = Color.WHITE
		t.position = Vector3(side * (half + 0.01), top * 0.52, 0.1)
		t.rotation.y = side * PI * 0.5
		add_child(t)

func _all(n: Node) -> Array:
	var out: Array = [n]
	for c in n.get_children():
		out.append_array(_all(c))
	return out

func _aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for n in _all(root):
		if n is MeshInstance3D:
			var xf: Transform3D = n.transform
			var p: Node = n.get_parent()
			while p != root:
				xf = p.transform * xf
				p = p.get_parent()
			var b: AABB = xf * n.get_aabb()
			out = b if first else out.merge(b)
			first = false
	return out

# белая служебная окраска вместо заводского цвета кузова
func _repaint(root: Node3D) -> void:
	for n in _all(root):
		if not (n is MeshInstance3D):
			continue
		for i in n.mesh.get_surface_count():
			var m: Material = n.get_active_material(i)
			if m is BaseMaterial3D and String(m.resource_name) == "Glass":
				var g: BaseMaterial3D = m.duplicate()
				g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				g.albedo_color = Color(0.25, 0.32, 0.4, 0.22)
				g.roughness = 0.03
				n.set_surface_override_material(i, g)
				continue
			if m is BaseMaterial3D and String(m.resource_name).contains("Interior 3"):
				var dk: BaseMaterial3D = m.duplicate()
				dk.albedo_texture = null
				dk.albedo_color = Color(0.05, 0.05, 0.06)
				n.set_surface_override_material(i, dk)
				continue
			if m is BaseMaterial3D and String(m.resource_name).to_lower().contains("paint"):
				var w: BaseMaterial3D = m.duplicate()
				w.albedo_texture = null
				w.albedo_color = Color(0.03, 0.1, 0.45) if String(m.resource_name).contains("Paint 2") else Color(0.86, 0.88, 0.9)
				w.metallic = 0.4
				w.roughness = 0.3
				n.set_surface_override_material(i, w)
