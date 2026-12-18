extends SceneTree
## Isolated real profile store and native controls; producing a quote never
## writes. Old quotes, duplicate callbacks, missing room and active writer are safe.
const Shop = preload("res://ui/lobby_pack_purchase.gd")
const Profile = preload("res://scripts/progression/profile_store.gd")
const EMBER := "draft.ember_ledger"
const BONE := "draft.bone_registry"
const BOTH := "draft.half_throne"
var allowed := true
var callbacks: Array[Dictionary] = []
var checks := 0
var errors: Array[String] = []
var f: String
var profile: Profile
var holder: VBoxContainer

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok: errors.append(why)

func _pay(store: Profile, id: String, waves:=15) -> Dictionary:
	return store.award_run({"run_id":id,"boss":"vulkan","waves_cleared":waves,"mode":"quick","difficulty":2,"outcome":"win" if waves==15 else "defeat"})

func _attach() -> VBoxContainer:
	return Shop.attach(holder,profile,profile.summary(),func() -> bool: return allowed,func(receipt: Dictionary) -> void: callbacks.append(receipt))

func _pick(pane: Node, id: String) -> bool:
	var menu: OptionButton = pane.get_node("PackPicker")
	for ix: int in range(1,menu.item_count):
		if menu.get_item_metadata(ix) == id:
			menu.select(ix)
			menu.item_selected.emit(ix)
			return true
	return false

func _run() -> void:
	var folder := "user://qa-room-pack-buy-" + Crypto.new().generate_random_bytes(6).hex_encode()
	f = folder.path_join("career.json")
	profile = Profile.new(f)
	holder = VBoxContainer.new()
	root.add_child(holder)
	profile.load_from_disk()
	check(_attach() == null and not FileAccess.file_exists(f),"no offer from an empty wallet or write on read")
	check(_pay(profile,"earned-first").ok and profile.summary().crystals==39,"first actual profile receipt earns the budget")
	var pane: VBoxContainer = _attach()
	if pane == null: push_error("no affordable packs after first receipt"); quit(1); return
	var picker: OptionButton = pane.get_node("PackPicker")
	var cancel: Button = pane.get_node("Quote/Actions/Cancel")
	var buy: Button = pane.get_node("Quote/Actions/Confirm")
	var caption: Label = pane.get_node("Quote/Caption")
	var note: Label = pane.get_node("Feedback")
	var clean := FileAccess.get_file_as_string(f)
	var ids: Array = []
	for ix: int in range(1,picker.item_count): ids.append(picker.get_item_metadata(ix))
	check(ids.size()==4 and ids.has(EMBER) and not ids.has("hero.gromm") and not ids.has("difficulty.nightmare"),"only affordable unowned packs reach the purchase menu")
	check(_pick(pane,EMBER) and pane.get_node("Quote").visible and caption.text.contains("22 из 39") and caption.text.contains("Останется 17"),"quote contains exact debit and personal balance after")
	check(cancel.has_focus() and callbacks.is_empty() and FileAccess.get_file_as_string(f)==clean,"default focus is Cancel; a quote hasn't written anything")
	cancel.pressed.emit()
	check(not pane.get_node("Quote").visible and FileAccess.get_file_as_string(f)==clean,"cancel produces no write")
	_pick(pane,EMBER)
	allowed=false
	buy.pressed.emit()
	check(not pane.get_node("Quote").visible and FileAccess.get_file_as_string(f)==clean,"readiness/room no longer eligible blocks stale confirm")
	allowed=true
	_pick(pane,EMBER)
	var other := Profile.new(f)
	check(_pay(other,"one-more-wave",1).ok and other.summary().crystals==41,"a simultaneous legitimate transaction updates the same file")
	var newer := FileAccess.get_file_as_string(f)
	buy.pressed.emit()
	check(note.visible and note.text.contains("Баланс изменился") and FileAccess.get_file_as_string(f)==newer and callbacks.is_empty(),"stale but still affordable quote cannot debit")
	check(_pick(pane,EMBER) and caption.text.contains("22 из 41"),"fresh quote describes the current wallet")
	var lock_dir := ProjectSettings.globalize_path(f)+".lock"
	check(DirAccess.make_dir_absolute(lock_dir)==OK,"temporary writer lock exists")
	buy.pressed.emit()
	check(note.visible and note.text.contains("Профиль занят") and FileAccess.get_file_as_string(f)==newer and callbacks.is_empty(),"busy writer isn't mistaken for a full loadout or wallet change")
	DirAccess.remove_absolute(lock_dir)
	_pick(pane,EMBER)
	buy.pressed.emit()
	check(callbacks.size()==1 and callbacks[0].equipped and profile.summary().crystals==19 and profile.draft_unlocks()==[EMBER],"one confirmed debit and exactly one auto-equipped first pack")
	var banked := FileAccess.get_file_as_string(f)
	buy.pressed.emit()
	check(callbacks.size()==1 and FileAccess.get_file_as_string(f)==banked and not picker.visible,"repeated old confirm no-ops; unaffordable remaining items hidden")
	holder.remove_child(pane); pane.queue_free()
	check(_pay(profile,"second-clear").ok and profile.purchase(BONE).ok and _pay(profile,"third-clear").ok,"two owned/equipped, crystal funds for third")
	var full: Array = profile.draft_unlocks()
	pane = _attach()
	check(pane != null and _pick(pane,BOTH) and pane.get_node("Quote/Caption").text.contains("останется в запасе"),"full-slot consequence explicit before spending")
	pane.get_node("Quote/Actions/Confirm").pressed.emit()
	check(callbacks.size()==2 and not callbacks[1].equipped and profile.draft_unlocks()==full and profile.is_unlocked(BOTH),"third pack in reserve; never silently evicts an active card pool")
	var reload := Profile.new(f)
	reload.load_from_disk()
	check(reload.is_unlocked(BOTH) and reload.draft_unlocks()==full and reload.summary().crystals==37,"actual permanent save agrees after reopening")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	if errors.is_empty(): print("LOBBY PACK PURCHASE PASS: %d checks; zero-owned first win, price and default Cancel, denied room, stale-but-affordable, busy writer, clean reload, exactly-once and full reserve." % checks)
	else:
		for reason: String in errors: push_error(reason)
	quit(0 if errors.is_empty() else 1)
