extends RefCounted
## All rules. Orders in, state and events out, fixed step, own seeded generator.
## No nodes, no engine vectors, no sin/cos/pow: the same orders give the same state everywhere.
const Rng := preload("res://rules/rng.gd")
const Map := preload("res://rules/map.gd")
const Loot := preload("res://rules/loot.gd")
const Skills := preload("res://rules/skills.gd")
const DT := 1.0 / 60.0
const SAMURAI := 0
const YUMI := 1
const CREEPER := 0
const HUSK := 1
const SPITTER := 2
const BRUTE := 3
const WISP := 4                          ## races in and bursts
const CRAWLER := 5                       ## leaps from a distance
const MOTHER := 6                        ## only in the Void: births creepers
const STALKER := 7                       ## only in the Void: steps through the dark behind you
const ECLIPSE := 8                       ## the lord of a Void province
const BOAR := 9                          ## paws the ground, then charges in a straight line
const SHIELD := 10                       ## takes little damage unless it is swinging or stunned
const CROW := 11                         ## keeps its distance and throws three feathers
const KIND_COUNT := 12
const XP := [3, 8, 8, 30, 3, 10, 30, 20, 300, 12, 16, 9]
## which creatures a zone sends: creeper, husk, spitter, wisp, crawler, mother, stalker, boar, shield, crow
const MIX := [
	[50, 25, 15, 6, 4, 0, 0, 8, 4, 6],
	[62, 14, 8, 6, 10, 0, 0, 6, 2, 10],
	[36, 24, 14, 24, 2, 0, 0, 8, 10, 4],
	[34, 42, 14, 4, 6, 0, 0, 5, 10, 8],
	[32, 14, 24, 4, 26, 0, 0, 10, 4, 6],
	[18, 18, 10, 16, 12, 8, 18, 6, 8, 8],
	[40, 34, 12, 8, 6, 0, 0, 6, 8, 8],
	[44, 14, 14, 8, 20, 0, 0, 14, 2, 10],
	[32, 24, 20, 18, 6, 0, 0, 4, 8, 12],
]
## twelve directions around, written out for the ring of the Eclipse
const RING := [[1.0, 0.0], [0.866025, 0.5], [0.5, 0.866025], [0.0, 1.0], [-0.5, 0.866025], [-0.866025, 0.5], [-1.0, 0.0], [-0.866025, -0.5], [-0.5, -0.866025], [0.0, -1.0], [0.5, -0.866025], [0.866025, -0.5]]
## life, speed (m/s), radius, hit, reach, wind-up (s), rest after a hit (s), gold
const KINDS := [[20.0, 3.1, 0.34, 5.0, 0.55, 0.30, 0.8, 2], [62.0, 2.3, 0.42, 10.0, 0.75, 0.50, 1.1, 5], [40.0, 2.0, 0.40, 8.0, 8.0, 0.60, 2.2, 6], [300.0, 1.5, 0.80, 26.0, 1.4, 0.90, 1.8, 30], [14.0, 4.3, 0.30, 16.0, 0.6, 0.45, 1.0, 2], [48.0, 2.7, 0.46, 12.0, 4.0, 0.55, 2.4, 6], [140.0, 1.3, 0.70, 8.0, 9.0, 1.00, 4.5, 20], [75.0, 2.7, 0.40, 16.0, 0.8, 0.40, 1.3, 12], [1100.0, 1.7, 1.30, 30.0, 2.6, 1.10, 2.0, 250], [70.0, 2.4, 0.50, 18.0, 7.0, 0.70, 2.6, 6], [150.0, 1.6, 0.55, 14.0, 0.9, 0.70, 1.6, 10], [34.0, 3.0, 0.36, 7.0, 9.0, 0.55, 2.4, 6]]
const R_HERO := 0.38
## directions turned by 14 degrees, written out because sin and cos are not exact everywhere
const C14 := 0.970295726
const S14 := 0.241921896


class Order:
	var mx := 0.0                        ## walk, -1 to 1
	var my := 0.0
	var has_goto := false                ## click to walk
	var gx := 0.0
	var gy := 0.0
	var ax := 0.0                        ## aim direction; 0,0 = the game picks the nearest enemy
	var ay := 0.0
	var attack := false
	var alt := false
	var skill1 := false
	var skill2 := false
	var dodge := false
	var tea := false
	var equip := 0                       ## item id
	var sell := 0
	var best := false                    ## put on the best of everything, sell nothing
	var learn := ""                      ## skill id
	var forget := false                  ## give all skill points back
	var buy := 0                         ## item id at the trader
	var gamble := false                  ## an unseen piece
	var refill := false                  ## tea at the trader


class Mob:
	var id := 0
	var kind := 0
	var x := 0.0
	var y := 0.0
	var hp := 1.0
	var max_hp := 1.0
	var awake := false
	var wind := 0.0                      ## preparing a hit
	var rest := 0.0
	var stun := 0.0
	var kx := 0.0
	var ky := 0.0
	var hurt := 0.0
	var scorch := 0.0                    ## burning from a ground zone (looks only, no rule uses it)
	var dead := false
	var leap := 0.0                      ## crawler in the air
	var lx := 0.0
	var ly := 0.0
	var leapt_hit := false
	var prey := -1                       ## several heroes: whom it hunts, and how long it stays angry with him
	var anger := 0.0
	var turn := 0                        ## which of its tricks comes next
	var born := 0


