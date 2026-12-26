extends Node
# Синтез сигналов СГУ. Частоты подобраны на слух по типовым сиренам:
# в мануале «Элины» герцы не указаны.

const RATE := 22050.0

var power := true
var tone := ""          # "", "HILO", "YELP", "WAIL"
var horn := false
var manual_held := false

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _t := 0.0
var _ph := 0.0
var _ph2 := 0.0
var _manual_f := 0.0
var _horn_on := false
var _horn: AudioStreamPlayer
var _tail: AudioStreamPlayer

func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.08
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	_player.volume_db = -6.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback()
	# настоящий air horn из записи пользователя
	var loop: AudioStreamWAV = load("res://sound/horn.wav")
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 5953
	loop.loop_end = 16184
	_horn = AudioStreamPlayer.new()
	_horn.stream = loop
	add_child(_horn)
	_tail = AudioStreamPlayer.new()
	_tail.stream = load("res://sound/horn_tail.wav")
	add_child(_tail)

func start_tone(n: String) -> void:
	tone = n
	_t = 0.0

func press_manual() -> void:
	manual_held = true
	if _manual_f < 500.0:
		_manual_f = 500.0

func _process(_d: float) -> void:
	var h := horn and power
	if h != _horn_on:
		_horn_on = h
		if h:
			_tail.stop()
			_horn.play()
		else:
			_horn.stop()
			_tail.play()
	var n := _playback.get_frames_available()
	for i in n:
		var s := _sample(1.0 / RATE)
		_playback.push_frame(Vector2(s, s))

func _horn_wave(p: float) -> float:
	# прямоугольник с гармониками — похоже на рупор
	return clampf(sin(p * TAU) * 3.0, -1.0, 1.0) * 0.7 + sin(p * TAU * 2.0) * 0.2

func _sample(dt: float) -> float:
	if not power:
		_manual_f = 0.0
		return 0.0
	if manual_held:
		_manual_f = minf(_manual_f + 700.0 * dt, 1450.0)
	elif _manual_f > 0.0:
		_manual_f -= 420.0 * dt
		if _manual_f < 450.0:
			_manual_f = 0.0
	if horn:
		return 0.0
	var f := 0.0
	if _manual_f > 0.0:
		f = _manual_f
	elif tone != "":
		_t += dt
		match tone:
			"WAIL":
				var k := fmod(_t, 4.2) / 4.2
				k = k / 0.45 if k < 0.45 else (1.0 - k) / 0.55
				f = lerpf(620.0, 1420.0, sin(k * PI * 0.5))
			"YELP":
				var k := fmod(_t, 0.31) / 0.31
				k = k / 0.6 if k < 0.6 else (1.0 - k) / 0.4
				f = lerpf(650.0, 1450.0, k)
			"HILO":
				f = 650.0 if fmod(_t, 1.0) < 0.5 else 480.0
	if f <= 0.0:
		return 0.0
	_ph = fmod(_ph + f * dt, 1.0)
	return _horn_wave(_ph) * 0.6
