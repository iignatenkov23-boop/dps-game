extends Node
var rpm := 0.0      # 0..1
var load_k := 0.0
var _pb: AudioStreamGeneratorPlayback
var _a := 0.0
var _b := 0.0
var _lp := 0.0

func _ready() -> void:
	var g := AudioStreamGenerator.new()
	g.mix_rate = 22050.0
	g.buffer_length = 0.1
	var p := AudioStreamPlayer.new()
	p.stream = g
	p.volume_db = -14.0
	add_child(p)
	p.play()
	_pb = p.get_stream_playback()

func _process(_d: float) -> void:
	var f := 32.0 + rpm * 120.0
	for i in _pb.get_frames_available():
		_a = fmod(_a + f / 22050.0, 1.0)
		_b = fmod(_b + f * 0.5 / 22050.0, 1.0)
		var s := (_a * 2.0 - 1.0) * 0.4 + sin(_b * TAU) * 0.5 + randf_range(-0.2, 0.2) * load_k
		_lp += (s - _lp) * (0.12 + rpm * 0.25)
		var v := _lp * (0.55 + load_k * 0.45)
		_pb.push_frame(Vector2(v, v))