class Hero:
	var slot := 0                        ## several heroes: whose it is, whether he is in the province, how far he is helped up
	var here := true
	var help := 0.0
	var xp := 0
	var level := 1
	var ranks := {}                          ## skill id -> rank
	var shop: Array = []                     ## what the trader offers in this province
	var thorn_time := 0.0
	var cls := 0
	var x := 0.0
	var y := 0.0
	var fx := 1.0                            ## facing
	var fy := 0.0
	var hp := 100.0
	var max_hp := 100.0
	var moving := false
	var gold := 0
	var kills := 0
	var teas := 3
	var gear := {}                           ## slot -> item
	var bag: Array = []
	var cd_attack := 0.0
	var cd_alt := 0.0
	var cd_skill1 := 0.0
	var cd_skill2 := 0.0
	var cd_dodge := 0.0
	var cd_tea := 0.0
	var combo := 0
	var combo_time := 0.0
	var charge := 0.0
	var drawn := false
	var parry := 0.0
	var safe := 0.0
	var dash := 0.0
	var dash_x := 0.0
	var dash_y := 0.0
	var dash_cut := 0.0                      ## > 0: the dash cuts what it passes
	var dash_hit := {}
	var whirl := 0.0
	var arrows_loosed := 0
	var dead := false
	var flow := PackedInt32Array()
	var flow_cell := -1
	var goto_flow := PackedInt32Array()
	var goto_cell := -1


var many := false                        ## several heroes, see party.gd
var heroes: Array[Hero] = []
var tough := 1.0                         ## life of the creatures
var crowd := 100                         ## their number, percent
var h := Hero.new()                      ## the hero whose turn it is; a single player's only one
var zone := 0
var has_trader := false                  ## he waits after every Void province
var trader_x := 0.0
var trader_y := 0.0
var rng: Rng
var map := Map.new()
var depth := 1
var tick := 0
var next_item := 1
var mobs: Array[Mob] = []
var shots: Array = []                    ## [x, y, vx, vy, damage, life, friendly, pierce, hit ids, kind]
var drops: Array = []                    ## [x, y, gold, item or null]
var zones: Array = []                    ## [x, y, radius, time, delay, damage, look] (look 1 = fire, only for drawing)
var events: Array = []                   ## [name, x, y, a, b] of the last step, for picture and sound
var lit := false                         ## the lantern is relit: the map is won
var lantern := 0.0                       ## 0 to 1 while standing at it
var guards := 0                          ## enemies left in the lantern room
var tune_hit := 1.0                      ## sliders
var tune_hurt := 1.0
var tune_foe_speed := 1.0
var _guard_ids := {}
var _next_mob := 1


func setup(seed_value: int, hero: int, level := 1, carry := {}) -> void:
	rng = Rng.new(seed_value * 7919 + level)
	h.cls = hero
	depth = level
	zone = zone_of(seed_value, level)
	map.build(rng, zone)
	h.x = map.start_x
	h.y = map.start_y
	h.gold = carry.get("gold", 0)
	h.kills = carry.get("kills", 0)
	h.gear = carry.get("gear", {}).duplicate()
	h.bag = carry.get("bag", []).duplicate()
	next_item = carry.get("next_item", 1)
	h.xp = carry.get("xp", 0)
	h.level = carry.get("level", 1)
	h.ranks = carry.get("ranks", {}).duplicate()
	_refresh_stats()
	h.hp = h.max_hp
	h.teas = max_teas()
	h.shop.clear()
	has_trader = depth > 1 and (depth - 1) % 5 == 0
	if has_trader:
		trader_x = map.start_x + 2.4
		trader_y = map.start_y - 1.6
		if int(carry.get("shop_depth", 0)) == depth:      # the same province again: the same wares
			h.shop = carry.shop.duplicate(true)
		else:
			for i in 6:
				h.shop.append(_roll(0.12))
	_populate()


## names of the named pieces already in this run, so that none is found twice
func _owned() -> Array:
	var names: Array = []
	for slot: String in h.gear:
		names.append(h.gear[slot].name)
	for it: Dictionary in h.bag + h.shop:
		names.append(it.name)
	for d: Array in drops:
		if d[3] != null:
			names.append(d[3].name)
	return names


func _roll(boost: float) -> Dictionary:
	var it := Loot.roll(rng, next_item, h.cls, depth, boost, _owned())
	next_item += 1
	return it


func carry() -> Dictionary:
	var c := {"gold": h.gold, "kills": h.kills, "gear": h.gear, "bag": h.bag, "next_item": next_item, "xp": h.xp, "level": h.level, "ranks": h.ranks}
	if has_trader:
		c.shop = h.shop
		c.shop_depth = depth
	return c


## every fifth province lies in the Void, the others are drawn from the lands, never the same twice in a row
static func zone_of(seed_value: int, depth_: int) -> int:
	if depth_ % 5 == 0:
		return Map.VOID
	var at := 0
	var r := Rng.new(seed_value * 31 + 17)
	for d in range(2, depth_ + 1):
		var step_ := 1 + r.below(Map.LANDS.size() - 1)
		if d % 5 != 0:
			at = (at + step_) % Map.LANDS.size()
	return Map.LANDS[at]


func rank(id: String) -> int:
	return int(h.ranks.get(id, 0))


func max_teas() -> int:
	return 3 + rank("tea")


func xp_needed() -> int:
	return 60 + 45 * (h.level - 1)


func points() -> int:
	var spent := 0
	for id: String in h.ranks:
		spent += int(h.ranks[id])
	return h.level - 1 - spent


func at_trader() -> bool:
	return has_trader and (h.x - trader_x) * (h.x - trader_x) + (h.y - trader_y) * (h.y - trader_y) < 12.25


func refill_price() -> int:
	return 15 + 5 * depth


func gamble_price() -> int:
	return 70 + 20 * depth


func _populate() -> void:
	var reach := map.flow(int(map.start_x), int(map.start_y))
	for room: Array in map.rooms:
		var kind: int = room[4]
		if kind == 0:
			continue
		var n := 9 + rng.below(6) + mini(depth, 10)
		if kind == 3:
			n = 10 + mini(depth, 8) * 2
		if kind == 2:
			n = 6 + rng.below(4) + mini(depth, 8)
		if zone == Map.BAMBOO:
			n = n * 4 / 5                    # more rooms in the grove, fewer in each
		n = n * crowd / 100
		for i in n:
			_spawn(_pick(), room, reach)
		if zone == Map.VOID and kind == 3:
			_spawn(ECLIPSE, room, reach)
		elif kind == 3 or (kind == 2 and rng.below(2) == 0):
			_spawn(BRUTE, room, reach)


