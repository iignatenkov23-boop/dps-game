extends Node3D
# Движение по сетке: прямые участки и дуги на перекрёстках, светофоры.

const CarScript := preload("res://scripts/car.gd")
const LANE := 3.5
const COUNT := 32
const COLORS := [Color(0.75, 0.76, 0.78), Color(0.05, 0.05, 0.06), Color(0.45, 0.02, 0.03), Color(0.04, 0.16, 0.4),
	Color(0.85, 0.85, 0.83), Color(0.1, 0.25, 0.15), Color(0.35, 0.36, 0.38), Color(0.6, 0.45, 0.1)]
const NAMES := ["Иванов Пётр Сергеевич", "Смирнова Анна Игоревна", "Кузнецов Олег Павлович", "Попова Мария Андреевна",
	"Соколов Денис Викторович", "Морозова Елена Юрьевна", "Волков Артём Романович", "Лебедева Ольга Николаевна"]

var world: Node3D
var pedestrians: Node3D
var cars: Array = []
var siren_on := false # legacy compatibility
var emergency_active := false
var player_dir := Vector3.ZERO
var wet := false
var clock := 0.0
var rng := RandomNumberGenerator.new()
var _sig := []

static func right_of(d: Vector3) -> Vector3:
	return d.cross(Vector3.UP)

func green(d: Vector3) -> bool:
	var phase := fmod(clock, 22.0)
	return phase < 9.0 if absf(d.z) > 0.5 else (phase >= 11.0 and phase < 20.0)

func _ready() -> void:
	rng.seed = 11
	_signals()
	for i in COUNT:
		_spawn(i)

func _signals() -> void:
	for axis in 2:
		var m: StandardMaterial3D = world.mat(Color(1, 0, 0), 0.3, 0.0, 3.0)
		_sig.append(m)
	var pole: StandardMaterial3D = world.mat(Color(0.12, 0.12, 0.13), 0.5, 0.6)
	for i in range(-world.HALF, world.HALF + 1):
		for j in range(-world.HALF, world.HALF + 1):
			var c := Vector3(i * world.BLOCK, 0, j * world.BLOCK)
			for d in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
				var p: Vector3 = c - d * 9.0 + right_of(d) * 7.8
				world.box(Vector3(0.14, 3.6, 0.14), pole, p + Vector3(0, 1.8, 0), self)
				world.box(Vector3(0.34, 0.8, 0.34), pole, p + Vector3(0, 3.9, 0), self)
				world.box(Vector3(0.24, 0.24, 0.24), _sig[0 if absf(d.z) > 0.5 else 1], p + Vector3(0, 3.9, 0) - d * 0.09, self)

