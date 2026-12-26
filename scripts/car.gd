extends Node3D
# Кузов строится по сечениям вдоль оси (+Z — нос), с вырезами колёсных арок.

var wheels: Array[Node3D] = []
var steer_pivots: Array[Node3D] = []
var spinners := []
var _spin := 0.0
var lamps := []
var brake_mat: StandardMaterial3D
var head_mat: StandardMaterial3D
var indicator_lamps: Array[Dictionary] = []
var indicator_side := 0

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

# тип -> [масштаб длины, добавка высоты кузова, крыша (высота), сдвиг задней части салона]
const TYPES := {
	"sedan": {"body": BODY, "cabin": CABIN},
	"octavia": {"body": BODY, "cabin": CABIN, "axle": 1.48, "radius": 0.36, "clear": 0.29},
	"hatch": {"body": [[-2.02, 0.68, 0.86], [-1.96, 0.84, 1.02], [-1.7, 0.89, 1.06], [-0.6, 0.91, 1.03], [0.4, 0.91, 1.0],
			[1.05, 0.9, 0.99], [1.55, 0.89, 0.92], [2.0, 0.84, 0.8], [2.14, 0.62, 0.62]],
		"cabin": [[-2.0, 0.83, 0.7, 1.05], [-1.78, 0.85, 0.66, 1.45], [-0.8, 0.86, 0.65, 1.55], [0.05, 0.86, 0.65, 1.52],
			[0.5, 0.85, 0.66, 1.36], [1.12, 0.82, 0.7, 0.99]], "axle": 1.35},
	"suv": {"body": [[-2.3, 0.8, 1.0], [-2.24, 0.93, 1.22], [-1.45, 0.96, 1.25], [-0.6, 0.96, 1.2], [0.4, 0.96, 1.18],
			[1.05, 0.95, 1.17], [1.6, 0.94, 1.12], [2.1, 0.9, 1.0], [2.3, 0.7, 0.8]],
		"cabin": [[-2.26, 0.9, 0.76, 1.24], [-2.05, 0.9, 0.74, 1.82], [-0.7, 0.91, 0.73, 1.9], [0.1, 0.91, 0.73, 1.86],
			[0.55, 0.9, 0.74, 1.7], [1.1, 0.87, 0.78, 1.18]], "radius": 0.42, "clear": 0.42},
	"van": {"body": [[-2.7, 0.9, 1.1], [-2.65, 0.99, 1.25], [-1.0, 1.0, 1.25], [0.6, 1.0, 1.22], [1.5, 0.99, 1.2],
			[2.2, 0.95, 1.08], [2.55, 0.86, 0.86], [2.62, 0.7, 0.7]],
		"cabin": [[-2.68, 0.98, 0.93, 1.23], [-2.6, 0.98, 0.93, 2.3], [0.4, 0.98, 0.93, 2.32], [1.0, 0.97, 0.9, 2.22],
			[1.45, 0.96, 0.86, 1.9], [2.0, 0.92, 0.84, 1.18]], "axle": 1.75, "clear": 0.42},
}
var kind := "sedan"
var axle := AXLE
var radius := RADIUS
var clear := 0.3
var body: Array = BODY
var cabin: Array = CABIN
var half_len := 2.34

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
	var y := clear
	for a in [-axle, axle]:
		var d: float = absf(z - a)
		var r: float = radius + 0.09
		if d < r:
			y = maxf(y, radius + sqrt(r * r - d * d))
	return y

func _section(z: float) -> Array:
	var i := 0
	while i < body.size() - 2 and z > body[i + 1][0]:
		i += 1
	var k := clampf((z - body[i][0]) / (body[i + 1][0] - body[i][0]), 0.0, 1.0)
	var w := lerpf(body[i][1], body[i + 1][1], k)
	var top := lerpf(body[i][2], body[i + 1][2], k)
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

