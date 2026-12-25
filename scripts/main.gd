extends Node3D

const CarScript := preload("res://scripts/car.gd")
const Duty := preload("res://scripts/duty.gd")

var world: Node3D
var traffic: Node3D
var car: Node3D
var siren: Node
var engine: Node
var panel: Control
var hud: Control
var cam: Camera3D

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
var chase_t := 0.0
var _signal_was := false
var _talks := 0
var _light_tick := 0.0
var duty: Node3D

func _ready() -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	traffic = load("res://scripts/traffic.gd").new()
	traffic.world = world
	add_child(traffic)
	car = Node3D.new()
	car.set_script(CarScript)
	add_child(car)
	car.build(Color(0.88, 0.9, 0.92), true, "А 001 МР 77")
	car.position = Vector3(28.0, 0, 3.5)
	siren = load("res://scripts/siren.gd").new()
	add_child(siren)
	engine = load("res://scripts/engine_sound.gd").new()
	add_child(engine)
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 600.0
	add_child(cam)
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
	match id:
		"sgu":
			_layout_panel()
			panel.visible = not panel.visible
		"cam": cam_mode = (cam_mode + 1) % 4
		"patrol", "post": duty.start(id)
		"menu":
			hud.menu = true
			hud.held.clear()
			panel.visible = false
		"night": world.set_night(not world.night)
		"action": _action()
		"fine", "detain", "release": _verdict(id)

func _at_post() -> bool:
	return car.position.distance_to(world.POST) < 13.0 and absf(speed) < 1.0

func action_label() -> String:
	if duty != null and duty.can_process_scene():
		return "ОФОРМИТЬ ДТП"
	if target != null and target.mode == "stopped" and car.position.distance_to(target.node.position) < 11.0 and absf(speed) < 1.0:
		return "ПРОВЕРИТЬ ДОКУМЕНТЫ"
	if target == null and _at_post() and _candidate() != null:
		return "ВЗМАХНУТЬ ЖЕЗЛОМ"
	return ""

func _action() -> void:
	if duty.can_process_scene():
		duty.process_scene()
	elif target != null and target.mode == "stopped":
		_open_docs()
	else:
		_order_stop()

func forward() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

# машина, которой сейчас можно приказать остановиться
func _candidate():
	var best = null
	var best_d := 45.0 if _at_post() else 34.0
	for c in traffic.cars:
		if c.mode == "crashed" or (_at_post() and absf(c.node.position.z) > 8.0):
			continue
		var r: Vector3 = c.node.position - car.position
		var d := r.length()
		if d < best_d and (_at_post() or r.normalized().dot(forward()) > 0.6):
			best = c
			best_d = d
	return best

func _order_stop() -> void:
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
	hud.say("Сигнал водителю: %s" % c.plate)

func _react() -> void:
	var chance := 0.18
	if target.speeder or target.drunk: chance = 0.5
	if target.get("stolen", false): chance = 0.95
	var flee := randf() < chance
	if force_reaction != "":
		flee = force_reaction == "flee"
	if flee:
		target.mode = "flee"
		target.fled = true
		chase_t = 0.0
		hud.say("Нарушитель уходит! Погоня — держитесь рядом с сиреной", 6.0)
	else:
		target.mode = "pull"
		hud.say("Водитель принимает вправо. Остановитесь позади него")

func _open_docs() -> void:
	var t = target
	var reason := "плановая проверка"
	if t.get("stolen", false): reason = "автомобиль в розыске (угон)"
	elif t.fled: reason = "неподчинение, попытка скрыться"
	elif t.speeder: reason = "превышение скорости"
	hud.doc = {"lines": [
		"Водитель: " + t.name, "Госномер: " + t.plate, "Основание: " + reason,
		"Водительское удостоверение: " + ("действительно" if t.license else "ЛИШЁН ПРАВ"),
		"Полис ОСАГО: " + ("есть" if t.osago else "ОТСУТСТВУЕТ"),
		"Признаки опьянения: " + ("ЕСТЬ: запах алкоголя, невнятная речь" if t.drunk else "нет"),
		"", "Ваше решение:"]}
	panel.visible = false
	hud.held.clear()

func _verdict(id: String) -> void:
	var t = target
	var right := "release"
	if not t.license or t.drunk or t.get("stolen", false): right = "detain"
	elif t.fled or t.speeder or not t.osago: right = "fine"
	if id == right:
		score += 100
		stops += 1
		hud.say("Решение верное: +100")
	else:
		score -= 50
		var names := {"fine": "штраф", "detain": "задержание", "release": "отпустить"}
		hud.say("Ошибка: следовало выбрать «%s». −50" % names[right], 5.0)
	hud.doc = {}
	duty.on_verdict(t)
	t.stolen = false
	t.mode = "drive"
	t.speeder = false
	t.fled = false
	t.drunk = false
	t.license = true
	t.osago = true
	t.cruise = 12.0
	target = null

