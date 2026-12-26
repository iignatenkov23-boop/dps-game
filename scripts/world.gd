extends Node3D
# Город: сетка улиц с шагом BLOCK, правостороннее движение.

const BLOCK := 80.0
const HALF := 3                 # улицы с индексами -HALF..HALF
const EDGE := BLOCK * HALF
const ROAD := 14.0
const POST := Vector3(40.0, 0.0, 11.0)   # стационарный пост у центральной улицы

var walls: Array[Rect2] = []
var lamp_points: PackedVector3Array = []
var night := false
var rain := false
var _rain: CPUParticles3D
var _snow: CPUParticles3D
var weather := "clear"
var time_of_day := 12.0 * 3600.0
var _roads: Array[StandardMaterial3D] = []
var _env: Environment
var _sun: DirectionalLight3D
var _sky_day: Material
var _sky_night: Material
var _pool: Array[OmniLight3D] = []
var _bmats: Array[ShaderMaterial] = []
var _lamp_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()

const BUILDING := """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float night = 0.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float side = step(abs(wn.y), 0.5);
	vec2 uv = abs(wn.x) > 0.5 ? vec2(wp.z, wp.y) : vec2(wp.x, wp.y);
	vec3 base = texture(tex, uv / 3.0).rgb * tint;
	vec2 cell = uv / vec2(2.6, 3.2);
	vec2 f = fract(cell);
	float frame = step(0.2, f.x) * step(f.x, 0.8) * step(0.24, f.y) * step(f.y, 0.82) * step(1.0, cell.y) * side;
	float glass = step(0.235, f.x) * step(f.x, 0.765) * step(0.27, f.y) * step(f.y, 0.79) * step(abs(f.x - 0.5), 0.5) * step(0.012, abs(f.x - 0.5)) * frame;
	float lit = step(0.62, fract(sin(dot(floor(cell), vec2(12.99, 78.23))) * 43758.5));
	ALBEDO = mix(mix(base, vec3(0.85), frame), vec3(0.05, 0.08, 0.12), glass);
	ROUGHNESS = mix(0.9, 0.06, glass);
	METALLIC = glass * 0.6;
	EMISSION = vec3(1.0, 0.72, 0.38) * glass * lit * night * 1.6;
}
"""