func build(color: Color, police := false, plate := "", type := "sedan") -> void:
	kind = type
	var t: Dictionary = TYPES[type]
	body = t.body
	cabin = t.cabin
	axle = t.get("axle", AXLE)
	radius = t.get("radius", RADIUS)
	clear = t.get("clear", 0.3)
	half_len = body[body.size() - 1][0]
	if police and type != "octavia" and ResourceLoader.exists(MODEL):
		_build_model(plate)
		return
	var shader := Shader.new()
	shader.code = PAINT
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("color", color)
	paint.set_shader_parameter("stripe", Color(0.02, 0.1, 0.5))
	paint.set_shader_parameter("police", 1.0 if police else 0.0)
	var glass := _m(Color(0.1, 0.16, 0.22, 0.5), 0.03, 0.6)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var black := _m(Color(0.015, 0.015, 0.017), 0.8)
	var chrome := _m(Color(0.78, 0.8, 0.83), 0.18, 1.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 56
	var rear: float = body[0][0]
	var prev := _section(rear)
	for i in range(1, n + 1):
		var cur := _section(lerpf(rear, half_len, float(i) / n))
		for j in cur.size() - 1:
			_quad(st, prev[j], cur[j], cur[j + 1], prev[j + 1])
		prev = cur
	for z in [rear, half_len]:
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
	var belt: float = cabin[cabin.size() - 1][3] - 0.02
	for i in cabin.size() - 1:
		var a: Array = cabin[i]
		var b: Array = cabin[i + 1]
		var at := func(s: Array, side: float, top: bool) -> Vector3:
			return Vector3(side * (s[2] if top else s[1]), s[3] if top else belt, s[0])
		for side in [-1.0, 1.0]:
			if side > 0:
				_quad(win, at.call(a, side, false), at.call(b, side, false), at.call(b, side, true), at.call(a, side, true))
			else:
				_quad(win, at.call(b, side, false), at.call(a, side, false), at.call(a, side, true), at.call(b, side, true))
		var sloped := i == 0 or i == cabin.size() - 2
		_quad(win if sloped else roof, at.call(a, 1.0, true), at.call(b, 1.0, true), at.call(b, -1.0, true), at.call(a, -1.0, true))
	_commit(win, glass)
	_commit(roof, paint)
	# стойки и рамки стёкол
	for side in [-1.0, 1.0]:
		for i in cabin.size() - 1:
			_bar(Vector3(side * cabin[i][2], cabin[i][3], cabin[i][0]), Vector3(side * cabin[i + 1][2], cabin[i + 1][3], cabin[i + 1][0]), 0.075, paint)
		_bar(Vector3(side * (cabin[2][1] - 0.005), belt + 0.01, cabin[2][0] + 0.3), Vector3(side * cabin[2][2], cabin[2][3], cabin[2][0] + 0.3), 0.085, black)
		_box(Vector3(0.22, 0.13, 0.12), paint if not police else black, Vector3(side * 0.99, 1.07, 0.92))
		for z in [-0.75, 0.35]:
			_box(Vector3(0.02, 0.035, 0.17), chrome, Vector3(side * 0.915, 0.9, z))
		_box(Vector3(0.008, 0.6, 0.012), black, Vector3(side * 0.912, 0.68, -0.3))
		_box(Vector3(0.008, 0.55, 0.012), black, Vector3(side * 0.912, 0.68, 0.82))
		_box(Vector3(0.06, 0.12, 1.9), black, Vector3(side * 0.85, 0.34, 0))
	# днище, салон и водитель
	_box(Vector3(1.5, 0.12, half_len * 1.8), black, Vector3(0, clear + 0.06, 0))
	var seat_z: float = cabin[cabin.size() - 1][0] - 1.15
	for sx in [-0.42, 0.42]:
		_box(Vector3(0.5, 0.7, 0.16), black, Vector3(sx, belt + 0.02, seat_z - 0.22))
	var skin := _m(Color(0.62, 0.45, 0.36), 0.8)
	var coat := _m(Color(0.12, 0.14, 0.2), 0.9)
	_box(Vector3(0.42, 0.42, 0.24), coat, Vector3(0.42, belt + 0.02, seat_z))
	var head := SphereMesh.new()
	head.radius = 0.13
	head.height = 0.28
	_add(head, skin, Vector3(0.42, belt + 0.34, seat_z))
	head_mat = _m(Color(0.9, 0.93, 1.0), 0.08, 0.6, 0.6)
	brake_mat = _m(Color(0.6, 0.01, 0.01), 0.15, 0.2, 0.6)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.42, 0.11, 0.1), head_mat, Vector3(side * 0.52, 0.66, half_len - 0.04))
		_box(Vector3(0.44, 0.15, 0.08), brake_mat, Vector3(side * 0.54, 0.84, rear + 0.02))
		for front in [true, false]:
			var amber := _m(Color(0.9, 0.24, 0.015), 0.22, 0.1, 0.0)
			var z := half_len + 0.075 if front else rear - 0.055
			_box(Vector3(0.12, 0.045, 0.025), amber, Vector3(side * 0.72, 0.69, z))
			indicator_lamps.append({"material": amber, "side": int(side)})
	_box(Vector3(0.62, 0.17, 0.08), black, Vector3(0, 0.64, half_len - 0.01))
	for i in 3:
		_box(Vector3(0.6, 0.012, 0.02), chrome, Vector3(0, 0.59 + i * 0.05, half_len + 0.035))
	_box(Vector3(1.3, 0.14, 0.08), black, Vector3(0, 0.42, half_len - 0.04))
	_box(Vector3(1.4, 0.14, 0.08), black, Vector3(0, 0.45, rear + 0.03))
	for z in [half_len + 0.045, rear - 0.04]:
		var y := 0.48 if z > 0 else 0.68
		_box(Vector3(0.52, 0.11, 0.012), _m(Color(0.92, 0.92, 0.9), 0.4), Vector3(0, y, z))
		var l := Label3D.new()
		l.text = plate
		l.font_size = 40
		l.pixel_size = 0.0021
		l.modulate = Color.BLACK
		l.outline_size = 0
		l.position = Vector3(0, y, z + 0.009 * signf(z))
		l.rotation.y = 0.0 if z > 0 else PI
		l.visibility_range_end = 35.0
		add_child(l)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_wheel(Vector3(sx * (body[3][1] - 0.09), radius, sz * axle), sx, sz > 0, black, chrome)
	if police:
		_police(black)
	for w in wheels:
		w.scale = Vector3.ONE * (radius / RADIUS)
		_merge(w)
	_merge(self)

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
	# Отдельный патрульный седан класса Octavia, не случайный CarConcept из CI.
	var blue := _m(Color(0.015, 0.12, 0.52), 0.32, 0.42)
	var silver := _m(Color(0.72, 0.75, 0.79), 0.24, 0.9)
	# Передняя решётка, хромированная окантовка и нижняя губа бампера.
	_box(Vector3(0.78, 0.22, 0.075), black, Vector3(0, 0.65, half_len + 0.035))
	_box(Vector3(0.82, 0.025, 0.085), silver, Vector3(0, 0.77, half_len + 0.04))
	_box(Vector3(0.82, 0.025, 0.085), silver, Vector3(0, 0.53, half_len + 0.04))
	for i in 5:
		_box(Vector3(0.72, 0.012, 0.018), silver, Vector3(0, 0.57 + i * 0.038, half_len + 0.08))
	var badge := SphereMesh.new()
	badge.radius = 0.075
	badge.height = 0.035
	_add(badge, silver, Vector3(0, 0.66, half_len + 0.105), self, Vector3(PI * 0.5, 0, 0))
	_box(Vector3(1.48, 0.11, 0.12), black, Vector3(0, 0.39, half_len - 0.02))
	_box(Vector3(1.1, 0.045, 0.1), silver, Vector3(0, 0.36, half_len + 0.045))
	# Контрастная российская ливрея и маркировка на дверях.
	for side in [-1.0, 1.0]:
		_box(Vector3(0.018, 0.16, 1.12), blue, Vector3(side * 0.925, 0.69, -0.08))
		_box(Vector3(0.022, 0.035, 0.94), silver, Vector3(side * 0.94, 0.78, -0.08))
		_box(Vector3(0.18, 0.12, 0.18), black, Vector3(side * 0.98, 1.02, 0.76))
		_box(Vector3(0.19, 0.035, 0.2), silver, Vector3(side * 1.0, 1.08, 0.76))
		var t := Label3D.new()
		t.text = "ДПС  ПОЛИЦИЯ"
		t.font_size = 72
		t.pixel_size = 0.0022
		t.position = Vector3(side * 0.95, 0.71, 0.15)
		t.rotation.y = side * PI * 0.5
		add_child(t)
		var unit := Label3D.new()
		unit.text = "РОССИЯ"
		unit.font_size = 34
		unit.pixel_size = 0.0016
		unit.position = Vector3(side * 0.95, 0.56, -0.78)
		unit.rotation.y = side * PI * 0.5
		add_child(unit)
	# Короткая антенна и детализированная LED-балка.
	_bar(Vector3(-0.02, 1.57, -1.02), Vector3(-0.02, 1.88, -1.08), 0.018, black)
	_police_bar(black, 1.555, -0.3)