func step(d: float, inp: Dictionary) -> void:
	_player(d, inp)
	traffic.step(d, car.position)
	duty.step(d)
	var sig: bool = siren.tone != "" or siren.horn or siren.manual_held
	if (sig and not _signal_was) or panel.talk_count != _talks:
		_order_stop()
	_signal_was = sig
	_talks = panel.talk_count
	radar_text = ""
	var c = _candidate()
	if c != null:
		var kmh := roundi(c.speed * 3.6)
		radar_text = "Радар: %s — %d км/ч%s" % [c.plate, kmh, "  ПРЕВЫШЕНИЕ!" if kmh > 64 else ""]
	if target == null:
		return
	if react_t > 0.0:
		react_t -= d
		if react_t <= 0.0:
			_react()
		return
	var dist: float = car.position.distance_to(target.node.position)
	if target.mode == "flee":
		if dist < 24.0 and (siren.tone != "" or light_mode != 0):
			chase_t += d
		radar_text = "ПОГОНЯ: %d м" % roundi(dist)
		if chase_t > 7.0:
			target.mode = "pull"
			hud.say("Нарушитель сдаётся и принимает вправо")
		elif dist > 190.0:
			hud.say("Нарушитель скрылся. −30")
			score -= 30
			target.mode = "drive"
			target = null
	elif dist > 120.0 and hud.doc.is_empty():
		target.mode = "drive"
		target = null

func _player(d: float, inp: Dictionary) -> void:
	var steer_in := float(inp.get("right", false)) - float(inp.get("left", false))
	steer = move_toward(steer, steer_in, d * (2.2 if steer_in != 0.0 else 4.0))
	var gas: bool = inp.get("gas", false)
	var brake: bool = inp.get("brake", false)
	if gas:
		speed += (14.0 if speed < 0.0 else 9.0 * (1.0 - maxf(speed, 0.0) / 58.0)) * d
	elif brake:
		speed -= (15.0 if speed > 0.3 else 4.0) * d
		speed = maxf(speed, -8.0)
	else:
		speed = move_toward(speed, 0.0, (1.2 + 0.0012 * speed * speed) * d)
	var hand: bool = inp.get("hand", false)
	if hand:
		speed = move_toward(speed, 0.0, 7.0 * d)
	var off_road := not _on_road(car.position)
	if off_road and absf(speed) > 12.0:
		speed = move_toward(speed, 12.0 * signf(speed), 9.0 * d)
	var angle := steer * (0.75 if hand else 0.56) / (1.0 + absf(speed) / 17.0)
	var rate := clampf(speed / 2.9 * tan(angle), -1.5, 1.5)
	yaw -= rate * d
	var fwd := forward()
	var grip := 1.4 if hand else (4.5 if off_road else 7.5)
	vel = vel.lerp(fwd * speed, 1.0 - exp(-grip * d))
	var pitch := -0.02 if gas and speed < 25.0 else (0.035 if brake and speed > 1.0 else 0.0)
	car.rotation.x = lerpf(car.rotation.x, pitch, minf(1.0, d * 5.0))
	car.position += vel * d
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

func _camera(d: float) -> void:
	var fwd := forward()
	cam.near = 0.05 if cam_mode == 3 else 0.2
	if cam_mode == 3:
		cam.position = car.position + fwd * 0.12 + Vector3(0, 1.08, 0)
		cam.look_at(cam.position + fwd * 10.0 - Vector3(0, 0.9, 0))
		return
	var want: Vector3
	var look: Vector3
	if cam_mode == 1:
		cam.position = car.position + fwd * 0.95 + Vector3(0, 1.45, 0)
		cam.look_at(cam.position + fwd * 10.0 - Vector3(0, 0.6, 0))
		return
	var back := 7.2 if cam_mode == 0 else 14.0
	want = car.position - fwd * back + Vector3(0, 2.8 if cam_mode == 0 else 6.5, 0)
	want += world.push_out(want, 0.6)
	cam.position = cam.position.lerp(want, minf(1.0, d * 6.0))
	look = car.position + fwd * 3.0 + Vector3(0, 1.0, 0)
	cam.look_at(look)

func _process(d: float) -> void:
	d = minf(d, 0.05)
	if hud.doc.is_empty() and not hud.menu:
		step(d, hud.held)
	car.flash(light_mode)
	_camera(d)
	_light_tick -= d
	if _light_tick <= 0.0:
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
	var at: Vector2 = hud.rects()["patrol"].get_center()
	_touch(at, true)
	_touch(at, false)
	_check("touch: menu starts patrol", not hud.menu)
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
	_run(3.0, {"brake": true}, func(): return speed < 0.5)
	_check("car brakes", speed < 0.5)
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
	_order_stop()
	_check("stop order takes a target", target != null)
	_run(20.0, {}, func(): return target != null and target.mode == "stopped")
	_check("driver pulls over and stops", target != null and target.mode == "stopped")
	if target != null:
		car.position = target.node.position - Vector3(8, 0, 0)
		speed = 0.0
		vel = Vector3.ZERO
		_check("documents button", action_label() == "ПРОВЕРИТЬ ДОКУМЕНТЫ")
		_open_docs()
		_check("documents open", not hud.doc.is_empty())
		_verdict("release")
		_check("verdict closes", hud.doc.is_empty() and target == null)
	c = traffic.cars[2]
	_place(c)
	force_reaction = "flee"
	_order_stop()
	_run(2.0)
	_check("driver flees", target != null and target.mode == "flee")
	for i in 400:
		if target == null or target.mode != "flee":
			break
		car.position = target.node.position - target.dir * 12.0
		speed = 0.0
		vel = Vector3.ZERO
		step(1.0 / 30.0, {})
	_check("chase ends with surrender", target != null and target.mode != "flee")
	var bad := 0
	_run(120.0)
	_check("dispatcher gives a call", duty.make_call("crash") and duty.dest != null)
	car.position = duty.dest + Vector3(6, 0, 0)
	speed = 0.0
	_check("crash scene can be processed", duty.can_process_scene())
	duty.process_scene()
	_run(9.0)
	_check("crash closed", duty.kind == "")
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
	get_tree().quit()

func _snap(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)