func _pick() -> int:
	var mix: Array = MIX[zone]
	var total := 0
	for k in mix.size():
		total += _weight(k)
	var r := rng.below(total)
	for k in mix.size():
		r -= _weight(k)
		if r < 0:
			return [CREEPER, HUSK, SPITTER, WISP, CRAWLER, MOTHER, STALKER, BOAR, SHIELD, CROW][k]
	return CREEPER


## the stranger creatures arrive province by province
func _weight(k: int) -> int:
	if (k == 3 or k == 7 or k == 9) and depth < 2 or (k == 4 or k == 8) and depth < 3:
		return 0
	return int(MIX[zone][k])


func _spawn(k: int, room: Array, reach: PackedInt32Array) -> void:
	for attempt in 40:
		var px: float = int(room[0]) + rng.span(-float(room[2]), float(room[2]))
		var py: float = int(room[1]) + rng.span(-float(room[3]), float(room[3]))
		if not map.fits(px, py, minf(0.45, float(KINDS[k][2]))) or reach[int(py) * Map.W + int(px)] < 0:
			continue
		var m := _new_mob(k, px, py)
		if int(room[4]) == 3:
			_guard_ids[m.id] = true
			guards += 1
		return


func _new_mob(k: int, px: float, py: float) -> Mob:
	var m := Mob.new()
	m.id = _next_mob
	_next_mob += 1
	m.kind = k
	m.x = px
	m.y = py
	m.max_hp = float(KINDS[k][0]) * (1.0 + 0.3 * (depth - 1)) * tough
	m.hp = m.max_hp
	mobs.append(m)
	return m


# ---------------------------------------------------------------- numbers of the hero

func stat(p: String) -> int:
	var v := 0
	for slot: String in h.gear:
		v += int(h.gear[slot].get(p, 0))
	return v


func has_power(p: String) -> bool:
	for slot: String in h.gear:
		if h.gear[slot].power == p:
			return true
	return false


## damage that goes back to whoever hits from close by
func thorns_power() -> float:
	return (stat("thorns") + 8.0 * rank("thorns") * (1.0 + 0.25 * (depth - 1))) * (2.0 if has_power("oni") else 1.0)


## damage that goes back to whoever hits from far off: it comes from the skill, gear only adds a few percent of it (at most 30, which also tames pieces from kept runs)
func reflect_power() -> float:
	return 16.0 * rank("reflect") * (1.0 + 0.25 * (depth - 1)) * (1.0 + 0.01 * minf(float(stat("reflect")), 30.0)) * (2.0 if has_power("mirror") else 1.0)


func _refresh_stats() -> void:
	var old := h.max_hp
	h.max_hp = (130.0 if h.cls == SAMURAI else 100.0) + stat("life") + 18.0 * rank("life")
	if h.hp > 0.0 and tick > 0:
		h.hp = clampf(h.hp + maxf(0.0, h.max_hp - old), 1.0, h.max_hp)


func speed() -> float:
	return (4.6 if h.cls == SAMURAI else 4.8) * (1.0 + stat("speed") / 100.0 + 0.05 * rank("swift"))


func _haste() -> float:
	return 1.0 / (1.0 + stat("haste") / 100.0 + 0.08 * rank("haste"))


func _damage(base: float) -> float:
	var d := base * tune_hit * (1.0 + stat("dmg") / 100.0 + 0.08 * rank("damage")) * rng.span(0.9, 1.1)
	if rng.next() < 0.05 + stat("crit") / 100.0:
		d *= 2.0
	return d


# ---------------------------------------------------------------- one step

func step(o: Order) -> void:
	events.clear()
	_items(o)
	if h.dead or lit:
		return
	tick += 1
	_clocks()
	_hero(o)
	_update_flow()
	_mobs()
	_shots()
	_zones()
	_drops()
	_lantern_step()
	var alive: Array[Mob] = []
	for m in mobs:
		if not m.dead:
			alive.append(m)
	mobs = alive


func _clocks() -> void:
	h.cd_attack = maxf(0.0, h.cd_attack - DT)
	h.cd_alt = maxf(0.0, h.cd_alt - DT)
	h.cd_skill1 = maxf(0.0, h.cd_skill1 - DT)
	h.cd_skill2 = maxf(0.0, h.cd_skill2 - DT)
	h.cd_dodge = maxf(0.0, h.cd_dodge - DT)
	h.cd_tea = maxf(0.0, h.cd_tea - DT)
	h.parry = maxf(0.0, h.parry - DT)
	h.safe = maxf(0.0, h.safe - DT)
	h.combo_time = maxf(0.0, h.combo_time - DT)


func _items(o: Order) -> void:
	if o.learn != "":
		for s: Dictionary in Skills.of(h.cls):
			if s.id == o.learn and points() > 0 and rank(s.id) < int(s.max) and Skills.open(h.cls, h.ranks, s):
				h.ranks[s.id] = rank(s.id) + 1
				_refresh_stats()
				events.append(["learn", h.x, h.y, 0, 0])
	if o.forget:
		h.ranks.clear()
		_refresh_stats()
		h.hp = minf(h.hp, h.max_hp)
		h.teas = mini(h.teas, max_teas())
	if o.buy > 0 and at_trader():
		for i in h.shop.size():
			if int(h.shop[i].id) == o.buy and h.gold >= Loot.price(h.shop[i]):
				h.gold -= Loot.price(h.shop[i])
				h.bag.append(h.shop[i])
				h.shop.remove_at(i)
				events.append(["gold", h.x, h.y, 0, 0])
				break
	if o.gamble and at_trader() and h.gold >= gamble_price():
		h.gold -= gamble_price()
		var piece := _roll(0.15)
		h.bag.append(piece)
		events.append(["take", h.x, h.y, piece.rank, piece.name])
	if o.refill and at_trader() and h.gold >= refill_price() and h.teas < max_teas():
		h.gold -= refill_price()
		h.teas = max_teas()
		events.append(["tea", h.x, h.y, 0, 0])
	if o.equip > 0:
		for i in h.bag.size():
			if int(h.bag[i].id) == o.equip and int(h.bag[i].cls) == h.cls:
				var it: Dictionary = h.bag[i]
				h.bag.remove_at(i)
				if h.gear.has(it.slot):
					h.bag.append(h.gear[it.slot])
				h.gear[it.slot] = it
				_refresh_stats()
				events.append(["equip", h.x, h.y, 0, 0])
				break
	if o.sell > 0:
		for i in h.bag.size():
			if int(h.bag[i].id) == o.sell:
				h.gold += Loot.value(h.bag[i])
				h.bag.remove_at(i)
				events.append(["gold", h.x, h.y, 0, 0])
				break
	if o.best:
		for i in h.bag.size():
			var it: Dictionary = h.bag[i]
			if int(it.cls) == h.cls and (not h.gear.has(it.slot) or Loot.score(it) > Loot.score(h.gear[it.slot])):
				var old: Variant = h.gear.get(it.slot)
				h.gear[it.slot] = it
				h.bag[i] = old
		h.bag = h.bag.filter(func(v: Variant) -> bool: return v != null)
		_refresh_stats()
		events.append(["equip", h.x, h.y, 0, 0])


