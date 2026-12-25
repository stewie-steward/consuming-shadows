extends RefCounted
## Gear. An item is a Dictionary of plain values: id, slot, rank, name, and its properties.
const Rng := preload("res://rules/rng.gd")
const SAMURAI := 0
const YUMI := 1
const SLOTS: Array[String] = ["weapon", "head", "body", "hands", "feet", "charm"]
const RANKS: Array[String] = ["plain", "fine", "rare", "named"]
const PROPS: Array[String] = ["dmg", "life", "speed", "crit", "haste"]
const PROP_NAMES := {"dmg": "damage %", "life": "life", "speed": "speed %", "crit": "critical %", "haste": "faster skills %"}
const BASE := {"weapon": ["Katana", "Yumi"], "head": ["Kabuto", "Headband"], "body": ["Do armour", "Archer's coat"], "hands": ["Kote", "Archer's glove"], "feet": ["Suneate", "Sandals"], "charm": ["Charm", "Charm"]}
const FIRST: Array[String] = ["Old", "Lacquered", "Temple", "River", "Crane", "Ember", "Silent", "Autumn", "Iron", "Moon"]


static func roll(rng: Rng, id: int, cls: int, depth: int, boost: float) -> Dictionary:
	var r := rng.next() - boost
	var rank := 0
	if r < 0.04:
		rank = 3
	elif r < 0.16:
		rank = 2
	elif r < 0.45:
		rank = 1
	var slot: String = SLOTS[rng.below(SLOTS.size())]
	if rank == 3:
		slot = "weapon"
	var it := {"id": id, "cls": cls, "slot": slot, "rank": rank, "dmg": 0, "life": 0, "speed": 0, "crit": 0, "haste": 0, "power": ""}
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
		var v := 2 + rng.below(5) + rank
		if p == "life":
			v *= 3
		if p == "speed":
			v = mini(v, 6)
		it[p] = int(it[p]) + int(v * (k if p == "dmg" or p == "life" else 1.0))
	it.name = "%s %s" % [FIRST[rng.below(FIRST.size())], BASE[slot][cls]]
	if rank == 3:
		it.power = "moonwake" if cls == SAMURAI else "heron"
		it.name = "Moonwake" if cls == SAMURAI else "Heron String"
	return it


static func score(it: Dictionary) -> int:
	return int(it.dmg) * 3 + int(it.life) + int(it.speed) * 3 + int(it.crit) * 3 + int(it.haste) * 2 + (30 if it.power != "" else 0)


static func value(it: Dictionary) -> int:
	return 5 + int(it.rank) * 20 + score(it) / 3


static func price(it: Dictionary) -> int:
	return value(it) * 4


static func describe(it: Dictionary) -> String:
	var parts: Array[String] = []
	for p in PROPS:
		if int(it[p]) != 0:
			parts.append("+%d %s" % [int(it[p]), PROP_NAMES[p]])
	if it.power == "moonwake":
		parts.append("dash cuts twice")
	if it.power == "heron":
		parts.append("every third arrow splits")
	return ", ".join(parts)