func mat(col: Color, rough := 0.7, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m

func _tex(name: String, scale: float, rough := 0.9, tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/%s_diff.jpg" % name)
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load("res://assets/%s_nor.jpg" % name)
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func box(size: Vector3, m: Material, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi

func _multi(mesh: Mesh, m: Material, xf: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = m
	add_child(n)

func _ready() -> void:
	_rng.seed = 2026
	_environment()
	_ground()
	_buildings()
	_street()
	_crosswalks()
	_post()
	set_night(false)

func _environment() -> void:
	_env = Environment.new()
	var day := PanoramaSkyMaterial.new()
	day.panorama = load("res://assets/sky_day.hdr")
	var dark := PanoramaSkyMaterial.new()
	dark.panorama = load("res://assets/sky_night.hdr")
	_sky_day = day
	_sky_night = dark
	var sky := Sky.new()
	sky.sky_material = day
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.glow_enabled = true
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 90.0
	add_child(_sun)
	for i in 8:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.78, 0.48)
		l.omni_range = 17.0
		add_child(l)
		_pool.append(l)

func apply_quality(level: int) -> void:
	var q := clampi(level, 0, 2)
	_sun.shadow_enabled = q >= 1
	_sun.directional_shadow_max_distance = 44.0 if q == 1 else 90.0
	_env.glow_enabled = q >= 2
	for light in _pool:
		light.omni_range = 12.0 if q == 0 else 17.0

func set_night(on: bool) -> void:
	night = on
	time_of_day = 22.0 * 3600.0 if on else 12.0 * 3600.0
	_env.sky.sky_material = _sky_night if on else _sky_day
	_env.background_energy_multiplier = 0.5 if on else 1.0
	_env.ambient_light_energy = 1.3 if on else 0.9
	_env.fog_light_color = Color(0.48, 0.52, 0.58) if weather == "fog" else (Color(0.05, 0.06, 0.1) if on else Color(0.62, 0.68, 0.76))
	_env.fog_density = 0.014 if weather == "fog" else (0.006 if on else 0.0022)
	_env.fog_enabled = weather == "fog" or on
	_sun.rotation = Vector3(deg_to_rad(-52), deg_to_rad(38), 0)
	_sun.light_color = Color(0.55, 0.65, 1.0) if on else Color(1.0, 0.94, 0.84)
	_sun.light_energy = 0.3 if on else 1.25
	for m in _bmats:
		m.set_shader_parameter("night", 1.0 if on else 0.0)
	_lamp_mat.emission_energy_multiplier = 4.0 if on else 0.0
	for l in _pool:
		l.visible = on

# настоящие источники света переносятся к ближайшим фонарям
func update_lights(at: Vector3) -> void:
	if not night:
		return
	var order := Array(lamp_points)
	order.sort_custom(func(a, b): return a.distance_squared_to(at) < b.distance_squared_to(at))
	for i in _pool.size():
		_pool[i].position = order[i] + Vector3(0, -0.4, 0)
		_pool[i].light_energy = 2.6

func _ground() -> void:
	var asphalt := _tex("asphalt", 5.0, 0.55, Color(0.75, 0.75, 0.78))
	_roads.append(asphalt)
	box(Vector3(EDGE * 2 + 200, 0.2, EDGE * 2 + 200), _tex("ground", 6.0), Vector3(0, -0.13, 0))
	var white := mat(Color(0.86, 0.86, 0.84), 0.6)
	for i in range(-HALF, HALF + 1):
		box(Vector3(ROAD, 0.1, EDGE * 2 + ROAD), asphalt, Vector3(i * BLOCK, -0.05, 0))
		box(Vector3(EDGE * 2 + ROAD, 0.1, ROAD), asphalt, Vector3(0, -0.052, i * BLOCK))
	var dash: Array[Transform3D] = []
	var zebra: Array[Transform3D] = []
	for i in range(-HALF, HALF + 1):
		var s := -EDGE
		while s < EDGE:
			if absf(fposmod(s + BLOCK * 0.5, BLOCK) - BLOCK * 0.5) > 13.0:
				dash.append(Transform3D(Basis.IDENTITY, Vector3(i * BLOCK, 0.006, s)))
				dash.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s, 0.006, i * BLOCK)))
			s += 5.0
		for j in range(-HALF, HALF + 1):
			for k in range(-5, 6):
				for side in [-1.0, 1.0]:
					zebra.append(Transform3D(Basis.IDENTITY, Vector3(i * BLOCK + k * 1.2, 0.007, j * BLOCK + side * 9.0)))
					zebra.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(i * BLOCK + side * 9.0, 0.007, j * BLOCK + k * 1.2)))
	var dm := BoxMesh.new()
	dm.size = Vector3(0.16, 0.01, 2.4)
	_multi(dm, white, dash)
	var zm := BoxMesh.new()
	zm.size = Vector3(0.55, 0.01, 2.6)
	_multi(zm, white, zebra)

