extends SceneTree
## Player-facing exact-pack menu test. No shop confirms and no model fields are
## patched: navigation starts from two actual earned local ProfileStore receipts.
const Profile = preload("res://scripts/progression/profile_store.gd")
const ANCHOR := &"menu_anchor"
var viewport: SubViewport
var menu: Variant
var checks := 0
var failures: Array[String] = []
var changes := 0

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, why: String) -> bool:
	checks+=1
	if not ok: failures.append(why)
	return ok

func _frames() -> void:
	for _i: int in range(7): await process_frame

func _control(anchor: String) -> Control:
	for widget: Node in menu.find_children("*","Control",true,false):
		if widget.is_visible_in_tree() and str(widget.get_meta(ANCHOR,""))==anchor:
			return widget as Control
	return null

func _focused(anchor: String) -> bool:
	var current := viewport.gui_get_focus_owner()
	return is_instance_valid(current) and str(current.get_meta(ANCHOR,""))==anchor

func _key(k: Key) -> void:
	for down: bool in [true,false]:
		var input := InputEventKey.new()
		input.keycode=k; input.physical_keycode=k; input.pressed=down
		viewport.push_input(input,true)
	await _frames()

func _mouse(widget: Control) -> void:
	menu._scroller.ensure_control_visible(widget)
	await _frames()
	var point := widget.get_global_rect().get_center()
	var movement := InputEventMouseMotion.new()
	movement.position=point; movement.global_position=point
	viewport.push_input(movement,true)
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT; event.position=point; event.global_position=point; event.pressed=down
		viewport.push_input(event,true)
		await _frames()

func _mount(size: Vector2i, profile: Profile) -> void:
	viewport=SubViewport.new(); viewport.size=size;root.add_child(viewport)
	menu=(load("res://ui/main_menu.tscn") as PackedScene).instantiate()
	menu.bind_profile(profile)
	viewport.add_child(menu)
	await _frames()

func _career() -> bool:
	var action:=_control("page:profile")
	if not check(is_instance_valid(action),"home offers the real career launcher"):return false
	await _mouse(action)
	return check(menu._page=="profile","genuine menu route leads to the career hub")

func _journey(size: Vector2i, profile: Profile) -> void:
	await _mount(size,profile)
	if not await _career():return
	var view:=profile.summary()
	var rows: Array=view.next_steps
	var section: Node=menu.find_child("NextCareerSteps",true,false)
	if not check(is_instance_valid(section) and rows.size() in [2,3],"real local rows render once, no placeholder loading band"):return
	var used:=0
	for i: int in range(rows.size()):
		var row: Dictionary=rows[i]
		var anchor: String="goal:%d"%i
		var button:=_control(anchor) as Button
		if not check(is_instance_valid(button) and button.text=="Смотреть" and button.accessibility_name.contains(str(row.heading)),"each goal has a labelled native route, not a clickable Purchase"):
			continue
		var labels:=section.find_children("*","Label",true,false)
		check(labels.any(func(label: Label)->bool: return label.text==row.heading) and labels.any(func(label: Label)->bool: return label.text==row.detail),"exact authoritative local heading and detail rendered")
		if row.kind not in ["opening","shop"]: continue
		if row.action=="openings":
			button.grab_focus(); await _key(KEY_ENTER)
			var hero:=_control("opening:hero") as OptionButton
			check(menu._page=="openings" and is_instance_valid(hero) and str(hero.get_selected_metadata())==row.target and _focused("opening:hero"),"physical keyboard opens the real exact hero picker without selecting an opening")
		else:
			await _mouse(button)
			var category:=_control("shop:filter") as OptionButton
			var target: Variant=(view.catalog as Array).filter(func(x: Dictionary)->bool: return x.id==row.target).front()
			check(menu._page=="shop" and is_instance_valid(category) and str(category.get_selected_metadata())==target.category and _focused("shop:item:"+str(row.target)),"pointer opens the exact read-only visible item in the proper category, not a purchase confirmation")
		await _key(KEY_ESCAPE)
		check(menu._page=="profile" and _focused(anchor),"physical Escape restores the original goal focus and leaves the career hub intact")
		section=menu.find_child("NextCareerSteps",true,false)
		used+=1
	check(used==2,"both goal action routes exercised in the actual viewport %s"%[size])
	viewport.queue_free(); await _frames()

func _run() -> void:
	var dir: String="user://career-goal-ui-"+Crypto.new().generate_random_bytes(6).hex_encode()
	var path: String=dir.path_join("profile.json")
	var profile:=Profile.new(path)
	for i: int in range(2):
		var result:=profile.award_run({"run_id":"goal-ui-%d"%i,"boss":"mortis","mode":"quick","difficulty":2,"waves_cleared":15,"outcome":"win"})
		check(result.ok,"actual accepted career receipt for menu fixture")
	var before:=FileAccess.get_sha256(path)
	profile.changed.connect(func(_value: Dictionary)->void: changes+=1)
	await _journey(Vector2i(680,440),profile)
	await _journey(Vector2i(1280,720),profile)
	check(before==FileAccess.get_sha256(path) and profile.summary().crystals==78 and profile.opening_styles().is_empty() and changes==0,"four real navigation actions changed no receipt, balance, purchase or starting move")
	var copy:=FileAccess.open(dir.path_join("future.json"),FileAccess.WRITE)
	var raw: String="{\"version\":700,\"crystals\":260}"
	copy.store_string(raw);copy.close()
	var future:=Profile.new(dir.path_join("future.json"))
	await _mount(Vector2i(680,440),future)
	if await _career():
		check(menu.find_child("NextCareerSteps",true,false)==null and FileAccess.get_file_as_string(dir.path_join("future.json"))==raw,"removed stale career hints when native profile screen sees unsupported future bytes")
	viewport.queue_free(); await _frames()
	for file: String in [path,dir.path_join("future.json"),dir]: DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	for problem: String in failures: push_error(problem)
	if failures.is_empty(): print("CAREER GOAL NAVIGATION PASS: %d native checks, real keyboard/pointer, compact and full size, safe Escape focus and byte-identical profile."%checks)
	quit(int(not failures.is_empty()))
