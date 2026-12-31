extends "res://rules/sim.gd"
## One to four heroes in the same provinces, for a match over the network. The fight itself is the one of sim.gd:
## `h` is always the hero whose turn it is. Orders and wishes come in through `input`, in the same order for everybody.
const CROWD := [100, 100, 130, 155, 175]      ## how many creatures, percent, by the number of heroes
const TOUGH := [1.0, 1.0, 1.4, 1.75, 2.1]     ## and how much life they have
const HELP := 3.0                             ## seconds beside a fallen friend
const LATE := 90                              ## ticks after which an old order no longer counts
const SILENT := 600                           ## ticks without a word before a hero may be sent away
const REST := 1800                            ## ticks at the lantern before the group goes on
const FALL := 240                             ## ticks after the last hero fell
const FLAGS: Array[String] = ["attack", "alt", "skill1", "skill2", "dodge", "tea", "has_goto"]
const WISHES := {"learn": TYPE_STRING, "forget": TYPE_BOOL, "best": TYPE_BOOL, "gamble": TYPE_BOOL, "refill": TYPE_BOOL, "equip": TYPE_INT, "sell": TYPE_INT, "buy": TYPE_INT}
const HARD := {"easy": 0.6, "normal": 1.0, "hard": 1.5}

var mine := 0                            ## whose picture this is: `h` between two steps. No rule asks for it
var seed_ := 1
var goal := 5                            ## the last province, 0 = no end
var orders: Array[Order] = []            ## what every player holds
var age: PackedInt32Array = []           ## ticks since his last order
var word: PackedInt32Array = []          ## ticks since his last word of any kind
var ready: Array[bool] = []              ## wants to go on from the lantern
var left: Array[bool] = []               ## has left for good
var who: PackedInt32Array = []           ## per event: the hero it belongs to
var rest := 0                            ## ticks since the lantern burns
var fallen := 0                          ## ticks since the last hero fell
var tries := 0                           ## provinces lost
var felled := 0                          ## creatures cut down by all
var started := 0                         ## goes up with every province that begins
var ticks := 0                           ## of the whole match
var over := false
var won := false
var _taps: PackedInt32Array = []         ## pressed for a moment: counts for one turn
var _tap_age: PackedInt32Array = []
var _tap_aim: Array = []                 ## [x, y]: where the press pointed
var _early: Array = []                   ## events of wishes, shown with the next step
var _early_who: PackedInt32Array = []


func begin(seed_value: int, classes: Array, last: int, hard: String) -> void:
	many = true
	seed_ = seed_value
	goal = maxi(0, last)
	tune_hurt = HARD.get(hard, 1.0)
	heroes.clear()
	for i in classes.size():
		var n := Hero.new()
		n.slot = i
		n.cls = YUMI if int(classes[i]) == YUMI else SAMURAI
		heroes.append(n)
		orders.append(Order.new())
		ready.append(false)
		left.append(false)
		_tap_aim.append([0.0, 0.0])
	age.resize(heroes.size())
	word.resize(heroes.size())
	_taps.resize(heroes.size())
	_tap_age.resize(heroes.size())
	province(1)


func present() -> int:
	var n := 0
	for a in heroes:
		n += 1 if a.here else 0
	return n


func standing() -> int:
	var n := 0
	for a in heroes:
		n += 1 if a.here and not a.dead else 0
	return n


## a province begins, for the first time or again
func province(level: int) -> void:
	var again := level == depth and started > 0
	var n := clampi(present(), 1, 4)
	crowd = CROWD[n]
	tough = TOUGH[n]
	rng = Rng.new(seed_ * 7919 + level)
	depth = level
	zone = zone_of(seed_, level)
	map = Map.new()
	map.build(rng, zone)
	mobs.clear()
	shots.clear()
	drops.clear()
	zones.clear()
	_guard_ids.clear()
	guards = 0
	lantern = 0.0
	lit = false
	rest = 0
	fallen = 0
	tick = 0
	started += 1
	has_trader = depth > 1 and (depth - 1) % 5 == 0
	trader_x = map.start_x + 2.4
	trader_y = map.start_y - 1.6
	for a in heroes:
		h = a
		_arrive(a, map.start_x, map.start_y)
		ready[a.slot] = false
		h.flow_cell = -1
		h.goto_cell = -1
		if has_trader and not again:                      # the same province again: the same wares
			h.shop.clear()
			for i in 6:
				h.shop.append(_roll(0.12))
	_populate()
	h = heroes[mine]