func _buildings() -> void:
	var shader := Shader.new()
	shader.code = BUILDING
	var looks := [["brick", Color(1, 1, 1)], ["brick", Color(1.0, 0.85, 0.7)], ["plaster", Color(0.95, 0.9, 0.78)],
		["plaster", Color(0.7, 0.8, 0.92)], ["plaster", Color(0.92, 0.72, 0.62)], ["plaster", Color(0.9, 0.9, 0.9)],
		["brick", Color(0.56, 0.59, 0.62)], ["plaster", Color(0.58, 0.62, 0.64)]]
	for l in looks:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("tex", load("res://assets/%s_diff.jpg" % l[0]))
		m.set_shader_parameter("tint", l[1])
		_bmats.append(m)
	var pave := _tex("pavement", 3.0)
	var roof := mat(Color(0.16, 0.15, 0.15), 0.9)
	var curb := mat(Color(0.55, 0.55, 0.53), 0.8)
	for bx in range(-HALF, HALF):
		for bz in range(-HALF, HALF):
			var c := Vector3((bx + 0.5) * BLOCK, 0, (bz + 0.5) * BLOCK)
			var inner := BLOCK - ROAD
			box(Vector3(inner, 0.18, inner), curb, c + Vector3(0, 0.04, 0))
			box(Vector3(inner - 0.6, 0.18, inner - 0.6), pave, c + Vector3(0, 0.06, 0))
			box(Vector3(30, 0.2, 30), _tex("ground", 4.0), c + Vector3(0, 0.07, 0))
			for side in 4:
				for slot in 3:
					var along := (slot - 1) * 17.5
					var industrial: bool = abs(bx) >= 2 or abs(bz) >= 2
					var h := 3.2 * _rng.randi_range(2, 7) + 0.6
					if industrial:
						h = 3.2 * _rng.randi_range(2, 4) + 0.6
					var w := 15.5
					var off := Vector3(along, 0, -23.0)
					if slot != 1:
						w = 12.0
						off.x = (slot - 1) * 15.0
					off = off.rotated(Vector3.UP, side * PI * 0.5)
					if industrial:
						w = 19.0
					var size := Vector3(w, h, 10.0) if side % 2 == 0 else Vector3(10.0, h, w)
					var p := c + off + Vector3(0, h * 0.5, 0)
					var r := Rect2(p.x - size.x * 0.5, p.z - size.z * 0.5, size.x, size.z)
					var overlap := r.intersects(Rect2(28, 7, 26, 14))
					for o in walls:
						if o.intersects(r):
							overlap = true
					if overlap:
						continue
					walls.append(r)
					var material_index := _rng.randi_range(6, 7) if industrial else _rng.randi_range(0, 5)
					box(size, _bmats[material_index], p)
					box(Vector3(size.x + 0.5, 0.35, size.z + 0.5), roof, p + Vector3(0, h * 0.5 + 0.15, 0))
					box(Vector3(2.0, 1.2, 2.0), roof, p + Vector3(_rng.randf_range(-3, 3), h * 0.5 + 0.8, _rng.randf_range(-3, 3)))

func _street() -> void:
	_lamp_mat = mat(Color(1.0, 0.85, 0.6), 0.4, 0.0, 4.0)
	var metal := mat(Color(0.25, 0.26, 0.28), 0.4, 0.8)
	var poles: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var trunks: Array[Transform3D] = []
	var leaves: Array[Transform3D] = []
	for i in range(-HALF, HALF + 1):
		for seg in range(-HALF, HALF):
			for k in [0.25, 0.5, 0.75]:
				var s: float = (seg + k) * BLOCK
				var side := 1.0 if k == 0.5 else -1.0
				for flip in [false, true]:
					var p := Vector3(i * BLOCK + side * 8.2, 0, s)
					var arm := Vector3(-side * 1.6, 0, 0)
					var tree := Vector3(i * BLOCK - side * 9.6, 0, s + 4.0)
					if flip:
						p = Vector3(s, 0, i * BLOCK + side * 8.2)
						arm = Vector3(0, 0, -side * 1.6)
						tree = Vector3(s + 4.0, 0, i * BLOCK - side * 9.6)
					if absf(tree.x) > EDGE or absf(tree.z) > EDGE or tree.distance_to(POST) < 14.0:
						continue
					poles.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 3.5, 0)))
					heads.append(Transform3D(Basis.IDENTITY, p + arm + Vector3(0, 7.0, 0)))
					poles.append(Transform3D(Basis(Vector3(0, 0, 1) if not flip else Vector3(1, 0, 0), PI * 0.5).scaled(Vector3.ONE) * Basis().scaled(Vector3(1, 0.23, 1)), p + arm * 0.5 + Vector3(0, 7.0, 0)))
					lamp_points.append(p + arm + Vector3(0, 7.0, 0))
					trunks.append(Transform3D(Basis.IDENTITY, tree + Vector3(0, 1.4, 0)))
					for n in 7:
						var o := Vector3(_rng.randf_range(-1.1, 1.1), _rng.randf_range(-0.7, 1.1), _rng.randf_range(-1.1, 1.1))
						var sc := _rng.randf_range(0.7, 1.25)
						leaves.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(sc, sc * 0.85, sc)), tree + o + Vector3(0, 3.6, 0)))
	var pm := CylinderMesh.new()
	pm.top_radius = 0.09
	pm.bottom_radius = 0.13
	pm.height = 7.0
	_multi(pm, metal, poles)
	var hm := BoxMesh.new()
	hm.size = Vector3(0.55, 0.16, 0.55)
	_multi(hm, _lamp_mat, heads)
	var tm := CylinderMesh.new()
	tm.top_radius = 0.14
	tm.bottom_radius = 0.24
	tm.height = 2.8
	_multi(tm, mat(Color(0.22, 0.15, 0.1), 0.95), trunks)
	var lm := SphereMesh.new()
	lm.radius = 1.0
	lm.height = 2.0
	lm.radial_segments = 14
	lm.rings = 8
	var noise := NoiseTexture2D.new()
	noise.noise = FastNoiseLite.new()
	noise.noise.frequency = 0.09
	noise.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.04, 0.09, 0.02))
	ramp.set_color(1, Color(0.22, 0.36, 0.09))
	noise.color_ramp = ramp
	var leaf := StandardMaterial3D.new()
	leaf.albedo_texture = noise
	leaf.uv1_scale = Vector3(3, 2, 1)
	leaf.roughness = 0.95
	_multi(lm, leaf, leaves)

