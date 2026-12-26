extends Node
# Журнал радиосвязи дежурной части. Хранит входящие сообщения смены и голосовое сопровождение.

const MAX_ENTRIES := 40
var voice_enabled := false
var history: Array[Dictionary] = []
var unread := 0

func receive(message: String, source := "ДЕЖУРНАЯ ЧАСТЬ") -> void:
	var stamp := Time.get_time_string_from_system()
	history.push_front({"time": stamp, "source": source, "message": message})
	if history.size() > MAX_ENTRIES:
		history.resize(MAX_ENTRIES)
	unread += 1
	if voice_enabled:
		_speak(message)

func acknowledge(message: String) -> void:
	receive(message, "ЭКИПАЖ 01")
	unread = 0

func recent_lines(count := 3) -> Array[String]:
	var result: Array[String] = []
	for i in mini(count, history.size()):
		var item: Dictionary = history[i]
		result.append("[%s] %s: %s" % [item.time, item.source, item.message])
	return result

func clear_unread() -> void:
	unread = 0

func _speak(message: String) -> void:
	var voices := DisplayServer.tts_get_voices_for_language("ru")
	if voices.is_empty():
		return
	DisplayServer.tts_speak(message, voices[0], 82, 1.0, 1.0)
