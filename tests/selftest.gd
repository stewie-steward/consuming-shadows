extends RefCounted
## Rule tests without a picture: every map has a way through, the same orders give the same hash,
## and a simple player can finish a province with both heroes.
const Sim := preload("res://rules/sim.gd")
const Map := preload("res://rules/map.gd")
const Rng := preload("res://rules/rng.gd")
const Bot := preload("res://tests/bot.gd")


static func _play(seed_value: int, cls: int, steps: int, mercy: bool) -> Sim:
	var sim := Sim.new()
	sim.setup(seed_value, cls)
	if mercy:
		sim.tune_hurt = 0.3
	var bot := Bot.new()
	for i in steps:
		if sim.lit or sim.h.dead:
			break
		sim.step(bot.order(sim))
	return sim


## magic reflection: the skill gives the damage, gear only a few percent of it
static func _reflect() -> bool:
	var sim := Sim.new()
	sim.setup(5, 0)
	var piece := {"slot": "charm", "power": "", "reflect": 25}
	var many := {"slot": "head", "power": "", "reflect": 400}
	var ok := true
	if sim.reflect_power() != 0.0:
		print("FAIL reflection without skill or gear")
		ok = false
	sim.h.ranks["reflect"] = 4
	var base := sim.reflect_power()
	sim.h.gear["charm"] = piece
	var geared := sim.reflect_power()
	sim.h.gear["head"] = many
	var capped := sim.reflect_power()
	if not (geared > base and geared <= base * 1.26 and capped <= base * 1.31):
		print("FAIL reflection: skill %.1f, with gear %.1f, capped %.1f" % [base, geared, capped])
		ok = false
	print("SELFTEST reflection: rank 4 skill %.1f, with a +25%% piece %.1f, at the cap %.1f" % [base, geared, capped])
	return ok


static func run(matches: int) -> bool:
	var ok := true
	for s in 600:
		var map := Map.new()
		map.build(Rng.new(s * 7919 + 1), s % 9)
		var flow := map.flow(int(map.start_x), int(map.start_y))
		for room: Array in map.rooms:
			if flow[int(room[1]) * Map.W + int(room[0])] < 0:
				print("FAIL map %d: a room cannot be reached" % s)
				ok = false
	print("SELFTEST maps 600 checked over 9 zones")
	ok = _reflect() and ok
	for cls in 2:
		var a := _play(11, cls, 3600, false)
		var b := _play(11, cls, 3600, false)
		if a.state_hash() != b.state_hash():
			print("FAIL same orders, other state (hero %d)" % cls)
			ok = false
		print("SELFTEST hash hero %d: %d (kills %d, tick %d)" % [cls, a.state_hash(), a.h.kills, a.tick])
		var won := 0
		var lost := 0
		var ticks := 0
		var usec := Time.get_ticks_usec()
		var steps := 0
		for i in matches:
			var sim := _play(100 + i, cls, 36000, false)
			steps += sim.tick
			if sim.lit:
				won += 1
				ticks += sim.tick
			elif sim.h.dead:
				lost += 1
		var mean := (Time.get_ticks_usec() - usec) / 1000.0 / maxi(1, steps)
		print("SELFTEST hero %d: %d provinces, won %d, died %d, stuck %d, mean %.0f s, step %.3f ms" % [cls, matches, won, lost, matches - won - lost, ticks * Sim.DT / maxi(1, won), mean])
		if won == 0:
			print("FAIL hero %d never wins" % cls)
			ok = false
	# ten provinces in a row: skills, the trader and both Void provinces
	for cls in 2:
		var carry := {}
		var line: Array[String] = []
		for depth in range(1, 11):
			var sim := Sim.new()
			sim.setup(4242, cls, depth, carry)
			sim.tune_hurt = 0.4
			var bot := Bot.new()
			if not sim.h.shop.is_empty():
				var o := Sim.Order.new()
				o.buy = sim.h.shop[0].id
				o.gamble = true
				sim.step(o)
			for i in 36000:
				if sim.lit or sim.h.dead:
					break
				sim.step(bot.order(sim))
			line.append("%d %s %s lv%d" % [depth, Map.ZONE_NAMES[sim.zone], "won" if sim.lit else ("died" if sim.h.dead else "stuck"), sim.h.level])
			if not sim.lit and matches > 4:
				print("note: hero %d did not finish province %d" % [cls, depth])
			carry = sim.carry().duplicate(true)
			carry.erase("shop")
		print("SELFTEST run hero %d: %s" % [cls, ", ".join(line)])
		if not line[4].contains("won"):
			print("note: hero %d did not clear the Void in the test run" % cls)
	print("SELFTEST OK" if ok else "SELFTEST FAILED")
	return ok