func _crosswalks() -> void:
	var paint := mat(Color(0.9, 0.91, 0.88), 0.92)
	# Зебры на середине кварталов, где пешеходы переходят поперечные улицы.
	for gx in range(-HALF, HALF + 1):
		for seg in range(-HALF, HALF):
			var z := (seg + 0.5) * BLOCK
			for stripe in range(-3, 4):
				box(Vector3(ROAD - 1.0, 0.035, 0.52), paint,
					Vector3(gx * BLOCK, 0.105, z + stripe * 1.65))
	for gz in range(-HALF, HALF + 1):
		for seg in range(-HALF, HALF):
			var x := (seg + 0.5) * BLOCK
			for stripe in range(-3, 4):
				box(Vector3(0.52, 0.035, ROAD - 1.0), paint,
					Vector3(x + stripe * 1.65, 0.105, gz * BLOCK))

func _post() -> void:
	var p := POST + Vector3(0, 0, 3.0)
	box(Vector3(6, 3, 4), mat(Color(0.9, 0.91, 0.93), 0.6), p + Vector3(0, 1.5, 0))
	box(Vector3(6.1, 0.6, 4.1), mat(Color(0.03, 0.12, 0.5), 0.4), p + Vector3(0, 0.9, 0))
	box(Vector3(5.4, 1.0, 4.05), mat(Color(0.05, 0.1, 0.16), 0.08, 0.7), p + Vector3(0, 2.1, 0))
	box(Vector3(6.8, 0.25, 4.8), mat(Color(0.12, 0.12, 0.14)), p + Vector3(0, 3.15, 0))
	walls.append(Rect2(p.x - 3, p.z - 2, 6, 4))
	var t := Label3D.new()
	t.text = "ПОСТ ДПС"
	t.font_size = 110
	t.pixel_size = 0.006
	t.position = p + Vector3(0, 3.7, -2.2)
	t.rotation.y = PI
	add_child(t)
	for i in range(-4, 5):
		var cone := CylinderMesh.new()
		cone.top_radius = 0.03
		cone.bottom_radius = 0.22
		cone.height = 0.7
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = mat(Color(1.0, 0.35, 0.02), 0.6)
		mi.position = POST + Vector3(i * 2.4, 0.35, -3.6)
		add_child(mi)

# выталкивает круг из стен; возвращает вектор коррекции
# высота поверхности: тротуары и дворы приподняты над проезжей частью
func ground_y(p: Vector3) -> float:
	var x := absf(p.x - roundf(p.x / BLOCK) * BLOCK)
	var z := absf(p.z - roundf(p.z / BLOCK) * BLOCK)
	return 0.15 if x > ROAD * 0.5 and z > ROAD * 0.5 else 0.0

func push_out(p: Vector3, radius: float) -> Vector3:
	var out := Vector3.ZERO
	var q := Vector2(p.x, p.z)
	for r in walls:
		if not r.grow(radius).has_point(q):
			continue
		var c := q.clamp(r.position, r.end)
		var d := q - c
		if d.length() > 0.001:
			if d.length() < radius:
				var v := d.normalized() * (radius - d.length())
				out += Vector3(v.x, 0, v.y)
		else:
			var l := q.x - r.position.x
			var rr := r.end.x - q.x
			var tp := q.y - r.position.y
			var b := r.end.y - q.y
			var m := minf(minf(l, rr), minf(tp, b))
			if m == l: out.x -= l + radius
			elif m == rr: out.x += rr + radius
			elif m == tp: out.z -= tp + radius
			else: out.z += b + radius
	var lim := EDGE + ROAD * 0.5 - radius
	out.x += clampf(p.x, -lim, lim) - p.x
	out.z += clampf(p.z, -lim, lim) - p.z
	return out

