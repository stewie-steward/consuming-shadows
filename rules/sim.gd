extends RefCounted
## All rules. Orders in, state and events out, fixed step, own seeded generator.
## No nodes, no engine vectors, no sin/cos/pow: the same orders give the same state everywhere.
const Rng := preload("res://rules/rng.gd")
const Map := preload("res://rules/map.gd")
const Loot := preload("res://rules/loot.gd")
const DT := 1.0 / 60.0
const SAMURAI := 0
const YUMI := 1
const CREEPER := 0
const HUSK := 1
const SPITTER := 2
const BRUTE := 3
## life, speed (m/s), radius, hit, reach, wind-up (s), rest after a hit (s), gold
const KINDS := [[20.0, 3.1, 0.34, 5.0, 0.55, 0.30, 0.8, 2], [62.0, 2.3, 0.42, 10.0, 0.75, 0.50, 1.1, 5], [40.0, 2.0, 0.40, 8.0, 8.0, 0.60, 2.2, 6], [300.0, 1.5, 0.80, 26.0, 1.4, 0.90, 1.8, 30]]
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
	var dead := false


var rng: Rng
var map := Map.new()
var cls := 0
var depth := 1
var tick := 0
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
var next_item := 1
var mobs: Array[Mob] = []
var shots: Array = []                    ## [x, y, vx, vy, damage, life, friendly, pierce, hit ids, kind]
var drops: Array = []                    ## [x, y, gold, item or null]
var zones: Array = []                    ## [x, y, radius, time, delay, damage]
var events: Array = []                   ## [name, x, y, a, b] of the last step, for picture and sound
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
var lit := false                         ## the lantern is relit: the map is won
var lantern := 0.0                       ## 0 to 1 while standing at it
var guards := 0                          ## enemies left in the lantern room
var tune_hit := 1.0                      ## sliders
var tune_hurt := 1.0
var tune_foe_speed := 1.0
var _flow := PackedInt32Array()
var _flow_cell := -1
var _goto_flow := PackedInt32Array()
var _goto_cell := -1
var _guard_ids := {}
var _next_mob := 1


func setup(seed_value: int, hero: int, level := 1, carry := {}) -> void:
	rng = Rng.new(seed_value * 7919 + level)
	cls = hero
	depth = level
	map.build(rng)
	x = map.start_x
	y = map.start_y
	gold = carry.get("gold", 0)
	kills = carry.get("kills", 0)
	gear = carry.get("gear", {}).duplicate()
	bag = carry.get("bag", []).duplicate()
	next_item = carry.get("next_item", 1)
	_refresh_stats()
	hp = max_hp
	_populate()


func carry() -> Dictionary:
	return {"gold": gold, "kills": kills, "gear": gear, "bag": bag, "next_item": next_item}


func _populate() -> void:
	for room: Array in map.rooms:
		var kind: int = room[4]
		if kind == 0:
			continue
		var n := 9 + rng.below(6) + depth
		if kind == 3:
			n = 10 + depth * 2
		for i in n:
			var k := CREEPER
			var r := rng.next()
			if r > 0.62:
				k = HUSK
			if r > 0.84:
				k = SPITTER
			_spawn(k, room)
		if kind == 3 or (kind == 2 and rng.below(2) == 0):
			_spawn(BRUTE, room)


func _spawn(k: int, room: Array) -> void:
	for attempt in 30:
		var px: float = int(room[0]) + rng.span(-float(room[2]), float(room[2]))
		var py: float = int(room[1]) + rng.span(-float(room[3]), float(room[3]))
		if not map.fits(px, py, float(KINDS[k][2])):
			continue
		var m := Mob.new()
		m.id = _next_mob
		_next_mob += 1
		m.kind = k
		m.x = px
		m.y = py
		m.max_hp = float(KINDS[k][0]) * (1.0 + 0.3 * (depth - 1))
		m.hp = m.max_hp
		mobs.append(m)
		if int(room[4]) == 3:
			_guard_ids[m.id] = true
			guards += 1
		return


