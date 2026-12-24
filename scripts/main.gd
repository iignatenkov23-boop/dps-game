extends Node3D

var siren: Node
var panel: Control
var cam: Camera3D
var light_mode := 0
var _lamps := []
var _angle := 0.7
var _drag := -1
var _caption: Label
var _shot_path := ""
var _frames := 0

func _ready() -> void:
	_build_world()
	_build_car()
	siren = load("res://scripts/siren.gd").new()
	add_child(siren)
	var layer := CanvasLayer.new()
	add_child(layer)
	panel = load("res://scripts/sgu_panel.gd").new()
	panel.siren = siren
	panel.lights_changed.connect(func(m: int): light_mode = m)
	layer.add_child(panel)
	_caption = Label.new()
	_caption.position = Vector2(24, 18)
	_caption.add_theme_font_size_override("font_size", 24)
	_caption.text = "ДПС · пробная сборка на Godot\nПроведите по экрану, чтобы повернуть камеру"
	layer.add_child(_caption)
	get_viewport().size_changed.connect(_layout)
	_layout()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
			light_mode = 1
			panel.light_mode = 1

func _layout() -> void:
	var v := get_viewport().get_visible_rect().size
	var k := minf(1.0, (v.y - 24.0) / panel.SIZE.y)
	panel.scale = Vector2(k, k)
	panel.position = Vector2(v.x - panel.SIZE.x * k - 20.0, (v.y - panel.SIZE.y * k) * 0.5)