## a hero stands up fresh, a little beside the others
func _arrive(a: Hero, ax: float, ay: float) -> void:
	h = a
	var o: Array = RING[(a.slot * 3 + 1) % 12]
	h.x = ax
	h.y = ay
	_walk(float(o[0]) * 0.9, float(o[1]) * 0.9)
	h.fx = 1.0
	h.fy = 0.0
	_refresh_stats()
	h.hp = h.max_hp
	h.teas = max_teas()
	h.dead = false
	h.help = 0.0
	h.safe = 1.5
	_still()


func _still() -> void:
	h.dash = 0.0
	h.whirl = 0.0
	h.parry = 0.0
	h.charge = 0.0
	h.drawn = false
	h.moving = false
	h.combo_time = 0.0


# ---------------------------------------------------------------- what comes in from the players

## [stamp, flags, walk x, y, aim x, y, goal x, y], all whole numbers: what a player holds
## ["do", name, value]: gear, skills and trade. ["ready"], ["leave"], ["here"], ["gone", slot]
func input(slot: int, d: Variant) -> void:
	if slot < 0 or slot >= heroes.size() or not d is Array or d.is_empty() or over or left[slot]:
		return
	word[slot] = 0
	if d[0] is int:
		_hold(slot, d)
		return
	if not d[0] is String:
		return
	var a := heroes[slot]
	match str(d[0]):
		"do":
			if d.size() == 3 and a.here:
				_wish(a, d[1], d[2])
		"ready":
			ready[slot] = lit
		"here":
			_back(a)
		"leave":
			left[slot] = true
			_out(a)
		"gone":
			if d.size() == 2 and d[1] is int and d[1] >= 0 and d[1] < heroes.size() and d[1] != slot and word[d[1]] > SILENT:
				_out(heroes[d[1]])
	h = heroes[mine]


## the other way round: an order as it goes to the server
static func pack(o: Order, stamp: int) -> Array:
	var f := 0
	for i in FLAGS.size():
		if o.get(FLAGS[i]):
			f |= 1 << i
	return [stamp, f, roundi(clampf(o.mx, -1.0, 1.0) * 100.0), roundi(clampf(o.my, -1.0, 1.0) * 100.0), roundi(clampf(o.ax, -30.0, 30.0) * 100.0), roundi(clampf(o.ay, -30.0, 30.0) * 100.0), roundi(o.gx * 100.0) if o.has_goto else 0, roundi(o.gy * 100.0) if o.has_goto else 0]


func _hold(slot: int, d: Array) -> void:
	if d.size() != 8:
		return
	for v: Variant in d:
		if not v is int:
			return
	var o := orders[slot]
	o.mx = clampi(d[2], -100, 100) / 100.0
	o.my = clampi(d[3], -100, 100) / 100.0
	o.ax = clampi(d[4], -3000, 3000) / 100.0
	o.ay = clampi(d[5], -3000, 3000) / 100.0
	o.gx = clampi(d[6], 0, Map.W * 100 - 1) / 100.0
	o.gy = clampi(d[7], 0, Map.H * 100 - 1) / 100.0
	for i in FLAGS.size():
		o.set(FLAGS[i], (int(d[1]) & (1 << i)) != 0)
	if int(d[1]) & 63 != 0:
		_taps[slot] |= int(d[1]) & 63
		_tap_age[slot] = 0
		_tap_aim[slot] = [o.ax, o.ay]
	age[slot] = 0


func _wish(a: Hero, k: Variant, v: Variant) -> void:
	if not k is String or not WISHES.has(k) or typeof(v) != int(WISHES[k]):
		return
	var o := Order.new()
	o.set(k, v)
	h = a
	var kept := events
	events = []
	_items(o)
	_early.append_array(events)
	while _early_who.size() < _early.size():
		_early_who.append(a.slot)
	events = kept


func _out(a: Hero) -> void:
	if not a.here:
		return
	a.here = false
	a.dead = false
	h = a
	_still()
	drops = drops.filter(func(q: Array) -> bool: return q[3] == null or int(q[4]) != a.slot)
	for m in mobs:
		if m.prey == a.slot:
			m.prey = -1
			m.anger = 0.0
	if present() == 0 and left.find(false) < 0:
		over = true


## comes back to the friend who stands nearest to the start of the list, or to the beginning of the way
func _back(a: Hero) -> void:
	if a.here:
		return
	var px := map.start_x
	var py := map.start_y
	for f in heroes:
		if f.here and not f.dead:
			px = f.x
			py = f.y
			break
	a.here = true
	var tea := a.teas
	_arrive(a, px, py)
	a.teas = mini(tea, max_teas())


# ---------------------------------------------------------------- one step

