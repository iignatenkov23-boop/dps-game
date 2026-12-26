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
			"down": 0.0, "off": Vector3.ZERO, "crossing": false, "cross_t": 0.0,
			"cross_from": Vector3.ZERO, "cross_to": Vector3.ZERO, "next_c": block, "next_s": 0.0,
			"cross_cooldown": rng.randf_range(12.0, 35.0)})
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


func _crossing_clear(at: Vector3) -> bool:
	var patrol_delta: Vector3 = at - main.car.position
	var patrol_forward: Vector3 = main.forward()
	var patrol_lateral := absf(patrol_delta.dot(Vector3(patrol_forward.z, 0, -patrol_forward.x)))
	var patrol_ahead := patrol_delta.dot(patrol_forward)
	if patrol_ahead > -3.0 and patrol_ahead < 26.0 and patrol_lateral < 4.2 and absf(main.speed) > 1.0:
		return false
	for c in main.traffic.cars:
		if c.mode == "crashed" or c.speed < 1.0:
			continue
		var delta: Vector3 = at - c.node.position
		var ahead: float = delta.dot(c.dir)
		var lateral := absf(delta.dot(main.traffic.right_of(c.dir)))
		if ahead > -2.0 and ahead < 28.0 and lateral < 4.0:
			return false
	return true


func _begin_crossing(p: Dictionary, side: int, at: Vector3) -> bool:
	var next_c: Vector3 = p.c
	var next_s := 0.0
	var direction := Vector3.ZERO
	var side_len := HALF * 2.0
	match side:
		0:
			direction = Vector3(0, 0, -1)
			next_c.z -= 80.0
			next_s = side_len * 2.0 + HALF - at.x + p.c.x
		1:
			direction = Vector3.RIGHT
			next_c.x += 80.0
			next_s = side_len * 3.0 + HALF - (at.z - p.c.z)
		2:
			direction = Vector3(0, 0, 1)
			next_c.z += 80.0
			next_s = at.x - p.c.x + HALF
		3:
			direction = Vector3.LEFT
			next_c.x -= 80.0
			next_s = side_len + (at.z - p.c.z) + HALF
	if absf(next_c.x) > main.world.EDGE - 40.0 or absf(next_c.z) > main.world.EDGE - 40.0:
		return false
	var destination := at + direction * (80.0 - HALF * 2.0)
	var midpoint := (at + destination) * 0.5
	if not _crossing_clear(midpoint):
		return false
	p.cross_from = at
	p.cross_to = destination
	p.cross_t = 0.0
	p.next_c = next_c
	p.next_s = fposmod(next_s, side_len * 4.0)
	p.crossing = true
	return true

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
		# Пешеходы уступают дорогу патрулю со включённым спецсигналом.
		var signal_near: bool = (main.siren.tone != "" or main.siren.horn) and h.position.distance_to(main.me()) < 20.0
		if signal_near and not p.crossing:
			h.animate(d, 0.0)
			continue
		if p.crossing:
			p.cross_t += d
			var cross_k := clampf(p.cross_t / 5.2, 0.0, 1.0)
			var cross_spot: Vector3 = p.cross_from.lerp(p.cross_to, cross_k)
			var cross_dir: Vector3 = p.cross_to - p.cross_from
			h.rotation.y = atan2(cross_dir.x, cross_dir.z)
			h.position = cross_spot + Vector3(0, main.world.ground_y(cross_spot), 0)
			if h.position.distance_to(main.car.position) < 1.6 and absf(main.speed) > 6.0:
				p.down = 6.0
				h.pose = "down"
				p.crossing = false
				main.on_pedestrian_hit()
			elif cross_k >= 1.0:
				p.c = p.next_c
				p.s = p.next_s
				p.crossing = false
				p.cross_cooldown = rng.randf_range(25.0, 45.0)
			h.animate(d, 1.15)
			continue
		p.s += p.v * d
		var at := _on_path(p.c, p.s)
		var ahead := _on_path(p.c, p.s + signf(p.v) * 0.5)
		var perimeter := HALF * 2.0
		var side := int(floor(fposmod(p.s, perimeter * 4.0) / perimeter))
		var side_progress := fposmod(p.s, perimeter)
		p.cross_cooldown = maxf(0.0, p.cross_cooldown - d)
		if p.cross_cooldown <= 0.0 and absf(side_progress - perimeter * 0.5) < 1.2 and rng.randf() < 0.08:
			_begin_crossing(p, side, at)
			if p.crossing:
				p.cross_t += d
				var cross_k := clampf(p.cross_t / 5.2, 0.0, 1.0)
				var cross_spot: Vector3 = p.cross_from.lerp(p.cross_to, cross_k)
				h.position = cross_spot + Vector3(0, main.world.ground_y(cross_spot), 0)
				h.rotation.y = atan2(p.cross_to.x - p.cross_from.x, p.cross_to.z - p.cross_from.z)
				h.animate(d, 1.15)
				continue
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