# ---------------------------------------------------------------- numbers of the hero

func stat(p: String) -> int:
	var v := 0
	for slot: String in gear:
		v += int(gear[slot][p])
	return v


func _refresh_stats() -> void:
	var old := max_hp
	max_hp = (130.0 if cls == SAMURAI else 100.0) + stat("life")
	if hp > 0.0 and tick > 0:
		hp = clampf(hp + maxf(0.0, max_hp - old), 1.0, max_hp)


func speed() -> float:
	return (4.6 if cls == SAMURAI else 4.8) * (1.0 + stat("speed") / 100.0)


func power() -> String:
	return gear.weapon.power if gear.has("weapon") else ""


func _haste() -> float:
	return 1.0 / (1.0 + stat("haste") / 100.0)


func _damage(base: float) -> float:
	var d := base * tune_hit * (1.0 + stat("dmg") / 100.0) * rng.span(0.9, 1.1)
	if rng.next() < 0.05 + stat("crit") / 100.0:
		d *= 2.0
	return d


# ---------------------------------------------------------------- one step

func step(o: Order) -> void:
	events.clear()
	_items(o)
	if dead or lit:
		return
	tick += 1
	cd_attack = maxf(0.0, cd_attack - DT)
	cd_alt = maxf(0.0, cd_alt - DT)
	cd_skill1 = maxf(0.0, cd_skill1 - DT)
	cd_skill2 = maxf(0.0, cd_skill2 - DT)
	cd_dodge = maxf(0.0, cd_dodge - DT)
	cd_tea = maxf(0.0, cd_tea - DT)
	parry = maxf(0.0, parry - DT)
	safe = maxf(0.0, safe - DT)
	combo_time = maxf(0.0, combo_time - DT)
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


func _items(o: Order) -> void:
	if o.equip > 0:
		for i in bag.size():
			if int(bag[i].id) == o.equip and int(bag[i].cls) == cls:
				var it: Dictionary = bag[i]
				bag.remove_at(i)
				if gear.has(it.slot):
					bag.append(gear[it.slot])
				gear[it.slot] = it
				_refresh_stats()
				events.append(["equip", x, y, 0, 0])
				break
	if o.sell > 0:
		for i in bag.size():
			if int(bag[i].id) == o.sell:
				gold += Loot.value(bag[i])
				bag.remove_at(i)
				events.append(["gold", x, y, 0, 0])
				break
	if o.best:
		for i in bag.size():
			var it: Dictionary = bag[i]
			if int(it.cls) == cls and (not gear.has(it.slot) or Loot.score(it) > Loot.score(gear[it.slot])):
				var old: Variant = gear.get(it.slot)
				gear[it.slot] = it
				bag[i] = old
		bag = bag.filter(func(v: Variant) -> bool: return v != null)
		_refresh_stats()
		events.append(["equip", x, y, 0, 0])


## the enemy the hero would hit without an aim: nearest one that can be seen
func nearest(reach: float) -> Mob:
	var best: Mob = null
	var bd := reach * reach
	for m in mobs:
		var dx := m.x - x
		var dy := m.y - y
		var d := dx * dx + dy * dy
		if d < bd and not m.dead and map.sees(x, y, m.x, m.y):
			bd = d
			best = m
	return best


func _face(dx: float, dy: float) -> void:
	var l := sqrt(dx * dx + dy * dy)
	if l > 0.0001:
		fx = dx / l
		fy = dy / l


func _aim(o: Order, reach: float) -> void:
	if o.ax != 0.0 or o.ay != 0.0:
		_face(o.ax, o.ay)
		return
	var m := nearest(reach)
	if m != null:
		_face(m.x - x, m.y - y)


