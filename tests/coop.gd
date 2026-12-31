extends RefCounted
## Tests of the rules for several heroes: the same orders give the same state, bad orders do nothing,
## falling, helping up, leaving and coming back, going on together, and how long groups need.
const Party := preload("res://rules/party.gd")
const Sim := preload("res://rules/sim.gd")
const Bot := preload("res://tests/bot.gd")


## what a simple player does in a group: help who has fallen, else fight as when alone
static func wish(bot: Bot, p: Party, slot: int) -> Sim.Order:
	p.h = p.heroes[slot]
	var a := p.h
	var o := bot.order(p)
	if p.lit:
		o = Sim.Order.new()
	elif not a.dead:
		var foe := p.nearest(3.0)
		for f in p.heroes:
			if f != a and f.here and f.dead and foe == null:
				o = Sim.Order.new()
				o.has_goto = true
				o.gx = f.x
				o.gy = f.y
				o.tea = a.hp < a.max_hp * 0.4
	p.h = p.heroes[p.mine]
	return o


## orders and wishes of all bots for one turn of three ticks
static func turn(p: Party, bots: Array, last: Array) -> void:
	for s in bots.size():
		var a := p.heroes[s]
		if not a.here:
			continue
		var o := wish(bots[s], p, s)
		if o.learn != "":
			p.input(s, ["do", "learn", o.learn])
		if p.ticks % 600 < 3:
			p.input(s, ["do", "best", true])
		if p.lit and p.rest > 60 and not p.ready[s]:
			p.input(s, ["ready"])
		var d := Party.pack(o, p.ticks)
		if d.slice(1) != last[s] or p.age[s] > 57:
			last[s] = d.slice(1)
			p.input(s, d)
	for i in 3:
		p.step_all()


static func play(seed_value: int, classes: Array, goal: int, limit: int, hard := "normal") -> Party:
	var p := Party.new()
	p.begin(seed_value, classes, goal, hard)
	var bots: Array = []
	var last: Array = []
	for i in classes.size():
		bots.append(Bot.new())
		last.append([])
	while not p.over and p.ticks < limit:
		turn(p, bots, last)
	return p


static func run(matches: int) -> bool:
	var ok := true
	var say := func(good: bool, what: String) -> bool:
		if not good:
			print("FAIL ", what)
		return good
	# the same orders, the same state
	var a := play(11, [0, 1, 0], 0, 2400)
	var b := play(11, [0, 1, 0], 0, 2400)
	ok = say.call(a.state_hash() == b.state_hash(), "three heroes: same orders, other state") and ok
	print("COOP hash %d, felled %d, province %d" % [a.state_hash(), a.felled, a.depth])
	# whose picture it is does not matter
	var c := Party.new()
	c.mine = 1
	c.begin(5, [0, 1], 0, "normal")
	var d := Party.new()
	d.begin(5, [0, 1], 0, "normal")
	for i in 300:
		for p: Party in [c, d]:
			p.input(0, [i, 1, 100, 0, 0, 0, 0, 0])
			p.input(1, [i, 1, 80, 30, 0, 0, 0, 0])
			p.step_all()
	ok = say.call(c.state_hash() == d.state_hash(), "the picture changes the rules") and ok
	# nonsense does nothing
	var h := d.state_hash()
	for bad: Variant in [null, 1, "x", [], {}, [null], ["do"], ["do", "x", 1], ["do", "learn", 5], ["do", "equip", "a"], ["do", "buy", 99999], ["do", "gamble", true], ["gone", 0], ["gone", 9], ["gone", "a"], ["ready"], [1, 2], [1, "a", 0, 0, 0, 0, 0, 0], [1.5, 1, 1, 1, 1, 1, 1, 1], ["here"]]:
		d.input(0, bad)
	d.input(-1, ["leave"])
	d.input(7, ["leave"])
	ok = say.call(d.state_hash() == h, "nonsense changed something") and ok
	d.input(0, [1, 1 << 30, 999999, -999999, 99999999, 1, -5, 99999999])
	d.step_all()
	ok = say.call(d.heroes[0].x > 0.0 and d.heroes[0].x < 96.0, "a wild order moves a hero out of the land") and ok
	# down, helped up, all down
	var e := Party.new()
	e.begin(5, [0, 1], 0, "normal")
	e.mobs.clear()
	e.heroes[0].safe = 0.0
	e.h = e.heroes[0]
	e._hurt(9999.0)
	ok = say.call(e.heroes[0].dead and e.standing() == 1, "a hero falls") and ok
	for i in 200:
		e.step_all()
	ok = say.call(not e.heroes[0].dead and e.heroes[0].hp > 30.0, "a friend helps him up") and ok
	for s in 2:
		e.heroes[s].safe = 0.0
		e.heroes[s].gold = 100
		e.h = e.heroes[s]
		e._hurt(9999.0)
	for i in Party.FALL + 2:
		e.step_all()
	ok = say.call(e.standing() == 2 and e.tries == 1 and e.depth == 1 and e.heroes[1].gold == 80, "all fall: the province again, a fifth of the gold lost") and ok
	# away, back, gone for good
	e.input(1, ["gone", 0])
	ok = say.call(e.heroes[0].here, "nobody is sent away who has just spoken") and ok
	for i in Party.SILENT + 5:
		e.input(1, [i, 0, 0, 0, 0, 0, 0, 0])
		e.step_all()
	e.input(1, ["gone", 0])
	ok = say.call(not e.heroes[0].here, "a silent hero steps out") and ok
	e.input(0, ["here"])
	ok = say.call(e.heroes[0].here and not e.heroes[0].dead, "and comes back") and ok
	# the lantern: together, or after a while
	e.guards = 0
	e.heroes[1].x = e.map.end_x
	e.heroes[1].y = e.map.end_y
	for i in 100:
		e.step_all()
	ok = say.call(e.lit, "one hero lights the lantern") and ok
	e.input(0, ["ready"])
	e.step_all()
	ok = say.call(e.lit, "one alone does not go on") and ok
	e.input(1, ["ready"])
	e.step_all()
	ok = say.call(e.depth == 2 and not e.lit, "both go on") and ok
	e.input(0, ["leave"])
	e.input(0, ["here"])
	ok = say.call(not e.heroes[0].here and not e.over, "who has left does not come back") and ok
	e.input(1, ["leave"])
	ok = say.call(e.over, "the last one closes it") and ok
	# how long do groups need, how often do they fall, and what does a step cost
	for group: Array in [[0], [1], [0, 1], [0, 0, 1], [0, 1, 0, 1]]:
		var time := 0
		var lost := 0
		var far := 0
		var level := 0
		var usec := Time.get_ticks_usec()
		var all := 0
		for i in matches:
			var p := play(300 + i, group, 1, 60 * 300)
			time += p.ticks
			all += p.ticks
			lost += p.tries
			far += p.depth if p.won else p.depth - 1
			level += p.heroes[0].level
		print("COOP group %s: provinces %.2f of 1, %.0f s each, lost %.1f a match, level %.1f, step %.2f ms" % [group, far / float(matches), time / 60.0 / maxi(1, far), lost / float(matches), level / float(matches), (Time.get_ticks_usec() - usec) / 1000.0 / all])
	print("COOP OK" if ok else "COOP FAILED")
	return ok
