extends Node3D

const CarScript := preload("res://scripts/car.gd")
const Duty := preload("res://scripts/duty.gd")
const People := preload("res://scripts/people.gd")
const Foot := preload("res://scripts/foot.gd")
const Career := preload("res://scripts/career.gd")
const Protocol := preload("res://scripts/protocol.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Inspection := preload("res://scripts/inspection.gd")

var world: Node3D
var traffic: Node3D
var car: Node3D
var siren: Node
var engine: Node
var panel: Control
var hud: Control
var cam: Camera3D
# Desktop camera orbit: right mouse drag, wheel zoom.
var camera_orbit_yaw := 0.0
var camera_orbit_pitch := 0.16
var camera_distance := 7.2
var camera_drag := false
var _touch_camera_index := -1

var weather_index := 0
var _weather_tick := 105.0
const WEATHER_NAMES := ["ЯСНО", "ДОЖДЬ", "ТУМАН", "СНЕГ"]

var yaw := PI * 0.5
var speed := 0.0
var vel := Vector3.ZERO
var steer := 0.0
var cam_mode := 0
var light_mode := 0
var score := 0
var stops := 0
var target = null
var radar_text := ""
var react_t := 0.0
var force_reaction := ""
var _signal_was := false
var _talks := 0
var _light_tick := 0.0
var duty: Node3D
var dispatch: Node
var inspection
var people: Node3D
var foot: Node3D
var career: Node
var health := 100.0
var fuel := 100.0
var odometer_km := 0.0
var _fuel_warned := false
var flee_time := 0.0
var pressure := 0.0
var _far_t := 0.0
var _last_score := 0
var _save_t := 0.0
var shift_seconds := 0.0

func _ready() -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	traffic = load("res://scripts/traffic.gd").new()
	traffic.world = world
	add_child(traffic)
	car = Node3D.new()
	car.set_script(CarScript)
	add_child(car)
	car.build(Color(0.88, 0.9, 0.92), true, "А 001 МР 77", "octavia")
	car.position = Vector3(28.0, 0, 3.5)
	siren = load("res://scripts/siren.gd").new()
	add_child(siren)
	engine = load("res://scripts/engine_sound.gd").new()
	add_child(engine)
	dispatch = Dispatch.new()
	add_child(dispatch)
	inspection = Inspection.new()
	inspection.main = self
	_ensure_camera()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = load("res://scripts/hud.gd").new()
	hud.main = self
	hud.pressed.connect(_on_hud)
	layer.add_child(hud)
	panel = load("res://scripts/sgu_panel.gd").new()
	panel.siren = siren
	panel.lights_changed.connect(func(m: int): light_mode = m)
	panel.visible = false
	layer.add_child(panel)
	duty = Duty.new()
	duty.main = self
	add_child(duty)
	career = Career.new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=") or a == "--test":
			career.persist = false
	add_child(career)
	world.apply_quality(career.graphics_quality)
	fuel = career.vehicle_fuel
	odometer_km = career.odometer_km
	people = People.new()
	people.main = self
	add_child(people)
	traffic.pedestrians = people
	foot = Foot.new()
	foot.main = self
	add_child(foot)
	_camera(10.0)
	hud.menu = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=") or a == "--test":
			hud.menu = false
		if a.begins_with("--shot="):
			_shots(a.substr(7))
		elif a == "--test":
			_test.call_deferred()

func _layout_panel() -> void:
	var v := get_viewport().get_visible_rect().size
	var k := minf(0.74, (v.y - 360.0) / panel.SIZE.y)
	panel.scale = Vector2(k, k)
	panel.position = Vector2(v.x - panel.SIZE.x * k - 16.0, 86.0)

func _on_hud(id: String) -> void:
	if id.begins_with("art_"):
		var k := id.substr(4)
		if hud.doc.picked.has(k):
			hud.doc.picked.erase(k)
		else:
			hud.doc.picked[k] = true
		return
	if id == "inspection_cancel":
		inspection.finish()
		hud.doc = {}
		dispatch.receive("Проверка водителя прервана экипажем.", "ЭКИПАЖ 01")
		hud.say("Проверка завершена без вынесения решения.", 3.0)
		return
	if id.begins_with("inspection_"):
		var result: String = inspection.perform(id.trim_prefix("inspection_"))
		hud.doc["lines"] = inspection.summary_lines()
		hud.say(result, 3.5)
		return
	match id:
		"sgu":
			_layout_panel()
			panel.visible = not panel.visible and not foot.on_foot
		"radio":
			hud.dispatch_open = true
			dispatch.clear_unread()
		"radio_back":
			hud.dispatch_open = false
		"radio_ack":
			dispatch.acknowledge("Экипаж 01: сообщения приняты, связь проверена.")
		"radio_accept":
			duty.confirm_current_call()
		"radio_backup":
			duty.request_support("backup")
		"radio_ambulance":
			duty.request_support("ambulance")
		"radio_tow":
			duty.request_support("tow")
		"radio_voice":
			dispatch.voice_enabled = not dispatch.voice_enabled
			dispatch.save()
			hud.say("Голосовая радиосвязь: " + ("включена" if dispatch.voice_enabled else "выключена"), 3.0)
		"career":
			hud.career_open = true
			hud.settings_open = false
			hud.incidents_open = false
		"career_back":
			hud.career_open = false
		"settings":
			hud.settings_open = true
			hud.career_open = false
			hud.dispatch_open = false
			hud.incidents_open = false
		"incidents":
			hud.incidents_open = true
			hud.career_open = false
			hud.settings_open = false
		"incidents_back":
			hud.incidents_open = false
		"settings_back":
			hud.settings_open = false
		"quality":
			career.graphics_quality = (career.graphics_quality + 1) % 3
			world.apply_quality(career.graphics_quality)
			career.save()
		"steering":
			career.steering_sensitivity = 0.6 if career.steering_sensitivity > 1.2 else (1.0 if career.steering_sensitivity < 0.8 else 1.4)
			career.save()
		"camera_sensitivity":
			career.camera_sensitivity = 0.7 if career.camera_sensitivity > 1.2 else (1.0 if career.camera_sensitivity < 0.8 else 1.3)
			career.save()
		"control_size":
			career.touch_scale = 0.85 if career.touch_scale > 1.1 else (1.0 if career.touch_scale < 0.9 else 1.15)
			career.save()
		"left_handed":
			career.left_handed = not career.left_handed
			career.save()
		"cam": cam_mode = (cam_mode + 1) % 4
		"patrol", "post":
			hud.settings_open = false
			hud.career_open = false
			hud.dispatch_open = false
			hud.incidents_open = false
			career.begin_shift(score, stops)
			start_shift(id)
		"menu":
			career.finish_shift(shift_seconds, score, stops)
			career.vehicle_fuel = fuel
			career.odometer_km = odometer_km
			hud.menu = true
			hud.held.clear()
			panel.visible = false
			career.save()
		"night": world.set_night(not world.night)
		"weather":
			weather_index = (weather_index + 1) % WEATHER_NAMES.size()
			world.set_weather(["clear", "rain", "fog", "snow"][weather_index])
			traffic.wet = weather_index == 1 or weather_index == 3
			hud.say("Погода: " + WEATHER_NAMES[weather_index], 3.0)
		"action": _action()
		"exit":
			if foot.on_foot:
				foot.enter_car()
			else:
				foot.exit_car()
		"weapon": foot.toggle_weapon()
		"fire": foot.fire()
		"shout": foot.shout()
		"baton": foot.wave()
		"protocol":
			if hud.doc.stage == "contact":
				if inspection.ready_to_protocol():
					hud.doc.stage = "protocol"
					hud.doc.picked = {}
					dispatch.receive("Проверка завершена. Материалы переданы на оформление.", "ЭКИПАЖ 01")
				else:
					hud.say("Сначала выполните все этапы проверки: контакт, документы, базы, алкотестер и осмотр.", 5.0)
		"fine", "suspend", "detain", "release": _verdict(id)

func start_shift(mode: String) -> void:
	shift_seconds = 0.0
	foot.reset()
	foot.clear_suspect()
	if target != null:
		release_car(target)
	inspection.finish()
	health = 100.0
	car.set_damage(health)
	hud.doc = {}
	duty.start(mode)
	weather_index = [0, 0, 0, 1, 1, 2, 3][randi() % 7] if career.persist else 0
	world.set_weather(["clear", "rain", "fog", "snow"][weather_index])
	traffic.wet = weather_index == 1 or weather_index == 3
	if weather_index > 0:
		hud.say("Погода: " + WEATHER_NAMES[weather_index] + ". Учитывайте видимость и сцепление.", 5.0)

func me() -> Vector3:
	return foot.pos if foot != null and foot.on_foot else car.position

func _at_post() -> bool:
	return me().distance_to(world.POST) < 14.0 and absf(speed) < 1.0

func action_label() -> String:
	if foot == null:
		return ""
	if foot.can_arrest():
		return "ЗАДЕРЖАТЬ"
	if duty.can_process_scene():
		return "ОФОРМИТЬ ДТП"
	if (health <= 0.0 or fuel <= 0.0) and not foot.on_foot:
		return "ВЫЗВАТЬ ЭВАКУАТОР"
	if target != null and target.mode == "stopped" and not target.armed:
		if foot.on_foot and foot.pos.distance_to(target.node.position) < 5.0:
			return "ПРОВЕРИТЬ ДОКУМЕНТЫ"
		return ""
	if health < 100.0 and not foot.on_foot and _at_post():
		return "РЕМОНТ"
	if fuel < 99.0 and not foot.on_foot and _at_post():
		return "ЗАПРАВИТЬ"
	if target == null and _at_post() and _candidate() != null:
		return "ВЗМАХНУТЬ ЖЕЗЛОМ"
	return ""

func _action() -> void:
	match action_label():
		"ЗАДЕРЖАТЬ": foot.arrest()
		"ОФОРМИТЬ ДТП": duty.process_scene()
		"ПРОВЕРИТЬ ДОКУМЕНТЫ": _open_docs()
		"РЕМОНТ":
			health = 100.0
			car.set_damage(health)
			hud.say("Машина отремонтирована")
		"ЗАПРАВИТЬ":
			fuel = 100.0
			_fuel_warned = false
			hud.say("Топливный бак заполнен")
		"ВЫЗВАТЬ ЭВАКУАТОР":
			score -= 50
			health = 100.0
			fuel = 100.0
			_fuel_warned = false
			car.set_damage(health)
			car.position = Vector3(46.0, 0, 6.2)
			yaw = PI * 0.5
		"ВЗМАХНУТЬ ЖЕЗЛОМ":
			if foot.on_foot:
				foot.wave()
			else:
				order_stop()

func punish(text: String, points: int, end_shift := false) -> void:
	score -= points
	_last_score = score
	career.xp = maxi(0, career.xp - points)
	hud.say(text + "  −%d" % points, 7.0)
	if end_shift:
		career.finish_shift(shift_seconds, score, stops)
		hud.menu = true
		hud.held.clear()
		panel.visible = false
		career.save()

func on_pedestrian_hit() -> void:
	punish("Наезд на пешехода! Вызвана скорая", 150)

# водитель возвращается в поток
func release_car(t: Dictionary) -> void:
	if inspection != null and inspection.driver == t:
		inspection.finish()
	duty.on_verdict(t)
	for k in ["speeder", "drunk", "fled", "stolen", "armed", "ran_red", "flat"]:
		t[k] = false
	t.license = true
	t.osago = true
	t.top = 0
	t.cruise = 12.0
	t.mode = "drive"
	t.node.rotation.z = 0.0
	t.node.position.y = 0.0
	if target == t:
		target = null

func forward() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

# машина, которой сейчас можно приказать остановиться
func _candidate():
	var best = null
	var at := me()
	var best_d := 45.0 if _at_post() else 34.0
	for c in traffic.cars:
		if c.mode == "crashed" or (_at_post() and absf(c.node.position.z) > 8.0):
			continue
		var r: Vector3 = c.node.position - at
		var d := r.length()
		if d < best_d and (_at_post() or r.normalized().dot(forward()) > 0.6):
			best = c
			best_d = d
	return best

func order_stop() -> void:
	if target != null:
		return
	var c = _candidate()
	if c == null:
		return
	if light_mode == 0 and not _at_post():
		hud.say("Включите проблесковые маячки (СВЕТ), иначе водитель не поймёт")
		return
	target = c
	react_t = 1.4
	flee_time = 0.0
	hud.say("Сигнал водителю: %s" % c.plate)

func _react() -> void:
	var chance := 0.12
	if target.speeder or target.drunk: chance = 0.35
	if target.stolen or target.armed: chance = 0.9
	var flee := randf() < chance
	if force_reaction != "":
		flee = force_reaction == "flee"
	if flee:
		target.mode = "flee"
		target.fled = true
		pressure = 0.0
		_far_t = 0.0
		hud.say("Нарушитель уходит! Держитесь рядом с сиреной, пока не заполнится шкала", 6.0)
	else:
		target.mode = "pull"
		hud.say("Водитель принимает вправо. Остановитесь позади и выйдите к нему")

# давление на беглеца: чем ближе патруль с сиреной, тем быстрее он сдаётся
func _chase(d: float, dist: float) -> void:
	var signals: bool = siren.tone != "" or siren.horn or light_mode != 0
	if dist < 45.0 and signals:
		pressure += d * (14.0 if dist < 18.0 else 8.0)
	elif dist > 70.0:
		pressure = maxf(0.0, pressure - d * 3.0)
	# перекрытие дороги: патруль стоит перед беглецом
	var gap: Vector3 = car.position - target.node.position
	if not foot.on_foot and absf(speed) < 2.0 and gap.length() < 11.0 and gap.dot(target.dir) > 3.0:
		pressure = 100.0
	radar_text = "ПОГОНЯ: %d м" % roundi(dist)
	if pressure >= 100.0:
		target.mode = "pull"
		hud.say("Нарушитель сдаётся и принимает вправо")
		return
	_far_t = _far_t + d if dist > 170.0 else 0.0
	if _far_t > 8.0:
		hud.say("Нарушитель скрылся. −30")
		score -= 30
		release_car(target)

func _open_docs() -> void:
	if target == null or not foot.on_foot or foot.pos.distance_to(target.node.position) >= 5.0:
		return
	inspection.begin(target)
	panel.visible = false
	hud.held.clear()

func _verdict(id: String) -> void:
	if target == null or hud.doc.is_empty() or hud.doc.get("stage", "") != "protocol" or not inspection.ready_to_protocol():
		return
	var t = target
	var need: Array = Protocol.violations(t)
	var right: String = Protocol.measure(t)
	var picked: Array = hud.doc.picked.keys()
	var good := 0
	var bad := 0
	for k in picked:
		if need.has(k): good += 1
		else: bad += 1
	var missed := need.size() - good
	var names := {"fine": "выписать протокол", "suspend": "отстранить от управления", "detain": "задержать", "release": "отпустить"}
	var pts := good * 20 - (bad + missed) * 30
	var msg := ""
	if id == right:
		pts += 100
		stops += 1
		career.correct_verdicts += 1
		msg = "Решение верное"
	else:
		pts -= 50
		career.wrong_verdicts += 1
		msg = "Ошибка: следовало %s" % names[right]
	if bad + missed > 0:
		var list: Array = []
		for k in need:
			list.append(Protocol.ARTICLES[k][0])
		msg += ". Статьи: " + (", ".join(list) if not list.is_empty() else "нарушений не было")
	if not picked.is_empty() and id != "release":
		career.protocols += 1
	if id == "detain" and id == right:
		career.detentions += 1
	career.save()
	score += pts
	dispatch.receive("Решение по автомобилю %s: %s. Начислено %d очков." % [String(t.plate), names[id], pts], "ЭКИПАЖ 01")
	hud.say("%s. %s%d" % [msg, "+" if pts >= 0 else "", pts], 7.0)
	hud.doc = {}
	inspection.finish()
	release_car(t)

func step(d: float, inp: Dictionary) -> void:
	shift_seconds += d
	_weather_tick -= d
	if _weather_tick <= 0.0:
		_weather_tick = randf_range(95.0, 145.0)
		if randf() < 0.55:
			weather_index = (weather_index + randi_range(1, 3)) % WEATHER_NAMES.size()
			world.set_weather(["clear", "rain", "fog", "snow"][weather_index])
			traffic.wet = weather_index == 1 or weather_index == 3
			hud.say("Погода меняется: " + WEATHER_NAMES[weather_index], 5.0)
	if foot.on_foot:
		_player(d, {"brake": absf(speed) > 0.3 and speed > 0.0})
	else:
		_player(d, inp)
	foot.step(d, inp)
	people.step(d)
	var gained := score - _last_score
	_last_score = score
	if gained > 0:
		var before: int = career.rank_index()
		career.xp += gained
		if career.rank_index() > before:
			duty.announce("Поздравляем! Вам присвоено звание: %s." % career.rank())
	_save_t -= d
	if _save_t <= 0.0:
		_save_t = 15.0
		career.vehicle_fuel = fuel
		career.odometer_km = odometer_km
		career.save()
	var audible_signal: bool = siren.tone != "" or siren.horn or siren.manual_held
	traffic.siren_on = audible_signal # legacy compatibility
	traffic.emergency_active = light_mode > 0 and audible_signal
	traffic.player_dir = forward()
	traffic.step(d, car.position)
	duty.step(d)
	var sig: bool = siren.tone != "" or siren.horn or siren.manual_held
	if (sig and not _signal_was) or panel.talk_count != _talks:
		order_stop()
	_signal_was = sig
	_talks = panel.talk_count
	radar_text = ""
	var c = _candidate()
	if c != null:
		var kmh := roundi(c.speed * 3.6)
		radar_text = "Радар: %s — %d км/ч%s" % [c.plate, kmh, "  ПРЕВЫШЕНИЕ!" if kmh > 80 else ""]
	if target == null:
		return
	if react_t > 0.0:
		react_t -= d
		if react_t <= 0.0:
			_react()
		return
	var dist: float = me().distance_to(target.node.position)
	if target.mode == "flee":
		flee_time += d
		if siren.tone != "" or siren.horn:
			foot.warned_t = maxf(foot.warned_t, 10.0)
		_chase(d, dist)
	elif dist > 260.0 and hud.doc.is_empty() and foot.suspect == null:
		release_car(target)

func _player(d: float, inp: Dictionary) -> void:
	if health <= 0.0:
		inp = {"brake": speed > 0.3}
	var steer_in := clampf((float(inp.get("right", false)) - float(inp.get("left", false))) * career.steering_sensitivity, -1.0, 1.0)
	steer = move_toward(steer, steer_in, d * (2.2 if steer_in != 0.0 else 4.0))
	var gas: bool = inp.get("gas", false) and fuel > 0.0
	var brake: bool = inp.get("brake", false)
	if inp.get("gas", false) and fuel <= 0.0 and not _fuel_warned:
		_fuel_warned = true
		hud.say("Топливо закончилось. Нужна заправка на посту.", 6.0)
	if gas:
		fuel = maxf(0.0, fuel - d * (0.012 + absf(speed) * 0.00035))
		speed += (14.0 if speed < 0.0 else 11.0 * (1.0 - maxf(speed, 0.0) / 62.0)) * d
	elif brake:
		speed -= ((10.0 if world.rain or world.weather == "snow" else 15.0) if speed > 0.3 else 4.0) * d
		speed = maxf(speed, -8.0)
	else:
		speed = move_toward(speed, 0.0, (1.2 + 0.0012 * speed * speed) * d)
	var hand: bool = inp.get("hand", false)
	if hand:
		speed = move_toward(speed, 0.0, 7.0 * d)
	if health < 45.0 and speed > 20.0:
		speed = move_toward(speed, 20.0, 8.0 * d)
	var off_road := not _on_road(car.position)
	if off_road and absf(speed) > 12.0:
		speed = move_toward(speed, 12.0 * signf(speed), 9.0 * d)
	var angle := steer * (0.75 if hand else 0.56) / (1.0 + absf(speed) / 24.0)
	var rate := clampf(speed / 2.9 * tan(angle), -1.5, 1.5)
	yaw -= rate * d
	var fwd := forward()
	var grip := 1.4 if hand else (4.5 if off_road else 7.5)
	if world.rain or world.weather == "snow":
		grip *= 0.6
	vel = vel.lerp(fwd * speed, 1.0 - exp(-grip * d))
	var pitch := -0.02 if gas and speed < 25.0 else (0.035 if brake and speed > 1.0 else 0.0)
	car.rotation.x = lerpf(car.rotation.x, pitch, minf(1.0, d * 5.0))
	car.position += vel * d
	odometer_km += absf(speed) * d / 1000.0
	var fix := Vector3.ZERO
	for off in [1.35, -1.35]:
		var p: Vector3 = car.position + fwd * off
		fix += world.push_out(p, 1.05)
		for c in traffic.cars:
			for o2 in [1.3, -1.3]:
				var q: Vector3 = c.node.position + Vector3(sin(c.node.rotation.y), 0, cos(c.node.rotation.y)) * o2
				var r := p - q
				if r.length() < 1.9 and r.length() > 0.01:
					var n := r.normalized()
					fix += n * (1.9 - r.length()) * 0.5
					if c == target and c.mode == "flee" and absf(speed) > 6.0:
						pressure += 45.0 * d
					if c.mode != "crashed":
						c.node.position -= n * (1.9 - r.length()) * 0.35
						c.speed *= 0.97
	if fix.length() > 0.001:
		fix = fix.limit_length(1.5)
		car.position += fix
		var hit := absf(vel.dot(fix.normalized()))
		if hit > 3.0:
			speed *= 0.4
			vel *= 0.4
			Input.vibrate_handheld(120)
			duty.penalty(int(hit))
			health = maxf(0.0, health - hit * 1.8)
			car.set_damage(health)
			if health <= 0.0:
				hud.say("Машина разбита. Вызовите эвакуатор", 6.0)
		else:
			speed *= 1.0 - minf(0.6 * d, 0.5)
	car.position.y = 0.0
	car.rotation.y = yaw
	car.rotation.z = lerpf(car.rotation.z, rate * speed * 0.0016, minf(1.0, d * 6.0))
	car.animate(speed, -angle, (brake and speed > 0.3) or hand, world.night, d)
	var gears := [0.0, 9.0, 17.0, 26.0, 36.0, 60.0]
	var g := 1
	while g < 5 and absf(speed) > gears[g]:
		g += 1
	engine.rpm = clampf((absf(speed) - gears[g - 1] * 0.6) / (gears[g] - gears[g - 1] * 0.6), 0.05, 1.0)
	engine.load_k = 1.0 if gas else 0.2

func _on_road(p: Vector3) -> bool:
	for axis in [p.x, p.z]:
		if absf(axis - roundf(axis / world.BLOCK) * world.BLOCK) < 7.5:
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if hud.menu or not hud.doc.is_empty() or hud.dispatch_open:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			camera_drag = event.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if camera_drag else Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = clampf(camera_distance - 0.8, 3.5, 13.0)
			get_viewport().set_input_as_handled()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = clampf(camera_distance + 0.8, 3.5, 13.0)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and camera_drag:
		if cam_mode == 0 or cam_mode == 2:
			camera_orbit_yaw -= event.relative.x * 0.0045 * career.camera_sensitivity
			camera_orbit_pitch = clampf(camera_orbit_pitch - event.relative.y * 0.0035 * career.camera_sensitivity, -0.35, 0.55)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.pressed:
			var view: Vector2 = get_viewport().get_visible_rect().size
			# Правая центральная зона экрана зарезервирована для вращения камеры.
			var camera_zone: bool = event.position.x > view.x * 0.52 if not career.left_handed else event.position.x < view.x * 0.48
			if camera_zone and event.position.y > view.y * 0.18 and event.position.y < view.y * 0.68:
				_touch_camera_index = event.index
		else:
			if event.index == _touch_camera_index:
				_touch_camera_index = -1
	elif event is InputEventScreenDrag and event.index == _touch_camera_index:
		if cam_mode == 0 or cam_mode == 2:
			camera_orbit_yaw -= event.relative.x * 0.006 * career.camera_sensitivity
			camera_orbit_pitch = clampf(camera_orbit_pitch - event.relative.y * 0.0045 * career.camera_sensitivity, -0.35, 0.55)
		get_viewport().set_input_as_handled()
	elif event is InputEventMagnifyGesture:
		camera_distance = clampf(camera_distance / maxf(event.factor, 0.1), 3.5, 13.0)
		get_viewport().set_input_as_handled()


func _ensure_camera() -> bool:
	if is_instance_valid(cam) and not cam.is_queued_for_deletion():
		if cam.get_parent() == null:
			add_child(cam)
		return cam.is_inside_tree()
	cam = Camera3D.new()
	cam.name = "GameplayCamera"
	cam.fov = 62.0
	cam.far = 600.0
	add_child(cam)
	cam.current = true
	return is_instance_valid(cam) and cam.is_inside_tree()

func _camera(d: float) -> void:
	if not _ensure_camera() or not is_instance_valid(car):
		return
	var fwd := forward()
	if foot != null and foot.on_foot:
		var f: Vector3 = foot.forward()
		var base_yaw := atan2(f.x, f.z)
		var orbit_dir := Vector3(sin(base_yaw + camera_orbit_yaw), 0, cos(base_yaw + camera_orbit_yaw))
		var back := 3.0 if foot.drawn else clampf(camera_distance * 0.62, 3.0, 7.5)
		var want: Vector3 = foot.pos - orbit_dir * back + Vector3(0, 1.8 + camera_orbit_pitch * back, 0)
		want += world.push_out(want, 0.4)
		cam.near = 0.2
		cam.position = cam.position.lerp(want, minf(1.0, d * 8.0))
		cam.look_at(foot.pos + f * 1.2 + Vector3(0, 1.1, 0))
		return
	cam.near = 0.05 if cam_mode == 3 else 0.2
	if cam_mode == 3:
		cam.position = car.position + fwd * 0.12 + Vector3(0, 1.08, 0)
		cam.look_at(cam.position + fwd * 10.0 - Vector3(0, 0.9, 0))
		return
	if cam_mode == 1:
		cam.position = car.position + fwd * 0.95 + Vector3(0, 1.45, 0)
		cam.look_at(cam.position + fwd * 10.0 - Vector3(0, 0.6, 0))
		return
	var back := clampf(camera_distance * (1.0 if cam_mode == 0 else 1.85), 4.0, 24.0)
	var orbit_yaw := yaw + camera_orbit_yaw
	var orbit_dir := Vector3(sin(orbit_yaw), 0, cos(orbit_yaw))
	var height := (2.1 if cam_mode == 0 else 5.2) + camera_orbit_pitch * back
	var want := car.position - orbit_dir * back + Vector3(0, height, 0)
	want += world.push_out(want, 0.6)
	cam.position = cam.position.lerp(want, minf(1.0, d * 7.0))
	cam.look_at(car.position + fwd * 2.0 + Vector3(0, 1.0, 0))

func _process(d: float) -> void:
	d = minf(d, 0.05)
	if hud != null and hud.doc.is_empty() and not hud.menu and not hud.dispatch_open:
		var controls: Dictionary = hud.held.duplicate()
		controls["gas"] = controls.get("gas", false) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
		controls["brake"] = controls.get("brake", false) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
		controls["left"] = controls.get("left", false) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
		controls["right"] = controls.get("right", false) or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
		controls["hand"] = controls.get("hand", false) or Input.is_key_pressed(KEY_SPACE)
		step(d, controls)
	if is_instance_valid(car) and car.has_method("flash"):
		car.flash(light_mode)
	if is_instance_valid(world):
		if _ensure_camera():
			_camera(d)
			world.follow_rain(cam.position)
		_light_tick -= d
		if _light_tick <= 0.0 and is_instance_valid(car):
			_light_tick = 0.4
			world.update_lights(car.position)

# ---------- проверки на сервере сборки ----------
func _check(name: String, ok: bool) -> void:
	print(("OK   " if ok else "FAIL ") + name)

func _run(sec: float, inp := {}, until := Callable()) -> void:
	var t := 0.0
	while t < sec:
		step(1.0 / 30.0, inp)
		if until.is_valid() and until.call():
			return
		t += 1.0 / 30.0

func _place(c: Dictionary) -> void:
	c.node.position = Vector3(20.0, 0, -3.5 + 80.0)
	c.dir = Vector3(1, 0, 0)
	c.lane = 3.5
	c.curve = []
	c.mode = "drive"
	c.speed = 8.0
	c.node.rotation.y = PI * 0.5
	c.node.position.z = 80.0 + c.dir.cross(Vector3.UP).z * 3.5
	car.position = c.node.position - Vector3(14, 0, 0)
	yaw = PI * 0.5
	speed = 0.0
	vel = Vector3.ZERO

func _touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = at
	e.pressed = down
	get_viewport().push_input(e, true)

func _test() -> void:
	set_process(false)
	await get_tree().process_frame
	hud.menu = true
	var at: Vector2 = hud.rects()["incidents"].get_center()
	_touch(at, true)
	_touch(at, false)
	_check("incident archive opens from menu", hud.incidents_open)
	at = hud.rects()["incidents_back"].get_center()
	_touch(at, true)
	_touch(at, false)
	_check("incident archive returns to menu", not hud.incidents_open)
	at = hud.rects()["career"].get_center()
	_touch(at, true)
	_touch(at, false)
	_check("career screen opens from menu", hud.career_open and hud.rects().has("career_back"))
	at = hud.rects()["career_back"].get_center()
	_touch(at, true)
	_touch(at, false)
	_check("career screen returns to menu", not hud.career_open)
	at = hud.rects()["patrol"].get_center()
	_touch(at, true)
	_touch(at, false)
	_check("touch: menu starts patrol", not hud.menu)
	_check("patrol car uses dedicated Octavia build", car.kind == "octavia")
	_check("shift announcement reaches radio log", dispatch.history.size() > 0)
	at = hud.rects()["radio"].get_center()
	_touch(at, true)
	_touch(at, false)
	_check("radio opens full dispatch screen", hud.dispatch_open and hud.rects().has("radio_accept"))
	_on_hud("radio_accept")
	_on_hud("radio_backup")
	_run(4.5)
	_check("dispatch sends a backup unit", is_instance_valid(duty.backup_unit))
	_on_hud("radio_voice")
	_check("radio voice preference toggles", dispatch.voice_enabled)
	_on_hud("radio_back")
	_check("dispatch screen closes", not hud.dispatch_open)
	world.set_weather("rain")
	_check("rain toggles wet-road state", world.rain)
	world.set_weather("clear")
	at = hud.rects()["gas"].get_center()
	_touch(at, true)
	_check("touch: gas held", hud.held.has("gas"))
	_touch(at, false)
	_check("touch: gas released", not hud.held.has("gas"))
	duty.cancel()
	car.position = Vector3(28.0, 0, 3.5)
	yaw = PI * 0.5
	speed = 0.0
	vel = Vector3.ZERO
	var x0 := car.position.x
	_run(2.5, {"gas": true})
	_check("car accelerates", speed > 10.0 and car.position.x > x0 + 8.0)
	_check("fuel and odometer update while driving", fuel < 100.0 and odometer_km > 0.0)
	_run(3.0, {"brake": true}, func(): return speed < 0.5)
	_check("car brakes", speed < 0.5)
	var exit_rect: Rect2 = hud.rects()["exit"]
	var steer_left_rect: Rect2 = hud.rects()["left"]
	var steer_right_rect: Rect2 = hud.rects()["right"]
	_check("exit control is separate from steering", not exit_rect.intersects(steer_left_rect) and not exit_rect.intersects(steer_right_rect))
	_touch(exit_rect.get_center(), true)
	_touch(exit_rect.get_center(), false)
	_check("touch: exit vehicle", foot.on_foot)
	var enter_rect: Rect2 = hud.rects()["exit"]
	_touch(enter_rect.get_center(), true)
	_touch(enter_rect.get_center(), false)
	_check("touch: re-enter vehicle", not foot.on_foot)
	var y0 := yaw
	_run(1.0, {"gas": true, "right": true})
	_check("steering right lowers yaw", yaw < y0)
	panel.visible = true
	panel._down("horn", Vector2.ZERO)
	_check("horn on", siren.horn)
	panel._up("horn")
	_check("horn off", not siren.horn)
	panel._down("manual", Vector2.ZERO)
	_check("manual held", siren.manual_held)
	panel._up("manual")
	panel._hot_short()
	_check("hot key: yelp and lights", siren.tone == "YELP" and light_mode == 1)
	panel._hot_short()
	_check("hot key off", siren.tone == "" and light_mode == 0)
	var c: Dictionary = traffic.cars[1]
	_place(c)
	light_mode = 1
	force_reaction = "comply"
	order_stop()
	_check("stop order takes a target", target != null)
	_run(20.0, {}, func(): return target != null and target.mode == "stopped")
	_check("driver pulls over and stops", target != null and target.mode == "stopped")
	if target != null:
		car.position = target.node.position - Vector3(8, 0, 0)
		speed = 0.0
		vel = Vector3.ZERO
		foot.exit_car()
		_check("officer leaves the car", foot.on_foot)
		var p0: Vector3 = foot.pos
		_run(1.0, {"gas": true})
		_check("officer walks", foot.pos.distance_to(p0) > 1.5)
		foot.clear_suspect()
		target.armed = false
		target.mode = "stopped"
		foot.pos = target.node.position + Vector3(0, 0, 2.5)
		_check("documents button on foot", action_label() == "ПРОВЕРИТЬ ДОКУМЕНТЫ")
		target.drunk = true
		target.license = true
		target.osago = true
		target.top = 90
		target.ran_red = false
		_open_docs()
		_check("inspection contact screen opens", hud.doc.get("stage", "") == "contact")
		_on_hud("inspection_cancel")
		_check("inspection can be canceled without releasing the driver", hud.doc.is_empty() and target != null)
		_open_docs()
		_on_hud("inspection_greet")
		_on_hud("inspection_documents")
		_on_hud("inspection_database")
		_on_hud("inspection_breath")
		var breath_result: float = inspection.breath_value
		_on_hud("inspection_breath")
		_check("breath test result cannot be rerolled", is_equal_approx(inspection.breath_value, breath_result))
		_on_hud("inspection_vehicle")
		_check("inspection requires all five stages", inspection.ready_to_protocol())
		_on_hud("protocol")
		_check("inspection advances to protocol", hud.doc.get("stage", "") == "protocol")
		_on_hud("art_12.8")
		_on_hud("art_12.9.2")
		var before := score
		_on_hud("suspend")
		_check("protocol scored", score == before + 140 and hud.doc.is_empty() and target == null)
		foot.pos = car.position + Vector3(0, 0, 2.0)
		foot.enter_car()
		_check("officer gets back in", not foot.on_foot)
	c = traffic.cars[2]
	_place(c)
	force_reaction = "flee"
	order_stop()
	_run(2.0)
	_check("driver flees", target != null and target.mode == "flee")
	light_mode = 1
	siren.tone = "WAIL"
	var worst := 0.0
	for i in 1200:
		if target == null or target.mode != "flee":
			break
		# патруль следует за беглецом со скоростью не выше своей настоящей
		var to: Vector3 = target.node.position - car.position
		worst = maxf(worst, to.length())
		if to.length() > 12.0:
			car.position += to.normalized() * minf(28.0 / 30.0, to.length() - 12.0)
			yaw = atan2(to.x, to.z)
		speed = 0.0
		vel = Vector3.ZERO
		step(1.0 / 30.0, {})
	siren.tone = ""
	_check("chase can be won (max gap %d m)" % roundi(worst), target != null and target.mode != "flee" and worst < 90.0)
	light_mode = 0
	start_shift("patrol")
	c = traffic.cars[4]
	_place(c)
	c.drunk = true
	light_mode = 1
	target = c
	c.mode = "flee"
	c.fled = true
	react_t = 0.0
	pressure = 0.0
	_run(0.5)
	car.position = c.node.position - c.dir * 9.0
	yaw = atan2(c.dir.x, c.dir.z)
	foot.warned_t = 20.0
	foot.force_roll = 0.0
	foot.toggle_weapon()
	var sc := score
	foot.fire()
	_check("lawful shot flattens a tyre", c.flat and c.mode == "pull" and score == sc)
	release_car(c)
	foot.drawn = false
	c = traffic.cars[6]
	_place(c)
	c.armed = true
	target = c
	c.mode = "stopped"
	c.speed = 0.0
	car.position = c.node.position - c.dir * 9.0
	yaw = atan2(c.dir.x, c.dir.z)
	_run(0.2)
	_check("armed suspect appears", foot.suspect != null and foot.suspect_state == "armed")
	foot.exit_car()
	foot.toggle_weapon()
	foot.shout()
	_check("suspect surrenders", foot.suspect_state == "surrender")
	foot.pos = foot.suspect.position + Vector3(0, 0, 1.5)
	_check("arrest offered", action_label() == "ЗАДЕРЖАТЬ")
	_action()
	_check("suspect arrested", foot.suspect == null and target == null and career.arrests == 1)
	foot.reset()
	health = 30.0
	car.set_damage(health)
	_check("damage smokes", car._smoke != null and car._smoke.emitting)
	car.position = Vector3(46.0, 0, 6.2)
	speed = 0.0
	_check("repair at post", action_label() == "РЕМОНТ")
	_action()
	_check("repaired", health == 100.0 and not car._smoke.emitting)
	fuel = 12.0
	_check("refuel is offered at post", action_label() == "ЗАПРАВИТЬ")
	_action()
	_check("refuel restores full tank", fuel == 100.0)
	_check("pedestrians walk", people.list.size() == people.COUNT)
	people.step(0.05)
	_check("pedestrians stand on the pavement", people.list.all(func(p): return p.n.pose == "down" or absf(p.n.position.y - world.ground_y(p.n.position)) < 0.01))
	_check("career grows", career.xp > 0 and career.protocols >= 1)
	_check("career tracks correct inspection decisions", career.correct_verdicts >= 1 and career.wrong_verdicts == 0)
	_check("officer is a skinned character", foot.officer.avatar != null)
	_check("officer wears the hi-vis vest", foot.officer.avatar != null and foot.officer.avatar.vest_parts > 0)
	_check("officer has walk animation", foot.officer.avatar != null and foot.officer.avatar.player.has_animation("walk"))
	_check("pedestrians are skinned characters", people.list[0].n.avatar != null)
	duty.cancel()
	start_shift("patrol")
	c = traffic.cars[7]
	_place(c)
	c.drunk = false
	car.position = c.node.position - c.dir * 12.0
	yaw = atan2(c.dir.x, c.dir.z)
	panel.visible = true
	siren.tone = "WAIL"
	traffic.siren_on = true
	traffic.emergency_active = true
	traffic.player_dir = c.dir
	for i in 45:
		traffic.step(1.0 / 30.0, car.position)
	_check("traffic yields to the siren (lane %.1f, x %.0f, turning %s)" % [c.lane, c.node.position.x, not c.curve.is_empty()], c.lane > 4.5)
	c.node.set_indicator(1)
	_check("traffic car has animated turn indicators", not c.node.indicator_lamps.is_empty() and c.node.indicator_side == 1)
	c.node.set_indicator(0)
	siren.tone = ""
	traffic.siren_on = false
	traffic.emergency_active = false
	duty.cancel()
	foot.force_roll = -1.0
	var bad := 0
	_run(120.0)
	_check("dispatcher gives a call", duty.make_call("crash") and duty.dest != null)
	_check("ambulance dispatched to crash", is_instance_valid(duty.ambulance) and not duty.ambulance_lights.is_empty())
	car.position = duty.dest + Vector3(6, 0, 0)
	speed = 0.0
	_check("crash scene can be processed", duty.can_process_scene())
	duty.process_scene()
	_run(9.0)
	_check("crash closed", duty.kind == "")
	_check("ambulance clears after incident", not is_instance_valid(duty.ambulance))
	_check("accident report saved to shift log", not duty.reports.is_empty() and duty.reports[0].status == "Оформлено" and career.incidents > 0)
	_check("accident report copied to career archive", not career.incident_log.is_empty() and career.incident_log[0].status == "Оформлено")
	_check("stolen car call", duty.make_call("stolen") and duty.wanted != null and duty.wanted.stolen)
	duty.cancel()
	duty.start("post")
	_check("post shift places the patrol car", _at_post())
	_run(60.0, {}, func(): return _candidate() != null)
	_check("traffic reaches the post", _candidate() != null)
	light_mode = 0
	var moving := 0
	var before := {}
	for k in traffic.cars:
		before[k.plate] = k.node.position
	_run(5.0)
	for k in traffic.cars:
		if k.node.position.distance_to(before[k.plate]) > 3.0:
			moving += 1
	_check("traffic is moving (%d)" % moving, moving > 8)
	for k in traffic.cars:
		var p: Vector3 = k.node.position
		if absf(p.x) > world.EDGE + 12.0 or absf(p.z) > world.EDGE + 12.0 or world.push_out(p, 0.3).length() > 0.05:
			bad += 1
	_check("traffic stays on roads for 2 minutes (%d bad)" % bad, bad == 0)
	get_tree().quit()

func _shots(prefix: String) -> void:
	var wait := func(n: int):
		for i in n:
			await get_tree().process_frame
	await wait.call(30)
	_snap(prefix + "day.png")
	cam_mode = 1
	await wait.call(6)
	_snap(prefix + "hood.png")
	cam_mode = 0
	foot.exit_car()
	foot.wave_t = 60.0
	foot.yaw = PI * 0.5
	await wait.call(20)
	_snap(prefix + "foot.png")
	set_process(false)
	cam.position = foot.pos + Vector3(2.6, 1.7, 0.9)
	cam.look_at(foot.pos + Vector3(0, 1.1, 0))
	await wait.call(4)
	_snap(prefix + "officer.png")
	var lineup: Array = [traffic.cars[0], traffic.cars[2], traffic.cars[3], traffic.cars[6]]
	for i in 4:
		traffic.place(lineup[i], Vector3(52.0 + i * 3.4, 0, -2.0), Vector3(0, 0, 1))
	cam.position = Vector3(64.0, 3.2, 8.5)
	cam.look_at(Vector3(57.0, 0.7, -2.0))
	await wait.call(3)
	_snap(prefix + "types.png")
	var ped: Node3D = people.list[0].n
	var spot: Vector3 = ped.position
	cam.position = spot + Vector3(2.2, 1.6, 2.2)
	cam.look_at(spot + Vector3(0, 1.0, 0))
	await wait.call(4)
	_snap(prefix + "ped.png")
	world.set_rain(true)
	cam.position = car.position + Vector3(7, 2.5, 5)
	cam.look_at(car.position + Vector3(0, 0.8, 0))
	await wait.call(25)
	_snap(prefix + "rain.png")
	world.set_rain(false)
	foot.reset()
	health = 30.0
	car.set_damage(health)
	cam.position = car.position + Vector3(4.6, 2.2, 3.6)
	cam.look_at(car.position + Vector3(0, 0.8, 0))
	await wait.call(40)
	_snap(prefix + "damage.png")
	health = 100.0
	car.set_damage(health)
	hud.doc = {"stage": "protocol", "picked": {"12.8": true}, "lines": ["Водитель: Иванов Пётр Сергеевич"]}
	await wait.call(3)
	_snap(prefix + "protocol.png")
	hud.doc = {}
	set_process(true)
	cam_mode = 3
	await wait.call(6)
	_snap(prefix + "cockpit.png")
	cam_mode = 0
	var near: Dictionary = traffic.cars[3]
	traffic.place(near, car.position + forward() * 9.0 + Vector3(0, 0, -3.5), -forward())
	await wait.call(2)
	_snap(prefix + "traffic.png")
	hud.menu = true
	await wait.call(3)
	_snap(prefix + "menu.png")
	hud.menu = false
	world.set_night(true)
	light_mode = 1
	panel.light_mode = 1
	_layout_panel()
	panel.visible = true
	await wait.call(12)
	_snap(prefix + "night.png")
	world.set_night(false)
	light_mode = 0
	panel.visible = false
	set_process(false)
	cam.position = car.position + Vector3(4.6, 1.7, 4.6)
	cam.look_at(car.position + Vector3(0, 0.8, 0))
	await wait.call(4)
	_snap(prefix + "car.png")
	cam.position = car.position + Vector3(1.3, 2.45, 1.6)
	cam.look_at(car.position + Vector3(0, 1.5, -0.25))
	car.flash(1)
	await wait.call(3)
	_snap(prefix + "bar.png")
	get_tree().quit()

func _snap(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)
