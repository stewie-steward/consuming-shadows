extends RefCounted
## Gear. An item is a Dictionary of plain values: id, slot, rank, name, icon, and its properties.
const Rng := preload("res://rules/rng.gd")
const SAMURAI := 0
const YUMI := 1
const SLOTS: Array[String] = ["weapon", "head", "body", "hands", "feet", "charm"]
const RANKS: Array[String] = ["plain", "fine", "rare", "named"]
const PROPS: Array[String] = ["dmg", "life", "speed", "crit", "haste", "thorns", "reflect"]
const PROP_NAMES := {"dmg": "damage %", "life": "life", "speed": "speed %", "crit": "critical %", "haste": "faster skills %", "thorns": "armour thorns", "reflect": "magic reflection"}
## slot -> for each hero a list of [name, icon]
const BASE := {
	"weapon": [[["Katana", "i_katana"], ["Nodachi", "i_nodachi"], ["Wakizashi", "i_wakizashi"]], [["Yumi", "i_yumi"], ["Hankyu", "i_hankyu"], ["War bow", "i_yumi"]]],
	"head": [[["Kabuto", "i_kabuto"], ["Half mask", "i_mask"], ["Straw hat", "i_kasa"]], [["Headband", "i_headband"], ["Straw hat", "i_kasa"], ["Half mask", "i_mask"]]],
	"body": [[["Do armour", "i_armour"], ["War coat", "i_coat"]], [["Archer's coat", "i_coat"], ["Light armour", "i_armour"]]],
	"hands": [[["Kote", "i_kote"]], [["Archer's glove", "i_glove"], ["Kote", "i_kote"]]],
	"feet": [[["Suneate", "i_suneate"], ["Sandals", "i_sandals"]], [["Sandals", "i_sandals"], ["Suneate", "i_suneate"]]],
	"charm": [[["Omamori", "i_charm"], ["Prayer beads", "i_beads"], ["Magatama", "i_magatama"], ["Bronze mirror", "i_mirror"]], [["Omamori", "i_charm"], ["Prayer beads", "i_beads"], ["Magatama", "i_magatama"], ["Bronze mirror", "i_mirror"]]],
}
const FIRST: Array[String] = ["Old", "Lacquered", "Temple", "River", "Crane", "Ember", "Silent", "Autumn", "Iron", "Moon", "Snow", "Fox", "Pine", "Storm", "Jade", "Crimson", "Dusk", "Dawn", "Wolf", "Lotus", "Thunder", "Willow", "Hermit's", "Ronin's", "Pilgrim's", "Black", "Golden", "Winter", "Cedar", "Tiger"]
## named pieces: fixed names, each changes something. cls -1: both heroes. A name is never found twice.
const NAMED := [
	{"name": "Moonwake", "cls": 0, "slot": "weapon", "icon": "i_katana", "power": "moonwake"},
	{"name": "Ember Tongue", "cls": 0, "slot": "weapon", "icon": "i_nodachi", "power": "ember"},
	{"name": "Thunder Oath", "cls": 0, "slot": "weapon", "icon": "i_wakizashi", "power": "thunder"},
	{"name": "Heron String", "cls": 1, "slot": "weapon", "icon": "i_yumi", "power": "heron"},
	{"name": "Storm Sparrow", "cls": 1, "slot": "weapon", "icon": "i_hankyu", "power": "storm"},
	{"name": "Winter Branch", "cls": 1, "slot": "weapon", "icon": "i_yumi", "power": "frost"},
	{"name": "Brow of the Oni", "cls": -1, "slot": "head", "icon": "i_mask", "power": "oni"},
	{"name": "Sun Mirror", "cls": -1, "slot": "charm", "icon": "i_mirror", "power": "mirror"},
	{"name": "Fox Steps", "cls": -1, "slot": "feet", "icon": "i_sandals", "power": "fox"},
	{"name": "Tortoise Shell", "cls": -1, "slot": "body", "icon": "i_armour", "power": "tortoise"},
	{"name": "Abbot's Beads", "cls": -1, "slot": "charm", "icon": "i_beads", "power": "monk"},
	{"name": "Lucky Cat Charm", "cls": -1, "slot": "charm", "icon": "i_charm", "power": "cat"},
	{"name": "Red Maple Grip", "cls": -1, "slot": "hands", "icon": "i_kote", "power": "maple"},
]
const POWER_TEXT := {"moonwake": "dash cuts twice", "heron": "every third arrow splits", "ember": "every third cut leaves fire", "thunder": "a block calls lightning", "storm": "a full draw bursts where it hits", "frost": "arrows hold foes fast", "oni": "armour thorns doubled", "mirror": "magic reflection doubled", "fox": "a dodge leaves a burst behind", "tortoise": "tea shields you for 3 s", "monk": "+25% experience", "cat": "+60% gold", "maple": "each kill gives 3 life"}