func step_all() -> void:
	events = _early
	who = _early_who
	_early = []
	_early_who = PackedInt32Array()
	if over:
		return
	ticks += 1
	tick += 1
	for a in heroes:
		var s := a.slot
		age[s] += 1
		word[s] += 1
		_tap_age[s] += 1
		if _tap_age[s] > 3:
			_taps[s] = 0
		if not a.here:
			continue
		h = a
		_clocks()
		if a.dead:
			continue
		_hero(_order(s))
		_mark(s)
	if lit:
		_drops()
		_go_on()
	elif standing() == 0:
		if present() > 0:
			fallen += 1
			if fallen >= FALL:
				_again()
	else:
		h = heroes[tick % heroes.size()]
		if h.here and not h.dead:
			_update_flow()
		_mobs()
		_shots()
		_zones()
		_mark(-1)
		_drops()
		_help_up()
		_lantern_step()
		_mark(-1)
		var alive: Array[Mob] = []
		for m in mobs:
			if not m.dead:
				alive.append(m)
		mobs = alive
	h = heroes[mine]


func _order(s: int) -> Order:
	var held := orders[s]
	if age[s] > LATE:
		return Order.new()
	if _taps[s] == 0:
		return held
	var o := Order.new()
	for k: String in ["mx", "my", "ax", "ay", "gx", "gy", "has_goto"]:
		o.set(k, held.get(k))
	if o.ax == 0.0 and o.ay == 0.0:
		o.ax = _tap_aim[s][0]
		o.ay = _tap_aim[s][1]
	for i in 6:
		o.set(FLAGS[i], held.get(FLAGS[i]) or (_taps[s] & (1 << i)) != 0)
	return o


## everything that happened since the last call belongs to this hero
func _mark(slot: int) -> void:
	while who.size() < events.size():
		who.append(slot)


func _go_on() -> void:
	rest += 1
	if goal > 0 and depth >= goal:
		if rest >= 180:
			over = true
			won = true
		return
	var all := true
	for a in heroes:
		all = all and (ready[a.slot] or not a.here)
	if rest >= REST or (all and present() > 0):
		province(depth + 1)


func _again() -> void:
	tries += 1
	for a in heroes:
		a.gold -= a.gold / 5
	province(depth)


# ---------------------------------------------------------------- where several heroes make a difference

## nobody is attacked beside the trader
func _hunted(a: Hero) -> bool:
	return a.here and not a.dead and not (has_trader and (a.x - trader_x) * (a.x - trader_x) + (a.y - trader_y) * (a.y - trader_y) < 12.25)


func _prey(m: Mob) -> bool:
	if not m.awake and (tick + m.id) % 6 != 0:
		return false
	m.anger -= DT
	if m.prey >= 0 and not _hunted(heroes[m.prey]):
		m.prey = -1
	if m.prey < 0 or not m.awake or (m.anger <= 0.0 and (tick + m.id) % 20 == 0):
		var bd := 1.0e12
		m.prey = -1
		for a in heroes:
			if _hunted(a):
				var d := (a.x - m.x) * (a.x - m.x) + (a.y - m.y) * (a.y - m.y)
				if d < bd:
					bd = d
					m.prey = a.slot
	if m.prey < 0:
		return false
	h = heroes[m.prey]
	return true


func _hurt(amount: float) -> void:
	if not _hunted(h):
		return
	_mark(-1)
	super._hurt(amount)
	_mark(h.slot)
	if h.dead:
		_still()


func _blow(m: Mob, base: float) -> void:
	_mark(-1)
	super._blow(m, base)
	_mark(h.slot)


func _shot_reaches(s: Array) -> bool:
	for a in heroes:
		if not a.here or a.dead or (s[0] - a.x) * (s[0] - a.x) + (s[1] - a.y) * (s[1] - a.y) >= 0.22:
			continue
		h = a
		_mark(-1)
		if a.parry > 0.0:
			events.append(["parry", a.x, a.y, 0, 0])
		else:
			var reached := a.safe <= 0.0
			_hurt(s[4])
			if reached:
				_reflect(int(s[8]))
		_mark(a.slot)
		return true
	return false


## everybody gets the experience, the gold on the ground counts for everybody, gear is rolled for each hero
func _die(m: Mob) -> void:
	var by := h
	m.dead = true
	by.kills += 1
	felled += 1
	if _guard_ids.erase(m.id):
		guards -= 1
	events.append(["die", m.x, m.y, m.kind, 0])
	var g := int(KINDS[m.kind][7])
	if m.kind == BRUTE or rng.next() < 0.45:
		drops.append([m.x, m.y, g + rng.below(g + 1) + depth, null, -1])
	var chance := 1.0 if m.kind == BRUTE or m.kind == ECLIPSE else (0.3 if m.kind == MOTHER else 4.5 / crowd)
	var pieces := 3 if m.kind == ECLIPSE else 1
	var early := depth == 1 and tries == 0 and felled == 10
	for a in heroes:
		if not a.here:
			continue
		h = a
		_mark(-1)
		for i in pieces:
			if early or rng.next() < chance:
				var it := _roll(0.3 if m.kind == ECLIPSE else (0.25 if m.kind == BRUTE else 0.0))
				drops.append([m.x + 0.3 - 0.3 * i, m.y + 0.25 * a.slot, 0, it, a.slot])
				events.append(["loot", m.x, m.y, it.rank, 0])
		_gain(int(XP[m.kind]))
		_mark(a.slot)
	h = by
	var back := 2.0 * rank("leech") + (3.0 if has_power("maple") else 0.0)
	if back > 0.0 and not h.dead:
		h.hp = minf(h.max_hp, h.hp + back)