## the enemy the hero would hit without an aim: nearest one that can be seen
func nearest(reach: float) -> Mob:
	var best: Mob = null
	var bd := reach * reach
	for m in mobs:
		var dx := m.x - h.x
		var dy := m.y - h.y
		var d := dx * dx + dy * dy
		if d < bd and not m.dead and map.sees(h.x, h.y, m.x, m.y):
			bd = d
			best = m
	return best


func _face(dx: float, dy: float) -> void:
	var l := sqrt(dx * dx + dy * dy)
	if l > 0.0001:
		h.fx = dx / l
		h.fy = dy / l


func _aim(o: Order, reach: float) -> void:
	if o.ax != 0.0 or o.ay != 0.0:
		_face(o.ax, o.ay)
		return
	var m := nearest(reach)
	if m != null:
		_face(m.x - h.x, m.y - h.y)


func _hero(o: Order) -> void:
	h.moving = false
	var mx := o.mx
	var my := o.my
	if mx == 0.0 and my == 0.0 and o.has_goto:
		var w := _way_to(o.gx, o.gy)
		if not w.is_empty():
			mx = float(w[0]) - h.x
			my = float(w[1]) - h.y
			var far := sqrt((o.gx - h.x) * (o.gx - h.x) + (o.gy - h.y) * (o.gy - h.y))
			if far < 0.25:
				mx = 0.0
				my = 0.0
	var l := sqrt(mx * mx + my * my)
	if l > 0.0001:
		var k := minf(1.0, l) / l
		if o.has_goto and o.mx == 0.0 and o.my == 0.0:
			k = 1.0 / l
		mx *= k
		my *= k
	else:
		mx = 0.0
		my = 0.0

	if rank("thorns") > 0:
		h.thorn_time -= DT
		if h.thorn_time <= 0.0:
			h.thorn_time = 1.0
			var struck := false
			for m in mobs:
				if not m.dead and _near(m, h.x, h.y, 1.7):
					_hit(m, _damage(5.0 * rank("thorns")), 0.0, 0.0, 0.0)
					struck = true
			if struck:
				events.append(["thorns", h.x, h.y, 1.7, 0])

	if o.tea and h.cd_tea <= 0.0 and h.teas > 0 and h.hp < h.max_hp:
		h.teas -= 1
		h.cd_tea = 1.0
		h.hp = minf(h.max_hp, h.hp + h.max_hp * 0.45)
		events.append(["tea", h.x, h.y, 0, 0])
		if has_power("tortoise"):
			h.safe = maxf(h.safe, 3.0)

	if o.dodge and h.cd_dodge <= 0.0 and h.dash <= 0.0:
		var dx := mx
		var dy := my
		if dx == 0.0 and dy == 0.0:
			dx = h.fx
			dy = h.fy
		_face(dx, dy)
		_dash(h.fx, h.fy, 0.18, 0.0)
		h.cd_dodge = 0.9 * _haste()
		events.append(["dodge", h.x, h.y, 0, 0])
		if has_power("fox"):
			_zone([h.x, h.y, 2.0, 0.05, 0.15, 22.0])

	if h.dash > 0.0:
		h.dash -= DT
		_walk(h.dash_x * 17.0 * DT, h.dash_y * 17.0 * DT)
		if h.dash_cut > 0.0:
			for m in mobs:
				if not m.dead and not h.dash_hit.has(m.id) and _near(m, h.x, h.y, 1.1):
					h.dash_hit[m.id] = true
					_hit(m, _damage(h.dash_cut), h.dash_x, h.dash_y, 0.2)
			if h.dash <= 0.0 and has_power("moonwake"):
				_zone([h.x - h.dash_x * 1.6, h.y - h.dash_y * 1.6, 2.0, 0.05, 0.3, 34.0])
		return

	var slow := 1.0
	if h.cls == SAMURAI:
		_samurai(o)
		if h.cd_attack > 0.15 or h.parry > 0.0:
			slow = 0.45
	else:
		_yumi(o)
		if h.drawn:
			slow = 0.4
		elif h.cd_attack > 0.12:
			slow = 0.5
	if mx != 0.0 or my != 0.0:
		h.moving = true
		if h.cd_attack <= 0.0 and not h.drawn and h.whirl <= 0.0:
			_face(mx, my)
		_walk(mx * speed() * slow * DT, my * speed() * slow * DT)


