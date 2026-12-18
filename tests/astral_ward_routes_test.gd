extends SceneTree
## Real units chasing a co-op player camped directly behind the new side-market
## gates. Separately exercises both approach directions, both steering parities,
## two geometries and the restored, cleared version of each same street.
const MAP := preload("res://arena/astral_borough.tscn")
const ENEMY := preload("res://enemies/enemy_agent.gd")
var rows: Array[Dictionary] = []
var failed := 0
var checks := 0
var worst := 0

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	await _round(false)
	await _round(true)
	await _open_mid_detour()
	print("Street pursuit: %d/%d real actors reached attack range of a player directly across both shutter districts; slowest %.2fs."%[checks-failed,checks,float(worst)/60.0])
	quit(0 if failed==0 else 1)

func _round(opened: bool) -> void:
	rows.clear()
	var realm: Variant = MAP.instantiate()
	root.add_child(realm)
	await physics_frame
	await physics_frame
	if opened:
		for i in [1,2]:
			var p: Node3D = realm.get_node("Breakables/Prop%d"%i)
			realm.damage_at(p.global_position,.5,200)
		await physics_frame
		await physics_frame
	for number: int in [1,2]:
		var gate: Node3D = realm.get_node("CoveredMarket/Ward%d"%number)
		for approach: int in [-1,1]:
			var dir := gate.global_basis.z * approach
			for kind: String in ["swordsman","archer","golem"]:
				for parity in 2:
					var holder := Node3D.new()
					realm.add_child(holder)
					var key := rows.size()
					var actor := ENEMY.new()
					var target := gate.global_position - dir*4.75 + gate.global_basis.x*(.13 if parity%2==0 else -.13)
					var origin := gate.global_position + dir*4.75
					actor.configure({"id":4000+key,"kind":kind,"pos":origin},
						func() -> Array: return [{"id":0,"position":target,"hp":300.0,"max_hp":300.0}], Callable())
					actor.enemy_event.connect(func(event: Dictionary) -> void:
						if event.get("type", "")=="attack_warning": rows[key].done=true)
					rows.append({"actor":actor,"done":false,"gate":number,"kind":kind,"approach":approach,"parity":parity,"local_gate":gate,"max_x":0.0})
					holder.add_child(actor)
	var completed:=0
	var elapsed:=0
	for frame in 900:
		await physics_frame
		completed=0;elapsed=frame+1
		for row in rows:
			var local:Vector3 = row.local_gate.to_local(row.actor.global_position)
			row.max_x = maxf(row.max_x,absf(local.x))
			if row.done: completed+=1
			else: row.actor.step_host(1.0/60.0)
		if completed==rows.size(): break
	for row in rows:
		checks+=1
		var crossed_wrong: bool = str(row.kind)=="swordsman" and ((not opened and float(row.max_x)<3.35) or (opened and float(row.max_x)>.95))
		if not row.done or crossed_wrong or bool(row.local_gate.get("opened")) != opened:
			failed+=1
			push_error("STREET ROUTE opening=%s gate=%s side=%s %s parity=%s location=%s"%[opened,row.gate,row.approach,row.kind,row.parity,row.actor.global_position])
	worst=maxi(worst,elapsed)
	print("STREET ROUTES opened=%s %d/%d %.2fs"%[opened,completed,rows.size(),float(elapsed)/60])
	root.remove_child(realm)
	realm.queue_free()
	await process_frame

func _open_mid_detour() -> void:
	var realm: Variant = MAP.instantiate()
	root.add_child(realm)
	await physics_frame
	await physics_frame
	var gate: Node3D = realm.get_node("CoveredMarket/Ward1")
	var lamp: Node3D = realm.get_node("Breakables/Prop1")
	var axis := gate.global_basis.z
	var goal := gate.global_position - axis*4.70
	var attacker := ENEMY.new()
	attacker.configure({"id":4908,"kind":"swordsman","pos":gate.global_position+axis*4.4},
		func() -> Array: return [{"id":0,"position":goal,"hp":300.0,"max_hp":300.0}], Callable())
	var report := {"warning":false}
	attacker.enemy_event.connect(func(e: Dictionary) -> void:
		if e.get("type", "")=="attack_warning": report.warning=true)
	realm.add_child(attacker)
	var entered := false
	for n in 180:
		await physics_frame
		attacker.step_host(1.0/60.0)
		if not (attacker.get("_walkaround") as PackedVector3Array).is_empty(): entered=true;break
	realm.damage_at(lamp.global_position,.5,200)
	await physics_frame
	await physics_frame
	var lateral := 0.0
	for n in 240:
		await physics_frame
		attacker.step_host(1.0/60.0)
		lateral=maxf(lateral,absf(gate.to_local(attacker.global_position).x))
		if report.warning: break
	checks+=1
	if not entered or not report.warning or lateral>.95 or not bool(gate.get("opened")):
		failed+=1;push_error("opening an active street must cancel a pending bypass before the pursuer skirts a nonexistent wall")
	print("STREET MID-OPEN entered=",entered," warning=",report.warning," maximum sideways excursion=",lateral)
	root.remove_child(realm)
	realm.queue_free()
	await process_frame