## owned: names of named pieces that are already somewhere in the run
static func roll(rng: Rng, id: int, cls: int, depth: int, boost: float, owned: Array = []) -> Dictionary:
	var r := rng.next() - boost
	var rank := 0
	if r < 0.05:
		rank = 3
	elif r < 0.17:
		rank = 2
	elif r < 0.46:
		rank = 1
	var named := {}
	if rank == 3:
		var free := NAMED.filter(func(n: Dictionary) -> bool: return (n.cls == -1 or n.cls == cls) and not owned.has(n.name))
		if free.is_empty():
			rank = 2
		else:
			named = free[rng.below(free.size())]
	var slot: String = named.slot if rank == 3 else SLOTS[rng.below(SLOTS.size())]
	var it := {"id": id, "cls": cls, "slot": slot, "rank": rank, "power": ""}
	for p in PROPS:
		it[p] = 0
	var k := 1.0 + 0.25 * (depth - 1)
	if slot == "weapon":
		it.dmg = int((4 + rng.below(8) + rank * 7) * k)
	elif slot != "charm":
		it.life = int((5 + rng.below(10) + rank * 6) * k)
	var extra := [0, 2, 3, 3][rank] as int
	if slot == "charm":
		extra = maxi(1, extra)
	for i in extra:
		var p: String = PROPS[rng.below(PROPS.size())]
		if slot == "weapon" and (p == "thorns" or p == "reflect"):
			p = "crit"
		var v := 2 + rng.below(5) + rank
		if p == "life" or p == "thorns":
			v *= 3
		if p == "reflect":
			v *= 4
		if p == "speed":
			v = mini(v, 6)
		it[p] = int(it[p]) + int(v * (k if p in ["dmg", "life", "thorns", "reflect"] else 1.0))
	var kinds: Array = BASE[slot][cls]
	var base: Array = kinds[rng.below(kinds.size())]
	it.name = "%s %s" % [FIRST[rng.below(FIRST.size())], base[0]]
	it.icon = base[1]
	if rank == 3:
		it.power = named.power
		it.name = named.name
		it.icon = named.icon
		if named.power == "oni":
			it.thorns = int(it.thorns) + int(14 * k)
		if named.power == "mirror":
			it.reflect = int(it.reflect) + int(20 * k)
	return it


static func icon(it: Dictionary) -> String:
	return it.get("icon", BASE[it.slot][int(it.cls)][0][1])


static func score(it: Dictionary) -> int:
	return int(it.dmg) * 3 + int(it.life) + int(it.speed) * 3 + int(it.crit) * 3 + int(it.haste) * 2 + int(it.get("thorns", 0)) + int(it.get("reflect", 0)) + (30 if it.power != "" else 0)


static func value(it: Dictionary) -> int:
	return 5 + int(it.rank) * 20 + score(it) / 3


static func price(it: Dictionary) -> int:
	return value(it) * 4


static func describe(it: Dictionary) -> String:
	var parts: Array[String] = []
	for p in PROPS:
		if int(it.get(p, 0)) != 0:
			parts.append("+%d %s" % [int(it[p]), PROP_NAMES[p]])
	if it.power != "":
		parts.append(POWER_TEXT.get(it.power, it.power))
	return ", ".join(parts)
