extends Control
# Кнопки управления, спидометр, мини-карта, окно проверки документов.

signal pressed(id: String)

var main: Node
const Protocol := preload("res://scripts/protocol.gd")
var held := {}
var doc := {}
var menu := false
var message := ""
var _msg_t := 0.0
var _touch := {}

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func say(t: String, sec := 4.0) -> void:
	message = t
	_msg_t = sec

func rects() -> Dictionary:
	var v := get_viewport_rect().size
	var cx := v.x * 0.5
	if menu:
		return {"patrol": Rect2(cx - 330, v.y * 0.5 - 40, 320, 130), "post": Rect2(cx + 10, v.y * 0.5 - 40, 320, 130)}
	if not doc.is_empty():
		if doc.stage == "check":
			return {"protocol": Rect2(cx - 300, 560, 290, 80), "release": Rect2(cx + 10, 560, 290, 80)}
		var d := {}
		var i := 0
		for k in Protocol.ARTICLES:
			d["art_" + k] = Rect2(cx - 420 + (i % 2) * 425, 180 + (i / 2) * 84, 415, 76)
			i += 1
		var ids := ["fine", "suspend", "detain", "release"]
		for n in 4:
			d[ids[n]] = Rect2(cx - 420 + n * 212, 575, 204, 80)
		return d
	var foot: Node = main.foot
	var r := {
		"left": Rect2(24, v.y - 170, 150, 140), "right": Rect2(190, v.y - 170, 150, 140),
		"brake": Rect2(v.x - 350, v.y - 150, 150, 120), "gas": Rect2(v.x - 180, v.y - 200, 150, 170),
		"hand": Rect2(v.x - 350, v.y - 260, 150, 90), "weapon": Rect2(190, v.y - 260, 150, 80),
		"menu": Rect2(v.x - 668, 16, 120, 60), "night": Rect2(v.x - 536, 16, 120, 60),
		"weather": Rect2(v.x - 404, 16, 120, 60), "cam": Rect2(v.x - 272, 16, 120, 60), "sgu": Rect2(v.x - 140, 16, 120, 60),
	}
	if foot.on_foot:
		r.erase("sgu")
		r.erase("cam")
		r["shout"] = Rect2(v.x - 540, v.y - 150, 160, 120)
		r["baton"] = Rect2(v.x - 540, v.y - 260, 160, 90)
		if foot.pos.distance_to(main.car.position) < 4.0:
			r["exit"] = Rect2(24, v.y - 260, 150, 80)
	elif absf(main.speed) < 1.0:
		r["exit"] = Rect2(24, v.y - 260, 150, 80)
	if foot.drawn:
		r["fire"] = Rect2(v.x - 180, v.y - 315, 150, 100)
	if main.action_label() != "":
		r["action"] = Rect2(cx - 170, v.y - 130, 340, 90)
	return r

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			var rs := rects()
			for k in rs:
				if rs[k].has_point(e.position):
					_touch[e.index] = k
					held[k] = true
					pressed.emit(k)
					get_viewport().set_input_as_handled()
					break
		elif _touch.has(e.index):
			held.erase(_touch[e.index])
			_touch.erase(e.index)

func _process(d: float) -> void:
	_msg_t -= d
	if _msg_t <= 0.0:
		message = ""
	queue_redraw()

func _text(p: Vector2, t: String, sz: int, col := Color.WHITE, center := false) -> void:
	var f := ThemeDB.fallback_font
	if center:
		p.x -= f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x * 0.5
	draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 6, Color(0, 0, 0, 0.75))
	draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

