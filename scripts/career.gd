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
var detentions := 0
var correct_verdicts := 0
var wrong_verdicts := 0
var completed_shifts := 0
var total_duty_seconds := 0.0
var best_shift_score := 0
var last_shift_score := 0
var shift_history: Array[Dictionary] = []
var touch_scale := 1.0
var left_handed := false
var _shift_active := false
var _shift_score_start := 0
var _shift_stops_start := 0
var _shift_xp_start := 0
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
		detentions = int(c.get_value("career", "detentions", 0))
		correct_verdicts = int(c.get_value("career", "correct_verdicts", 0))
		wrong_verdicts = int(c.get_value("career", "wrong_verdicts", 0))
		completed_shifts = int(c.get_value("career", "completed_shifts", 0))
		total_duty_seconds = float(c.get_value("career", "total_duty_seconds", 0.0))
		best_shift_score = int(c.get_value("career", "best_shift_score", 0))
		last_shift_score = int(c.get_value("career", "last_shift_score", 0))
		var saved_history: Array = c.get_value("career", "shift_history", [])
		for entry in saved_history:
			if entry is Dictionary:
				shift_history.append(entry.duplicate(true))
		var saved_log: Array = c.get_value("career", "incident_log", [])
		for entry in saved_log:
			if entry is Dictionary:
				incident_log.append(entry.duplicate(true))
		vehicle_fuel = float(c.get_value("vehicle", "fuel", 100.0))
		odometer_km = float(c.get_value("vehicle", "odometer_km", 0.0))
		graphics_quality = int(c.get_value("settings", "graphics_quality", 1))
		steering_sensitivity = float(c.get_value("settings", "steering_sensitivity", 1.0))
		camera_sensitivity = float(c.get_value("settings", "camera_sensitivity", 1.0))
		touch_scale = clampf(float(c.get_value("settings", "touch_scale", 1.0)), 0.8, 1.15)
		left_handed = bool(c.get_value("settings", "left_handed", false))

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
	c.set_value("career", "detentions", detentions)
	c.set_value("career", "correct_verdicts", correct_verdicts)
	c.set_value("career", "wrong_verdicts", wrong_verdicts)
	c.set_value("career", "completed_shifts", completed_shifts)
	c.set_value("career", "total_duty_seconds", total_duty_seconds)
	c.set_value("career", "best_shift_score", best_shift_score)
	c.set_value("career", "last_shift_score", last_shift_score)
	c.set_value("career", "shift_history", shift_history)
	c.set_value("vehicle", "fuel", vehicle_fuel)
	c.set_value("vehicle", "odometer_km", odometer_km)
	c.set_value("settings", "graphics_quality", graphics_quality)
	c.set_value("settings", "steering_sensitivity", steering_sensitivity)
	c.set_value("settings", "camera_sensitivity", camera_sensitivity)
	c.set_value("settings", "touch_scale", touch_scale)
	c.set_value("settings", "left_handed", left_handed)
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

func begin_shift(current_score: int, current_stops: int) -> void:
	shifts += 1
	_shift_score_start = current_score
	_shift_stops_start = current_stops
	_shift_xp_start = xp
	_shift_active = true
	save()

func finish_shift(duration: float, current_score: int, current_stops: int) -> void:
	if not _shift_active:
		return
	var result := current_score - _shift_score_start
	last_shift_score = result
	best_shift_score = maxi(best_shift_score, result)
	completed_shifts += 1
	total_duty_seconds += maxf(0.0, duration)
	shift_history.push_front({
		"date": Time.get_date_string_from_system(),
		"duration": int(maxf(0.0, duration)),
		"score": result,
		"stops": maxi(0, current_stops - _shift_stops_start),
		"xp": maxi(0, xp - _shift_xp_start),
		"rank": rank()
	})
	if shift_history.size() > 20:
		shift_history.resize(20)
	_shift_active = false
	save()

func next_rank_xp() -> int:
	var i := rank_index()
	return int(RANKS[i + 1][1]) if i < RANKS.size() - 1 else int(RANKS[i][1])

func rank_progress() -> float:
	var i := rank_index()
	if i >= RANKS.size() - 1:
		return 1.0
	var floor_xp := int(RANKS[i][1])
	var ceil_xp := int(RANKS[i + 1][1])
	return clampf(float(xp - floor_xp) / maxf(1.0, float(ceil_xp - floor_xp)), 0.0, 1.0)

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
	return "%s · опыт %d%s · протоколов %d · задержаний %d · ДТП %d · смен %d" % [rank(), xp, next, protocols, arrests + detentions, incidents, shifts]
