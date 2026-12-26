extends RefCounted
## One province as a line of text: the seed, what the hero carried in, and every order given.
## The rules are repeatable, so playing the orders again gives the same fight.
const Sim := preload("res://rules/sim.gd")
const Look := preload("res://view/look.gd")
const PREFIX := "CNS"
const RULES := 1                          ## goes up with every change of the rules: older codes are then refused
const LONGEST := 90000                    ## steps a code may have
const FLAGS: Array[String] = ["attack", "alt", "skill1", "skill2", "dodge", "tea", "has_goto", "best", "forget", "gamble", "refill"]


class Record:
	var seed_value := 0
	var cls := 0
	var depth := 1
	var carry := {}
	var tune := [1.0, 1.0, 1.0]
	var steps: Array = []                  ## [packed order, times in a row]
	var count := 0
	var end_hash := 0


## the order as small whole numbers; the game itself plays the rounded order, so a replay cannot drift
static func pack(o: Sim.Order, paused: bool) -> Array:
	var f := 0
	for i in FLAGS.size():
		if o.get(FLAGS[i]):
			f |= 1 << i
	if paused:
		f |= 1 << FLAGS.size()
	return [f, roundi(clampf(o.mx, -1.0, 1.0) * 100.0), roundi(clampf(o.my, -1.0, 1.0) * 100.0), roundi(clampf(o.ax, -30.0, 30.0) * 100.0), roundi(clampf(o.ay, -30.0, 30.0) * 100.0), roundi(o.gx * 100.0) if o.has_goto else 0, roundi(o.gy * 100.0) if o.has_goto else 0, o.equip, o.sell, o.buy, o.learn]


static func unpack(p: Array) -> Sim.Order:
	var o := Sim.Order.new()
	for i in FLAGS.size():
		o.set(FLAGS[i], (int(p[0]) & (1 << i)) != 0)
	o.mx = int(p[1]) / 100.0
	o.my = int(p[2]) / 100.0
	o.ax = int(p[3]) / 100.0
	o.ay = int(p[4]) / 100.0
	o.gx = int(p[5]) / 100.0
	o.gy = int(p[6]) / 100.0
	o.equip = int(p[7])
	o.sell = int(p[8])
	o.buy = int(p[9])
	o.learn = str(p[10])
	return o


static func paused(p: Array) -> bool:
	return (int(p[0]) & (1 << FLAGS.size())) != 0


static func note(r: Record, p: Array) -> void:
	r.count += 1
	if not r.steps.is_empty() and r.steps[-1][0] == p:
		r.steps[-1][1] += 1
	else:
		r.steps.append([p, 1])


## runs one recorded order on the game, also one given while a page was open
static func step(sim: Sim, p: Array) -> void:
	if paused(p):
		var lit := sim.lit
		sim.lit = true
		sim.step(unpack(p))
		sim.lit = lit
	else:
		sim.step(unpack(p))


static func begin(r: Record) -> Sim:
	var sim := Sim.new()
	sim.setup(r.seed_value, r.cls, r.depth, r.carry.duplicate(true))
	sim.tune_hit = r.tune[0]
	sim.tune_hurt = r.tune[1]
	sim.tune_foe_speed = r.tune[2]
	return sim


static func write(r: Record) -> String:
	var raw := var_to_bytes([r.seed_value, r.cls, r.depth, r.carry, r.tune, r.steps, r.end_hash])
	var text := Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_DEFLATE))
	return "%s%d-%d-%08x-%s" % [PREFIX, RULES, raw.size(), text.hash(), text]


## the record, or null when the text is not a whole code of these rules
static func read(text: String) -> Record:
	var part := text.strip_edges().split("-", true, 3)
	if part.size() != 4 or part[0] != "%s%d" % [PREFIX, RULES] or not part[1].is_valid_int() or part[3].length() > 600000 or part[2] != "%08x" % part[3].hash():
		return null
	var size := int(part[1])
	if size < 16 or size > 6000000 or RegEx.create_from_string("^[A-Za-z0-9+/=]+$").search(part[3]) == null:
		return null
	var raw := Marshalls.base64_to_raw(part[3]).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != size:
		return null
	var v: Variant = bytes_to_var(raw)          # plain values only, never objects
	if not v is Array or v.size() != 7 or not (v[0] is int and v[1] is int and v[2] is int and v[3] is Dictionary and v[4] is Array and v[5] is Array and v[6] is int):
		return null
	if v[1] < 0 or v[1] > 1 or v[2] < 1 or v[2] > 999 or v[4].size() != 3:
		return null
	var r := Record.new()
	r.seed_value = v[0]
	r.cls = v[1]
	r.depth = v[2]
	r.carry = v[3]
	r.tune = v[4]
	r.end_hash = v[6]
	for s: Variant in v[5]:
		if not (s is Array and s.size() == 2 and s[0] is Array and s[0].size() == 11 and s[1] is int and s[1] > 0):
			return null
		r.steps.append(s)
		r.count += s[1]
		if r.count > LONGEST:
			return null
	return r