func _drops() -> void:
	var keep: Array = []
	for d: Array in drops:
		var near: Hero = null
		var bd := 1.0e9
		for a in heroes:
			if a.here and not a.dead and (d[3] == null or int(d[4]) == a.slot):
				var q: float = (a.x - d[0]) * (a.x - d[0]) + (a.y - d[1]) * (a.y - d[1])
				if q < bd:
					bd = q
					near = a
		if near != null and d[3] == null and bd < 6.0 and bd > 0.0001:        # gold flies to the nearest hero
			var l := sqrt(bd)
			d[0] += (near.x - d[0]) / l * 9.0 * DT
			d[1] += (near.y - d[1]) / l * 9.0 * DT
		if near == null or bd >= 0.6:
			keep.append(d)
			continue
		if d[3] == null:
			for a in heroes:
				if a.here:
					h = a
					h.gold += int(int(d[2]) * 1.6) if has_power("cat") else int(d[2])
			events.append(["gold", near.x, near.y, int(d[2]), 0])
			_mark(-1)
			continue
		h = near
		var it: Dictionary = d[3]
		_mark(-1)
		events.append(["take", h.x, h.y, it.rank, it.name])
		_mark(h.slot)
		if not h.gear.has(it.slot):
			h.gear[it.slot] = it
			_refresh_stats()
		else:
			h.bag.append(it)
	drops = keep


## a friend who stands beside a fallen hero helps him up
func _help_up() -> void:
	for a in heroes:
		if not a.here or not a.dead:
			continue
		var near := false
		for f in heroes:
			if f.here and not f.dead and (f.x - a.x) * (f.x - a.x) + (f.y - a.y) * (f.y - a.y) < 3.0:
				near = true
		a.help = a.help + DT if near else maxf(0.0, a.help - DT)
		if a.help >= HELP:
			_rise(a, a.max_hp / 3.0)


func _rise(a: Hero, life: float) -> void:
	a.dead = false
	a.help = 0.0
	a.hp = life
	a.safe = 1.5
	_mark(-1)
	events.append(["up", a.x, a.y, 0, 0])
	_mark(a.slot)


## one of them beside the lantern is enough. Its light helps up the fallen and burns what is left of the Unlit
func _lantern_step() -> void:
	var near := false
	for a in heroes:
		if a.here and not a.dead and (a.x - map.end_x) * (a.x - map.end_x) + (a.y - map.end_y) * (a.y - map.end_y) < 5.0:
			near = true
	if guards > 0 or not near:
		lantern = maxf(0.0, lantern - DT)
		return
	lantern = minf(1.0, lantern + DT / 1.5)
	if lantern < 1.0:
		return
	lit = true
	rest = 0
	events.append(["lit", map.end_x, map.end_y, 0, 0])
	_mark(-1)
	for a in heroes:
		h = a
		h.teas = mini(max_teas(), h.teas + 1)
		if a.here and a.dead:
			_rise(a, a.max_hp / 3.0)
	mobs.clear()
	shots.clear()
	zones.clear()


func state_hash() -> int:
	var sum := 2166136261
	var values := [ticks, tick, depth, rng.a, mobs.size(), shots.size(), drops.size(), zones.size(), guards, rest, fallen, tries, felled, next_item, int(lit), int(over)]
	for a in heroes:
		values.append_array([int(a.x * 1000.0), int(a.y * 1000.0), int(a.hp * 10.0), a.gold, a.kills, a.xp, a.level, a.teas, a.bag.size(), a.gear.size(), int(a.here), int(a.dead), int(a.help * 60.0), int(a.charge * 1000.0), int(a.cd_skill2 * 60.0), int(ready[a.slot])])
	for m in mobs:
		values.append_array([int(m.x * 1000.0), int(m.y * 1000.0), int(m.hp * 10.0), m.prey])
	for v: int in values:
		sum = ((sum ^ (v & 0xffffffff)) * 16777619) & 0xffffffff
	return sum