func _hero(o: Order) -> void:
	moving = false
	var mx := o.mx
	var my := o.my
	if mx == 0.0 and my == 0.0 and o.has_goto:
		var w := _way_to(o.gx, o.gy)
		if not w.is_empty():
			mx = float(w[0]) - x
			my = float(w[1]) - y
			var far := sqrt((o.gx - x) * (o.gx - x) + (o.gy - y) * (o.gy - y))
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

	if o.tea and cd_tea <= 0.0 and teas > 0 and hp < max_hp:
		teas -= 1
		cd_tea = 1.0
		hp = minf(max_hp, hp + max_hp * 0.45)
		events.append(["tea", x, y, 0, 0])

	if o.dodge and cd_dodge <= 0.0 and dash <= 0.0:
		var dx := mx
		var dy := my
		if dx == 0.0 and dy == 0.0:
			dx = fx
			dy = fy
		_face(dx, dy)
		_dash(fx, fy, 0.18, 0.0)
		cd_dodge = 0.9 * _haste()
		events.append(["dodge", x, y, 0, 0])

	if dash > 0.0:
		dash -= DT
		_walk(dash_x * 17.0 * DT, dash_y * 17.0 * DT)
		if dash_cut > 0.0:
			for m in mobs:
				if not m.dead and not dash_hit.has(m.id) and _near(m, x, y, 1.1):
					dash_hit[m.id] = true
					_hit(m, _damage(dash_cut), dash_x, dash_y, 0.2)
			if dash <= 0.0 and power() == "moonwake":
				zones.append([x - dash_x * 1.6, y - dash_y * 1.6, 2.0, 0.05, 0.3, 34.0])
		return

	var slow := 1.0
	if cls == SAMURAI:
		_samurai(o)
		if cd_attack > 0.15 or parry > 0.0:
			slow = 0.45
	else:
		_yumi(o)
		if drawn:
			slow = 0.4
		elif cd_attack > 0.12:
			slow = 0.5
	if mx != 0.0 or my != 0.0:
		moving = true
		if cd_attack <= 0.0 and not drawn and whirl <= 0.0:
			_face(mx, my)
		_walk(mx * speed() * slow * DT, my * speed() * slow * DT)


func _samurai(o: Order) -> void:
	if whirl > 0.0:
		whirl -= DT
		if int(whirl / DT) % 9 == 0:
			_sweep(2.3, -1.1, 11.0, 0.15)
			events.append(["whirl", x, y, 2.3, 0])
		return
	if o.alt and cd_alt <= 0.0:
		_aim(o, 3.0)
		parry = 0.35
		cd_alt = 1.4 * _haste()
		events.append(["guard", x, y, fx, fy])
	elif o.skill1 and cd_skill1 <= 0.0:
		_aim(o, 6.0)
		_dash(fx, fy, 0.3, 28.0)
		safe = 0.35
		cd_skill1 = 4.0 * _haste()
		events.append(["dash", x, y, fx, fy])
	elif o.skill2 and cd_skill2 <= 0.0:
		whirl = 0.9
		cd_skill2 = 7.0 * _haste()
	elif o.attack and cd_attack <= 0.0 and parry <= 0.0:
		_aim(o, 3.2)
		combo = combo + 1 if combo_time > 0.0 else 0
		combo_time = 0.8
		var third := combo % 3 == 2
		var reach := 2.5 if third else 2.0
		_sweep(reach, -0.15 if third else 0.35, 24.0 if third else 14.0, 0.35 if third else 0.12)
		cd_attack = 0.5 if third else 0.3
		events.append(["slash3" if third else "slash", x, y, fx, fy])


## everything in front: `cone` is the cosine of half the angle
func _sweep(reach: float, cone: float, base: float, stun: float) -> void:
	for m in mobs:
		if m.dead:
			continue
		var dx := m.x - x
		var dy := m.y - y
		var d := sqrt(dx * dx + dy * dy)
		if d > reach + float(KINDS[m.kind][2]):
			continue
		if d > 0.6 and (dx * fx + dy * fy) / d < cone:
			continue
		_hit(m, _damage(base), dx / maxf(d, 0.01), dy / maxf(d, 0.01), stun)


