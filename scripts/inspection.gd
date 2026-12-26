extends RefCounted
# Последовательная проверка водителя: контакт, документы, базы, освидетельствование и осмотр.

var main: Node
var driver: Dictionary = {}
var greeted := false
var documents_checked := false
var database_checked := false
var breath_checked := false
var vehicle_checked := false
var breath_value := 0.0
var findings: Dictionary = {}

func begin(vehicle: Dictionary) -> void:
	driver = vehicle
	greeted = false
	documents_checked = false
	database_checked = false
	breath_checked = false
	vehicle_checked = false
	breath_value = 0.0
	findings.clear()
	main.dispatch.receive("Начата проверка водителя автомобиля %s." % String(driver.get("plate", "без номера")), "ЭКИПАЖ 01")
	main.hud.doc = {"stage": "contact", "lines": summary_lines(), "picked": {}}

func perform(action: String) -> String:
	if driver.is_empty():
		return "Нет активной проверки"
	if action != "greet" and not greeted:
		return "Сначала представьтесь и объясните причину остановки"
	match action:
		"greet":
			greeted = true
			findings["Контакт"] = "Инспектор представился, причина остановки разъяснена"
			return "Контакт установлен. Водитель готов к проверке."
		"documents":
			if documents_checked:
				return "Документы уже проверены."
			documents_checked = true
			var license := "действительно" if bool(driver.get("license", true)) else ("лишён прав" if bool(driver.get("deprived", false)) else "не выдавалось")
			var osago := "действует" if bool(driver.get("osago", true)) else "не предъявлен / отсутствует"
			findings["Водительское удостоверение"] = license
			findings["ОСАГО"] = osago
			return "Документы проверены: ВУ %s, ОСАГО %s." % [license, osago]
		"database":
			if database_checked:
				return "Запрос по базам уже выполнен."
			database_checked = true
			findings["Розыск автомобиля"] = "числится в розыске" if bool(driver.get("stolen", false)) else "не числится"
			findings["Ориентировки"] = "есть совпадение" if bool(driver.get("armed", false)) else "совпадений нет"
			return "Запрос по базам выполнен. Результаты добавлены в материалы."
		"breath":
			if breath_checked:
				return "Результат алкотестера уже зафиксирован: " + String(findings["Проверка на алкоголь"])
			breath_checked = true
			breath_value = randf_range(0.32, 0.68) if bool(driver.get("drunk", false)) else 0.0
			findings["Проверка на алкоголь"] = ("обнаружено %.2f мг/л" % breath_value) if breath_value > 0.0 else "0,00 мг/л, признаков опьянения нет"
			return "Результат освидетельствования: " + String(findings["Проверка на алкоголь"])
		"vehicle":
			if vehicle_checked:
				return "Осмотр автомобиля уже зафиксирован."
			vehicle_checked = true
			findings["Регистрационный знак"] = String(driver.get("plate", "не установлен"))
			findings["Скорость по радару"] = "%d км/ч" % int(driver.get("top", 0))
			findings["Светофор"] = "проезд на запрещающий сигнал зафиксирован" if bool(driver.get("ran_red", false)) else "нарушений не зафиксировано"
			return "Осмотр завершён. Номер и обстоятельства сверены."
	return "Неизвестный этап проверки"

func ready_to_protocol() -> bool:
	return not driver.is_empty() and greeted and documents_checked and database_checked and breath_checked and vehicle_checked

func summary_lines() -> Array[String]:
	var lines: Array[String] = []
	if driver.is_empty():
		return lines
	lines.append("Водитель: " + String(driver.get("name", "Неизвестен")))
	lines.append("Автомобиль: " + String(driver.get("plate", "номер не установлен")))
	lines.append("Контакт: " + ("выполнен" if greeted else "ожидает"))
	lines.append("Документы: " + ("проверены" if documents_checked else "ожидают"))
	lines.append("Базы данных: " + ("проверены" if database_checked else "ожидают"))
	lines.append("Освидетельствование: " + ("выполнено" if breath_checked else "ожидает"))
	lines.append("Осмотр автомобиля: " + ("выполнен" if vehicle_checked else "ожидает"))
	for key in findings:
		lines.append("%s: %s" % [String(key), String(findings[key])])
	return lines

func finish() -> void:
	driver = {}
	findings.clear()
	greeted = false
	documents_checked = false
	database_checked = false
	breath_checked = false
	vehicle_checked = false
	breath_value = 0.0