func _samurai(o: Order) -> void:
	if h.whirl > 0.0:
		h.whirl -= DT
		if int(h.whirl / DT) % 9 == 0:
			var wide := 2.3 + 0.35 * rank("whirl_size")
			_sweep(wide, -1.1, 11.0, 0.15)
			events.append(["whirl", h.x, h.y, wide, 0])
		return
	if o.alt and h.cd_alt <= 0.0:
		_aim(o, 3.0)
		h.parry = 0.35 + 0.1 * rank("parry")
		h.cd_alt = 1.4 * _haste()
		events.append(["guard", h.x, h.y, h.fx, h.fy])
	elif o.skill1 and h.cd_skill1 <= 0.0:
		_aim(o, 6.0)
		_dash(h.fx, h.fy, 0.3 + 0.06 * rank("dash"), 28.0 * (1.0 + 0.2 * rank("dash")))
		h.safe = 0.35 + 0.06 * rank("dash")
		h.cd_skill1 = 4.0 * _haste()
		events.append(["dash", h.x, h.y, h.fx, h.fy])
	elif o.skill2 and h.cd_skill2 <= 0.0:
		h.whirl = 0.9 + 0.35 * rank("whirl_time")
		h.cd_skill2 = 7.0 * _haste()
	elif o.attack and h.cd_attack <= 0.0 and h.parry <= 0.0:
		_aim(o, 3.2)
		h.combo = h.combo + 1 if h.combo_time > 0.0 else 0
		h.combo_time = 0.8
		var third := h.combo % 3 == 2
		var reach := (2.5 if third else 2.0) + 0.25 * rank("reach")
		_sweep(reach, -0.15 if third else 0.35, 24.0 if third else 14.0, 0.35 if third else 0.12)
		h.cd_attack = 0.5 if third else 0.3
		if third and has_power("ember"):
			_zone([h.x + h.fx * 1.8, h.y + h.fy * 1.8, 1.7, 1.2, 0.2, 9.0, 1])
		events.append(["slash3" if third else "slash", h.x, h.y, h.fx, h.fy])


## everything in front: `cone` is the cosine of half the angle
func _sweep(reach: float, cone: float, base: float, stun: float) -> void:
	for m in mobs:
		if m.dead:
			continue
		var dx := m.x - h.x
		var dy := m.y - h.y
		var d := sqrt(dx * dx + dy * dy)
		if d > reach + float(KINDS[m.kind][2]):
			continue
		if d > 0.6 and (dx * h.fx + dy * h.fy) / d < cone:
			continue
		_hit(m, _damage(base), dx / maxf(d, 0.01), dy / maxf(d, 0.01), stun)


func _yumi(o: Order) -> void:
	if o.alt and h.cd_alt <= 0.0:
		_aim(o, 9.0)
		var ax := h.fx
		var ay := h.fy
		_arrow(ax, ay, 12.0, false)
		var lx := ax
		var ly := ay
		var rx := ax
		var ry := ay
		for i in 1 + rank("volley"):         # pairs further and further out
			var t1 := lx * C14 - ly * S14
			ly = lx * S14 + ly * C14
			lx = t1
			var t2 := rx * C14 + ry * S14
			ry = -rx * S14 + ry * C14
			rx = t2
			_arrow(lx, ly, 12.0, false)
			_arrow(rx, ry, 12.0, false)
		_dash(-ax, -ay, 0.14, 0.0)
		h.cd_alt = 3.0 * _haste()
		h.drawn = false
		h.charge = 0.0
	elif o.skill1 and h.cd_skill1 <= 0.0:
		var t := _spot(o, 9.0)
		var wide := 2.6 + 0.35 * rank("rain")
		_zone([t[0], t[1], wide, 1.6 + 0.4 * rank("rain"), 0.25, 13.0])
		h.cd_skill1 = 6.0 * _haste()
		events.append(["rain", t[0], t[1], wide, 0])
	elif o.skill2 and h.cd_skill2 <= 0.0:
		var t := _spot(o, 8.0)
		var wide := 2.4 + 0.4 * rank("snare")
		for m in mobs:
			if not m.dead and _near(m, t[0], t[1], wide):
				_hit(m, _damage(6.0), 0.0, 0.0, 2.2 + 0.5 * rank("snare"))
		h.cd_skill2 = 8.0 * _haste()
		events.append(["snare", t[0], t[1], wide, 0])
	# a tap looses a quick arrow, holding draws a piercing one
	if o.attack and h.cd_attack <= 0.0:
		_aim(o, 11.0)
		h.drawn = true
		h.charge = minf(1.0, h.charge + DT / (0.6 * (1.0 - 0.15 * rank("draw"))))
		if h.charge >= 1.0 and o.ax == 0.0 and o.ay == 0.0:
			_loose()                     # with auto aim (touch, pad) a full bow shoots by itself
	elif h.drawn:
		_loose()


func _loose() -> void:
	var full := h.charge >= 0.95
	_arrow(h.fx, h.fy, 34.0 if full else 12.0, full)
	h.arrows_loosed += 1
	if has_power("heron") and h.arrows_loosed % 3 == 0:
		_arrow(h.fx * C14 - h.fy * S14, h.fx * S14 + h.fy * C14, 12.0, full)
		_arrow(h.fx * C14 + h.fy * S14, -h.fx * S14 + h.fy * C14, 12.0, full)
	h.drawn = false
	h.charge = 0.0
	h.cd_attack = 0.34
	events.append(["shot_full" if full else "shot", h.x, h.y, h.fx, h.fy])


## where an area skill lands: along the aim, or on the nearest enemy
func _spot(o: Order, reach: float) -> Array:
	var m := nearest(reach)
	if o.ax != 0.0 or o.ay != 0.0:
		_face(o.ax, o.ay)
		var d := minf(reach, sqrt(o.ax * o.ax + o.ay * o.ay))
		return [h.x + h.fx * d, h.y + h.fy * d]
	if m != null:
		_face(m.x - h.x, m.y - h.y)
		return [m.x, m.y]
	return [h.x + h.fx * 4.0, h.y + h.fy * 4.0]


func _arrow(dx: float, dy: float, base: float, pierce: bool) -> void:
	var v := 22.0 if pierce else 17.0
	shots.append([h.x + dx * 0.5, h.y + dy * 0.5, dx * v, dy * v, _damage(base), 0.75, true, (4 if pierce else 1) + rank("pierce"), {}, 1 if pierce else 0, h.slot])


