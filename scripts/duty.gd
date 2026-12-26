extends Node3D
# Смена: вызовы дежурной части в патруле и поток машин на посту.

const CarScript := preload("res://scripts/car.gd")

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
var ambulance: Node3D
var ambulance_lights: Array[OmniLight3D] = []
var backup_unit: Node3D
var call_accepted := false
var _backup_timer := -1.0
var _tow_timer := -1.0
var _support_ambulance := false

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

func confirm_current_call() -> void:
	if kind == "":
		main.dispatch.acknowledge("Экипаж 01: активных вызовов нет, остаёмся на маршруте.")
		return
	call_accepted = true
	main.dispatch.acknowledge("Экипаж 01 принял вызов: %s. Следуем к месту." % title)
	main.hud.say("Вызов принят. Следуйте к отмеченному месту.", 4.0)

func request_support(request: String) -> void:
	match request:
		"backup":
			if is_instance_valid(backup_unit) or _backup_timer > 0.0:
				main.dispatch.receive("Подкрепление уже направлено.", "ДЕЖУРНАЯ ЧАСТЬ")
				return
			_backup_timer = 4.0
			main.dispatch.receive("Запрошено подкрепление к текущему местоположению экипажа.", "ЭКИПАЖ 01")
			main.hud.say("Подкрепление подтверждено. Ожидайте прибытия.", 4.0)
		"ambulance":
			if is_instance_valid(ambulance):
				main.dispatch.receive("Скорая уже направлена к месту происшествия.")
			else:
				_spawn_ambulance(main.me())
				_support_ambulance = true
				main.dispatch.receive("Скорая помощь направлена к экипажу.", "ДЕЖУРНАЯ ЧАСТЬ")
		"tow":
			if main.health >= 99.0 and main.fuel > 5.0:
				main.hud.say("Эвакуатор не требуется: автомобиль исправен.", 4.0)
				return
			if _tow_timer > 0.0:
				main.dispatch.receive("Эвакуатор уже в пути.")
				return
			_tow_timer = 6.0
			main.dispatch.receive("Эвакуатор направлен к служебному автомобилю. Ожидайте транспортировку.", "ДЕЖУРНАЯ ЧАСТЬ")
			main.hud.say("Эвакуатор в пути. Не покидайте автомобиль.", 5.0)

func _spawn_backup() -> void:
	if is_instance_valid(backup_unit):
		return
	backup_unit = Node3D.new()
	backup_unit.set_script(CarScript)
	add_child(backup_unit)
	backup_unit.build(Color(0.88, 0.9, 0.92), true, "А 002 МР 77", "octavia")
	var rear := -Vector3(sin(main.yaw), 0, cos(main.yaw))
	backup_unit.position = main.car.position + rear * 9.0 + Vector3(0, 0, 3.2)
	backup_unit.rotation.y = main.yaw
	main.dispatch.receive("Подкрепление прибыло. Экипаж 02 на месте.", "ДЕЖУРНАЯ ЧАСТЬ")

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
	if is_instance_valid(ambulance):
		ambulance.queue_free()
	ambulance = null
	ambulance_lights.clear()
	if is_instance_valid(backup_unit):
		backup_unit.queue_free()
	backup_unit = null
	_backup_timer = -1.0
	_tow_timer = -1.0
	_support_ambulance = false
	call_accepted = false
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
		_spawn_ambulance(p)
		announce("Экипажу ноль один: ДТП, два автомобиля. Скорая направлена к месту происшествия.")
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


func _service_box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = pos
	parent.add_child(part)

func _spawn_ambulance(at: Vector3) -> void:
	if is_instance_valid(ambulance):
		ambulance.queue_free()
	ambulance = Node3D.new()
	ambulance.set_script(CarScript)
	add_child(ambulance)
	ambulance.build(Color(0.92, 0.93, 0.9), false, "А 103 СМ 77", "van")
	ambulance.position = at + Vector3(0, 0, -13.0)
	ambulance.rotation.y = 0.0
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.94, 0.95, 0.93)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.78, 0.025, 0.025)
	red.emission_enabled = true
	red.emission = Color(0.7, 0.015, 0.015)
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color(0.025, 0.12, 0.8)
	blue.emission_enabled = true
	blue.emission = Color(0.02, 0.08, 0.8)
	for side in [-1.0, 1.0]:
		_service_box(ambulance, Vector3(0.025, 0.18, 2.0), Vector3(side * 1.005, 1.05, -0.15), red)
		_service_box(ambulance, Vector3(0.035, 0.42, 0.12), Vector3(side * 1.025, 1.24, -0.15), red)
		_service_box(ambulance, Vector3(0.035, 0.12, 0.42), Vector3(side * 1.025, 1.24, -0.15), red)
		var label := Label3D.new()
		label.text = "СКОРАЯ ПОМОЩЬ"
		label.font_size = 44
		label.pixel_size = 0.002
		label.position = Vector3(side * 1.025, 1.48, -0.15)
		label.rotation.y = side * PI * 0.5
		ambulance.add_child(label)
	_service_box(ambulance, Vector3(1.0, 0.06, 0.24), Vector3(0, 2.36, -0.15), white)
	for pair in [[-0.34, red], [0.34, blue]]:
		var beacon := OmniLight3D.new()
		beacon.position = Vector3(pair[0], 2.55, -0.15)
		beacon.light_color = red.albedo_color if pair[1] == red else blue.albedo_color
		beacon.omni_range = 11.0
		beacon.light_energy = 0.0
		ambulance.add_child(beacon)
		ambulance_lights.append(beacon)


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
	main.career.record_incident(report)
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
	var flash_on := fmod(Time.get_ticks_msec() / 1000.0, 0.4) < 0.2
	for i in ambulance_lights.size():
		ambulance_lights[i].light_energy = 2.8 if (i == 0) == flash_on else 0.0
	_beam.visible = dest != null
	if dest != null:
		_beam.position = dest + Vector3(0, 22.0, 0)
	if _backup_timer > 0.0:
		_backup_timer -= d
		if _backup_timer <= 0.0:
			_spawn_backup()
	if _tow_timer > 0.0:
		_tow_timer -= d
		if _tow_timer <= 0.0:
			main.score -= 50
			main.speed = 0.0
			main.vel = Vector3.ZERO
			main.car.position = main.world.POST + Vector3(0, 0, -4.0)
			main.yaw = PI * 0.5
			main.health = 100.0
			main.fuel = 100.0
			main.car.set_damage(main.health)
			main._fuel_warned = false
			main.dispatch.receive("Служебный автомобиль доставлен на пост. Списано 50 очков.", "ЭВАКУАТОР")
			main.hud.say("Эвакуатор доставил автомобиль на пост. −50", 5.0)
	if _busy > 0.0:
		_busy -= d
		if main.car.position.distance_to(dest) > 16.0:
			_busy = -1.0
			if not reports.is_empty():
				reports[0].status = "Прервано"
			main.career.update_latest_incident_status("Прервано")
			main.hud.say("Вы уехали с места ДТП, оформление прервано")
		elif _busy <= 0.0:
			main.score += 120
			if not reports.is_empty():
				reports[0].status = "Оформлено"
			main.career.update_latest_incident_status("Оформлено")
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
