extends Control
# Сенсорный интерфейс: масштабируется под телефоны и планшеты.

signal pressed(id: String)

var main: Node
const Protocol := preload("res://scripts/protocol.gd")
var held := {}
var doc := {}
var menu := false
var settings_open := false
var incidents_open := false
var career_open := false
var dispatch_open := false
var message := ""
var _msg_t := 0.0
var _touch := {}

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ui_scale() -> float:
	var v := get_viewport_rect().size
	var base := minf(v.x / 760.0, v.y / 720.0)
	var scale: float = main.career.touch_scale if main != null and main.career != null else 1.0
	return clampf(base * scale, 0.58, 1.0)

func say(t: String, sec := 4.0) -> void:
	message = t
	_msg_t = sec

func rects() -> Dictionary:
	var v := get_viewport_rect().size
	var s := _ui_scale()
	var cx := v.x * 0.5
	if menu:
		var bw := minf(320.0 * s, v.x - 32.0)
		var bh := 82.0 * s
		var gap := 10.0 * s
		if incidents_open:
			return {"incidents_back": Rect2(cx - bw * 0.5, v.y - 112.0 * s, bw, bh)}
		if career_open:
			return {"career_back": Rect2(cx - bw * 0.5, v.y - 112.0 * s, bw, bh)}
		if settings_open:
			var top := v.y * 0.19
			return {
				"quality": Rect2(cx - bw * 0.5, top, bw, bh),
				"steering": Rect2(cx - bw * 0.5, top + (bh + gap) * 1.0, bw, bh),
				"camera_sensitivity": Rect2(cx - bw * 0.5, top + (bh + gap) * 2.0, bw, bh),
				"control_size": Rect2(cx - bw * 0.5, top + (bh + gap) * 3.0, bw, bh),
				"left_handed": Rect2(cx - bw * 0.5, top + (bh + gap) * 4.0, bw, bh),
				"settings_back": Rect2(cx - bw * 0.5, top + (bh + gap) * 5.0, bw, bh)
			}
		if v.x < 700.0:
			var top := v.y * 0.48 - bh
			return {
				"patrol": Rect2(cx - bw * 0.5, top, bw, bh),
				"post": Rect2(cx - bw * 0.5, top + bh + gap, bw, bh),
				"settings": Rect2(cx - bw * 0.5, top + (bh + gap) * 2.0, bw, bh),
				"career": Rect2(cx - bw * 0.5, top + (bh + gap) * 3.0, bw, bh),
				"incidents": Rect2(cx - bw * 0.5, top + (bh + gap) * 4.0, bw, bh)
			}
		var base_y := v.y * 0.5 - bh * 0.5
		return {
			"patrol": Rect2(cx - bw - 8.0 * s, base_y, bw, bh),
			"post": Rect2(cx + 8.0 * s, base_y, bw, bh),
			"settings": Rect2(cx - bw * 0.5, base_y + bh + 12.0 * s, bw, bh),
			"career": Rect2(cx - bw * 0.5, base_y + (bh + gap) * 2.0, bw, bh),
			"incidents": Rect2(cx - bw * 0.5, base_y + (bh + gap) * 3.0, bw, bh)
		}
	if dispatch_open:
		var bw := (v.x - 40.0 * s) * 0.5
		var bh := 52.0 * s
		var gap := 8.0 * s
		var x1 := 14.0 * s
		var x2 := x1 + bw + 12.0 * s
		var top := v.y - (bh + gap) * 4.0 - 12.0 * s
		return {
			"radio_ack": Rect2(x1, top, bw, bh), "radio_accept": Rect2(x2, top, bw, bh),
			"radio_backup": Rect2(x1, top + bh + gap, bw, bh), "radio_ambulance": Rect2(x2, top + bh + gap, bw, bh),
			"radio_tow": Rect2(x1, top + (bh + gap) * 2.0, bw, bh), "radio_voice": Rect2(x2, top + (bh + gap) * 2.0, bw, bh),
			"radio_back": Rect2(cx - bw * 0.5, top + (bh + gap) * 3.0, bw, bh)
		}
	if not doc.is_empty():
		if doc.stage == "contact":
			var bw := (v.x - 40.0 * s) * 0.5
			var bh := 46.0 * s
			var gap := 7.0 * s
			var x1 := 14.0 * s
			var x2 := x1 + bw + 12.0 * s
			var top := v.y - (bh + gap) * 4.0 - 10.0 * s
			return {
				"inspection_greet": Rect2(x1, top, bw, bh), "inspection_documents": Rect2(x2, top, bw, bh),
				"inspection_database": Rect2(x1, top + bh + gap, bw, bh), "inspection_breath": Rect2(x2, top + bh + gap, bw, bh),
				"inspection_vehicle": Rect2(x1, top + (bh + gap) * 2.0, bw, bh),
				"protocol": Rect2(x2, top + (bh + gap) * 2.0, bw, bh),
				"inspection_cancel": Rect2(cx - bw * 0.5, top + (bh + gap) * 3.0, bw, bh)
			}
		var d := {}
		var i := 0
		for k in Protocol.ARTICLES:
			if v.x < 700.0:
				d["art_" + k] = Rect2(14.0 * s, 176.0 * s + i * 48.0 * s, v.x - 28.0 * s, 43.0 * s)
			else:
				d["art_" + k] = Rect2(cx - 420.0 * s + (i % 2) * 425.0 * s, 180.0 * s + (i / 2) * 84.0 * s, 415.0 * s, 76.0 * s)
			i += 1
		var ids := ["fine", "suspend", "detain", "release"]
		for n in 4:
			if v.x < 700.0:
				d[ids[n]] = Rect2(14.0 * s + (n % 2) * (v.x * 0.5 - 8.0 * s), v.y - 94.0 * s + (n / 2) * 46.0 * s, v.x * 0.5 - 18.0 * s, 40.0 * s)
			else:
				d[ids[n]] = Rect2(cx - 420.0 * s + n * 212.0 * s, v.y - 90.0 * s, 204.0 * s, 64.0 * s)
		return d
	var foot: Node = main.foot
	# Seven independent top-row slots: exit/enter is never placed over steering.
	var top_gap := 4.0 * s
	var top_w := minf(110.0 * s, (v.x - 32.0 * s - 6.0 * top_gap) / 7.0)
	var top_x := v.x - 16.0 * s - 7.0 * top_w - 6.0 * top_gap
	var bw := minf(130.0 * s, (v.x - 52.0 * s) / 4.0)
	var bh := 108.0 * s
	var left_x := 16.0 * s
	var right_x := left_x + bw + 8.0 * s
	var brake_x := v.x - 2.0 * bw - 24.0 * s
	var gas_x := v.x - bw - 16.0 * s
	if main.career.left_handed:
		left_x = v.x - bw - 16.0 * s
		right_x = left_x - bw - 8.0 * s
		brake_x = 16.0 * s
		gas_x = bw + 24.0 * s
	var r := {
		"left": Rect2(left_x, v.y - bh - 16.0 * s, bw, bh),
		"right": Rect2(right_x, v.y - bh - 16.0 * s, bw, bh),
		"brake": Rect2(brake_x, v.y - 16.0 * s - 88.0 * s, bw, 88.0 * s),
		"gas": Rect2(gas_x, v.y - bh - 16.0 * s, bw, bh),
		"hand": Rect2(brake_x, v.y - bh - 112.0 * s, bw, 82.0 * s),
		"weapon": Rect2(right_x, v.y - bh - 112.0 * s, bw, 82.0 * s),
		"exit": Rect2(top_x, 12.0 * s, top_w, 48.0 * s),
		"menu": Rect2(top_x + (top_w + top_gap), 12.0 * s, top_w, 48.0 * s),
		"night": Rect2(top_x + (top_w + top_gap) * 2.0, 12.0 * s, top_w, 48.0 * s),
		"weather": Rect2(top_x + (top_w + top_gap) * 3.0, 12.0 * s, top_w, 48.0 * s),
		"cam": Rect2(top_x + (top_w + top_gap) * 4.0, 12.0 * s, top_w, 48.0 * s),
		"sgu": Rect2(top_x + (top_w + top_gap) * 5.0, 12.0 * s, top_w, 48.0 * s),
		"radio": Rect2(top_x + (top_w + top_gap) * 6.0, 12.0 * s, top_w, 48.0 * s)
	}
	if foot.on_foot:
		r.erase("sgu")
		r["shout"] = Rect2(left_x, v.y - bh - 16.0 * s, bw, bh)
		r["baton"] = Rect2(left_x, v.y - bh - 112.0 * s, bw, 82.0 * s)
	if not foot.on_foot and absf(main.speed) >= 1.0:
		r.erase("exit")
	elif foot.on_foot and foot.pos.distance_to(main.car.position) >= 4.0:
		r.erase("exit")
	if foot.drawn:
		r["fire"] = Rect2(gas_x, v.y - bh - 120.0 * s, bw, 82.0 * s)
	if main.action_label() != "":
		r["action"] = Rect2(cx - minf(170.0 * s, v.x * 0.42), v.y - 126.0 * s, minf(340.0 * s, v.x * 0.84), 76.0 * s)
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
	var size := maxi(12, roundi(float(sz) * _ui_scale()))
	if center:
		p.x -= f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5
	draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.75))
	draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _draw() -> void:
	var v := get_viewport_rect().size
	var s := _ui_scale()
	var foot: Node = main.foot
	var labels := {"left": "◀", "right": "▶", "brake": "ТОРМОЗ", "gas": "ГАЗ", "sgu": "СГУ", "cam": "КАМЕРА",
		"night": "ДЕНЬ/НОЧЬ", "weather": "ПОГОДА", "hand": "РУЧНИК", "menu": "МЕНЮ", "radio": "РАЦИЯ %d" % main.dispatch.unread, "patrol": "ПАТРУЛЬ", "post": "СТАЦ. ПОСТ", "settings": "НАСТРОЙКИ", "settings_back": "НАЗАД", "incidents": "АРХИВ ДТП", "incidents_back": "НАЗАД", "career": "КАРЬЕРА", "career_back": "НАЗАД", "action": main.action_label(), "fine": "ВЫПИСАТЬ", "detain": "ЗАДЕРЖАТЬ", "release": "ОТПУСТИТЬ",
		"suspend": "ОТСТРАНИТЬ", "protocol": "К МАТЕРИАЛАМ", "exit": "СЕСТЬ" if foot.on_foot else "ВЫЙТИ",
		"weapon": "КОБУРА" if foot.drawn else "ОРУЖИЕ", "fire": "ОГОНЬ %d" % foot.ammo, "shout": "КРИК", "baton": "ЖЕЗЛ",
		"inspection_greet": "ПРЕДСТАВИТЬСЯ", "inspection_documents": "ДОКУМЕНТЫ", "inspection_database": "ПРОВЕРИТЬ БАЗЫ",
		"inspection_breath": "АЛКОТЕСТЕР", "inspection_vehicle": "ОСМОТР АВТО", "inspection_cancel": "ЗАВЕРШИТЬ",
		"radio_ack": "ОТМЕТИТЬ", "radio_accept": "ПРИНЯТЬ ВЫЗОВ", "radio_backup": "ПОДКРЕПЛЕНИЕ",
		"radio_ambulance": "СКОРАЯ", "radio_tow": "ЭВАКУАТОР", "radio_voice": "ГОЛОС: %s" % ("ВКЛ" if main.dispatch.voice_enabled else "ВЫКЛ"), "radio_back": "ЗАКРЫТЬ"}
	var quality_names := ["НИЗКАЯ", "СРЕДНЯЯ", "ВЫСОКАЯ"]
	labels["quality"] = "ГРАФИКА: " + quality_names[main.career.graphics_quality]
	labels["steering"] = "РУЛЬ: %.1fx" % main.career.steering_sensitivity
	labels["camera_sensitivity"] = "КАМЕРА: %.1fx" % main.career.camera_sensitivity
	labels["control_size"] = "РАЗМЕР КНОПОК: %.0f%%" % (main.career.touch_scale * 100.0)
	labels["left_handed"] = "РАСКЛАДКА: " + ("ЛЕВОША" if main.career.left_handed else "ПРАВОША")
	if foot.on_foot:
		labels.merge({"gas": "ВПЕРЁД", "brake": "НАЗАД", "hand": "БЕГ"}, true)
	for k in Protocol.ARTICLES:
		labels["art_" + k] = Protocol.ARTICLES[k][0] + "  " + Protocol.ARTICLES[k][1]
	if menu:
		draw_rect(Rect2(Vector2.ZERO, v), Color(0.02, 0.03, 0.07, 0.78))
		_text(Vector2(v.x * 0.5, v.y * 0.5 - 105.0 * s), "СИМУЛЯТОР ДПС", 64, Color.WHITE, true)
		if incidents_open:
			_text(Vector2(v.x * 0.5, v.y * 0.5 - 55.0 * s), "АРХИВ ПРОИСШЕСТВИЙ", 30, Color(0.7, 0.8, 1.0), true)
			var log: Array = main.career.incident_log
			if log.is_empty():
				_text(Vector2(v.x * 0.5, v.y * 0.5 + 5.0 * s), "Записей пока нет", 20, Color.WHITE, true)
			else:
				for i in mini(6, log.size()):
					var item: Dictionary = log[i]
					var line := "%s · %s · %s" % [String(item.get("time", "--:--")), String(item.get("status", "Не оформлено")), String(item.get("weather", "погода неизвестна"))]
					_text(Vector2(v.x * 0.5, v.y * 0.5 - 5.0 * s + i * 31.0 * s), line, 16, Color(0.85, 0.9, 0.96), true)
		elif career_open:
			_text(Vector2(v.x * 0.5, v.y * 0.5 - 92.0 * s), "КАРЬЕРА ИНСПЕКТОРА", 30, Color(0.7, 0.8, 1.0), true)
			_text(Vector2(v.x * 0.5, v.y * 0.5 - 52.0 * s), main.career.rank(), 24, Color.WHITE, true)
			_text(Vector2(v.x * 0.5, v.y * 0.5 - 18.0 * s), "Опыт: %d / %d" % [main.career.xp, main.career.next_rank_xp()], 18, Color(0.8, 0.88, 0.96), true)
			var bar := Rect2(v.x * 0.2, v.y * 0.5 + 2.0 * s, v.x * 0.6, 12.0 * s)
			draw_rect(bar, Color(0.1, 0.15, 0.2, 0.9))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * main.career.rank_progress(), bar.size.y)), Color(0.2, 0.7, 0.48, 0.95))
			_text(Vector2(v.x * 0.5, v.y * 0.5 + 48.0 * s), "Смены: %d начато / %d завершено · Время службы: %d ч" % [main.career.shifts, main.career.completed_shifts, int(main.career.total_duty_seconds / 3600.0)], 16, Color(0.85, 0.9, 0.96), true)
			_text(Vector2(v.x * 0.5, v.y * 0.5 + 78.0 * s), "Протоколы: %d · Верные решения: %d · Ошибки: %d" % [main.career.protocols, main.career.correct_verdicts, main.career.wrong_verdicts], 15, Color(0.8, 0.86, 0.92), true)
			_text(Vector2(v.x * 0.5, v.y * 0.5 + 108.0 * s), "Задержания: %d · ДТП: %d · Лучший результат смены: %d" % [main.career.arrests + main.career.detentions, main.career.incidents, main.career.best_shift_score], 15, Color(0.8, 0.86, 0.92), true)
			for i in mini(3, main.career.shift_history.size()):
				var entry: Dictionary = main.career.shift_history[i]
				_text(Vector2(v.x * 0.5, v.y * 0.5 + 148.0 * s + i * 25.0 * s), "%s · %s · %d очк. · %d остановок" % [String(entry.get("date", "")), String(entry.get("rank", "")), int(entry.get("score", 0)), int(entry.get("stops", 0))], 14, Color(0.75, 0.83, 0.9), true)
		elif settings_open:
			_text(Vector2(v.x * 0.5, v.y * 0.5 - 55.0 * s), "НАСТРОЙКИ", 30, Color(0.7, 0.8, 1.0), true)
		else:
			_text(Vector2(v.x * 0.5, v.y * 0.5 - 55.0 * s), "Выберите смену", 30, Color(0.7, 0.8, 1.0), true)
			_text(Vector2(v.x * 0.5, v.y * 0.5 - 15.0 * s), "%s · опыт %d · смен %d" % [main.career.rank(), main.career.xp, main.career.shifts], 17, Color(0.75, 0.85, 0.95), true)
			_text(Vector2(v.x * 0.5, v.y * 0.5 + 18.0 * s), "Протоколы: %d · задержания: %d · ДТП: %d" % [main.career.protocols, main.career.arrests, main.career.incidents], 16, Color(0.65, 0.76, 0.86), true)
			_text(Vector2(v.x * 0.5, v.y * 0.5 + 105.0 * s), "Свободный патруль по городу", 22, Color.WHITE, true)
			_text(Vector2(v.x * 0.5, v.y * 0.5 + 136.0 * s), "Пост ДПС: контроль потока и остановка нарушителей", 19, Color.WHITE, true)
			_text(Vector2(v.x * 0.5, v.y - 10.0 * s), "Модель авто: E. Chadwick, CC BY 4.0 · Персонажи: Microsoft Rocketbox, MIT", 13, Color(1, 1, 1, 0.6), true)
	if dispatch_open:
		draw_rect(Rect2(8.0 * s, 72.0 * s, v.x - 16.0 * s, v.y - 80.0 * s), Color(0.025, 0.055, 0.07, 0.97))
		_text(Vector2(v.x * 0.5, 108.0 * s), "ДЕЖУРНАЯ ЧАСТЬ · РАДИОЖУРНАЛ", 24, Color(0.55, 0.95, 0.78), true)
		_text(Vector2(22.0 * s, 142.0 * s), "Непрочитано: %d · Активный вызов: %s" % [main.dispatch.unread, main.duty.title if main.duty.kind != "" else "нет"], 15, Color(0.8, 0.88, 0.92))
		var lines: Array[String] = main.dispatch.recent_lines(8)
		if lines.is_empty():
			_text(Vector2(v.x * 0.5, 205.0 * s), "Сообщений пока нет", 18, Color.WHITE, true)
		else:
			for i in lines.size():
				var line := lines[i]
				if line.length() > 72:
					line = line.substr(0, 69) + "..."
				_text(Vector2(22.0 * s, 184.0 * s + i * 28.0 * s), line, 14, Color(0.9, 0.94, 0.92))
	if not doc.is_empty():
		var panel_w := v.x - 24.0 * s
		var panel_h := v.y - 100.0 * s
		draw_rect(Rect2(12.0 * s, 48.0 * s, panel_w, panel_h), Color(0.05, 0.07, 0.11, 0.97))
		if doc.stage == "contact":
			_text(Vector2(v.x * 0.5, 88.0 * s), "ПРОВЕРКА ВОДИТЕЛЯ", 24, Color(0.55, 0.95, 0.78), true)
			var y := 126.0 * s
			for line in doc.lines:
				_text(Vector2(22.0 * s, y), String(line), 16, Color(0.9, 0.94, 0.92))
				y += 27.0 * s
		else:
			_text(Vector2(v.x * 0.5, 86.0 * s), "ПРОТОКОЛ: ОТМЕТЬТЕ НАРУШЕНИЯ", 22, Color.WHITE, true)
			var brief_y := 118.0 * s
			for line in main.inspection.summary_lines().slice(0, 5):
				_text(Vector2(20.0 * s, brief_y), String(line), 14, Color(0.8, 0.88, 0.92))
				brief_y += 23.0 * s
	var rs := rects()
	for k in rs:
		var r: Rect2 = rs[k]
		var style := StyleBoxFlat.new()
		var on: bool = held.has(k)
		if k.begins_with("art_"):
			on = doc.picked.has(k.substr(4))
		style.bg_color = Color(0.75, 0.55, 0.1, 0.9) if on else Color(0.08, 0.1, 0.16, 0.78)
		style.set_corner_radius_all(roundi(12.0 * s))
		style.set_border_width_all(1)
		style.border_color = Color(1, 1, 1, 0.35)
		draw_style_box(style, r)
		var sz := 38 if k == "left" or k == "right" else (18 if k.begins_with("art_") else 20)
		_text(r.get_center() + Vector2(0, sz * 0.34 * s), labels[k], sz, Color.WHITE, true)
	if message != "":
		_text(Vector2(v.x * 0.5, 145.0 * s), message, 22, Color(1.0, 0.9, 0.4), true)
	if menu or dispatch_open or not doc.is_empty():
		return
	_text(Vector2(16.0 * s, 92.0 * s), "%s · машина %d%%" % [main.career.rank(), roundi(main.health)], 17, Color(1.0, 0.5, 0.4) if main.health < 50.0 else Color.WHITE)
	if foot.drawn:
		var c := v * 0.5
		draw_arc(c + Vector2(0, -30.0 * s), 9.0 * s, 0.0, TAU, 20, Color(1, 1, 1, 0.8), 2.0)
	if not foot.on_foot:
		_text(Vector2(v.x * 0.5, v.y - 145.0 * s), "%d км/ч" % roundi(absf(main.speed) * 3.6), 38, Color.WHITE, true)
		_text(Vector2(v.x * 0.5, v.y - 112.0 * s), "ОБОРОТЫ %d  ·  ТОПЛИВО %d%%  ·  ПРОБЕГ %.1f км" % [roundi(main.engine.rpm * 6000.0), roundi(main.fuel), main.odometer_km], 15, Color(0.78, 0.85, 0.9), true)
	_text(Vector2(16.0 * s, 122.0 * s), "Очки: %d   Остановок: %d   ДТП: %d" % [main.score, main.stops, main.career.incidents], 18)
	var game_seconds: int = int(main.world.time_of_day)
	var clock_text := "%02d:%02d" % [int(game_seconds / 3600.0), int(fposmod(game_seconds / 60.0, 60.0))]
	var shift_min := int(main.shift_seconds / 60.0)
	var shift_sec := int(main.shift_seconds) % 60
	_text(Vector2(16.0 * s, 205.0 * s), "%s  ·  %s  ·  СМЕНА %02d:%02d" % [clock_text, main.world.weather.to_upper(), shift_min, shift_sec], 16, Color(0.75, 0.85, 0.95))
	if main.radar_text != "":
		_text(Vector2(16.0 * s, 150.0 * s), main.radar_text, 17, Color(0.5, 1.0, 0.6))
	var radio_lines: Array[String] = main.dispatch.recent_lines(3) if main.dispatch != null else []
	if not radio_lines.is_empty():
		var rw := minf(410.0 * s, v.x * 0.46)
		var rx := v.x - rw - 16.0 * s
		var ry := 190.0 * s
		draw_rect(Rect2(rx, ry, rw, (radio_lines.size() + 1) * 25.0 * s + 12.0 * s), Color(0.025, 0.045, 0.055, 0.82))
		_text(Vector2(rx + 9.0 * s, ry + 21.0 * s), "РАДИО · ДЕЖУРНАЯ ЧАСТЬ", 15, Color(0.45, 0.9, 0.7))
		for i in radio_lines.size():
			var line := radio_lines[i]
			if line.length() > 54:
				line = line.substr(0, 51) + "..."
			_text(Vector2(rx + 9.0 * s, ry + (44.0 + i * 25.0) * s), line, 13, Color(0.9, 0.93, 0.9))
	if main.duty.dest != null:
		var m: float = main.car.position.distance_to(main.duty.dest)
		var to: Vector3 = main.duty.dest - main.car.position
		var turn := wrapf(atan2(to.x, to.z) - main.yaw, -PI, PI)
		var side := "прямо" if absf(turn) < 0.5 else ("сзади" if absf(turn) > 2.5 else ("налево" if turn > 0 else "направо"))
		_text(Vector2(16.0 * s, 178.0 * s), "%s: %d м, %s" % [main.duty.title, roundi(m), side], 17, Color(1.0, 0.6, 0.3))
	var t = main.target
	if t != null and t.mode == "flee":
		var to: Vector3 = t.node.position - main.me()
		var turn := wrapf(atan2(to.x, to.z) - main.yaw, -PI, PI)
		var at := Vector2(v.x * 0.5, 215.0 * s)
		var dir := Vector2(0, -1).rotated(-turn)
		draw_colored_polygon(PackedVector2Array([at + dir * 28.0 * s, at + dir.rotated(2.4) * 20.0 * s, at + dir.rotated(-2.4) * 20.0 * s]), Color(1.0, 0.25, 0.15))
		draw_rect(Rect2(v.x * 0.5 - 110.0 * s, 250.0 * s, 220.0 * s, 12.0 * s), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(v.x * 0.5 - 110.0 * s, 250.0 * s, 2.2 * s * clampf(main.pressure, 0.0, 100.0), 12.0 * s), Color(1.0, 0.75, 0.1))
	_map(Rect2(16.0 * s, 16.0 * s, 150.0 * s, 150.0 * s))