func _draw() -> void:
	var v := get_viewport_rect().size
	var foot: Node = main.foot
	var labels := {"left": "◀", "right": "▶", "brake": "ТОРМОЗ", "gas": "ГАЗ", "sgu": "СГУ", "cam": "КАМЕРА",
		"night": "ДЕНЬ/НОЧЬ", "weather": "ПОГОДА", "hand": "РУЧНИК", "menu": "МЕНЮ", "patrol": "ПАТРУЛЬ", "post": "СТАЦ. ПОСТ", "action": main.action_label(), "fine": "ВЫПИСАТЬ", "detain": "ЗАДЕРЖАТЬ", "release": "ОТПУСТИТЬ",
		"suspend": "ОТСТРАНИТЬ", "protocol": "СОСТАВИТЬ ПРОТОКОЛ", "exit": "СЕСТЬ" if foot.on_foot else "ВЫЙТИ",
		"weapon": "КОБУРА" if foot.drawn else "ОРУЖИЕ", "fire": "ОГОНЬ %d" % foot.ammo, "shout": "КРИК", "baton": "ЖЕЗЛ"}
	if foot.on_foot:
		labels.merge({"gas": "ВПЕРЁД", "brake": "НАЗАД", "hand": "БЕГ"}, true)
	for k in Protocol.ARTICLES:
		labels["art_" + k] = Protocol.ARTICLES[k][0] + "\n" + Protocol.ARTICLES[k][1]
	if menu:
		draw_rect(Rect2(Vector2.ZERO, v), Color(0.02, 0.03, 0.07, 0.72))
		_text(Vector2(v.x * 0.5, v.y * 0.5 - 150), "СИМУЛЯТОР ДПС", 64, Color.WHITE, true)
		_text(Vector2(v.x * 0.5, v.y * 0.5 - 90), "Выберите смену", 30, Color(0.7, 0.8, 1.0), true)
		_text(Vector2(v.x * 0.5, v.y * 0.5 + 230), main.career.summary(), 22, Color(1.0, 0.9, 0.5), true)
		_text(Vector2(v.x * 0.5, v.y * 0.5 + 150), "Патруль: вызовы дежурной части и нарушители в городе", 22, Color.WHITE, true)
		_text(Vector2(v.x * 0.5, v.y * 0.5 + 184), "Пост: останавливайте жезлом, уезжающих догоняйте", 22, Color.WHITE, true)
		_text(Vector2(v.x * 0.5, v.y - 12), "Модель авто: E. Chadwick, CC BY 4.0. Люди: Microsoft Rocketbox, MIT. Текстуры: Poly Haven, CC0", 14, Color(1, 1, 1, 0.6), true)
	if not doc.is_empty():
		draw_rect(Rect2(v.x * 0.5 - 450, 70, 900, 610), Color(0.05, 0.07, 0.11, 0.97))
		if doc.stage == "check":
			var y := 130.0
			for line in doc.lines:
				_text(Vector2(v.x * 0.5 - 400, y), line, 28)
				y += 52.0
		else:
			_text(Vector2(v.x * 0.5, 115), "ПРОТОКОЛ ОБ АДМИНИСТРАТИВНОМ ПРАВОНАРУШЕНИИ", 26, Color.WHITE, true)
			_text(Vector2(v.x * 0.5, 155), "Отметьте статьи КоАП и выберите меру", 22, Color(0.7, 0.8, 1.0), true)
	var rs := rects()
	for k in rs:
		var r: Rect2 = rs[k]
		var s := StyleBoxFlat.new()
		var on: bool = held.has(k)
		if k.begins_with("art_"):
			on = doc.picked.has(k.substr(4))
		s.bg_color = Color(0.75, 0.55, 0.1, 0.85) if on else Color(0.08, 0.1, 0.16, 0.65)
		s.set_corner_radius_all(18)
		s.set_border_width_all(2)
		s.border_color = Color(1, 1, 1, 0.35)
		draw_style_box(s, r)
		var sz := 44 if k == "left" or k == "right" else 22
		var parts: PackedStringArray = String(labels[k]).split("\n")
		if parts.size() > 1:
			_text(r.get_center() + Vector2(0, -6), parts[0], 20, Color.WHITE, true)
			_text(r.get_center() + Vector2(0, 24), parts[1], 18, Color(1.0, 0.9, 0.5), true)
		else:
			_text(r.get_center() + Vector2(0, sz * 0.35), labels[k], sz, Color.WHITE, true)
	if message != "":
		_text(Vector2(v.x * 0.5, 160), message, 24, Color(1.0, 0.9, 0.4), true)
	if menu or not doc.is_empty():
		return
	_text(Vector2(250, 142), "%s · машина %d%%" % [main.career.rank(), roundi(main.health)], 20, Color(1.0, 0.5, 0.4) if main.health < 50.0 else Color.WHITE)
	if foot.drawn:
		var c := v * 0.5
		draw_arc(c + Vector2(0, -30), 9.0, 0.0, TAU, 20, Color(1, 1, 1, 0.8), 2.0)
	if not foot.on_foot:
		_text(Vector2(v.x * 0.5, v.y - 180), "%d км/ч" % roundi(absf(main.speed) * 3.6), 44, Color.WHITE, true)
	_text(Vector2(250, 40), "Очки: %d   Остановок: %d" % [main.score, main.stops], 24)
	if main.radar_text != "":
		_text(Vector2(250, 74), main.radar_text, 22, Color(0.5, 1.0, 0.6))
	if main.duty.dest != null:
		var m: float = main.car.position.distance_to(main.duty.dest)
		var to: Vector3 = main.duty.dest - main.car.position
		var turn := wrapf(atan2(to.x, to.z) - main.yaw, -PI, PI)
		var side := "прямо" if absf(turn) < 0.5 else ("сзади" if absf(turn) > 2.5 else ("налево" if turn > 0 else "направо"))
		_text(Vector2(250, 108), "%s: %d м, %s" % [main.duty.title, roundi(m), side], 24, Color(1.0, 0.6, 0.3))
	var t = main.target
	if t != null and t.mode == "flee":
		var to: Vector3 = t.node.position - main.me()
		var turn := wrapf(atan2(to.x, to.z) - main.yaw, -PI, PI)
		var at := Vector2(v.x * 0.5, 215.0)
		var dir := Vector2(0, -1).rotated(-turn)
		draw_colored_polygon(PackedVector2Array([at + dir * 34, at + dir.rotated(2.4) * 24, at + dir.rotated(-2.4) * 24]), Color(1.0, 0.25, 0.15))
		draw_rect(Rect2(v.x * 0.5 - 130, 262, 260, 16), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(v.x * 0.5 - 130, 262, 2.6 * clampf(main.pressure, 0.0, 100.0), 16), Color(1.0, 0.75, 0.1))
		_text(Vector2(v.x * 0.5, 304), "%d м · давление на водителя" % roundi(to.length()), 20, Color.WHITE, true)
	_map(Rect2(20, 20, 200, 200))

