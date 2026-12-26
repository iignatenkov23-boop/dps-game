extends Node
# Звания и статистика, сохраняются на телефоне.

const PATH := "user://career.cfg"
const RANKS := [["Младший лейтенант", 0], ["Лейтенант", 600], ["Старший лейтенант", 1800],
	["Капитан", 4000], ["Майор", 8000], ["Подполковник", 14000], ["Полковник", 22000]]

var xp := 0
var protocols := 0
var arrests := 0
var shifts := 0
var incidents := 0
var incident_log: Array[Dictionary] = []
var vehicle_fuel := 100.0
var odometer_km := 0.0
var graphics_quality := 1
var steering_sensitivity := 1.0
var camera_sensitivity := 1.0
var persist := true

func _ready() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) == OK:
		xp = int(c.get_value("career", "xp", 0))
		protocols = int(c.get_value("career", "protocols", 0))
		arrests = int(c.get_value("career", "arrests", 0))
		shifts = int(c.get_value("career", "shifts", 0))
		incidents = int(c.get_value("career", "incidents", 0))
		var saved_log: Array = c.get_value("career", "incident_log", [])
		for entry in saved_log:
			if entry is Dictionary:
				incident_log.append(entry.duplicate(true))
		vehicle_fuel = float(c.get_value("vehicle", "fuel", 100.0))
		odometer_km = float(c.get_value("vehicle", "odometer_km", 0.0))
		graphics_quality = int(c.get_value("settings", "graphics_quality", 1))
		steering_sensitivity = float(c.get_value("settings", "steering_sensitivity", 1.0))
		camera_sensitivity = float(c.get_value("settings", "camera_sensitivity", 1.0))

func save() -> void:
	if not persist:
		return
	var c := ConfigFile.new()
	c.set_value("career", "xp", xp)
	c.set_value("career", "protocols", protocols)
	c.set_value("career", "arrests", arrests)
	c.set_value("career", "shifts", shifts)
	c.set_value("career", "incidents", incidents)
	c.set_value("career", "incident_log", incident_log)
	c.set_value("vehicle", "fuel", vehicle_fuel)
	c.set_value("vehicle", "odometer_km", odometer_km)
	c.set_value("settings", "graphics_quality", graphics_quality)
	c.set_value("settings", "steering_sensitivity", steering_sensitivity)
	c.set_value("settings", "camera_sensitivity", camera_sensitivity)
	c.save(PATH)

func record_incident(report: Dictionary) -> void:
	incident_log.push_front(report.duplicate(true))
	if incident_log.size() > 50:
		incident_log.resize(50)
	save()

func update_latest_incident_status(status: String) -> void:
	if incident_log.is_empty():
		return
	incident_log[0]["status"] = status
	save()

func rank_index() -> int:
	var k := 0
	for i in RANKS.size():
		if xp >= int(RANKS[i][1]):
			k = i
	return k

func rank() -> String:
	return RANKS[rank_index()][0]

func summary() -> String:
	var i := rank_index()
	var next := "" if i == RANKS.size() - 1 else " из %d" % int(RANKS[i + 1][1])
	return "%s · опыт %d%s · протоколов %d · задержаний %d · ДТП %d · смен %d" % [rank(), xp, next, protocols, arrests, incidents, shifts]
