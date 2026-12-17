extends RefCounted
## Puzzle-like attack geometry sampled at wind-up start, never tracked through the hit.
const WORLD_EDGE := 30.1


static func ground(point: Vector3) -> Vector3:
	var flat := Vector2(point.x, point.z).limit_length(WORLD_EDGE)
	return Vector3(flat.x, 0, flat.y)


static func direction(origin: Vector3, aim: Vector3) -> Vector3:
	var diff := Vector3(aim.x - origin.x, 0, aim.z - origin.z)
	return diff.normalized() if diff.length_squared() > 0.0001 else Vector3.FORWARD


static func make(skill: String, origin: Vector3, target: Vector3, step: int, phase: int, slot: int, base_windup: float, base_damage: float, reach: float, support: bool = false) -> Dictionary:
	var forward := direction(origin, target)
	var output := {
		"shape": "arc", "origin": ground(origin), "pos": ground(origin), "forward": forward,
		"end": ground(origin + forward * reach), "radius": reach + 0.28, "angle": 1.02,
		"width": 0.53, "duration": base_windup, "damage": base_damage, "status": "",
		"flavor": skill, "support": false, "terrain": false, "charge": false,
	}
	match skill:
		"bolt":
			_line(output, origin, forward, reach + 1.8, 0.48)
		"fire", "ice", "gear", "lob":
			var size: float = {"fire": 2.55, "ice": 2.69, "gear": 2.12, "lob": 3.50}[skill]
			_circle(output, target, size)
			if skill == "ice":
				output["status"] = "ice"
			if skill == "lob":
				output["terrain"] = true
		"heal", "rally":
			if support:
				_circle(output, target, 2.50 if skill == "heal" else 4.68)
				output["support"] = true
			else:
				_line(output, origin, forward, minf(12.3, reach + 1.7), 0.55)
		"charge":
			_line(output, origin, forward, minf(12.5, origin.distance_to(target) + 2.9), 1.20)
			output["charge"] = true
		"impact":
			_circle(output, origin + forward * 1.10, 3.45)
			output["terrain"] = true
		"tether":
			_line(output, origin, forward, reach + 1.8, 0.80)
			output["status"] = "slow"
		"blink":
			_circle(output, target, 2.0)
			output["charge"] = true
			output["end"] = ground(target - forward * 1.0)
		"captain":
			if step % 2 == 0:
				_line(output, origin, forward, 8.2, 1.37)
				output["charge"] = true
			else:
				output["radius"] = 4.30
				output["angle"] = 1.20
			if phase >= 2:
				output["duration"] = maxf(0.86, base_windup - 0.13)
				output["damage"] = base_damage * 1.14
		"elements":
			match step % 4:
				0:
					_circle(output, target, 3.2)
					output["flavor"] = "fire"
				1:
					_circle(output, target, 3.6)
					output["flavor"] = "ice"
					output["status"] = "ice"
				2:
					_line(output, origin, forward, 16.1, 1.22)
					output["flavor"] = "storm"
				3:
					_circle(output, origin, 5.9)
					output["flavor"] = "wind"
					output["status"] = "slow"
		"twins":
			if posmod(step + slot, 2) == 0:
				_line(output, origin, forward, 12.7, 1.10)
			else:
				_circle(output, target, 2.92)
			output["flavor"] = "sun" if slot == 0 else "moon"
			if slot == 1:
				output["status"] = "ice"
		"paladin":
			if step % 3 == 0 and support:
				_circle(output, origin, 6.1)
				output["support"] = true
				output["flavor"] = "sanctuary"
			elif step % 2 == 0:
				_line(output, origin, forward, 11.4, 1.62)
			else:
				_circle(output, target, 3.75)
		"sky":
			if step % 2 == 0:
				_circle(output, target, 4.3)
				output["flavor"] = "airship"
			else:
				_line(output, origin, forward, 17.0, 1.65)
				output["flavor"] = "storm"
			output["terrain"] = true
		"king":
			var mode: int = step % (2 if phase == 1 else 3)
			if mode == 0:
				_circle(output, target, 3.70 + float(phase) * 0.55)
			elif mode == 1:
				_line(output, origin, forward, 16.0 + float(phase), 1.45 + float(phase) * 0.26)
			else:
				_circle(output, origin, 6.6 + float(phase) * 0.52)
			output["terrain"] = phase >= 2
			output["damage"] = base_damage * (1.0 + float(phase - 1) * 0.115)
		"general":
			match slot:
				1:
					_line(output, origin, forward, 10.4, 1.29)
				2:
					_circle(output, target, 2.82)
					output["flavor"] = "fire"
				3:
					_circle(output, target, 3.08)
					output["flavor"] = "ice"
					output["status"] = "ice"
				_:
					if support and step % 3 == 0:
						_circle(output, origin, 5.0)
						output["flavor"] = "sanctuary"
						output["support"] = true
					else:
						_line(output, origin, forward, 10.9, 1.14)
	return output


static func construction(origin: Vector3, marker: Vector3) -> Dictionary:
	# The engineering action is safe to stand near; the finished device then
	# acquires targets with its own ordinary, red bolt windups.
	return {"shape": "circle", "origin": ground(origin), "pos": marker, "end": marker,
		"forward": direction(origin, marker), "radius": 0.90, "angle": PI, "width": 0.52,
		"duration": 1.28, "damage": 0.0, "status": "", "flavor": "gear_build",
		"support": true, "terrain": false, "charge": false}


static func _circle(out: Dictionary, center: Vector3, radius: float) -> void:
	out["shape"] = "circle"
	out["pos"] = ground(center)
	out["radius"] = radius
	out["end"] = out["pos"]


static func _line(out: Dictionary, origin: Vector3, aim: Vector3, length: float, half_width: float) -> void:
	out["shape"] = "line"
	out["pos"] = ground(origin)
	out["end"] = ground(origin + aim * length)
	out["width"] = half_width
	out["radius"] = half_width


static func contains(intent: Dictionary, point: Vector3, extra: float = 0.36) -> bool:
	var p := Vector3(point.x, 0, point.z)
	var center: Vector3 = intent["pos"]
	match str(intent["shape"]):
		"circle":
			return center.distance_squared_to(p) <= pow(float(intent["radius"]) + extra, 2.0)
		"line":
			var end: Vector3 = intent["end"]
			var v: Vector3 = end - center
			var along: float = clampf((p - center).dot(v) / maxf(0.001, v.length_squared()), 0, 1)
			return (center + v * along).distance_squared_to(p) <= pow(float(intent["width"]) + extra, 2.0)
		"arc":
			if center.distance_squared_to(p) <= extra * extra:
				return true
			var f: Vector3 = intent["forward"]
			return center.distance_squared_to(p) <= pow(float(intent["radius"]) + extra, 2.0) and f.dot((p - center).normalized()) >= cos(float(intent["angle"]))
	return false
