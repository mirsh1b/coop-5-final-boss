## Real Godot GLTFDocument import and sampled animation check for the Citadel models.
extends SceneTree

const MODELS := {"general":1.08,"dragon_slayer":1.29,"twins":1.05,"twins_moon":1.05, "banner": 0.91, "engineer": 1.12, "swordsman": 0.64, "shieldbearer": 0.78, "archer": 0.91, "captain": 1.10, "king": 1.42, "archmage": 1.22, "paladin": 1.25, "golem": 1.14, "frost_mage": 1.09, "fire_mage": 1.12, "healer": 1.08}
const CLIPS := [&"idle", &"walk", &"run", &"attack_1", &"cast", &"hurt", &"death"]

func _initialize() -> void:
	call_deferred("_check")

func _find(n: Node, type: String) -> Node:
	if n.is_class(type):
		return n
	for c in n.get_children():
		var hit := _find(c, type)
		if hit != null:
			return hit
	return null

func _sample(p: AnimationPlayer, s: Skeleton3D, bone: int, t: float) -> Vector3:
	p.seek(t, true)
	s.force_update_all_bone_transforms()
	return s.get_bone_global_pose(bone).origin

func _stance(p: AnimationPlayer, s: Skeleton3D, n: int, clip: StringName) -> Vector2:
	p.play(clip)
	var d := p.get_animation(clip).length
	var prev := _sample(p,s,n,d*.12)
	var min_y := prev.y
	var max_y := prev.y
	var start := prev.z
	for i in range(1,7):
		prev = _sample(p,s,n,d*(.12+.19*float(i)/6.))
		min_y = minf(min_y,prev.y)
		max_y = maxf(max_y,prev.y)
	return Vector2((start-prev.z)/(.19*d),max_y-min_y)

func _check() -> void:
	var models: Array = Array(OS.get_cmdline_user_args())
	if models.is_empty():
		models=MODELS.keys()
	var failed := false
	for model in models:
		var path := "res://assets/models/enemies/%s.glb" % model
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path,state) != OK:
			printerr("LEGION rejected ",path)
			failed=true
			continue
		var actor := doc.generate_scene(state)
		root.add_child(actor)
		var skeleton := _find(actor,"Skeleton3D") as Skeleton3D
		var player := _find(actor,"AnimationPlayer") as AnimationPlayer
		if skeleton==null or player==null or skeleton.get_bone_count()!=(27 if model=="general" else 25 if model in ["dragon_slayer","banner"] else 23):
			printerr("LEGION bad skin/player ",model)
			failed=true
			actor.free()
			continue
		for clip in CLIPS:
			if not player.has_animation(clip):
				printerr("LEGION missing ",model," ",clip)
				failed=true
		var extra := 1 if model in ["twins","twins_moon"] else 0
		if model=="general":
			extra = 7
			for kit_clip: StringName in [&"cast_censer",&"cast_prism",&"cast_standard",&"cast_command",&"ready_censer",&"ready_prism",&"ready_standard"]:
				if not player.has_animation(kit_clip):
					failed = true
		if model=="dragon_slayer":
			extra = 4
			for specialized: StringName in [&"cast_crosswind",&"cast_downbeat",&"open_single",&"open_double"]:
				if not player.has_animation(specialized):
					failed = true
		if player.get_animation_list().size()!=CLIPS.size()+extra or (extra==1 and not player.has_animation(&"kneel")):
			failed=true
		var foot := skeleton.find_bone("Foot.L")
		var hand := skeleton.find_bone("Hand.L" if model=="archer" else "Hand.R")
		var origin := skeleton.find_bone("Root")
		var w := _stance(player,skeleton,foot,&"walk")
		var r := _stance(player,skeleton,foot,&"run")
		player.play(&"cast")
		var rest := _sample(player,skeleton,hand,0.0)
		var hit := _sample(player,skeleton,hand,float(MODELS[model]))
		var world_root := _sample(player,skeleton,origin,float(MODELS[model]))
		print("LEGION-GODOT %s walk=%s run=%s release-delta=%.3f root-drift=%.4f" % [
			model,w,r,rest.distance_to(hit),world_root.length()])
		if w.x<1.1 or r.x<2.4 or w.y>.05 or r.y>.05 or rest.distance_to(hit)<.14 or world_root.length()>.0001:
			failed=true
		actor.free()
	quit(int(failed))
