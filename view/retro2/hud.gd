extends Control
## "Retro 2": the head-up display of the first painted look (the advice still names the controls in use).
## What lies over the level: life, gold, goal, small map, numbers that fly up, messages and the first hints.
const Look := preload("res://view/retro2/look.gd")
const Sim := preload("res://rules/sim.gd")
const Map := preload("res://rules/map.gd")

var app
var world
var step_ms := 0.0
var pad := false                         ## the last thing pressed was on a gamepad: its buttons are named
var _numbers: Array = []                 ## [world x, world y, text, age, colour, size]
var _messages: Array = []                ## [text, age, colour]
var _seen: Image
var _seen_tex: ImageTexture
var _seen_at := Vector2i(-1, -1)
var _hurt := 0.0
var _age := 0.0
var _tip: Array = []                   ## the advice on screen (keys, gamepad, touch), and how long it has been there
var _tip_age := 0.0
var _told := {}


func _ready() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		pad = true
	elif e is InputEventKey or (e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION):
		pad = false


func start() -> void:
	_numbers.clear()
	_messages.clear()
	_seen = Image.create_empty(Map.W, Map.H, false, Image.FORMAT_RGBA8)
	_seen_tex = ImageTexture.create_from_image(_seen)
	_seen_at = Vector2i(-1, -1)
	_age = 0.0
	_hurt = 0.0
	_tip = []
	_told.clear()


func say(text: String, col := Look.TEXT) -> void:
	_messages.append([text, 0.0, col])
	if _messages.size() > 4:
		_messages.pop_front()


func event(e: Array, own := true) -> void:
	match str(e[0]):
		"hit":
			if _numbers.size() < 40:
				var tick: bool = e.size() > 5          # a lasting zone hitting again and again
				_numbers.append([e[1], e[2], str(e[3]), 0.0, Color("ffb066") if tick else Look.TEXT, 22 if tick else 30])
		"hurt":
			_hurt = 1.0 if own else _hurt
			_numbers.append([e[1], e[2], str(e[3]), 0.0, Look.DANGER, 40 if own else 26])
		"gold":
			if int(e[3]) > 0:
				_numbers.append([e[1], e[2], "+%d" % int(e[3]), 0.0, Look.GOLD, 30])
		"take":
			say("Found: %s" % e[4], Look.RANK_COLORS[int(e[3])])
		"parry":
			_numbers.append([e[1], e[2], "PARRY", 0.0, Look.ACCENT, 40])
		"level":
			say("Level %d  -  a skill point is yours" % int(e[3]), Look.GOLD)
		"lit":
			say("The lantern burns. The colour is back.", Look.GOLD)


func _reveal(sim: Sim) -> void:
	var at := Vector2i(int(sim.h.x), int(sim.h.y))
	if at == _seen_at:
		return
	_seen_at = at
	for y in range(maxi(0, at.y - 9), mini(Map.H, at.y + 10)):
		for x in range(maxi(0, at.x - 11), mini(Map.W, at.x + 12)):
			if sim.map.open_cell(x, y):
				_seen.set_pixel(x, y, Color(Look.MUTED, 0.75))
	_seen_tex.update(_seen)


func _process(dt: float) -> void:
	visible = app.sim != null and not app.away and app.demo == ""
	if not visible:
		return
	if app.playing() or app.online != null:
		_age += dt
		_hurt = maxf(0.0, _hurt - dt * 3.0)
		for n: Array in _numbers:
			n[3] += dt
		for m: Array in _messages:
			m[1] += dt
		_numbers = _numbers.filter(func(n: Array) -> bool: return n[3] < 0.7)
		_messages = _messages.filter(func(m: Array) -> bool: return m[1] < 4.0)
		_reveal(app.sim)
		_tips(app.sim, dt)
	queue_redraw()