func _map(r: Rect2) -> void:
	draw_rect(r, Color(0.05, 0.08, 0.06, 0.75))
	var w: Node = main.world
	var k: float = r.size.x / (w.EDGE * 2.0 + 30.0)
	var c := r.get_center()
	# карта: север сверху, ось X отражена, чтобы повороты совпадали с видом из машины
	var to := func(p: Vector3) -> Vector2: return c + Vector2(-p.x, -p.z) * k
	for i in range(-w.HALF, w.HALF + 1):
		draw_line(to.call(Vector3(i * w.BLOCK, 0, -w.EDGE)), to.call(Vector3(i * w.BLOCK, 0, w.EDGE)), Color(0.4, 0.42, 0.45), 4)
		draw_line(to.call(Vector3(-w.EDGE, 0, i * w.BLOCK)), to.call(Vector3(w.EDGE, 0, i * w.BLOCK)), Color(0.4, 0.42, 0.45), 4)
	draw_rect(Rect2(to.call(w.POST) - Vector2(4, 4), Vector2(8, 8)), Color(0.2, 0.5, 1.0))
	for car in main.traffic.cars:
		var hot: bool = car == main.target
		draw_circle(to.call(car.node.position), 5.0 if hot else 2.5, Color(1.0, 0.2, 0.15) if hot else Color(0.8, 0.8, 0.8))
	if main.duty.dest != null:
		draw_circle(to.call(main.duty.dest), 7.0, Color(1.0, 0.55, 0.1))
	if main.foot.on_foot:
		draw_circle(to.call(main.foot.pos), 4.0, Color(0.3, 1.0, 0.3))
	var me: Vector2 = to.call(main.car.position)
	var f := Vector2(-sin(main.yaw), -cos(main.yaw))
	draw_colored_polygon(PackedVector2Array([me + f * 9, me + f.rotated(2.5) * 7, me + f.rotated(-2.5) * 7]), Color(0.2, 0.8, 1.0))
