extends RefCounted
## Entry-point fallback when developing combat independently of the content pack.

const SLOTS: Array[String] = ["primary", "special", "q", "e", "ultimate", "dash"]
const HEROES := {
	"vulkan": {"name": "Вулкан", "max_hp": 335.0, "move_speed": 8.1, "physical_radius": 0.90, "height": 4.8, "element": "fire", "color": Color("#ff8036")},
	"mortis": {"name": "Мортис", "max_hp": 270.0, "move_speed": 8.5, "physical_radius": 0.75, "height": 4.85, "element": "bone", "color": Color("#6fffc1")},
	"gromm": {"name": "Громм", "max_hp": 460.0, "move_speed": 6.9, "physical_radius": 1.12, "height": 5.15, "element": "stone", "color": Color("#ffbf79")},
	"zevron": {"name": "Зеврон", "max_hp": 242.0, "move_speed": 9.8, "physical_radius": 0.70, "height": 4.6, "element": "storm", "color": Color("#6fcbff")},
	"drakar": {"name": "Дракар", "max_hp": 355.0, "move_speed": 8.4, "physical_radius": 1.13, "height": 4.7, "element": "fire", "color": Color("#ff7059")},
	"glups": {"name": "Глупс", "max_hp": 295.0, "move_speed": 8.0, "physical_radius": 1.04, "height": 4.3, "element": "acid", "color": Color("#a4ed55")}
}

# style, damage, cooldown, radius, range, status, duration, motion, count, speed, windup, knockback
const ABILITIES := {
	"vulkan": [
		["combo", 31.0, 0.48, 5.7, 7.05, "", 0.0, 0.5, 3, 0.0, 0.115, 5.0],
		["fire_wave", 47.0, 3.3, 2.1, 17.0, "burn", 0.0, 0.0, 1, 34.0, 0.17, 6.0],
		["leap_blast", 61.0, 6.8, 6.6, 10.0, "burn", 0.0, 10.0, 1, 0.0, 0.12, 10.0],
		["lava_ring", 34.0, 8.5, 7.5, 0.0, "burn", 3.8, 0.0, 4, 0.0, 0.18, 3.0],
		["meteor_rain", 92.0, 25.0, 7.6, 14.0, "burn", 2.8, 0.0, 5, 0.0, 0.30, 10.0]],
	"mortis": [
		["bolt", 34.0, 0.57, 0.85, 22.0, "", 0.0, 0.0, 1, 35.0, 0.10, 3.0],
		["drain", 52.0, 4.0, 2.6, 14.0, "mark", 0.0, 0.0, 2, 0.0, 0.17, 2.0],
		["skeletons", 13.0, 9.0, 1.7, 0.0, "", 16.0, 0.0, 5, 0.0, 0.22, 2.0],
		["raise", 20.0, 11.0, 10.0, 0.0, "mark", 14.0, 0.0, 4, 0.0, 0.20, 3.0],
		["titan", 64.0, 26.5, 5.2, 9.0, "stun", 13.0, 0.0, 1, 0.0, 0.35, 9.0]],
	"gromm": [
		["stone_combo", 42.0, 0.64, 6.8, 7.5, "", 0.0, 0.7, 2, 0.0, 0.18, 7.0],
		["boulder", 68.0, 5.1, 2.0, 20.0, "stun", 0.0, 0.0, 2, 21.0, 0.28, 11.0],
		["quake", 57.0, 7.4, 8.0, 0.0, "slow", 2.0, 0.0, 3, 0.0, 0.23, 7.0],
		["ram", 62.0, 8.2, 4.0, 14.0, "stun", 0.0, 16.0, 1, 0.0, 0.11, 13.0],
		["colossus", 105.0, 29.0, 10.5, 0.0, "stun", 15.0, 0.0, 1, 0.0, 0.31, 15.0]],
	"zevron": [
		["shock_bolt", 26.0, 0.39, 0.85, 24.0, "shock", 0.0, 0.0, 1, 43.0, 0.08, 2.0],
		["chain", 42.0, 4.0, 5.3, 16.0, "shock", 0.0, 0.0, 5, 0.0, 0.13, 4.0],
		["blink_storm", 53.0, 6.2, 5.2, 11.0, "shock", 0.0, 10.0, 1, 0.0, 0.09, 7.0],
		["tornado", 27.0, 9.5, 6.8, 8.0, "slow", 4.0, 0.0, 5, 0.0, 0.22, 5.0],
		["storm", 55.0, 26.0, 28.0, 0.0, "shock", 3.7, 0.0, 6, 0.0, 0.30, 7.0]],
	"drakar": [
		["fang_combo", 38.0, 0.53, 6.2, 7.25, "", 0.0, 0.5, 2, 0.0, 0.12, 5.0],
		["breath", 32.0, 4.3, 9.5, 13.5, "burn", 1.45, 0.0, 5, 0.0, 0.18, 4.0],
		["tail", 64.0, 7.1, 7.1, 0.0, "stun", 0.0, 0.0, 1, 0.0, 0.19, 12.0],
		["flight", 36.0, 8.9, 5.2, 10.0, "burn", 3.4, 12.0, 1, 0.0, 0.12, 8.0],
		["bombardment", 79.0, 25.0, 7.8, 15.0, "burn", 2.8, 0.0, 6, 0.0, 0.29, 12.0]],
	"glups": [
		["acid_spit", 31.0, 0.46, 1.1, 18.0, "acid", 0.0, 0.0, 2, 28.0, 0.11, 2.0],
		["devour", 55.0, 4.8, 3.0, 7.2, "acid", 0.0, 0.0, 1, 0.0, 0.16, 4.0],
		["split", 15.0, 8.5, 3.0, 0.0, "acid", 12.0, 0.0, 4, 0.0, 0.21, 2.0],
		["slime_leap", 66.0, 7.6, 8.2, 12.0, "slow", 0.0, 11.0, 1, 0.0, 0.16, 10.0],
		["slime_form", 77.0, 26.0, 9.6, 0.0, "acid", 12.0, 0.0, 4, 0.0, 0.25, 8.0]]
}

static func character(id: String) -> Dictionary:
	return HEROES.get(id, HEROES["vulkan"]).duplicate(true)

static func ability(id: String, slot: String) -> Dictionary:
	var index: int = SLOTS.find(slot)
	if slot == "dash":
		return {"style": "dash", "damage": 0.0, "cooldown": 1.65, "radius": 2.3, "range": 8.0, "status": "", "duration": 0.22, "motion": 8.0, "count": 1, "speed": 32.0, "windup": 0.0, "knockback": 0.0, "element": "neutral"}
	if index < 0:
		return {}
	var row: Array = ABILITIES.get(id, ABILITIES["vulkan"])[index]
	return {"style": row[0], "damage": row[1], "cooldown": row[2], "radius": row[3], "range": row[4],
		"status": row[5], "duration": row[6], "motion": row[7], "count": row[8], "speed": row[9],
		"windup": row[10], "knockback": row[11], "element": HEROES.get(id, HEROES["vulkan"])["element"]}