## a place that hits again and again
func _zone(z: Array) -> void:
	if many:                             # it belongs to somebody
		if z.size() < 7:
			z.append(0)
		z.append(h.slot)
	zones.append(z)


func _dash(dx: float, dy: float, time: float, cut: float) -> void:
	h.dash = time
	h.dash_x = dx
	h.dash_y = dy
	h.dash_cut = cut
	h.dash_hit = {}
	h.safe = maxf(h.safe, time)


func _walk(dx: float, dy: float) -> void:
	if map.fits(h.x + dx, h.y, R_HERO):
		h.x += dx
	if map.fits(h.x, h.y + dy, R_HERO):
		h.y += dy


func _way_to(tx: float, ty: float) -> Array:
	if map.walkable(h.x, h.y, tx, ty, R_HERO):
		return [tx, ty]
	var cell := int(ty) * Map.W + int(tx)
	if not map.open_at(tx, ty):
		return [tx, ty]
	if cell != h.goto_cell:
		h.goto_cell = cell
		h.goto_flow = map.flow(int(tx), int(ty))
	return map.step_along(h.goto_flow, h.x, h.y)


func _update_flow() -> void:
	var cell := int(h.y) * Map.W + int(h.x)
	if cell != h.flow_cell:
		h.flow_cell = cell
		h.flow = map.flow(int(h.x), int(h.y), 30)


func _near(m: Mob, px: float, py: float, r: float) -> bool:
	var dx := m.x - px
	var dy := m.y - py
	var rr := r + float(KINDS[m.kind][2])
	return dx * dx + dy * dy <= rr * rr


func _hit(m: Mob, amount: float, dx: float, dy: float, stun: float) -> void:
	if m.kind == SHIELD and m.wind <= 0.0 and m.stun <= 0.0:
		amount *= 0.4
	m.hp -= amount
	m.awake = true
	if many:
		m.prey = h.slot
		m.anger = 4.0
	m.hurt = 0.12
	var heavy := m.kind == BRUTE or m.kind == MOTHER or m.kind == ECLIPSE
	m.stun = maxf(m.stun, stun if not heavy else stun * (0.05 if m.kind == ECLIPSE else 0.3))
	var push := 5.0 if not heavy else (0.0 if m.kind == ECLIPSE else 1.0)
	m.kx += dx * push
	m.ky += dy * push
	events.append(["hit", m.x, m.y, int(amount), m.kind])
	if m.hp <= 0.0:
		_die(m)


func _die(m: Mob) -> void:
	m.dead = true
	h.kills += 1
	if _guard_ids.erase(m.id):
		guards -= 1
	events.append(["die", m.x, m.y, m.kind, 0])
	var g := int(KINDS[m.kind][7])
	if m.kind == BRUTE or rng.next() < 0.45:
		var coins := g + rng.below(g + 1) + depth
		drops.append([m.x, m.y, int(coins * 1.6) if has_power("cat") else coins, null])
	var chance := 1.0 if m.kind == BRUTE or m.kind == ECLIPSE else (0.3 if m.kind == MOTHER else 0.045)
	var pieces := 3 if m.kind == ECLIPSE else 1
	if depth == 1 and next_item == 1 and h.kills >= 8:
		chance = 1.0                          # the first piece of gear comes early in a new run
	for i in pieces:
		if rng.next() < chance:
			var it := _roll(0.3 if m.kind == ECLIPSE else (0.25 if m.kind == BRUTE else 0.0))
			drops.append([m.x + 0.3 - 0.3 * i, m.y, 0, it])
			events.append(["loot", m.x, m.y, it.rank, 0])
	_gain(int(XP[m.kind]))
	var back := 2.0 * rank("leech") + (3.0 if has_power("maple") else 0.0)
	if back > 0.0 and not h.dead:
		h.hp = minf(h.max_hp, h.hp + back)


func _gain(amount: int) -> void:
	h.xp += int(amount * 1.25) if has_power("monk") else amount
	while h.xp >= xp_needed():
		h.xp -= xp_needed()
		h.level += 1
		events.append(["level", h.x, h.y, h.level, 0])


func _mobs() -> void:
	# who is close to whom, in cells of 2 metres
	var grid := {}
	for m in mobs:
		if m.awake and not m.dead:
			var key := int(m.x * 0.5) + int(m.y * 0.5) * 64
			if not grid.has(key):
				grid[key] = []
			grid[key].append(m)
	for m: Mob in mobs.duplicate():
		if m.dead or many and not _prey(m):
			continue
		m.hurt = maxf(0.0, m.hurt - DT)
		m.scorch = maxf(0.0, m.scorch - DT)
		var dx := h.x - m.x
		var dy := h.y - m.y
		var d := sqrt(dx * dx + dy * dy)
		if not m.awake:
			if d < 10.0 and map.sees(m.x, m.y, h.x, h.y):
				m.awake = true
			else:
				continue
		var k: Array = KINDS[m.kind]
		var r: float = k[2]
		if m.kx != 0.0 or m.ky != 0.0:
			_push(m, m.kx * DT, m.ky * DT)
			m.kx *= 0.82
			m.ky *= 0.82
		if m.stun > 0.0:
			m.stun -= DT
			m.wind = 0.0
			continue
		m.rest = maxf(0.0, m.rest - DT)
		if m.leap > 0.0:
			m.leap -= DT
			_push(m, m.lx * DT, m.ly * DT)
			if not m.leapt_hit and _near(m, h.x, h.y, R_HERO):
				m.leapt_hit = true
				_blow(m, float(k[3]))
			continue
		var reach: float = k[4]
		var far := m.kind == SPITTER or m.kind == MOTHER or m.kind == CROW
		var springs := m.kind == CRAWLER or m.kind == BOAR
		var in_reach := d <= reach + R_HERO + r * 0.5
		if far or springs:
			in_reach = d <= reach and map.sees(m.x, m.y, h.x, h.y)
		if m.kind == STALKER and m.turn == 0 and d > 2.5 and d < 10.0:
			in_reach = true                  # it does not need to walk there
		if m.kind == MOTHER and m.born >= 10:
			in_reach = false
		if m.wind > 0.0:
			m.wind -= DT
			if m.wind <= 0.0:
				m.rest = float(k[6])
				_strike(m, d, dx / maxf(d, 0.01), dy / maxf(d, 0.01))
		elif in_reach and m.rest <= 0.0:
			m.wind = float(k[5])
		else:
			var want := 0.0
			var vx := 0.0
			var vy := 0.0
			if far and in_reach and d < 4.0:
				vx = -dx
				vy = -dy
				want = 1.0
			elif not (in_reach if far else d <= (0.9 if springs else reach) + R_HERO + r * 0.5 - 0.1):
				want = 1.0
				if map.sees(m.x, m.y, h.x, h.y):
					vx = dx
					vy = dy
				else:
					var w := map.step_along(h.flow, m.x, m.y)
					if w.is_empty():
						want = 0.0
					else:
						vx = float(w[0]) - m.x
						vy = float(w[1]) - m.y
			var l := sqrt(vx * vx + vy * vy)
			if want > 0.0 and l > 0.001:
				var s: float = float(k[1]) * tune_foe_speed * DT / l
				_push(m, vx * s, vy * s)
		# keep apart
		var gx := int(m.x * 0.5)
		var gy := int(m.y * 0.5)
		for oy in range(-1, 2):
			for ox in range(-1, 2):
				for other: Mob in grid.get(gx + ox + (gy + oy) * 64, []):
					if other.id == m.id:
						continue
					var sx := m.x - other.x
					var sy := m.y - other.y
					var rr: float = r + float(KINDS[other.kind][2])
					var dd := sx * sx + sy * sy
					if dd < rr * rr and dd > 0.0001:
						var sd := sqrt(dd)
						var p := (rr - sd) * 0.25 / sd
						_push(m, sx * p, sy * p)