func _mat(col: Color, rough := 0.7, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m

func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D = null, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	(parent if parent else self).add_child(mi)
	return mi

func _box(size: Vector3, mat: Material, pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(b, mat, pos, parent)

func _build_world() -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.03, 0.05, 0.12)
	sky_mat.sky_horizon_color = Color(0.18, 0.14, 0.2)
	sky_mat.ground_horizon_color = Color(0.1, 0.09, 0.11)
	sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.03)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.1, 0.1, 0.16)
	env.fog_density = 0.008
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation = Vector3(deg_to_rad(-40), deg_to_rad(35), 0)
	moon.light_color = Color(0.6, 0.7, 1.0)
	moon.light_energy = 0.9
	moon.shadow_enabled = true
	add_child(moon)

	_box(Vector3(120, 0.2, 120), _mat(Color(0.09, 0.1, 0.09), 0.95), Vector3(0, -0.2, 0))
	_box(Vector3(9, 0.2, 120), _mat(Color(0.07, 0.07, 0.08), 0.35), Vector3(0, -0.1, 0))
	for i in range(-14, 15):
		_box(Vector3(0.15, 0.01, 2.0), _mat(Color(0.8, 0.8, 0.8)), Vector3(0, 0.01, i * 4.0))
	for side in [-1.0, 1.0]:
		_box(Vector3(2.4, 0.3, 120), _mat(Color(0.2, 0.2, 0.21), 0.9), Vector3(side * 5.8, -0.05, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for side in [-1.0, 1.0]:
		for i in range(-5, 6):
			var h := rng.randf_range(6.0, 16.0)
			var x: float = side * 13.0
			var z := i * 9.0
			_box(Vector3(7, h, 7.5), _mat(Color(0.14, 0.12, 0.13).lightened(rng.randf() * 0.08)), Vector3(x, h * 0.5, z))
			var fl := 1.6
			while fl < h - 1.0:
				for w in [-2.4, -0.8, 0.8, 2.4]:
					if rng.randf() < 0.4:
						_box(Vector3(0.05, 0.9, 0.8), _mat(Color(1.0, 0.78, 0.45), 0.5, 0.0, 1.3), Vector3(x - side * 3.53, fl, z + w))
				fl += 1.8
		for i in range(-3, 4):
			var p := Vector3(side * 5.0, 0, i * 14.0 + (7.0 if side > 0 else 0.0))
			_box(Vector3(0.14, 6.0, 0.14), _mat(Color(0.2, 0.2, 0.22), 0.5, 0.6), p + Vector3(0, 3.0, 0))
			_box(Vector3(0.7, 0.14, 0.3), _mat(Color(1.0, 0.82, 0.5), 0.5, 0.0, 3.0), p + Vector3(-side * 0.3, 6.0, 0))
			var l := OmniLight3D.new()
			l.position = p + Vector3(-side * 0.8, 5.6, 0)
			l.light_color = Color(1.0, 0.8, 0.5)
			l.light_energy = 2.0
			l.omni_range = 10.0
			add_child(l)

func _extrude(profile: PackedVector2Array, width: float, mat: Material, parent: Node3D) -> void:
	# профиль (z, y) выдавливается по ширине машины
	var p := CSGPolygon3D.new()
	p.polygon = profile
	p.depth = width
	p.material = mat
	p.rotation = Vector3(0, -PI * 0.5, 0)
	p.position = Vector3(-width * 0.5, 0, 0)
	parent.add_child(p)

func _build_car() -> void:
	var car := Node3D.new()
	car.position = Vector3(2.0, 0, 0)
	add_child(car)
	var white := _mat(Color(0.86, 0.88, 0.9), 0.22, 0.35)
	var blue := _mat(Color(0.03, 0.12, 0.5), 0.25, 0.35)
	var glass := _mat(Color(0.04, 0.06, 0.09), 0.05, 0.9)
	var black := _mat(Color(0.02, 0.02, 0.02), 0.85)
	var chrome := _mat(Color(0.75, 0.77, 0.8), 0.2, 1.0)
	_extrude(PackedVector2Array([Vector2(-2.3, 0.35), Vector2(2.3, 0.35), Vector2(2.34, 0.7), Vector2(2.15, 0.86),
		Vector2(1.05, 1.0), Vector2(-1.7, 1.06), Vector2(-2.3, 0.96)]), 1.8, white, car)
	_extrude(PackedVector2Array([Vector2(-1.7, 1.03), Vector2(1.05, 0.98), Vector2(0.3, 1.48),
		Vector2(-0.8, 1.52), Vector2(-1.3, 1.42)]), 1.62, glass, car)
	_box(Vector3(1.5, 0.07, 1.35), white, Vector3(0, 1.52, -0.3), car)
	_box(Vector3(1.83, 0.24, 3.9), blue, Vector3(0, 0.64, 0), car)
	for side in [-1.0, 1.0]:
		var t := Label3D.new()
		t.text = "ДПС  ПОЛИЦИЯ"
		t.font_size = 64
		t.pixel_size = 0.0028
		t.position = Vector3(side * 0.93, 0.65, 0)
		t.rotation.y = side * PI * 0.5
		car.add_child(t)
		for z in [-1.45, 1.45]:
			var tyre := CylinderMesh.new()
			tyre.top_radius = 0.37
			tyre.bottom_radius = 0.37
			tyre.height = 0.26
			_mesh(tyre, black, Vector3(side * 0.86, 0.37, z), car, Vector3(0, 0, PI * 0.5))
			var rim := CylinderMesh.new()
			rim.top_radius = 0.23
			rim.bottom_radius = 0.23
			rim.height = 0.28
			_mesh(rim, chrome, Vector3(side * 0.87, 0.37, z), car, Vector3(0, 0, PI * 0.5))
		_box(Vector3(0.4, 0.14, 0.06), _mat(Color(1.0, 0.95, 0.85), 0.2, 0.0, 2.5), Vector3(side * 0.62, 0.74, 2.33), car)
		_box(Vector3(0.4, 0.14, 0.06), _mat(Color(0.8, 0.02, 0.02), 0.2, 0.0, 1.5), Vector3(side * 0.62, 0.82, -2.31), car)
	_box(Vector3(1.35, 0.06, 0.34), black, Vector3(0, 1.58, -0.3), car)
	# две половины балки, по передней и задней секции в каждой
	for side in [-1.0, 1.0]:
		var col := Color(1.0, 0.03, 0.03) if side > 0 else Color(0.03, 0.15, 1.0)
		for dz in [0.08, -0.08]:
			var m := _mat(col.darkened(0.6), 0.1, 0.2)
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = 0.0
			_box(Vector3(0.58, 0.13, 0.15), m, Vector3(side * 0.34, 1.68, -0.3 + dz), car)
			var l := OmniLight3D.new()
			l.position = Vector3(side * 0.5, 1.95, -0.3 + dz * 4.0)
			l.light_color = col
			l.light_energy = 0.0
			l.omni_range = 11.0
			car.add_child(l)
			_lamps.append({"m": m, "l": l, "side": side, "front": dz > 0})
	cam = Camera3D.new()
	cam.fov = 55.0
	add_child(cam)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		_drag = e.index if e.pressed else -1
	elif e is InputEventScreenDrag and e.index == _drag:
		_angle -= e.relative.x * 0.006

func _process(_d: float) -> void:
	var target := Vector3(2.0, 0.9, 0)
	cam.position = target + Vector3(sin(_angle) * 6.8, 1.6, cos(_angle) * 6.8)
	cam.look_at(target)
	# сдвиг кадра, чтобы машину не закрывал пульт
	cam.h_offset = 1.1
	var t := Time.get_ticks_msec() / 1000.0
	var flash := fmod(t * 14.0, 2.0) < 1.0
	var turn := fmod(t * 2.6, 1.0) < 0.5
	for x in _lamps:
		var on := false
		match light_mode:
			1: on = flash and ((x.side < 0) == turn)
			2: on = x.front and flash and ((x.side < 0) == turn)
			3: on = not x.front and flash and ((x.side < 0) == turn)
			4: on = fmod(t, 1.0) < 0.15
		x.m.emission_energy_multiplier = 5.0 if on else 0.0
		x.l.light_energy = 4.0 if on else 0.0
	if _shot_path != "":
		_frames += 1
		if _frames == 40:
			get_viewport().get_texture().get_image().save_png(_shot_path)
			get_tree().quit()