## one short piece of advice when it is first needed: the first enemy, the first hit, the first low life
func _tips(sim: Sim, dt: float) -> void:
	_tip_age += dt
	var low: bool = sim.h.hp < sim.h.max_hp * 0.55 and not _told.has("tea")   # the tea cannot wait
	if sim.depth != 1 or app.bot != null or (not _tip.is_empty() and _tip_age < 5.0 and not low):
		return
	_tip = []
	var near := false
	for m in sim.mobs:
		if not m.dead and m.awake and Vector2(m.x - sim.h.x, m.y - sim.h.y).length() < 9.0:
			near = true
			break
	if low:
		_told["tea"] = true
		_tip = ["press Q.", "press cross up.", "tap TEA."].map(func(w: String) -> String: return "Low life! Heal with your tea: " + w)
	elif near and not _told.has("dodge"):
		_told["dodge"] = true
		_tip = ["Space", "B", "DODGE"].map(func(w: String) -> String: return "Enemies! " + w + " rolls you out of the way of a blow.")
	elif sim.h.hp < sim.h.max_hp and not _told.has("hit"):
		_told["hit"] = true
		var samurai: bool = sim.h.cls == Sim.SAMURAI
		var does := ": block, and throw the attacker back if you time it." if samurai else ": a volley that holds them off."
		_tip = ["Right click", "LB", "BLOCK" if samurai else "VOLLEY"].map(func(w: String) -> String: return w + does)
	_tip_age = 0.0


## an arrow at the edge of the picture towards the lantern, as long as it is out of sight
func _lantern_arrow(sim: Sim) -> void:
	var to := Vector2(sim.map.end_x - sim.h.x, sim.map.end_y - sim.h.y)
	if to.length() < 2.0:
		return
	var at: Vector3 = Vector3(sim.map.end_x, 1.5, sim.map.end_y)
	if not world.camera.is_position_behind(at) and Rect2(120, 150, 1680, 700).has_point(world.camera.unproject_position(at)):
		return
	var here := Vector3(sim.h.x, 1.0, sim.h.y)
	var dir: Vector2 = (world.camera.unproject_position(here + Vector3(to.x, 0, to.y).normalized() * 2.0) - world.camera.unproject_position(here)).normalized()
	var p := Vector2(960, 520) + Vector2(dir.x * 620.0, dir.y * 320.0)
	var side := dir.orthogonal()
	draw_colored_polygon(PackedVector2Array([p + dir * 34.0, p - dir * 14.0 + side * 26.0, p - dir * 14.0 - side * 26.0]), Look.GOLD)
	Look.text(self, p + Vector2(0, 62), "LANTERN", 24, Look.GOLD, 1)


## the others: name and life over their heads, an arrow at the edge for who is out of sight
func _friends(sim: Sim) -> void:
	var on = app.online
	for a in sim.heroes:
		if not a.here:
			continue
		var col: Color = on.COLORS[a.slot % on.COLORS.size()]
		var own: bool = a.slot == sim.h.slot
		var head := Vector3(a.x, 0.9 if a.dead else 2.7, a.y)
		var p: Vector2 = world.camera.unproject_position(head)
		var inside: bool = not world.camera.is_position_behind(head) and Rect2(40, 130, 1840, 850).has_point(p)
		if own and not a.dead:
			continue
		if inside:
			if a.dead:
				Look.text(self, p + Vector2(0, -8), "DOWN" if own else "%s: HELP" % on.names[a.slot], 28, Look.DANGER, 1)
				_bar(Rect2(p.x - 70, p.y, 140, 20), a.help / 3.0, Look.OK)
			else:
				Look.text(self, p + Vector2(0, -8), on.names[a.slot], 26, col, 1)
				_bar(Rect2(p.x - 60, p.y, 120, 18), a.hp / a.max_hp, Color("d8404a"))
			continue
		var here := Vector3(sim.h.x, 1.0, sim.h.y)
		var to := Vector3(a.x - sim.h.x, 0, a.y - sim.h.y)
		if to.length() < 0.5:
			continue
		var dir: Vector2 = (world.camera.unproject_position(here + to.normalized() * 2.0) - world.camera.unproject_position(here)).normalized()
		var q := Vector2(960, 540) + Vector2(dir.x * 700.0, dir.y * 360.0)
		var side := dir.orthogonal()
		draw_colored_polygon(PackedVector2Array([q + dir * 30.0, q - dir * 12.0 + side * 22.0, q - dir * 12.0 - side * 22.0]), Look.DANGER if a.dead else col)
		Look.text(self, q + Vector2(0, 54), "%s%s" % [on.names[a.slot], " IS DOWN" if a.dead else ""], 24, Look.DANGER if a.dead else col, 1)


