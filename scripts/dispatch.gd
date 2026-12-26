extends Node
# Журнал радиосвязи дежурной части. Хранит входящие сообщения смены и голосовое сопровождение.

const MAX_ENTRIES := 40
const PATH := "user://radio.cfg"
var persist := true
var voice_enabled := false
var history: Array[Dictionary] = []
var unread := 0
var accepted_messages := 0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--test" or arg.begins_with("--shot="):
			persist = false
	if not persist:
		return
	var config := ConfigFile.new()
	if config.load(PATH) == OK:
		var saved: Array = config.get_value("radio", "history", [])
		for item in saved:
			if item is Dictionary:
				history.append(item.duplicate(true))
		if history.size() > MAX_ENTRIES:
			history.resize(MAX_ENTRIES)
		voice_enabled = bool(config.get_value("radio", "voice_enabled", false))

func save() -> void:
	if not persist:
		return
	var config := ConfigFile.new()
	config.set_value("radio", "history", history)
	config.set_value("radio", "voice_enabled", voice_enabled)
	config.save(PATH)

func receive(message: String, source := "ДЕЖУРНАЯ ЧАСТЬ") -> void:
	var stamp := Time.get_time_string_from_system()
	history.push_front({"time": stamp, "source": source, "message": message})
	if history.size() > MAX_ENTRIES:
		history.resize(MAX_ENTRIES)
	unread += 1
	if voice_enabled:
		_speak(message)
	save()

func acknowledge(message: String) -> void:
	receive(message, "ЭКИПАЖ 01")
	unread = 0
	accepted_messages += 1
	save()

func unread_count() -> int:
	return unread

func recent_lines(count := 3) -> Array[String]:
	var result: Array[String] = []
	for i in mini(count, history.size()):
		var item: Dictionary = history[i]
		result.append("[%s] %s: %s" % [item.time, item.source, item.message])
	return result

func clear_unread() -> void:
	unread = 0
	save()

func _speak(message: String) -> void:
	var voices := DisplayServer.tts_get_voices_for_language("ru")
	if voices.is_empty():
		return
	DisplayServer.tts_speak(message, voices[0], 82, 1.0, 1.0)
