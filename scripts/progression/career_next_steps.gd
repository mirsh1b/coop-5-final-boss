extends RefCounted
## Read-only, local navigation hints. Inputs are the same validated summaries used
## by the store and opening selector; none of these rows are authority or are saved.
const Catalog = preload("res://scripts/progression/boss_catalog.gd")
const School = preload("res://scripts/progression/roster_school.gd")
static var _supports: Dictionary = {}

static func suggest(view: Dictionary, levels: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not str(view.get("read_error", "")).is_empty():
		return out
	var unlocked: Array = view.unlocks
	var roster: Array[Dictionary] = []
	for hero: Dictionary in Catalog.roster(false):
		if bool(hero.starter) or unlocked.has("hero." + str(hero.id)):
			roster.append(hero)
	var goods: Array = view.catalog
	var by_id := {}
	for item: Dictionary in goods:
		by_id[str(item.id)] = item
	var opening := _opening(view, roster, by_id, levels)
	var school := _school(view, roster, goods)
	var already_suggested: Array[String] = []
	for step: Dictionary in [opening, school]:
		if step.get("action", "") == "shop":
			already_suggested.append(str(step.target))
	var shop := _shop(view, roster, goods, already_suggested)
	if opening.get("status", "") == "ready": out.append(opening)
	if not shop.is_empty(): out.append(shop)
	if not opening.is_empty() and opening.status != "ready": out.append(opening)
	if not school.is_empty(): out.append(school)
	return out

static func _row(kind: String, heading: String, detail: String, action: String, target: String, status: String, current: int, maximum: int, unit: String) -> Dictionary:
	assert(maximum > 0)
	return {"kind":kind, "heading":heading, "detail":detail, "action":action, "target":target, "status":status,
		"progress":clampi(current,0,maximum), "goal":maximum, "unit":unit}

static func _earlier(a: Array[int], b: Array[int]) -> bool:
	if b.is_empty(): return true
	for i: int in range(a.size()):
		if a[i] != b[i]: return a[i] < b[i]
	return false # Catalogue order is intentional and stable for exact ties.

static func _pack_support() -> Dictionary:
	if not _supports.is_empty(): return _supports
	# Derive compatibility from real draft candidates, not flavor text or an
	# independently maintained map that could drift after the next update.
	for card: Dictionary in Catalog.upgrades():
		var id := str(card.get("unlock", ""))
		if id.is_empty(): continue
		var entry: Dictionary = _supports.get(id, {"any":false,"heroes":{}})
		var heroes: Array = card.get("characters", [])
		if heroes.is_empty(): entry.any = true
		else:
			for hero: String in heroes: entry.heroes[hero] = true
		_supports[id] = entry
	return _supports

static func _matching_hero(id: String, roster: Array[Dictionary], mastery: Dictionary) -> Dictionary:
	var compatible: Dictionary = _pack_support().get(id, {})
	var best: Dictionary = {}
	var score: Array[int] = []
	for hero: Dictionary in roster:
		if not bool(compatible.get("any",false)) and not compatible.get("heroes",{}).has(str(hero.id)): continue
		var played: Dictionary = mastery.get(str(hero.id), {})
		var weight: Array[int] = [-int(played.get("runs",0)), -int(played.get("xp",0))]
		if _earlier(weight,score): best=hero; score=weight
	return best

static func _shop(view: Dictionary, roster: Array[Dictionary], goods: Array, excluded: Array[String]) -> Dictionary:
	var best: Dictionary = {}
	var key: Array[int] = []
	var balance := int(view.crystals)
	for item: Dictionary in goods:
		if bool(item.unlocked) or not bool(item.implemented) or bool(item.get("auto_unlock",false)) or int(item.cost)<=0 or excluded.has(str(item.id)):
			continue
		var category := str(item.category)
		if category not in ["hero","draft_pack"]: continue
		var draft_pack := category=="draft_pack"
		var id := str(item.id)
		var hero: Dictionary = _matching_hero(id,roster,view.mastery) if draft_pack else {"id":str(item.target),"name":str(item.name)}
		if hero.is_empty(): continue # Don't direct the player to a book they cannot draft from with anyone they own.
		var available := bool(item.can_purchase)
		var cost := int(item.cost)
		var shortfall := maxi(0,cost-balance)
		var record: Dictionary = view.mastery.get(str(hero.id),{}) if draft_pack else {}
		var weight: Array[int] = [shortfall,-int(record.get("runs",0)),-int(record.get("xp",0)),cost]
		if not _earlier(weight,key): continue
		var detail := "Можно открыть за %d кр." % cost if available else "Не хватает %d кр. из %d." % [shortfall,cost]
		if draft_pack:
			detail += " Подходит: %s." % str(hero.name)
			if view.equipped_packs.size()>=2: detail += " Покупка останется в запасе."
		best = _row("shop",str(item.name),detail,"shop",id,"ready" if available else "earn",balance,cost,"crystals")
		best.merge({"hero":str(hero.id),"cost":cost,"shortfall":shortfall})
		key = weight
	return best

static func _opening(view: Dictionary, roster: Array[Dictionary], goods: Dictionary, levels: Dictionary) -> Dictionary:
	var unlocked: Array = view.unlocks
	var key: Array[int] = []
	var best: Dictionary = {}
	for hero: Dictionary in roster:
		var id := str(hero.id)
		var record: Dictionary = view.mastery.get(id,{})
		var used := int(record.get("runs",0))
		var xp := int(record.get("xp",0))
		var current := str(record.get("opening_style",""))
		for option: Dictionary in record.get("openings",[]):
			if str(option.id)==current: continue
			var level := int(option.level)
			var threshold := int(levels.get(level,0))
			if threshold<=0: continue
			var title := "%s · %s" % [str(hero.name),str(option.name)]
			var pack_id := str(option.requires_pack)
			var missing: bool = not pack_id.is_empty() and not unlocked.has(pack_id)
			var pack: Dictionary = goods.get(pack_id,{})
			if missing and not bool(pack.get("implemented",false)): continue
			var need := maxi(0,threshold-xp)
			var weight: Array[int] = []
			var suggestion: Dictionary = {}
			if bool(option.available):
				weight = [0 if current.is_empty() else 1,0,-used,-xp,level]
				suggestion = _row("opening",title,"Открыт стартовый приём на %s. Выбор заменит обычный приём, а не добавит второй." % str(option.key),"openings",id,"ready",1,1,"step")
			elif not str(option.basis).is_empty() and missing:
				var cost := int(pack.cost)
				var balance := int(view.crystals)
				var shortfall := maxi(0,cost-balance)
				var detail := "Для приёма осталось открыть набор «%s»: %d кр." % [str(pack.name),cost]
				if shortfall>0: detail += " Не хватает %d." % shortfall
				weight = [2,shortfall,-used,-xp,level]
				suggestion = _row("opening",title,detail,"shop",pack_id,"pack",balance,cost,"crystals")
			else:
				var track: Dictionary = view.roster_school.get(level,{})
				var wave := int(track.get("wave",0))
				var reached := int(record.get("best_wave",0))
				if not missing and bool(track.get("active",false)) and wave>0 and not School.studied(record,wave):
					weight = [3,maxi(0,wave-reached),-used,-xp,level]
					suggestion = _row("opening",title,"Школа уже пройдена. Этим боссом нужно завершить %d волн за забег." % wave,"openings",id,"practice",reached if used>0 and xp>0 else 0,wave,"waves")
				else:
					var detail := "Ещё %d опыта этим боссом до уровня %d." % [need,level]
					if missing: detail += " Также нужен набор «%s»." % str(pack.name)
					weight = [4 if not missing else 5,need,-used,-xp,level]
					suggestion = _row("opening",title,detail,"openings",id,"earn",xp,threshold,"xp")
			if not _earlier(weight,key): continue
			suggestion.merge({"hero":id,"option_id":str(option.id),"level":level})
			best = suggestion
			key = weight
	return best

static func _school(view: Dictionary, roster: Array[Dictionary], goods: Array) -> Dictionary:
	for level: int in [10,25]:
		var track: Dictionary = view.roster_school.get(level,{})
		if track.is_empty() or bool(track.active): continue
		var title := "Школа совета · %s" % str(track.title)
		var xp_goal := int(track.xp_goal)
		var wave := int(track.wave)
		var cap := int(track.per_hero)
		var heroes_goal := int(track.heroes_goal)
		var required_owned := maxi(heroes_goal,ceili(float(xp_goal)/float(cap)))
		var hero_count := int(track.heroes)
		var xp_left := maxi(0,xp_goal-int(track.xp))
		var prefixes := "%d/%d разных боссов · %d опыта осталось. " % [mini(hero_count,heroes_goal),heroes_goal,xp_left]
		var advice: Dictionary = {}
		if roster.size()<required_owned:
			var candidate: Dictionary = {}
			for item: Dictionary in goods:
				if item.category=="hero" and bool(item.implemented) and not bool(item.unlocked) and (candidate.is_empty() or int(item.cost)<int(candidate.cost)):
					candidate = item
			var target := str(candidate.get("id",""))
			if target.is_empty(): continue
			var detail := "%sОткройте ещё боссов: %d." % [prefixes,required_owned-roster.size()]
			advice = _row("school",title,detail,"shop",target,"roster",roster.size(),required_owned,"heroes")
		else:
			var best: Dictionary = {}
			var score: Array[int] = []
			var must_train_new := hero_count<heroes_goal
			var studies := false
			for hero: Dictionary in roster:
				var record: Dictionary = view.mastery.get(str(hero.id),{})
				var studied := School.studied(record,wave)
				var headroom := cap-mini(cap,int(record.get("xp",0))) if studied else cap
				if headroom<=0 or (studied and must_train_new): continue
				var key: Array[int] = [0 if studied else 1,-mini(headroom,xp_left),-mini(int(record.get("best_wave",0)),wave),-int(record.get("runs",0))]
				if _earlier(key,score): best=hero; score=key; studies=studied
			if best.is_empty(): continue
			var name := str(best.name)
			var detail := "%sБосс: %s. %s" % [prefixes,name,"Опыт этого босса ещё засчитывается." if studies else "Завершите %d волн за забег." % wave]
			advice = _row("school",title,detail,"openings",str(best.id),"practice",int(track.xp),xp_goal,"xp")
		advice.merge({"level":level,"wave":wave,"heroes_missing":maxi(0,heroes_goal-hero_count),"xp_shortfall":xp_left})
		return advice
	return {}