# Крыша: алюминиевое основание, светодиодные модули с отражателями и линзами,
# цветные колпаки из поликарбоната, боковые фары и центральная секция с динамиком.
var bar_lights := []

func _police_bar(black: Material, y: float, z: float) -> void:
	var bar := Node3D.new()
	bar.position = Vector3(0, y, z)
	add_child(bar)
	var alu := _m(Color(0.55, 0.57, 0.6), 0.35, 0.9)
	var mirror := _m(Color(0.85, 0.87, 0.9), 0.08, 1.0)
	var white := _m(Color(0.9, 0.91, 0.93), 0.35)
	var alley := _m(Color(0.75, 0.78, 0.82), 0.1, 0.6)
	_box(Vector3(1.34, 0.035, 0.34), black, Vector3(0, 0.0, 0), bar)
	_box(Vector3(1.3, 0.012, 0.3), alu, Vector3(0, 0.022, 0), bar)
	for x in [-0.46, 0.46]:
		_box(Vector3(0.11, 0.08, 0.26), black, Vector3(x, -0.05, 0), bar)
		_box(Vector3(0.15, 0.016, 0.3), black, Vector3(x, -0.09, 0), bar)
	# центр: белая секция, решётка динамика СГУ
	_box(Vector3(0.13, 0.085, 0.31), white, Vector3(0, 0.07, 0), bar)
	for face in [-1.0, 1.0]:
		for i in 5:
			_box(Vector3(0.11, 0.006, 0.008), black, Vector3(0, 0.038 + i * 0.012, face * 0.158), bar)
		var l := Label3D.new()
		l.text = "ДПС"
		l.font_size = 40
		l.pixel_size = 0.0012
		l.modulate = Color(0.03, 0.12, 0.55)
		l.outline_size = 0
		l.position = Vector3(0, 0.126, face * 0.09)
		l.rotation = Vector3(-PI * 0.5, 0.0 if face > 0 else PI, 0)
		bar.add_child(l)
	for side in [-1.0, 1.0]:
		var col := Color(1.0, 0.03, 0.03) if side > 0 else Color(0.03, 0.18, 1.0)
		for front in [true, false]:
			var face := 1.0 if front else -1.0
			for idx in 4:
				var m := _m(col.darkened(0.6), 0.1, 0.3)
				m.emission_enabled = true
				m.emission = col
				m.emission_energy_multiplier = 0.0
				var seg := Node3D.new()
				seg.position = Vector3(side * (0.145 + idx * 0.155), 0.065, face * 0.125)
				if idx == 3:
					seg.position = Vector3(side * 0.605, 0.065, face * 0.095)
					seg.rotation.y = side * face * PI * 0.22
				bar.add_child(seg)
				# отражатель и рамка модуля
				_box(Vector3(0.14, 0.06, 0.014), mirror, Vector3(0, 0, -face * 0.012), seg)
				_box(Vector3(0.146, 0.008, 0.035), black, Vector3(0, 0.034, 0), seg)
				_box(Vector3(0.146, 0.008, 0.035), black, Vector3(0, -0.034, 0), seg)
				for led in 4:
					var x := -0.0495 + led * 0.033
					_box(Vector3(0.026, 0.034, 0.016), m, Vector3(x, 0, face * 0.004), seg)
					_box(Vector3(0.004, 0.046, 0.022), mirror, Vector3(x + 0.0165, 0, 0), seg)
				_merge(seg)
				lamps.append({"m": m, "side": side, "front": front, "idx": idx})
			var light := OmniLight3D.new()
			light.position = Vector3(side * 0.5, 0.35, face * 0.35)
			light.light_color = col
			light.light_energy = 0.0
			light.omni_range = 13.0
			bar.add_child(light)
			bar_lights.append({"l": light, "side": side, "front": front})
		# боковая фара подсветки
		_box(Vector3(0.03, 0.05, 0.09), alley, Vector3(side * 0.665, 0.06, 0), bar)
		var dome := _m(Color(col.r, col.g, col.b, 0.16), 0.04, 0.2)
		dome.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dome(bar, side * 0.068, side * 0.685, dome)
	_merge(bar)