## party.gd: whom this creature hunts (he becomes `h`); false = it does nothing now
func _prey(_m: Mob) -> bool:
	return true


## party.gd: a shot of a creature has flown on; true = it hit somebody
func _shot_reaches(_s: Array) -> bool:
	return false


func _push(m: Mob, dx: float, dy: float) -> void:
	var r := minf(0.45, float(KINDS[m.kind][2]))
	if map.fits(m.x + dx, m.y, r):
		m.x += dx
	if map.fits(m.x, m.y + dy, r):
		m.y += dy


## a blow that reaches the hero, unless blocked
func _blow(m: Mob, base: float) -> void:
	if h.parry > 0.0:
		m.stun = 1.6 if m.kind != BRUTE and m.kind != ECLIPSE else 0.5
		m.leap = 0.0
		events.append(["parry", h.x, h.y, 0, 0])
		_hit(m, _damage(18.0), 0.0, 0.0, m.stun)
		if has_power("thunder"):
			_zone([h.x, h.y, 2.8, 0.05, 0.05, 40.0])
		return
	var reached := h.safe <= 0.0
	_hurt(base * (1.0 + 0.2 * (depth - 1)))
	var back := thorns_power()
	if reached and back > 0.0 and not m.dead:
		events.append(["thorns", m.x, m.y, 0.9, 0])
		_hit(m, back, 0.0, 0.0, 0.1)


func _strike(m: Mob, d: float, dx: float, dy: float) -> void:
	var k: Array = KINDS[m.kind]
	var amount := float(k[3]) * (1.0 + 0.2 * (depth - 1))
	if m.kind == WISP:
		events.append(["pop", m.x, m.y, 1.7, 0])
		if d <= 1.7:
			_blow(m, float(k[3]))
		if not m.dead:
			_die(m)
		return
	if m.kind == CRAWLER:
		m.leap = 0.32
		m.lx = dx * minf(14.0, d / 0.28)
		m.ly = dy * minf(14.0, d / 0.28)
		m.leapt_hit = false
		events.append(["leap", m.x, m.y, 0, 0])
		return
	if m.kind == BOAR:
		m.leap = 0.6
		m.lx = dx * 12.0
		m.ly = dy * 12.0
		m.leapt_hit = false
		events.append(["leap", m.x, m.y, 0, 0])
		return
	if m.kind == CROW:
		for side: float in [-1.0, 0.0, 1.0]:
			var vx := dx * (C14 if side != 0.0 else 1.0) - dy * S14 * side
			var vy := dx * S14 * side + dy * (C14 if side != 0.0 else 1.0)
			shots.append([m.x, m.y, vx * 8.0, vy * 8.0, amount, 1.5, false, 1, m.id, 2])
		events.append(["spit", m.x, m.y, 0, 0])
		return
	if m.kind == MOTHER:
		for i in 3:
			var o: Array = RING[(i * 4 + m.born) % 12]
			var px := m.x + float(o[0]) * 1.1
			var py := m.y + float(o[1]) * 1.1
			if map.fits(px, py, 0.34):
				var child := _new_mob(CREEPER, px, py)
				child.awake = true
				m.born += 1
		events.append(["birth", m.x, m.y, 1.4, 0])
		return
	if m.kind == STALKER and m.turn == 0 and d > 2.5:
		var px := h.x - h.fx * 1.2
		var py := h.y - h.fy * 1.2
		if map.fits(px, py, 0.4):
			events.append(["blink", m.x, m.y, 0, 0])
			m.x = px
			m.y = py
			events.append(["blink", px, py, 0, 0])
			m.turn = 1
			m.rest = 0.05                    # and strikes at once
		return
	if m.kind == STALKER:
		m.turn = 0
	if m.kind == ECLIPSE:
		m.turn += 1
		if m.turn % 3 == 0:
			for i in 12:
				var o: Array = RING[i]
				shots.append([m.x, m.y, float(o[0]) * 6.0, float(o[1]) * 6.0, amount * 0.5, 2.2, false, 1, m.id, 2])
			events.append(["spit", m.x, m.y, 0, 0])
			return
		if m.turn % 5 == 0:
			for i in 4:
				var o: Array = RING[i * 3]
				var px := m.x + float(o[0]) * 2.0
				var py := m.y + float(o[1]) * 2.0
				if map.fits(px, py, 0.3):
					var child := _new_mob(WISP, px, py)
					child.awake = true
			events.append(["birth", m.x, m.y, 2.4, 0])
			return
		events.append(["slam", m.x, m.y, 3.2, 0])
		if d <= float(k[4]) + R_HERO + float(k[2]):
			_blow(m, float(k[3]))
		return
	if m.kind == SPITTER:
		shots.append([m.x, m.y, dx * 7.0, dy * 7.0, amount, 1.6, false, 1, m.id, 2])
		events.append(["spit", m.x, m.y, 0, 0])
		return
	if d > float(k[4]) + R_HERO + float(k[2]):
		return
	if m.kind == BRUTE:
		events.append(["slam", m.x, m.y, 2.0, 0])
	_blow(m, float(k[3]))


