extends Node3D
# Инспектор пешком, табельный пистолет, вооружённый подозреваемый.

const Human := preload("res://scripts/human.gd")
const MAG := 8

var main: Node
var officer: Node3D
var on_foot := false
var pos := Vector3.ZERO
var yaw := 0.0
var drawn := false
var ammo := MAG
var wave_t := 0.0
var warned_t := 0.0          # сколько ещё действует предупреждение
var suspect: Node3D = null
var suspect_state := ""      # armed, surrender, down
var suspect_car = null
var _cool := 0.0
var _reload := 0.0
var _sus_t := 0.0
var _shot: AudioStreamPlayer
var _flash: OmniLight3D
var _flash_t := 0.0
var force_roll := -1.0       # для проверок

func _ready() -> void:
	officer = Human.new()
	add_child(officer)
	officer.build(Color(0.04, 0.07, 0.18), Color(0.03, 0.04, 0.1), true)
	officer.visible = false
	_shot = AudioStreamPlayer.new()
	_shot.stream = _gunshot()
	add_child(_shot)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.75, 0.35)
	_flash.omni_range = 9.0
	_flash.light_energy = 0.0
	add_child(_flash)

func _gunshot() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate)
	var lp := 0.0
	for i in rate / 2:
		var t := float(i) / rate
		lp += (randf_range(-1.0, 1.0) - lp) * 0.55
		var s := lp * exp(-t * 22.0) * 1.6 + sin(t * TAU * 90.0) * exp(-t * 14.0) * 0.7 + randf_range(-1.0, 1.0) * exp(-t * 6.0) * 0.12
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func forward() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func say(text: String) -> void:
	var voices := DisplayServer.tts_get_voices_for_language("ru")
	if voices.size() > 0:
		DisplayServer.tts_speak(text, voices[0], 100, 0.8, 1.05)

func exit_car() -> void:
	if on_foot or absf(main.speed) > 1.0:
		return
	on_foot = true
	yaw = main.yaw
	var f: Vector3 = main.forward()
	var left := Vector3(f.z, 0, -f.x)
	pos = main.car.position + left * 1.7
	pos += main.world.push_out(pos, 0.35)
	officer.position = pos + Vector3(0, main.world.ground_y(pos), 0)
	officer.rotation.y = yaw
	officer.visible = true
	drawn = false
	main.panel.visible = false

func enter_car() -> void:
	if not on_foot or pos.distance_to(main.car.position) > 4.0:
		return
	reset()

func reset() -> void:
	on_foot = false
	officer.visible = false
	drawn = false

func clear_suspect() -> void:
	if suspect != null:
		suspect.queue_free()
	suspect = null
	suspect_state = ""
	suspect_car = null

func toggle_weapon() -> void:
	drawn = not drawn
	main.hud.say("Пистолет приведён в готовность" if drawn else "Пистолет в кобуре", 2.0)

func wave() -> void:
	wave_t = 1.6
	main.order_stop()

func shout() -> void:
	warned_t = 25.0
	var t := "Стой! Полиция! Стрелять буду!" if drawn else "Стоять! Полиция!"
	main.hud.say(t, 3.0)
	say(t)
	if suspect_state == "armed" and pos.distance_to(suspect.position) < 25.0 and drawn:
		if _roll() < 0.4:
			_surrender()

func _roll() -> float:
	return force_roll if force_roll >= 0.0 else randf()

func _surrender() -> void:
	suspect_state = "surrender"
	suspect.pose = "surrender"
	suspect.gun.visible = false
	main.hud.say("Подозреваемый бросил оружие и поднял руки. Подойдите и задержите его", 6.0)

# цель в узком конусе перед стрелком
func _aimed(from: Vector3, dir: Vector3, at: Vector3, dist: float, cone: float) -> bool:
	var r := at - from
	r.y = 0.0
	return r.length() < dist and r.length() > 0.3 and r.normalized().dot(dir) > cos(cone)

func fire() -> void:
	if not drawn or _cool > 0.0 or _reload > 0.0:
		return
	if ammo <= 0:
		_reload = 2.0
		main.hud.say("Перезарядка…", 2.0)
		return
	ammo -= 1
	_cool = 0.45
	var from: Vector3 = pos if on_foot else main.car.position
	var dir: Vector3 = forward() if on_foot else main.forward()
	_shot.play()
	_flash.position = from + dir * 0.8 + Vector3(0, 1.45, 0)
	_flash_t = 0.07
	Input.vibrate_handheld(60)
	# подозреваемый
	if suspect != null and suspect_state != "down" and _aimed(from, dir, suspect.position, 30.0, 0.17):
		if suspect_state == "surrender":
			main.punish("Выстрел по сдавшемуся. Вы отстранены от службы.", 600, true)
		elif warned_t <= 0.0:
			main.punish("Выстрел без предупреждения", 100)
		suspect_state = "down"
		suspect.pose = "down"
		suspect.gun.visible = false
		main.hud.say("Подозреваемый ранен и обезврежен. Окажите помощь и вызовите скорую", 6.0)
		return
	# люди
	for p in main.people.list:
		if p.down <= 0.0 and _aimed(from, dir, p.n.position, 25.0, 0.06):
			p.down = 8.0
			p.n.pose = "down"
			main.punish("Ранен посторонний человек. Возбуждено дело, смена окончена.", 600, true)
			return
	# колёса машины
	var t = main.target
	if t != null and _aimed(from, dir, t.node.position, 35.0, 0.22):
		_tyre(t, from.distance_to(t.node.position))
		return
	for c in main.traffic.cars:
		if _aimed(from, dir, c.node.position, 25.0, 0.09):
			main.punish("Стрельба по постороннему автомобилю неправомерна", 300)
			_flat(c)
			return
	warned_t = 25.0
	main.hud.say("Предупредительный выстрел в воздух", 3.0)
	if suspect_state == "armed" and from.distance_to(suspect.position) < 30.0 and _roll() < 0.85:
		_surrender()

