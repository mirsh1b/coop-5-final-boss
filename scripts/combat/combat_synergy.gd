extends RefCounted
## Pair order is irrelevant. Each recipe picks a different spatial/behavior pattern.

const RECIPE := {
	"mortis:vulkan": {"label": "Костры подземелья", "pattern": "forge_bones", "element": "fire", "status": "burn"},
	"gromm:vulkan": {"label": "Жерло бастиона", "pattern": "fissure", "element": "fire", "status": "burn"},
	"vulkan:zevron": {"label": "Плазменная корона", "pattern": "plasma", "element": "storm", "status": "shock"},
	"drakar:vulkan": {"label": "Два солнца", "pattern": "twin_meteors", "element": "fire", "status": "burn"},
	"glups:vulkan": {"label": "Кипящий мармелад", "pattern": "boiling_pool", "element": "acid", "status": "acid"},
	"gromm:mortis": {"label": "Костяная цитадель", "pattern": "citadel", "element": "bone", "status": "stun"},
	"mortis:zevron": {"label": "Грозовой некрополь", "pattern": "necropolis", "element": "storm", "status": "shock"},
	"drakar:mortis": {"label": "Огненный легион", "pattern": "fire_legion", "element": "fire", "status": "burn"},
	"glups:mortis": {"label": "Кислотный склеп", "pattern": "crypt", "element": "acid", "status": "acid"},
	"gromm:zevron": {"label": "Электротрясение", "pattern": "thunderquake", "element": "storm", "status": "shock"},
	"drakar:gromm": {"label": "Крылатый обвал", "pattern": "landslide", "element": "stone", "status": "stun"},
	"glups:gromm": {"label": "Королевский бросок", "pattern": "slime_toss", "element": "acid", "status": "acid"},
	"drakar:zevron": {"label": "Крылья грозы", "pattern": "sky_cross", "element": "storm", "status": "shock"},
	"glups:zevron": {"label": "Липкая гроза", "pattern": "static_web", "element": "storm", "status": "shock"},
	"drakar:glups": {"label": "Карамельный дождь", "pattern": "caramel_rain", "element": "fire", "status": "burn"}
}

static func recipe(first: String, second: String) -> Dictionary:
	var actors: Array[String] = [first, second]
	actors.sort()
	return RECIPE.get(":".join(actors), {"label": "Удар двух корон", "pattern": "twin_blast", "element": "pair", "status": "stun"}).duplicate()