func _yumi(o: Order) -> void:
	if o.alt and cd_alt <= 0.0:
		_aim(o, 9.0)
		var ax := fx
		var ay := fy
		_arrow(ax, ay, 12.0, false)
		_arrow(ax * C14 - ay * S14, ax * S14 + ay * C14, 12.0, false)
		_arrow(ax * C14 + ay * S14, -ax * S14 + ay * C14, 12.0, false)
		_dash(-ax, -ay, 0.14, 0.0)
		cd_alt = 3.0 * _haste()
		drawn = false
		charge = 0.0
	elif o.skill1 and cd_skill1 <= 0.0:
		var t := _spot(o, 9.0)
		zones.append([t[0], t[1], 2.6, 1.6, 0.25, 13.0])
		cd_skill1 = 6.0 * _haste()
		events.append(["rain", t[0], t[1], 2.6, 0])
	elif o.skill2 and cd_skill2 <= 0.0:
		var t := _spot(o, 8.0)
		for m in mobs:
			if not m.dead and _near(m, t[0], t[1], 2.4):
				_hit(m, _damage(6.0), 0.0, 0.0, 2.2 if m.kind != BRUTE else 0.8)
		cd_skill2 = 8.0 * _haste()
		events.append(["snare", t[0], t[1], 2.4, 0])
	# a tap looses a quick arrow, holding draws a piercing one
	if o.attack and cd_attack <= 0.0:
		_aim(o, 11.0)
		drawn = true
		charge = minf(1.0, charge + DT / 0.6)
		if charge >= 1.0 and o.ax == 0.0 and o.ay == 0.0:
			_loose()                     # with auto aim (touch, pad) a full bow shoots by itself
	elif drawn:
		_loose()


func _loose() -> void:
	var full := charge >= 0.95
	_arrow(fx, fy, 34.0 if full else 12.0, full)
	arrows_loosed += 1
	if power() == "heron" and arrows_loosed % 3 == 0:
		_arrow(fx * C14 - fy * S14, fx * S14 + fy * C14, 12.0, full)
		_arrow(fx * C14 + fy * S14, -fx * S14 + fy * C14, 12.0, full)
	drawn = false
	charge = 0.0
	cd_attack = 0.34
	events.append(["shot_full" if full else "shot", x, y, fx, fy])


## where an area skill lands: along the aim, or on the nearest enemy
func _spot(o: Order, reach: float) -> Array:
	var m := nearest(reach)
	if o.ax != 0.0 or o.ay != 0.0:
		_face(o.ax, o.ay)
		var d := minf(reach, sqrt(o.ax * o.ax + o.ay * o.ay))
		return [x + fx * d, y + fy * d]
	if m != null:
		_face(m.x - x, m.y - y)
		return [m.x, m.y]
	return [x + fx * 4.0, y + fy * 4.0]


func _arrow(dx: float, dy: float, base: float, pierce: bool) -> void:
	var v := 22.0 if pierce else 17.0
	shots.append([x + dx * 0.5, y + dy * 0.5, dx * v, dy * v, _damage(base), 0.75, true, 4 if pierce else 1, {}, 1 if pierce else 0])


func _dash(dx: float, dy: float, time: float, cut: float) -> void:
	dash = time
	dash_x = dx
	dash_y = dy
	dash_cut = cut
	dash_hit = {}
	safe = maxf(safe, time)


func _walk(dx: float, dy: float) -> void:
	if map.fits(x + dx, y, R_HERO):
		x += dx
	if map.fits(x, y + dy, R_HERO):
		y += dy


func _way_to(tx: float, ty: float) -> Array:
	if map.sees(x, y, tx, ty) and map.fits(tx, ty, R_HERO):
		return [tx, ty]
	var cell := int(ty) * Map.W + int(tx)
	if not map.open_at(tx, ty):
		return [tx, ty]
	if cell != _goto_cell:
		_goto_cell = cell
		_goto_flow = map.flow(int(tx), int(ty))
	return map.step_along(_goto_flow, x, y)


