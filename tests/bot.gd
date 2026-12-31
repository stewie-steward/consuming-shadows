extends RefCounted
## A simple player for the tests: fights what it sees, else walks to the next guard, then to the lantern.
const Sim := preload("res://rules/sim.gd")
const Skills := preload("res://rules/skills.gd")


func order(sim: Sim) -> Sim.Order:
	var o := Sim.Order.new()
	o.best = sim.tick % 600 == 599
	if sim.points() > 0:
		var low := 99
		for s: Dictionary in Skills.of(sim.h.cls):
			if sim.rank(s.id) < mini(low, int(s.max)) and Skills.open(sim.h.cls, sim.h.ranks, s):
				low = sim.rank(s.id)
				o.learn = s.id
	o.tea = sim.h.hp < sim.h.max_hp * 0.4
	var m := sim.nearest(9.0 if sim.h.cls == Sim.YUMI else 5.0)
	if m != null:
		var dx := m.x - sim.h.x
		var dy := m.y - sim.h.y
		var d := sqrt(dx * dx + dy * dy)
		o.ax = dx
		o.ay = dy
		if sim.h.cls == Sim.SAMURAI:
			o.attack = d < 2.2
			if not o.attack:
				o.has_goto = true
				o.gx = m.x
				o.gy = m.y
			o.skill1 = d > 3.0
			o.skill2 = d < 2.0
			o.alt = m.wind > 0.0 and m.wind < 0.2
		else:
			o.attack = sim.tick % 30 < 24
			o.alt = d < 2.5
			o.skill1 = true
			o.skill2 = d < 5.0
			if d < 4.0:
				o.mx = -dx / d
				o.my = -dy / d
		o.dodge = m.kind == Sim.BRUTE and m.wind > 0.0 and d < 3.0
		return o
	o.has_goto = true
	o.gx = sim.map.end_x
	o.gy = sim.map.end_y
	if sim.guards > 0:
		var best := 1.0e12
		for g in sim.mobs:
			if sim._guard_ids.has(g.id):
				var d := (g.x - sim.h.x) * (g.x - sim.h.x) + (g.y - sim.h.y) * (g.y - sim.h.y)
				if d < best:
					best = d
					o.gx = g.x
					o.gy = g.y
	return o