# колпак: скруглённый профиль, вытянутый вдоль X, с торцом
func _dome(bar: Node3D, x0: float, x1: float, m: Material) -> void:
	var prof := [Vector2(-0.168, 0.02), Vector2(-0.162, 0.085), Vector2(-0.125, 0.115), Vector2(-0.05, 0.128),
		Vector2(0.05, 0.128), Vector2(0.125, 0.115), Vector2(0.162, 0.085), Vector2(0.168, 0.02)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in prof.size() - 1:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		_quad(st, Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, b.y, b.x))
		_quad(st, Vector3(x1, a.y, a.x), Vector3(x1, 0.02, 0), Vector3(x1, 0.02, 0), Vector3(x1, b.y, b.x))
	st.generate_normals()
	_add(st.commit(), m, Vector3.ZERO, bar)

# режимы: 1 — все, 2 — передние, 3 — задние, 4 — дежурный огонь
func flash(mode: int) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var strobe := fmod(t * 18.0, 2.0) < 1.0
	var turn := fmod(t * 2.2, 1.0) < 0.5
	var pattern := int(t / 2.6) % 3
	var head := pingpong(t * 16.0, 7.0)
	var lit := {}
	for x in lamps:
		var left: bool = x.side < 0
		var on := false
		if mode == 4:
			on = x.idx == 3 and fmod(t, 1.0) < 0.15
		elif mode == 1 or (mode == 2 and x.front) or (mode == 3 and not x.front):
			match pattern:
				0: on = strobe and left == turn
				1:
					var g: float = 3.0 - x.idx if left else 4.0 + x.idx
					on = absf(g - head) <= 1.0
				2: on = strobe and ((not left) == x.front) == turn
		x.m.emission_energy_multiplier = 6.0 if on else 0.0
		if on:
			lit[[x.side, x.front]] = true
	for x in bar_lights:
		x.l.light_energy = 3.5 if lit.has([x.side, x.front]) else 0.0