func _update_flow() -> void:
	var cell := int(y) * Map.W + int(x)
	if cell != _flow_cell:
		_flow_cell = cell
		_flow = map.flow(int(x), int(y), 30)


func _near(m: Mob, px: float, py: float, r: float) -> bool:
	var dx := m.x - px
	var dy := m.y - py
	var rr := r + float(KINDS[m.kind][2])
	return dx * dx + dy * dy <= rr * rr


func _hit(m: Mob, amount: float, dx: float, dy: float, stun: float) -> void:
	m.hp -= amount
	m.awake = true
	m.hurt = 0.12
	m.stun = maxf(m.stun, stun if m.kind != BRUTE else stun * 0.3)
	var push := 5.0 if m.kind != BRUTE else 1.0
	m.kx += dx * push
	m.ky += dy * push
	events.append(["hit", m.x, m.y, int(amount), m.kind])
	if m.hp <= 0.0:
		_die(m)


func _die(m: Mob) -> void:
	m.dead = true
	kills += 1
	if _guard_ids.erase(m.id):
		guards -= 1
	events.append(["die", m.x, m.y, m.kind, 0])
	var g := int(KINDS[m.kind][7])
	if m.kind == BRUTE or rng.next() < 0.45:
		drops.append([m.x, m.y, g + rng.below(g + 1) + depth, null])
	var chance := 1.0 if m.kind == BRUTE else 0.045
	if rng.next() < chance:
		var it := Loot.roll(rng, next_item, cls, depth, 0.25 if m.kind == BRUTE else 0.0)
		next_item += 1
		drops.append([m.x + 0.3, m.y, 0, it])
		events.append(["loot", m.x, m.y, it.rank, 0])


func _mobs() -> void:
	# who is close to whom, in cells of 2 metres
	var grid := {}
	for m in mobs:
		if m.awake and not m.dead:
			var key := int(m.x * 0.5) + int(m.y * 0.5) * 64
			if not grid.has(key):
				grid[key] = []
			grid[key].append(m)
	for m in mobs:
		if m.dead:
			continue
		m.hurt = maxf(0.0, m.hurt - DT)
		var dx := x - m.x
		var dy := y - m.y
		var d := sqrt(dx * dx + dy * dy)
		if not m.awake:
			if d < 10.0 and map.sees(m.x, m.y, x, y):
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
		var reach: float = k[4]
		var in_reach := d <= reach + R_HERO + r * 0.5 if m.kind != SPITTER else d <= reach and map.sees(m.x, m.y, x, y)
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
			if m.kind == SPITTER and in_reach and d < 4.0:
				vx = -dx
				vy = -dy
				want = 1.0
			elif not (in_reach if m.kind == SPITTER else d <= reach + R_HERO + r * 0.5 - 0.1):
				want = 1.0
				if map.sees(m.x, m.y, x, y):
					vx = dx
					vy = dy
				else:
					var w := map.step_along(_flow, m.x, m.y)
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


func _push(m: Mob, dx: float, dy: float) -> void:
	var r := minf(0.45, float(KINDS[m.kind][2]))
	if map.fits(m.x + dx, m.y, r):
		m.x += dx
	if map.fits(m.x, m.y + dy, r):
		m.y += dy


func _strike(m: Mob, d: float, dx: float, dy: float) -> void:
	var k: Array = KINDS[m.kind]
	var amount := float(k[3]) * (1.0 + 0.2 * (depth - 1))
	if m.kind == SPITTER:
		shots.append([m.x, m.y, dx * 7.0, dy * 7.0, amount, 1.6, false, 1, {}, 2])
		events.append(["spit", m.x, m.y, 0, 0])
		return
	if d > float(k[4]) + R_HERO + float(k[2]):
		return
	if m.kind == BRUTE:
		events.append(["slam", m.x, m.y, 2.0, 0])
	if parry > 0.0:
		m.stun = 1.6 if m.kind != BRUTE else 0.9
		events.append(["parry", x, y, 0, 0])
		_hit(m, _damage(18.0), -dx, -dy, m.stun)
		return
	_hurt(amount)


