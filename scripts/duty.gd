extends Node3D
# Смена: вызовы дежурной части в патруле и поток машин на посту.

var main: Node
var mode := "patrol"
var kind := ""          # "", "crash", "stolen", "drunk"
var title := ""
var dest = null         # Vector3 или null
var wanted = null
var _wait := 20.0
var _busy := -1.0
var _crashed: Array = []
var _beam: MeshInstance3D
var _feed := 0.0
var reports: Array[Dictionary] = []

func _ready() -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.55, 0.1, 0.28)
	var c := CylinderMesh.new()
	c.top_radius = 0.7
	c.bottom_radius = 0.7
	c.height = 40.0
	_beam = MeshInstance3D.new()
	_beam.mesh = c
	_beam.material_override = m
	_beam.visible = false
	add_child(_beam)

func announce(text: String) -> void:
	main.hud.say("Событие: " + text, 6.0)
	if main.dispatch != null:
		main.dispatch.receive(text)

func start(m: String) -> void:
	cancel()
	mode = m
	main.hud.menu = false
	main.target = null
	main.speed = 0.0
	main.vel = Vector3.ZERO
	_wait = 20.0
	if m == "post":
		main.car.position = Vector3(46.0, 0, 6.2)
		main.yaw = PI * 0.5
		announce("Заступили на стационарный пост. Останавливайте нарушителей жезлом.")
	else:
		main.car.position = Vector3(28.0, 0, 3.5)
		main.yaw = PI * 0.5
		announce("%s, экипаж ноль один заступил на патрулирование." % main.career.rank())
	main.car.rotation.y = main.yaw
	main._camera(10.0)

func cancel() -> void:
	for c in _crashed:
		c.mode = "drive"
		c.speed = 0.0
		main.traffic.place(c, Vector3(-77.0 + 3.5, 0, -40.0), Vector3(0, 0, -1))
	_crashed.clear()
	if wanted != null:
		wanted.stolen = false
		wanted.armed = false
	wanted = null
	kind = ""
	dest = null
	_busy = -1.0
	_wait = 30.0

# свободные машины подальше от игрока
func _free() -> Array:
	var out: Array = []
	for c in main.traffic.cars:
		if c != main.target and c.mode == "drive" and c.node.position.distance_to(main.car.position) > 60.0:
			out.append(c)
	return out

func make_call(k: String) -> bool:
	cancel()
	var free := _free()
	if free.size() < 2:
		return false
	kind = k
	if k == "crash":
		var line: float = randi_range(-1, 1) * 80.0
		var p := Vector3(randi_range(-2, 1) * 80.0 + 40.0, 0, line + 3.5)
		for i in 2:
			var c: Dictionary = free[i]
			main.traffic.place(c, p + Vector3(i * 3.6, 0, i * 0.9), Vector3(1, 0, 0))
			c.node.rotation.y += 0.5 if i == 0 else -0.35
			c.mode = "crashed"
			c.speed = 0.0
			_crashed.append(c)
		dest = p
		title = "ДТП"
		announce("Экипажу ноль один: дорожно-транспортное происшествие, два автомобиля. Выезжайте.")
	else:
		wanted = free[randi() % free.size()]
		if k == "armed":
			wanted.armed = true
			title = "Вооружённый"
			announce("Внимание! Водитель автомобиля %s вооружён. Соблюдать осторожность." % wanted.plate)
		elif k == "stolen":
			wanted.stolen = true
			title = "Угон"
			announce("Ориентировка: угнан автомобиль, номер %s. Задержать." % wanted.plate)
		else:
			wanted.drunk = true
			title = "Пьяный водитель"
			announce("Очевидцы сообщают о нетрезвом водителе, номер %s." % wanted.plate)
		dest = wanted.node.position
	return true

func can_process_scene() -> bool:
	return kind == "crash" and _busy < 0.0 and dest != null and main.car.position.distance_to(dest) < 14.0 and absf(main.speed) < 1.0

func process_scene() -> void:
	if kind != "crash" or _busy >= 0.0 or dest == null:
		return
	var plates: Array[String] = []
	for c in _crashed:
		plates.append(String(c.plate))
	var report := {
		"time": Time.get_time_string_from_system(),
		"weather": String(main.world.weather),
		"location": Vector2i(roundi(dest.x), roundi(dest.z)),
		"vehicles": plates,
		"officer_rank": main.career.rank(),
		"status": "Оформляется"
	}
	reports.push_front(report)
	if reports.size() > 20:
		reports.resize(20)
	main.career.incidents += 1
	main.dispatch.receive("Начато оформление ДТП. Автомобили: %s." % ", ".join(plates), "ЭКИПАЖ 01")
	main.hud.say("Оформляем ДТП: схема, объяснения, фиксация обстоятельств…", 8.0)
	_busy = 8.0

func on_verdict(t: Dictionary) -> void:
	if t == wanted:
		main.score += 150
		announce("Принято, задание выполнено. Отличная работа.")
		wanted = null
		kind = ""
		dest = null
		_wait = randf_range(25.0, 50.0)

func penalty(force: int) -> void:
	main.score -= mini(force, 20)

func step(d: float) -> void:
	_beam.visible = dest != null
	if dest != null:
		_beam.position = dest + Vector3(0, 22.0, 0)
	if _busy > 0.0:
		_busy -= d
		if main.car.position.distance_to(dest) > 16.0:
			_busy = -1.0
			main.hud.say("Вы уехали с места ДТП, оформление прервано")
		elif _busy <= 0.0:
			main.score += 120
			if not reports.is_empty():
			reports[0].status = "Оформлено"
			main.dispatch.receive("ДТП оформлено. Материалы внесены в журнал происшествий.")
		announce("ДТП оформлено, движение восстановлено.")
			cancel()
	if wanted != null:
		dest = wanted.node.position
	if mode == "patrol":
		if kind == "":
			_wait -= d
			if _wait <= 0.0:
				_wait = 30.0
				make_call(["crash", "stolen", "drunk", "armed"][randi() % 4])
	else:
		_feed -= d
		if _feed <= 0.0:
			_feed = randf_range(6.0, 11.0)
			var free := _free()
			if not free.is_empty():
				var c: Dictionary = free[randi() % free.size()]
				main.traffic.place(c, Vector3(-30.0, 0, 3.5), Vector3(1, 0, 0))