func _flat(c: Dictionary) -> void:
	c.flat = true
	c.node.rotation.z = 0.035
	c.node.position.y = -0.07

func _tyre(t: Dictionary, dist: float) -> void:
	var danger: bool = t.stolen or t.drunk or t.armed or main.flee_time > 8.0
	var lawful: bool = t.mode == "flee" and danger and warned_t > 0.0
	if _roll() > clampf(1.05 - dist / 40.0, 0.3, 0.92):
		main.hud.say("Мимо колеса", 2.0)
	else:
		_flat(t)
		if t.mode == "flee":
			t.mode = "pull"
		main.hud.say("Колесо пробито — машина останавливается", 4.0)
	if not lawful:
		var why := "Сначала предупредите водителя (СГУ или КРИК)"
		if t.mode == "stopped" or (t.mode == "pull" and not t.flat):
			why = "Водитель не скрывался"
		elif not danger:
			why = "Не было реальной опасности для людей"
		main.punish("Неправомерное применение оружия. " + why, 200)

func arrest() -> void:
	main.score += 250
	main.career.arrests += 1
	main.hud.say("Подозреваемый задержан и передан следственной группе: +250", 5.0)
	var c = suspect_car
	clear_suspect()
	if c != null:
		main.release_car(c)

func can_arrest() -> bool:
	return on_foot and suspect != null and suspect_state != "armed" and pos.distance_to(suspect.position) < 2.5

func step(d: float, inp: Dictionary) -> void:
	_cool -= d
	warned_t -= d
	wave_t -= d
	if _reload > 0.0:
		_reload -= d
		if _reload <= 0.0:
			ammo = MAG
	_flash_t -= d
	_flash.light_energy = 6.0 if _flash_t > 0.0 else 0.0
	_suspect_step(d)
	if not on_foot:
		return
	yaw += (float(inp.get("left", false)) - float(inp.get("right", false))) * 2.3 * d
	var v := 0.0
	if inp.get("gas", false):
		v = 5.6 if inp.get("hand", false) else 2.6
	elif inp.get("brake", false):
		v = -1.6
	pos += forward() * v * d
	pos += main.world.push_out(pos, 0.35)
	var cars: Array = [main.car]
	for c in main.traffic.cars:
		cars.append(c.node)
	for n in cars:
		var cf := Vector3(sin(n.rotation.y), 0, cos(n.rotation.y))
		for off in [1.2, 0.0, -1.2]:
			var r: Vector3 = pos - (n.position + cf * off)
			r.y = 0.0
			if r.length() < 1.25 and r.length() > 0.01:
				pos += r.normalized() * (1.25 - r.length())
	officer.position = pos + Vector3(0, main.world.ground_y(pos), 0)
	officer.rotation.y = yaw
	officer.pose = "aim" if drawn else ("wave" if wave_t > 0.0 else "")
	officer.gun.visible = drawn
	officer.baton.visible = wave_t > 0.0 and not drawn
	officer.animate(d, v)

func _suspect_step(d: float) -> void:
	var t = main.target
	if suspect == null:
		if t != null and t.armed and t.mode == "stopped":
			var me: Vector3 = pos if on_foot else main.car.position
			if me.distance_to(t.node.position) < 22.0:
				suspect = Human.new()
				add_child(suspect)
				suspect.build(Color(0.07, 0.07, 0.08), Color(0.1, 0.1, 0.12))
				suspect.arm_gun()
				suspect.gun.visible = true
				var f: Vector3 = t.dir
				suspect.position = t.node.position + Vector3(f.z, 0, -f.x) * 1.6
				suspect_state = "armed"
				suspect_car = t
				_sus_t = 0.0
				main.hud.say("ВНИМАНИЕ: водитель вышел с оружием! Выйдите из машины, достаньте пистолет и крикните", 8.0)
		return
	if suspect_state == "armed":
		var me: Vector3 = pos if on_foot else main.car.position
		var look := me - suspect.position
		suspect.rotation.y = atan2(look.x, look.z)
		suspect.pose = "aim"
		if not (on_foot and drawn):
			_sus_t += d
		if _sus_t > 18.0:
			clear_suspect()
			main.punish("Вооружённый скрылся дворами", 150)
			main.release_car(t)
			return
	suspect.animate(d, 0.0)
