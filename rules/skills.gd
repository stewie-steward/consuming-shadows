extends RefCounted
## The skill tree: passive ranks bought with the points of each level. A node opens when the one above it has a rank.
## cls -1: both heroes. col and row place the node in the tree.
const SAMURAI := 0
const YUMI := 1
const BRANCHES := [["Whirlwind", "Thorns and guard", "Wanderer"], ["Volley", "Thorns and rain", "Wanderer"]]
const LIST := [
	{"id": "damage", "cls": -1, "col": 0, "row": 0, "max": 5, "name": "Keen edge", "text": "+8% damage"},
	{"id": "whirl_time", "cls": 0, "col": 0, "row": 1, "max": 4, "name": "Long whirlwind", "text": "whirl lasts 0.35 s longer"},
	{"id": "whirl_size", "cls": 0, "col": 0, "row": 2, "max": 3, "name": "Wide whirlwind", "text": "whirl reaches 0.35 m further"},
	{"id": "reach", "cls": 0, "col": 0, "row": 3, "max": 3, "name": "Long blade", "text": "cuts reach 0.25 m further"},
	{"id": "volley", "cls": 1, "col": 0, "row": 1, "max": 3, "name": "Bigger volley", "text": "volley looses 2 more arrows"},
	{"id": "pierce", "cls": 1, "col": 0, "row": 2, "max": 3, "name": "Through and through", "text": "arrows pass through 1 more"},
	{"id": "draw", "cls": 1, "col": 0, "row": 3, "max": 3, "name": "Quick draw", "text": "full draw 15% faster"},
	{"id": "life", "cls": -1, "col": 1, "row": 0, "max": 5, "name": "Vigour", "text": "+18 life"},
	{"id": "thorns", "cls": -1, "col": 1, "row": 1, "max": 4, "name": "Armour thorns", "text": "melee attackers bleed for it"},
	{"id": "reflect", "cls": -1, "col": 1, "row": 2, "max": 4, "name": "Magic reflection", "text": "ranged attackers get it back; gear adds a few %"},
	{"id": "parry", "cls": 0, "col": 1, "row": 3, "max": 3, "name": "Patient guard", "text": "block holds 0.1 s longer"},
	{"id": "dash", "cls": 0, "col": 1, "row": 4, "max": 3, "name": "Long dash", "text": "dash goes further and cuts harder"},
	{"id": "rain", "cls": 1, "col": 1, "row": 3, "max": 3, "name": "Cloudburst", "text": "arrow rain wider and longer"},
	{"id": "snare", "cls": 1, "col": 1, "row": 4, "max": 3, "name": "Deep snare", "text": "snare wider, holds 0.5 s longer"},
	{"id": "swift", "cls": -1, "col": 2, "row": 0, "max": 3, "name": "Light feet", "text": "+5% walking speed"},
	{"id": "leech", "cls": -1, "col": 2, "row": 1, "max": 3, "name": "Taken back", "text": "each kill gives 2 life"},
	{"id": "tea", "cls": -1, "col": 2, "row": 2, "max": 2, "name": "Deep kettle", "text": "carry 1 more tea"},
	{"id": "haste", "cls": -1, "col": 2, "row": 3, "max": 3, "name": "Clear mind", "text": "skills come back 8% faster"},
]


static func of(cls: int) -> Array:
	return LIST.filter(func(s: Dictionary) -> bool: return s.cls == -1 or s.cls == cls)


## the node above, or {} for the top of a branch
static func above(cls: int, s: Dictionary) -> Dictionary:
	for o: Dictionary in of(cls):
		if o.col == s.col and o.row == s.row - 1:
			return o
	return {}


static func open(cls: int, ranks: Dictionary, s: Dictionary) -> bool:
	var up := above(cls, s)
	return up.is_empty() or int(ranks.get(up.id, 0)) > 0
