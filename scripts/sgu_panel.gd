extends Control
# Упрощённый игровой пульт СГУ. Звуковые режимы синтезируются локально.

signal lights_changed(mode: int)

const LIGHT_NAMES := ["ВЫКЛ", "ПРОБЛЕСК", "ТОЛЬКО ВПЕРЁД", "ТОЛЬКО НАЗАД", "ПРИСУТСТВИЕ"]
const PHRASES := [
	"Водитель, остановитесь!",
	"Водитель, примите вправо и остановитесь!",
	"Пропустите патрульный автомобиль!",
	"Водитель, заглушите двигатель!",
]
const SELECTOR := ["SIREN", "TWO_TONE", "FAST"]
const SELECTOR_NAMES := ["СИРЕНА", "ДВУХТОН.", "ЧАСТЫЙ"]
const HOLD := 0.5
const SIZE := Vector2(330, 560)

var siren: Node
var light_mode := 0
var selector := 2
var phrase := 0

var _touches := {}
var _hot_t := -1.0
var _light_t := -1.0
var _auto_left := 0.0
var _saved_light := 0
var _talk := false
var talk_count := 0

var _rects := {
	"power": Rect2(232, 14, 84, 44),
	"manual": Rect2(22, 130, 136, 84),
	"horn": Rect2(172, 130, 136, 84),
	"light": Rect2(22, 228, 136, 84),
	"hot": Rect2(172, 228, 136, 84),
	"sel": Rect2(22, 326, 286, 70),
	"talk": Rect2(22, 410, 286, 86),
	"next": Rect2(22, 506, 286, 40),
}

func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _input(e: InputEvent) -> void:
	if not visible and (not (e is InputEventScreenTouch) or e.pressed):
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			var p: Vector2 = get_global_transform_with_canvas().affine_inverse() * e.position
			for k in _rects:
				if _rects[k].has_point(p):
					_touches[e.index] = k
					_down(k, p)
					get_viewport().set_input_as_handled()
					break
		elif _touches.has(e.index):
			var k: String = _touches[e.index]
			_touches.erase(e.index)
			_up(k)
			get_viewport().set_input_as_handled()

func _down(k: String, p: Vector2) -> void:
	if k == "power":
		_set_power(not siren.power)
		return
	if k == "sel":
		var r: Rect2 = _rects[k]
		selector = clampi(int((p.x - r.position.x) / (r.size.x / 3.0)), 0, 2)
		if siren.tone != "":
			siren.start_tone(SELECTOR[selector])
		return
	if k == "next":
		phrase = (phrase + 1) % PHRASES.size()
		return
	if not siren.power:
		return
	match k:
		"horn": siren.horn = true
		"manual": siren.press_manual()
		"hot": _hot_t = 0.0
		"light": _light_t = 0.0
		"talk":
			_talk = true
			talk_count += 1
			_speak()

func _up(k: String) -> void:
	match k:
		"horn": siren.horn = false
		"manual": siren.manual_held = false
		"talk": _talk = false
		"hot":
			if _hot_t >= 0.0:
				_hot_short()
			_hot_t = -1.0
		"light":
			if _light_t >= 0.0:
				_set_light((light_mode + 1) % 4)
			_light_t = -1.0

func _hot_short() -> void:
	if _auto_left > 0.0:
		_end_auto()
	elif siren.tone != "":
		siren.tone = ""
	else:
		_saved_light = light_mode
		_set_light(1)
		siren.start_tone("YELP")
		_auto_left = 15.0

func _end_auto() -> void:
	_auto_left = 0.0
	siren.tone = ""
	_set_light(_saved_light)

func _set_light(m: int) -> void:
	light_mode = m
	lights_changed.emit(m)

func _set_power(on: bool) -> void:
	siren.power = on
	if not on:
		siren.tone = ""
		siren.horn = false
		siren.manual_held = false
		_auto_left = 0.0
		_hot_t = -1.0
		_light_t = -1.0
		_set_light(0)

