extends Node
# Процедурный звук спецсигнала для игрового СГУ.
# Это оригинальная синтезированная стилизация, не запись реальной службы.

const RATE := 22050.0

var power := true
var tone := ""          # "", "SIREN", "TWO_TONE", "FAST"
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

func _signal_wave(p: float, second: float) -> float:
	# Насыщенная двухгармоническая форма без резкого цифрового клиппинга.
	return sin(p * TAU) * 0.72 + sin(p * TAU * 2.0) * 0.18 + sin(second * TAU * 0.5) * 0.10

func _sample(dt: float) -> float:
	if not power:
		_manual_f = 0.0
		return 0.0
	if manual_held:
		_manual_f = minf(_manual_f + 760.0 * dt, 1320.0)
	elif _manual_f > 0.0:
		_manual_f -= 460.0 * dt
		if _manual_f < 430.0:
			_manual_f = 0.0
	if horn:
		return 0.0
	var f := 0.0
	var f2 := 0.0
	if _manual_f > 0.0:
		f = _manual_f
		f2 = f * 1.5
	elif tone != "":
		_t += dt
		match tone:
			"SIREN":
				var phase := fposmod(_t, 3.2) / 3.2
				f = lerpf(540.0, 1120.0, 0.5 - 0.5 * cos(phase * TAU))
				f2 = f * 1.48
			"TWO_TONE":
				f = 610.0 if fposmod(_t, 0.86) < 0.43 else 790.0
				f2 = f * 1.34
			"FAST", "YELP":
				# YELP/FAST: быстрый частый цикл, отдельный режим от WAIL и двухтонального сигнала.
				var phase := fposmod(_t, 0.28) / 0.28
				f = lerpf(690.0, 1240.0, 0.5 - 0.5 * cos(phase * TAU))
				f2 = f * 1.42
	if f <= 0.0:
		return 0.0
	_ph = fposmod(_ph + f * dt, 1.0)
	_ph2 = fposmod(_ph2 + f2 * dt, 1.0)
	return _signal_wave(_ph, _ph2) * 0.52