func _hurt(amount: float) -> void:
	if safe > 0.0 or dead:
		return
	amount *= tune_hurt
	hp -= amount
	events.append(["hurt", x, y, int(amount), 0])
	if hp <= 0.0:
		hp = 0.0
		dead = true
		events.append(["death", x, y, 0, 0])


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
			var hit: Dictionary = s[8]
			for m in mobs:
				if not m.dead and not hit.has(m.id) and _near(m, s[0], s[1], 0.15):
					hit[m.id] = true
					var v := sqrt(s[2] * s[2] + s[3] * s[3])
					_hit(m, s[4], s[2] / v, s[3] / v, 0.05)
					s[7] -= 1
					if s[7] <= 0:
						gone = true
						break
		else:
			var dx: float = s[0] - x
			var dy: float = s[1] - y
			if dx * dx + dy * dy < 0.22:
				if parry > 0.0:
					events.append(["parry", x, y, 0, 0])
				else:
					_hurt(s[4])
				gone = true
		if not gone:
			keep.append(s)
	shots = keep


## arrow rain and the second cut of Moonwake: wait, then hit again and again until the time is over
func _zones() -> void:
	var keep: Array = []
	for z: Array in zones:
		z[4] -= DT
		if z[4] <= 0.0:
			z[4] = 0.3
			events.append(["burst", z[0], z[1], z[2], 0])
			for m in mobs:
				if not m.dead and _near(m, z[0], z[1], z[2]):
					_hit(m, _damage(z[5]), 0.0, 0.0, 0.1)
		z[3] -= DT
		if z[3] > 0.0:
			keep.append(z)
	zones = keep


func _drops() -> void:
	var keep: Array = []
	for d: Array in drops:
		var dx: float = x - d[0]
		var dy: float = y - d[1]
		var dd := dx * dx + dy * dy
		if d[3] == null and dd < 6.0 and dd > 0.0001:        # gold flies to the hero
			var l := sqrt(dd)
			d[0] += dx / l * 9.0 * DT
			d[1] += dy / l * 9.0 * DT
		if dd < 0.6:
			if d[3] == null:
				gold += int(d[2])
				events.append(["gold", x, y, int(d[2]), 0])
			else:
				var it: Dictionary = d[3]
				events.append(["take", x, y, it.rank, it.name])
				if not gear.has(it.slot):
					gear[it.slot] = it
					_refresh_stats()
				else:
					bag.append(it)
		else:
			keep.append(d)
	drops = keep


## the lantern lights when its guards are gone and the hero stays beside it
func _lantern_step() -> void:
	var dx := x - map.end_x
	var dy := y - map.end_y
	if guards <= 0 and dx * dx + dy * dy < 5.0:
		lantern = minf(1.0, lantern + DT / 1.5)
		if lantern >= 1.0:
			lit = true
			teas = mini(3, teas + 1)
			events.append(["lit", map.end_x, map.end_y, 0, 0])
	else:
		lantern = maxf(0.0, lantern - DT)


func state_hash() -> int:
	var h := 2166136261
	var values := [tick, int(x * 1000.0), int(y * 1000.0), int(hp * 10.0), gold, kills, rng.a, mobs.size(), shots.size(), drops.size(), bag.size()]
	for m in mobs:
		values.append(int(m.x * 1000.0))
		values.append(int(m.y * 1000.0))
		values.append(int(m.hp * 10.0))
	for v: int in values:
		h = ((h ^ (v & 0xffffffff)) * 16777619) & 0xffffffff
	return h