func set_indicator(side: int) -> void:
	indicator_side = clampi(side, -1, 1)

func animate(speed: float, steer: float, braking: bool, night: bool, d: float) -> void:
	var indicator_on := indicator_side != 0 and fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.48
	for lamp in indicator_lamps:
		lamp.material.emission_energy_multiplier = 3.2 if indicator_on and lamp.side == indicator_side else 0.0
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
		t.double_sided = false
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

# все неподвижные меши с одним материалом склеиваются в один — меньше вызовов отрисовки
func _merge(parent: Node3D) -> void:
	var groups := {}
	for ch in parent.get_children():
		if not (ch is MeshInstance3D) or ch.material_override == null:
			continue
		var m: Material = ch.material_override
		if not groups.has(m):
			groups[m] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "i": PackedInt32Array()}
		var g: Dictionary = groups[m]
		var xf: Transform3D = ch.transform
		var nb: Basis = xf.basis.inverse().transposed()
		for s in ch.mesh.get_surface_count():
			var a: Array = ch.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var base: int = g.v.size()
			for k in verts.size():
				g.v.push_back(xf * verts[k])
				g.n.push_back((nb * norms[k]).normalized())
			var idx = a[Mesh.ARRAY_INDEX]
			if idx == null or idx.size() == 0:
				for k in verts.size():
					g.i.push_back(base + k)
			else:
				for k in idx:
					g.i.push_back(base + k)
		ch.free()
	for m in groups:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = groups[m].v
		arr[Mesh.ARRAY_NORMAL] = groups[m].n
		arr[Mesh.ARRAY_INDEX] = groups[m].i
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = m
		parent.add_child(mi)

var _damage_stage := 0
var _smoke: CPUParticles3D

# 0 — цела, 1 — зеркала, 2 — капот, 3 — фары и дым
func set_damage(health: float) -> void:
	var stage := 0
	if health < 45.0: stage = 3
	elif health < 62.0: stage = 2
	elif health < 80.0: stage = 1
	if stage == _damage_stage:
		return
	_damage_stage = stage
	for n in _all(self):
		var nm := String(n.name)
		if not (n is Node3D):
			continue
		if nm.begins_with("BodyDoor") and nm.contains("Mirror"):
			n.visible = not (stage >= 1 and (nm.begins_with("BodyDoorL") or stage >= 3))
		elif nm == "BodyHood":
			if not n.has_meta("base"):
				n.set_meta("base", n.transform)
			var base: Transform3D = n.get_meta("base")
			n.transform = base
			if stage >= 2:
				n.rotate_object_local(Vector3.RIGHT, 0.07)
				n.position.z += 0.06
		elif nm == "BodyHeadlights":
			n.visible = stage < 3
	if _smoke == null:
		_smoke = CPUParticles3D.new()
		var q := SphereMesh.new()
		q.radius = 0.16
		q.height = 0.32
		q.radial_segments = 8
		q.rings = 4
		var sm := _m(Color(0.35, 0.35, 0.37, 0.3), 1.0)
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		q.material = sm
		_smoke.mesh = q
		_smoke.amount = 28
		_smoke.lifetime = 1.8
		_smoke.direction = Vector3.UP
		_smoke.spread = 18.0
		_smoke.gravity = Vector3(0, 0.8, 0)
		_smoke.initial_velocity_min = 0.5
		_smoke.initial_velocity_max = 1.2
		_smoke.scale_amount_min = 0.5
		_smoke.scale_amount_max = 1.8
		_smoke.local_coords = false
		_smoke.position = Vector3(0, 0.95, 1.6)
		add_child(_smoke)
	_smoke.emitting = stage >= 3