func _bar(r: Rect2, part: float, col: Color) -> void:
	Look.panel(self, r, Color(Look.BG2, 0.75), Color(Look.LINE, 0.7), 2.0, 10.0)
	if part > 0.0:
		var inner := r.grow(-5.0)
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(part, 0.0, 1.0), inner.size.y)), col)


func _draw() -> void:
	if app.sim == null:
		return
	var sim: Sim = app.sim
	var touch: bool = app.touch.enabled
	if _hurt > 0.0 and not app.menu.prefs.video.calm:
		draw_rect(Rect2(0, 0, 1920, 1080), Color(Look.DANGER, _hurt * 0.55), false, 18.0)
	for n: Array in _numbers:
		var p: Vector2 = world.camera.unproject_position(Vector3(n[0], 1.6 + float(n[3]) * 1.4, n[1]))
		Look.text(self, p, n[2], n[5], Color(n[4], 1.0 - float(n[3]) / 0.7 * 0.7), 1)

	if app.online != null:
		_friends(sim)
	_bar(Rect2(30, 26, 460, 40), sim.h.hp / sim.h.max_hp, Color("d8404a"))
	Look.text(self, Vector2(260, 56), "%d / %d" % [ceili(sim.h.hp), int(sim.h.max_hp)], 28, Look.TEXT, 1)
	draw_rect(Rect2(36, 70, 448, 7), Color(Look.BG2, 0.8))
	draw_rect(Rect2(36, 70, 448.0 * clampf(float(sim.h.xp) / sim.xp_needed(), 0.0, 1.0), 7), Look.GOLD)
	Look.text(self, Vector2(505, 56), "LV %d" % sim.h.level, 30, Look.GOLD)
	if sim.points() > 0 and not touch:
		Look.text(self, Vector2(505, 92), "%s: %d to spend" % ["Cross left" if pad else "T", sim.points()], 24, Look.OK)
	draw_texture_rect(Look.icon("i_gold"), Rect2(28, 78, 40, 40), false)
	Look.text(self, Vector2(74, 108), "%d" % sim.h.gold, 32, Look.GOLD)
	Look.round_icon(self, Vector2(250, 97), 20.0, "a_tea")
	Look.text(self, Vector2(278, 108), "%d" % sim.h.teas, 32, Look.OK)
	if not touch:
		if not pad:
			Look.panel(self, Rect2(308, 82, 34, 32), Color(Look.BG1, 0.85), Color(Look.OK, 0.8), 2.0, 6.0)
			Look.text(self, Vector2(325, 107), "Q", 24, Look.TEXT, 1)
	if not sim.h.bag.is_empty():
		Look.text(self, Vector2(370, 108), "BAG %d" % sim.h.bag.size(), 32, Look.ACCENT)

	var goal := "Cut down the guards at the lantern: %d left" % sim.guards
	if sim.guards <= 0:
		goal = "Stand by the lantern"
	Look.text(self, Vector2(960, 46), "PROVINCE %d  -  %s" % [sim.depth, Map.ZONE_NAMES[sim.zone]], 30, Look.VOID if sim.zone == Map.VOID else Look.ACCENT, 1)
	Look.text(self, Vector2(960, 84), goal, 28, Look.TEXT, 1)
	if sim.lantern > 0.0 and not sim.lit:
		_bar(Rect2(810, 100, 300, 24), sim.lantern, Look.GOLD)

	# small map with the way to the lantern
	var mr := Rect2(30, 130, Map.W * 2.6, Map.H * 2.6)
	if touch:
		mr = Rect2(30, 130, Map.W * 2.2, Map.H * 2.2)
	draw_rect(mr, Color(Look.BG2, 0.45))
	draw_texture_rect(_seen_tex, mr, false)
	var s := mr.size.x / Map.W
	var goal_at := mr.position + Vector2(sim.map.end_x, sim.map.end_y) * s
	draw_circle(goal_at, 7.0, Look.GOLD)
	draw_arc(goal_at, 11.0, 0.0, TAU, 20, Look.GOLD, 2.0)
	Look.text(self, Vector2(mr.position.x, mr.end.y + 24), "Gold ring: the lantern", 20, Look.MUTED)
	_lantern_arrow(sim)
	if app.online != null:
		for a in sim.heroes:
			if a.here and a.slot != sim.h.slot:
				draw_circle(mr.position + Vector2(a.x, a.y) * s, 5.0, app.online.COLORS[a.slot % 4])
		var note: Array = app.online.note()
		if not note.is_empty():
			Look.text(self, Vector2(960, 420), note[0], 64, Look.DANGER, 1)
			Look.text(self, Vector2(960, 470), note[1], 32, Look.TEXT, 1)
	draw_circle(mr.position + Vector2(sim.h.x, sim.h.y) * s, 5.0, Look.DANGER)
	if sim.has_trader:
		draw_circle(mr.position + Vector2(sim.trader_x, sim.trader_y) * s, 4.0, Look.OK)
	if sim.at_trader() and not touch:
		Look.text(self, Vector2(960, 900), ("Cross down" if pad else "E") + ": trade", 34, Look.OK, 1)
	for m in sim.mobs:
		if m.kind == Sim.ECLIPSE and m.awake and not m.dead:
			_bar(Rect2(660, 130, 600, 30), m.hp / m.max_hp, Color("9a4ae0"))
			Look.text(self, Vector2(960, 190), "THE ECLIPSE", 26, Look.VOID, 1)

	if not touch:
		var names := ["Block", "Dash", "Whirl"] if sim.h.cls == Sim.SAMURAI else ["Volley", "Rain", "Snare"]
		var keys := ["LB", "Y", "RB", "B"] if pad else ["Right click", "1", "2", "Space"]
		var slots := [[keys[0], names[0], sim.h.cd_alt], [keys[1], names[1], sim.h.cd_skill1], [keys[2], names[2], sim.h.cd_skill2], [keys[3], "Dodge", sim.h.cd_dodge]]
		var icons: Array = ["a_block", "a_dash", "a_whirl", "a_dodge"] if sim.h.cls == Sim.SAMURAI else ["a_volley", "a_rain", "a_snare", "a_dodge"]
		for i in slots.size():
			var r := Rect2(530 + i * 220, 988, 200, 72)
			var ready_: bool = float(slots[i][2]) <= 0.0
			Look.panel(self, r, Color(Look.BG1, 0.8), Color(Look.ACCENT if ready_ else Look.MUTED, 0.8), 2.0, 10.0)
			Look.round_icon(self, r.position + Vector2(38, 36), 30.0, icons[i], 1.0 if ready_ else 0.4)
			Look.text(self, r.position + Vector2(132, 32), slots[i][1] if ready_ else "%.1f" % slots[i][2], 26, Look.TEXT if ready_ else Look.MUTED, 1)
			Look.text(self, r.position + Vector2(132, 60), slots[i][0], 20, Look.MUTED, 1)

	for i in _messages.size():
		var m: Array = _messages[i]
		Look.text(self, Vector2(960, 190 + i * 42), m[0], 32, Color(m[2], clampf(4.0 - float(m[1]), 0.0, 1.0)), 1)

	if _age < 14.0 and sim.depth == 1:
		var line := "Left thumb: walk.   ATTACK: hold it. The game aims for you." if touch else ("Left stick walks.   X attacks, the right stick aims." if pad else "WASD or click to walk.   Click an enemy (or hold Shift) to attack.   I: bag   T: skills")
		Look.text(self, Vector2(960, 330 if touch else 950), line, 30, Color(Look.TEXT, clampf(14.0 - _age, 0.0, 1.0)), 1)
	if not _tip.is_empty() and _tip_age < 5.0:
		Look.text(self, Vector2(960, 390 if touch else 890), _tip[2 if touch else int(pad)], 32, Color(Look.GOLD, clampf(5.0 - _tip_age, 0.0, 1.0)), 1)
	if app.replay != null:
		Look.text(self, Vector2(1890, 46), "REPLAY", 34, Look.GOLD, 2)