func _spawn(i: int) -> void:
	var dirs := [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	var d: Vector3 = dirs[rng.randi() % 4]
	var line: float = rng.randi_range(-world.HALF, world.HALF) * world.BLOCK
	var from: float = rng.randi_range(-world.HALF, world.HALF - 1) * world.BLOCK
	if d.x + d.z < 0:
		from += world.BLOCK
	var along: float = from + (d.x + d.z) * rng.randf_range(16.0, 62.0)
	var base := Vector3(line, 0, along) if absf(d.z) > 0.5 else Vector3(along, 0, line)
	var pos := base + right_of(d) * LANE
	var node := Node3D.new()
	node.set_script(CarScript)
	add_child(node)
	var plate := "%s %03d %s%s 77" % ["АВЕКМНОРСТУХ"[rng.randi() % 12], rng.randi_range(1, 999), "АВЕКМНОРСТУХ"[rng.randi() % 12], "АВЕКМНОРСТУХ"[rng.randi() % 12]]
	var types := ["sedan", "sedan", "hatch", "suv", "sedan", "hatch", "van", "suv"]
	var type: String = types[i % types.size()]
	node.build(Color(0.85, 0.85, 0.83) if type == "van" else COLORS[(i * 3) % COLORS.size()], false, plate, type)
	node.position = pos
	var speeder := i % 5 == 0
	var c := {"node": node, "dir": d, "speed": 0.0, "cruise": rng.randf_range(23.5, 31.0) if speeder else rng.randf_range(11.0, 15.0),
		"mode": "drive", "lane": LANE, "curve": [], "t": 0.0, "len": 0.0, "speeder": speeder, "plate": plate,
		"name": NAMES[rng.randi() % NAMES.size()], "license": rng.randf() > 0.1, "deprived": rng.randf() < 0.4, "ran_red": false, "armed": false, "flat": false, "top": 0, "type": type, "osago": rng.randf() > 0.14,
		"drunk": rng.randf() < 0.09, "fled": false, "stolen": false, "wait": 0.0}
	node.rotation.y = atan2(d.x, d.z)
	cars.append(c)

# расстояние до центра следующего перекрёстка
func _to_node(c: Dictionary) -> float:
	var d: Vector3 = c.dir
	var s: float = c.node.position.dot(d)
	var next: float = (floorf((s - 7.0) / world.BLOCK) + 1.0) * world.BLOCK
	return next - s

func step(dt: float, player_pos: Vector3) -> void:
	clock += dt
	for a in 2:
		var g := green(Vector3(0, 0, 1) if a == 0 else Vector3(1, 0, 0))
		var col := Color(0.1, 1.0, 0.25) if g else Color(1.0, 0.05, 0.03)
		_sig[a].albedo_color = col
		_sig[a].emission = col
	for c in cars:
		_drive(c, dt, player_pos)

func _drive(c: Dictionary, dt: float, player_pos: Vector3) -> void:
	var node: Node3D = c.node
	var pos := node.position
	var want: float = c.cruise
	var mode: String = c.mode
	if mode == "crashed":
		c.speed = 0.0
		node.animate(0.0, 0.0, true, world.night, dt)
		return
	if mode == "flee":
		var gap := pos.distance_to(player_pos)
		want = 21.0
		if gap > 80.0:
			want = 12.0
		elif gap > 45.0:
			want = 16.5
		if not c.curve.is_empty():
			want = minf(want, 12.0)
	elif mode == "pull":
		want = 7.0
	elif mode == "stopped":
		want = 0.0
	var fwd := Vector3(sin(node.rotation.y), 0, cos(node.rotation.y))
	if mode != "flee":
		# дистанция до впереди идущих и до патрульной машины
		var others: Array = [player_pos]
		for o in cars:
			if o != c:
				others.append(o.node.position)
		for q in others:
			var r: Vector3 = q - pos
			var ahead := r.dot(fwd)
			if ahead > 0.0 and ahead < 13.0 and absf(r.dot(right_of(fwd))) < 2.0:
				want = minf(want, maxf(0.0, (ahead - 7.0) * 2.0))
	# Приоритет спецтранспорта: одновременно должны работать маячки и слышимый сигнал.
	# Уступают как машины впереди патруля, так и встречный поток на близкой дистанции.
	var yielding := false
	if mode == "drive" and emergency_active and c.curve.is_empty():
		var to_patrol: Vector3 = player_pos - pos
		var longitudinal := to_patrol.dot(c.dir)
		var lateral := absf(to_patrol.dot(right_of(c.dir)))
		var same_direction := player_dir.dot(c.dir) > 0.55 and longitudinal < 3.0 and longitudinal > -52.0
		var oncoming := player_dir.dot(c.dir) < -0.55 and longitudinal > -3.0 and longitudinal < 52.0
		yielding = lateral < 8.5 and (same_direction or oncoming)
	if yielding:
		# Уводим автомобиль к правому краю своей полосы, затем освобождаем коридор.
		c.lane = move_toward(c.lane, 6.1, dt * 2.8)
		var emergency_gap := pos.distance_to(player_pos)
		want = minf(want, 2.0 if emergency_gap < 15.0 else 7.0)
	elif mode == "drive" and not c.drunk and c.lane > LANE:
		c.lane = move_toward(c.lane, LANE, dt * 1.2)
	# Водители заранее сбрасывают скорость перед пешеходом на переходе.
	if pedestrians != null and mode != "crashed":
		for pedestrian in pedestrians.list:
			if not pedestrian.crossing:
				continue
			var pedestrian_pos: Vector3 = pedestrian.n.position
			var to_pedestrian: Vector3 = pedestrian_pos - pos
			var pedestrian_ahead := to_pedestrian.dot(fwd)
			var pedestrian_side := absf(to_pedestrian.dot(right_of(fwd)))
			if pedestrian_ahead > -1.0 and pedestrian_ahead < 16.0 and pedestrian_side < 3.2:
				want = minf(want, maxf(0.0, (pedestrian_ahead - 2.5) * 1.25))
	if wet and mode != "flee":
		want *= 0.85
	var curve: Array = c.curve
	if curve.is_empty():
		var dist := _to_node(c)
		if mode != "flee" and not c.speeder and not green(c.dir) and dist > 9.0 and dist < 28.0:
			want = minf(want, maxf(0.0, (dist - 11.5) * 0.9))
		if mode == "pull" and dist > 18.0 and dist < world.BLOCK - 16.0:
			c.lane = move_toward(c.lane, 5.6, dt * 1.6)
			if c.lane > 5.4:
				want = 0.0
	c.top = maxi(c.top, roundi(c.speed * 3.6))
	c.speed = move_toward(c.speed, want, (16.0 if want < c.speed else 4.5) * dt)
	if mode == "pull" and c.speed < 0.2 and c.lane > 5.0:
		c.mode = "stopped"
	var step_len: float = c.speed * dt
	if c.drunk and mode == "drive" and c.curve.is_empty():
		c.lane = LANE + sin(clock * 1.7) * 1.3
	if not curve.is_empty():
		c.t += step_len / maxf(c.len, 0.1)
		var t: float = minf(c.t, 1.0)
		var p: Vector3 = curve[0].lerp(curve[1], t).lerp(curve[1].lerp(curve[2], t), t)
		var move := p - pos
		if move.length() > 0.01:
			node.rotation.y = atan2(move.x, move.z)
		node.position = p
		if t >= 1.0:
			c.curve = []
			node.set_indicator(0)
	else:
		var d: Vector3 = c.dir
		var dist := _to_node(c)
		var side := right_of(d)
		var line: float = roundf(pos.dot(side) / world.BLOCK) * world.BLOCK
		var target_side: float = line + c.lane
		var p := pos + d * step_len
		p += side * (target_side - p.dot(side)) * minf(1.0, dt * 2.5 * signf(c.speed))
		node.position = p
		node.rotation.y = lerp_angle(node.rotation.y, atan2(d.x, d.z), minf(1.0, dt * 8.0))
		if dist <= 8.5:
			_turn(c, dist)
	node.animate(c.speed, 0.0, want < c.speed - 0.5 or c.speed < 0.3, world.night, dt)

func _turn(c: Dictionary, dist: float) -> void:
	var d: Vector3 = c.dir
	var pos: Vector3 = c.node.position
	if c.speeder and not green(d):
		c.ran_red = true
	var center := pos + d * dist
	center -= right_of(d) * (center.dot(right_of(d)) - roundf(center.dot(right_of(d)) / world.BLOCK) * world.BLOCK)
	var opts: Array = []
	var choices: Array = [d, d, right_of(d), -right_of(d)]
	if c.mode == "flee":
		choices = [d, d, d, d, d, right_of(d), -right_of(d)]
	for n in choices:
		var nxt: Vector3 = center + n * world.BLOCK
		if absf(nxt.x) <= world.EDGE + 1.0 and absf(nxt.z) <= world.EDGE + 1.0:
			opts.append(n)
	if opts.is_empty():
		opts = [-right_of(d)]
	var nd: Vector3 = opts[rng.randi() % opts.size()]
	nd = nd.round()
	if absf(nd.dot(d)) < 0.5:
		c.node.set_indicator(-1 if nd == right_of(d) else 1)
	else:
		c.node.set_indicator(0)
	c.lane = LANE
	var exit: Vector3 = center + nd * 8.5 + right_of(nd) * LANE
	var ctrl := (pos + exit) * 0.5
	if absf(nd.dot(d)) < 0.5:
		ctrl = pos + d * (exit - pos).dot(d)
	c.curve = [pos, ctrl, exit]
	c.len = pos.distance_to(ctrl) * 0.5 + ctrl.distance_to(exit) * 0.5 + pos.distance_to(exit) * 0.5
	c.t = 0.0
	c.dir = nd

# переставить машину на участок улицы (для поста и вызовов)
func place(c: Dictionary, pos: Vector3, d: Vector3) -> void:
	c.node.position = pos
	c.node.rotation.y = atan2(d.x, d.z)
	c.dir = d
	c.lane = LANE
	c.curve = []
	c.mode = "drive"
	c.speed = c.cruise * 0.8