func _hurt(amount: float) -> void:
	if h.safe > 0.0 or h.dead:
		return
	amount *= tune_hurt
	h.hp -= amount
	events.append(["hurt", h.x, h.y, int(amount), 0])
	if h.hp <= 0.0:
		h.hp = 0.0
		h.dead = true
		events.append(["death", h.x, h.y, 0, 0])


func _shots() -> void:
	var keep: Array = []
	for s: Array in shots:
		s[5] -= DT
		s[0] += s[2] * DT
		s[1] += s[3] * DT
		if s[5] <= 0.0 or not map.open_at(s[0], s[1]):
			continue
		var gone := false
		if s[6]:
			if many:
				h = heroes[s[10]]
			var hit: Dictionary = s[8]
			for m in mobs:
				if not m.dead and not hit.has(m.id) and _near(m, s[0], s[1], 0.15):
					hit[m.id] = true
					var v := sqrt(s[2] * s[2] + s[3] * s[3])
					_hit(m, s[4], s[2] / v, s[3] / v, 0.7 if has_power("frost") else 0.05)
					if int(s[9]) == 1 and hit.size() == 1 and has_power("storm"):
						_zone([s[0], s[1], 2.2, 0.05, 0.05, 20.0])
					s[7] -= 1
					if s[7] <= 0:
						gone = true
						break
		elif many:
			gone = _shot_reaches(s)
		else:
			var dx: float = s[0] - h.x
			var dy: float = s[1] - h.y
			if dx * dx + dy * dy < 0.22:
				if h.parry > 0.0:
					events.append(["parry", h.x, h.y, 0, 0])
				else:
					var reached := h.safe <= 0.0
					_hurt(s[4])
					if reached:
						_reflect(int(s[8]))
				gone = true
		if not gone:
			keep.append(s)
	shots = keep


func _reflect(id: int) -> void:
	var back := reflect_power()
	if back <= 0.0:
		return
	for m in mobs:
		if m.id == id and not m.dead:
			events.append(["reflect", m.x, m.y, 0.9, 0])
			_hit(m, back, 0.0, 0.0, 0.1)


## arrow rain and the second cut of Moonwake: wait, then hit again and again until the time is over
func _zones() -> void:
	var keep: Array = []
	for z: Array in zones:
		if many:
			h = heroes[z[7]]
		z[4] -= DT
		if z[4] <= 0.0:
			z[4] = 0.3
			events.append(["burst", z[0], z[1], z[2], z[6] if z.size() > 6 else 0])
			for m in mobs:
				if not m.dead and _near(m, z[0], z[1], z[2]):
					var was: float = m.hurt
					var at := events.size()
					_hit(m, _damage(z[5]), 0.0, 0.0, 0.1)
					if z[3] > 0.1:                  # a lasting zone ticking again and again must not strobe white
						events[at].append(1)        # tells the screen: a tick, show it small and warm
						if not m.dead:
							m.hurt = was
							m.scorch = 0.2
		z[3] -= DT
		if z[3] > 0.0:
			keep.append(z)
	zones = keep


func _drops() -> void:
	var keep: Array = []
	for d: Array in drops:
		var dx: float = h.x - d[0]
		var dy: float = h.y - d[1]
		var dd := dx * dx + dy * dy
		if d[3] == null and dd < 6.0 and dd > 0.0001:        # gold flies to the hero
			var l := sqrt(dd)
			d[0] += dx / l * 9.0 * DT
			d[1] += dy / l * 9.0 * DT
		if dd < 0.6:
			if d[3] == null:
				h.gold += int(d[2])
				events.append(["gold", h.x, h.y, int(d[2]), 0])
			else:
				var it: Dictionary = d[3]
				events.append(["take", h.x, h.y, it.rank, it.name])
				if not h.gear.has(it.slot):
					h.gear[it.slot] = it
					_refresh_stats()
				else:
					h.bag.append(it)
		else:
			keep.append(d)
	drops = keep


## the lantern lights when its guards are gone and the hero stays beside it
func _lantern_step() -> void:
	var dx := h.x - map.end_x
	var dy := h.y - map.end_y
	if guards <= 0 and dx * dx + dy * dy < 5.0:
		lantern = minf(1.0, lantern + DT / 1.5)
		if lantern >= 1.0:
			lit = true
			h.teas = mini(max_teas(), h.teas + 1)
			events.append(["lit", map.end_x, map.end_y, 0, 0])
	else:
		lantern = maxf(0.0, lantern - DT)


func state_hash() -> int:
	var sum := 2166136261
	var values := [tick, int(h.x * 1000.0), int(h.y * 1000.0), int(h.hp * 10.0), h.gold, h.kills, rng.a, mobs.size(), shots.size(), drops.size(), h.bag.size(), h.xp, h.level, zone]
	for m in mobs:
		values.append(int(m.x * 1000.0))
		values.append(int(m.y * 1000.0))
		values.append(int(m.hp * 10.0))
	for v: int in values:
		sum = ((sum ^ (v & 0xffffffff)) * 16777619) & 0xffffffff
	return sum
