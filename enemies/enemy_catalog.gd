extends RefCounted
## Compact fantasy combat/readability profiles. No scenes depend on their ordering.
const TYPES := {
	"swordsman": ["Мечник", 52.0, 4.40, 2.10, 10.0, 0.64, 0.95, "sweep", Color("e77f59"), 1.78, "melee"],
	"shieldbearer": ["Щитоносец", 91.0, 3.46, 2.24, 11.0, 0.78, 1.04, "sweep", Color("5d9dd0"), 1.90, "shield"],
	"archer": ["Лучник", 40.0, 4.00, 11.0, 12.0, 0.91, 1.30, "bolt", Color("8fc36c"), 1.72, "bow"],
	"fire_mage": ["Маг огня", 61.0, 3.48, 12.3, 15.0, 1.12, 1.70, "fire", Color("fc6849"), 1.87, "staff"],
	"frost_mage": ["Маг инея", 63.0, 3.45, 11.8, 12.0, 1.09, 1.72, "ice", Color("6edee9"), 1.87, "staff"],
	"healer": ["Целитель", 56.0, 3.55, 10.0, 9.0, 1.08, 1.57, "heal", Color("f1e7ad"), 1.81, "staff"],
	"banner": ["Знаменосец", 80.0, 3.82, 6.8, 11.0, 0.91, 1.52, "rally", Color("e686bd"), 1.92, "banner"],
	"rider": ["Кавалерист", 103.0, 5.10, 9.0, 17.0, 1.02, 1.52, "charge", Color("c88c63"), 2.18, "rider"],
	"golem": ["Боевой голем", 194.0, 2.92, 3.58, 24.0, 1.14, 1.45, "impact", Color("83c5a1"), 2.78, "golem"],
	"engineer": ["Инженер", 73.0, 3.66, 10.5, 13.0, 1.12, 1.66, "gear", Color("e0ac6b"), 1.69, "gear"],
	"turret": ["Заклёпка · турель", 57.0, 0.0, 10.4, 10.0, 0.96, 1.84, "bolt", Color("e9af62"), 1.04, "turret"],
	"siege": ["Осадная машина", 156.0, 2.76, 15.6, 21.0, 1.52, 2.22, "lob", Color("b78b72"), 2.35, "siege"],
	"hunter": ["Охотник", 80.0, 4.05, 13.0, 15.0, 1.06, 1.50, "tether", Color("5ed4ad"), 1.95, "bow"],
	"assassin": ["Фокусник", 60.0, 5.30, 10.7, 18.0, 0.92, 1.32, "blink", Color("c48cf1"), 1.78, "cloak"],
	"berserker": ["Берсерк", 104.0, 4.64, 2.88, 17.0, 0.81, 1.09, "sweep", Color("d16b8f"), 1.97, "melee"],
	"captain": ["Артур · капитан", 940.0, 4.19, 5.8, 23.0, 1.10, 1.45, "captain", Color("ffb964"), 2.46, "captain"],
	"archmage": ["Элира · архимаг", 1450.0, 3.68, 14.0, 25.0, 1.22, 1.48, "elements", Color("a795ff"), 2.36, "archmage"],
	"twins": ["Близнец", 1080.0, 4.88, 9.2, 24.0, 1.05, 1.31, "twins", Color("ec9271"), 2.45, "captain"],
	"paladin": ["Паладин", 2400.0, 4.06, 8.8, 30.0, 1.25, 1.52, "paladin", Color("fff1a0"), 2.74, "paladin"],
	"dragon_slayer": ["Драконоборец", 3100.0, 4.25, 14.0, 32.0, 1.29, 1.46, "sky", Color("76c2d9"), 2.79, "dragon_slayer"],
	"king": ["Король", 4370.0, 4.15, 13.5, 37.0, 1.42, 1.49, "king", Color("f1b369"), 3.68, "king"],
	"general": ["Генерал", 585.0, 4.15, 8.9, 22.0, 1.08, 1.37, "general", Color("e9be7f"), 2.44, "captain"],
}


static func get_profile(kind: String) -> Dictionary:
	var row: Array = TYPES.get(kind, TYPES["swordsman"])
	return {
		"name": row[0], "hp": row[1], "speed": row[2], "reach": row[3], "damage": row[4],
		"windup": row[5], "recover": row[6], "skill": row[7], "color": row[8],
		"height": row[9], "art": row[10], "radius": clampf(float(row[9]) * 0.22, 0.28, 0.72),
	}


static func is_legend(kind: String) -> bool:
	return kind in ["captain", "archmage", "twins", "paladin", "dragon_slayer", "king", "general"]