func _map(r: Rect2) -> void:
	draw_rect(r, Color(0.05, 0.08, 0.06, 0.75))
	var w: Node = main.world
	var k: float = r.size.x / (w.EDGE * 2.0 + 30.0)
	var c := r.get_center()
	var to := func(p: Vector3) -> Vector2: return c + Vector2(-p.x, -p.z) * k
	for i in range(-w.HALF, w.HALF + 1):
		draw_line(to.call(Vector3(i * w.BLOCK, 0, -w.EDGE)), to.call(Vector3(i * w.BLOCK, 0, w.EDGE)), Color(0.4, 0.42, 0.45), 3.0)
		draw_line(to.call(Vector3(-w.EDGE, 0, i * w.BLOCK)), to.call(Vector3(w.EDGE, 0, i * w.BLOCK)), Color(0.4, 0.42, 0.45), 3.0)
	draw_rect(Rect2(to.call(w.POST) - Vector2(3, 3), Vector2(6, 6)), Color(0.2, 0.5, 1.0))
	for car in main.traffic.cars:
		var hot: bool = car == main.target
		draw_circle(to.call(car.node.position), 4.0 if hot else 2.0, Color(1.0, 0.2, 0.15) if hot else Color(0.8, 0.8, 0.8))
	if main.duty.dest != null:
		draw_circle(to.call(main.duty.dest), 5.0, Color(1.0, 0.55, 0.1))
	if main.foot.on_foot:
		draw_circle(to.call(main.foot.pos), 3.0, Color(0.3, 1.0, 0.3))
	var me: Vector2 = to.call(main.car.position)
	var f := Vector2(-sin(main.yaw), -cos(main.yaw))
	draw_colored_polygon(PackedVector2Array([me + f * 7.0, me + f.rotated(2.5) * 5.0, me + f.rotated(-2.5) * 5.0]), Color(0.2, 0.8, 1.0))
