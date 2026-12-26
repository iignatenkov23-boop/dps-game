extends Node3D
# Пешеходы ходят по тротуарам вокруг кварталов и отскакивают от машины.

const Human := preload("res://scripts/human.gd")
const HALF := 29.3
const COUNT := 28

var main: Node
var list: Array = []
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 99
	var shirts := [Color(0.5, 0.08, 0.08), Color(0.08, 0.2, 0.4), Color(0.55, 0.52, 0.45), Color(0.1, 0.1, 0.11),
		Color(0.12, 0.3, 0.18), Color(0.7, 0.45, 0.1), Color(0.4, 0.4, 0.45), Color(0.75, 0.75, 0.73)]
	for i in COUNT:
		var h := Human.new()
		add_child(h)
		h.build(shirts[i % shirts.size()], shirts[(i + 3) % shirts.size()].darkened(0.55), false,
			Color(0.08, 0.05, 0.03).lightened(rng.randf() * 0.25))
		h.scale = Vector3.ONE * rng.randf_range(0.92, 1.05)
		var block := Vector3((rng.randi_range(-3, 2) + 0.5) * 80.0, 0, (rng.randi_range(-2, 1) + 0.5) * 80.0)
		if i < 8:
			block = Vector3(40.0 if i % 2 == 0 else -40.0, 0, 40.0 if i % 4 < 2 else -40.0)
		list.append({"n": h, "c": block, "s": rng.randf() * HALF * 8.0, "v": rng.randf_range(1.0, 1.5) * (1 if i % 2 == 0 else -1),
			"down": 0.0, "off": Vector3.ZERO})
	step(0.0)

func _on_path(c: Vector3, s: float) -> Vector3:
	var side := HALF * 2.0
	s = fposmod(s, side * 4.0)
	var k := int(s / side)
	var t := s - k * side - HALF
	match k:
		0: return c + Vector3(t, 0, -HALF)
		1: return c + Vector3(HALF, 0, t)
		2: return c + Vector3(-t, 0, HALF)
	return c + Vector3(-HALF, 0, -t)

func step(d: float) -> void:
	for p in list:
		var h: Node3D = p.n
		var near: bool = main.car == null or h.position.distance_squared_to(main.me()) < 4900.0 or d == 0.0
		if p.down > 0.0:
			p.down -= d
			if p.down <= 0.0:
				h.pose = ""
			h.animate(d, 0.0)
			continue
		p.s += p.v * d
		var at := _on_path(p.c, p.s)
		var ahead := _on_path(p.c, p.s + signf(p.v) * 0.5)
		var off: Vector3 = p.off
		if main.car != null:
			var r: Vector3 = at + off - main.car.position
			r.y = 0.0
			if absf(main.speed) > 2.0 and r.length() < 5.0:
				if r.length() < 1.6 and absf(main.speed) > 6.0:
					p.down = 6.0
					h.pose = "down"
					main.on_pedestrian_hit()
				else:
					off += r.normalized() * d * 5.0
			else:
				off = off.move_toward(Vector3.ZERO, d * 0.8)
		p.off = off.limit_length(3.0)
		var look := ahead - at
		h.rotation.y = atan2(look.x, look.z)
		var spot: Vector3 = at + p.off
		h.position = spot + Vector3(0, main.world.ground_y(spot), 0)
		if near:
			h.animate(d, absf(p.v))