func _speak() -> void:
	var voices := DisplayServer.tts_get_voices_for_language("ru")
	if voices.size() > 0:
		DisplayServer.tts_speak(PHRASES[phrase], voices[0], 100, 0.8, 1.0)

func _process(d: float) -> void:
	if _hot_t >= 0.0:
		_hot_t += d
		if _hot_t >= HOLD:      # удержание: выбранный переключателем сигнал
			_auto_left = 0.0
			siren.start_tone(SELECTOR[selector])
			_hot_t = -1.0
	if _light_t >= 0.0:
		_light_t += d
		if _light_t >= HOLD:    # удержание: режим «присутствие»
			_set_light(4)
			_light_t = -1.0
	if _auto_left > 0.0:
		_auto_left -= d
		if _auto_left <= 0.0:
			_end_auto()
	queue_redraw()

func _box(r: Rect2, col: Color, radius: int) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.set_border_width_all(2)
	s.border_color = col.lightened(0.25)
	draw_style_box(s, r)

func _text(r: Rect2, t: String, sz: int, col := Color.WHITE) -> void:
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string(f, r.position + Vector2((r.size.x - w) * 0.5, r.size.y * 0.5 + sz * 0.35), t,
		HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

func _key(k: String, label: String, col: Color) -> void:
	var down := _touches.values().has(k)
	var r: Rect2 = _rects[k]
	_box(r.grow(-3) if down else r, col.lightened(0.2) if down else col, 16)
	_text(r, label, 22 if label.length() < 9 else 16)

func _draw() -> void:
	_box(Rect2(Vector2.ZERO, SIZE), Color(0.07, 0.07, 0.08, 0.97), 36)
	_text(Rect2(20, 14, 190, 44), "СГУ  ЭЛИНА", 26, Color(0.85, 0.85, 0.88))
	_key("power", "ПИТ", Color(0.15, 0.4, 0.18) if siren.power else Color(0.3, 0.12, 0.12))
	# индикатор из 8 светодиодов
	var t := Time.get_ticks_msec() / 1000.0
	var blink := fmod(t * 3.0, 1.0) < 0.5
	for i in 8:
		var on := false
		var col := Color(0.2, 0.9, 0.3)
		if siren.power:
			match light_mode:
				1: on = (i < 4) == blink
				2: on = i < 4 and blink
				3: on = i >= 4 and blink
				4: on = (i == 0 or i == 7) and fmod(t, 1.0) < 0.2
			if light_mode == 0 and (i == 3 or i == 4):
				on = true
				col = Color(0.15, 0.5, 0.2)
		draw_circle(Vector2(50 + i * 33, 82), 8, col if on else Color(0.14, 0.16, 0.14))
	var status := "ПИТАНИЕ ВЫКЛ"
	if siren.power:
		status = LIGHT_NAMES[light_mode]
		if _auto_left > 0.0:
			status += "  ·  авто %d с" % ceili(_auto_left)
	_text(Rect2(20, 96, 290, 28), status, 18, Color(0.6, 0.75, 0.62))
	_key("manual", "MANUAL", Color(0.2, 0.22, 0.26))
	_key("horn", "AIR-HORN", Color(0.2, 0.22, 0.26))
	_key("light", "СВЕТ", Color(0.14, 0.2, 0.36))
	_key("hot", "ГОР. КЛАВИША", Color(0.4, 0.12, 0.12))
	var r: Rect2 = _rects["sel"]
	_box(r, Color(0.12, 0.12, 0.14), 14)
	for i in 3:
		var c := Rect2(r.position.x + i * r.size.x / 3.0 + 4, r.position.y + 4, r.size.x / 3.0 - 8, r.size.y - 8)
		if i == selector:
			_box(c, Color(0.75, 0.55, 0.1), 10)
		_text(c, SELECTOR_NAMES[i], 22)
	_key("talk", "ТАНГЕНТА", Color(0.3, 0.3, 0.33) if not _talk else Color(0.5, 0.4, 0.1))
	_key("next", "фраза %d из %d ▸" % [phrase + 1, PHRASES.size()], Color(0.13, 0.13, 0.15))