# дождь: капли вокруг камеры, мокрый асфальт
func set_rain(on: bool) -> void:
	rain = on
	for m in _roads:
		m.roughness = 0.12 if on else 0.55
		m.metallic = 0.25 if on else 0.0
		m.albedo_color = Color(0.45, 0.46, 0.5) if on else Color(0.75, 0.75, 0.78)
	if _rain == null:
		_rain = CPUParticles3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.012, 0.55)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.75, 0.82, 0.95, 0.35)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		q.material = m
		_rain.mesh = q
		_rain.amount = 900
		_rain.lifetime = 0.7
		_rain.preprocess = 0.7
		_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_rain.emission_box_extents = Vector3(18, 1, 18)
		_rain.direction = Vector3.DOWN
		_rain.spread = 2.0
		_rain.gravity = Vector3(0, -12, 0)
		_rain.initial_velocity_min = 14.0
		_rain.initial_velocity_max = 18.0
		_rain.local_coords = false
		add_child(_rain)
	_rain.emitting = on
	_rain.visible = on

func set_weather(kind: String) -> void:
	weather = kind
	set_rain(kind == "rain")
	if kind == "snow":
		for road in _roads:
			road.roughness = 0.28
			road.albedo_color = Color(0.62, 0.66, 0.72)
	if _env != null:
		_env.fog_enabled = kind == "fog" or night
		_env.fog_density = 0.014 if kind == "fog" else (0.006 if night else 0.0022)
		_env.fog_light_color = Color(0.48, 0.52, 0.58) if kind == "fog" else (Color(0.05, 0.06, 0.1) if night else Color(0.62, 0.68, 0.76))
	if kind == "snow":
		if _snow == null:
			_snow = CPUParticles3D.new()
			var flake := QuadMesh.new()
			flake.size = Vector2(0.055, 0.055)
			var mat_snow := StandardMaterial3D.new()
			mat_snow.albedo_color = Color(0.92, 0.95, 1.0, 0.82)
			mat_snow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat_snow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat_snow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			flake.material = mat_snow
			_snow.mesh = flake
			_snow.amount = 260
			_snow.lifetime = 5.0
			_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			_snow.emission_box_extents = Vector3(18, 2, 18)
			_snow.direction = Vector3(0.15, -1.0, 0.08)
			_snow.spread = 18.0
			_snow.gravity = Vector3(0, -0.8, 0)
			_snow.initial_velocity_min = 0.8
			_snow.initial_velocity_max = 1.8
			_snow.local_coords = false
			add_child(_snow)
		_snow.emitting = true
		_snow.visible = true
	elif _snow != null:
		_snow.emitting = false
		_snow.visible = false

func _process(d: float) -> void:
	# Один игровой день занимает около 48 минут реального времени.
	time_of_day = fposmod(time_of_day + d * 30.0, 86400.0)
	var should_be_night := time_of_day < 6.0 * 3600.0 or time_of_day >= 20.0 * 3600.0
	if should_be_night != night:
		# Сохраняем естественный ход времени при переходе через рассвет/закат.
		night = should_be_night
		_env.sky.sky_material = _sky_night if night else _sky_day
		_env.background_energy_multiplier = 0.5 if night else 1.0
		_env.ambient_light_energy = 1.3 if night else 0.9
		_env.fog_light_color = Color(0.48, 0.52, 0.58) if weather == "fog" else (Color(0.05, 0.06, 0.1) if night else Color(0.62, 0.68, 0.76))
		_env.fog_density = 0.014 if weather == "fog" else (0.006 if night else 0.0022)
		_env.fog_enabled = weather == "fog" or night
	_sun.rotation.x = (time_of_day / 86400.0) * TAU - PI * 0.5

func follow_rain(at: Vector3) -> void:
	if rain and _rain != null:
		_rain.position = at + Vector3(0, 11, 0)
	if weather == "snow" and _snow != null:
		_snow.position = at + Vector3(0, 10, 0)
