extends Control
## What lies over the level: life and tea in their orbs, the skills, goal, small map, numbers that fly up,
## messages and the first hints.
const Look := preload("res://view/look.gd")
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
var _time := 0.0
var _tip: Array = []                   ## the advice on screen (keys, gamepad, touch), and how long it has been there
var _tip_age := 0.0
var _told := {}
var _fly: Control                       ## numbers, arrows and the red edge: these move every frame
var _orbs: Control                      ## the two glass balls: their surface never stands still
var _shown: Array = []                  ## what the panels were last drawn from


func _ready() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly = Control.new()
	_fly.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly.show_behind_parent = true      # under the panels, as when all was drawn in one go
	_fly.draw.connect(_draw_fly)
	add_child(_fly)
	_orbs = Control.new()
	_orbs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_orbs.draw.connect(_draw_orbs)
	add_child(_orbs)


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
				_numbers.append([e[1], e[2], str(e[3]), 0.0, Color("ffb066") if tick else Look.TEXT, 24 if tick else 34])
		"hurt":
			_hurt = 1.0 if own else _hurt
			_numbers.append([e[1], e[2], str(e[3]), 0.0, Look.DANGER, 44 if own else 28])
		"gold":
			if int(e[3]) > 0:
				_numbers.append([e[1], e[2], "+%d" % int(e[3]), 0.0, Look.GOLD, 32])
		"take":
			say("Found: %s" % e[4], Look.RANK_COLORS[int(e[3])])
		"parry":
			_numbers.append([e[1], e[2], "PARRY", 0.0, Look.ACCENT, 44])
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
		_time += dt
		_hurt = maxf(0.0, _hurt - dt * 3.0)
		for n: Array in _numbers:
			n[3] += dt
		for m: Array in _messages:
			m[1] += dt
		_numbers = _numbers.filter(func(n: Array) -> bool: return n[3] < 0.7)
		_messages = _messages.filter(func(m: Array) -> bool: return m[1] < 4.0)
		_reveal(app.sim)
		_tips(app.sim, dt)
	_fly.queue_redraw()
	_orbs.queue_redraw()
	# building the panels anew costs milliseconds on a phone: only when something on them is different
	var now := _state(app.sim)
	if now != _shown:
		_shown = now
		queue_redraw()


## everything the panels are drawn from, as finely as it can be seen
func _state(sim: Sim) -> Array:
	var h = sim.h
	var boss := -1
	for m in sim.mobs:
		if m.kind == Sim.ECLIPSE and m.awake and not m.dead:
			boss = int(m.hp / m.max_hp * 680.0)
			break
	var online: Array = []
	if app.online != null:
		online = [app.online.note()]
		for a in sim.heroes:
			online.append(Vector3i(int(a.x * 2.0), int(a.y * 2.0), int(a.here)))
	var said: Array = []
	for m: Array in _messages:
		said.append([m[0], int(clampf(4.0 - float(m[1]), 0.0, 1.0) * 20.0)])
	var tip := "" if _tip.is_empty() or _tip_age >= 5.0 else str(_tip[0]) + str(int(clampf(5.0 - _tip_age, 0.0, 1.0) * 20.0))
	return [app.touch.enabled, pad, sim.depth, sim.zone, sim.guards, sim.lit, int(sim.lantern * 300.0), boss, online, said, tip,
		int(clampf(14.0 - _age, 0.0, 1.0) * 20.0), app.replay != null, Vector2i(int(h.x * 3.4), int(h.y * 3.4)), h.cls, h.level, h.gold,
		h.bag.size(), sim.points(), int(_xp(sim) * 500.0), sim.at_trader(),
		ceili(h.cd_alt * 60.0), ceili(h.cd_skill1 * 60.0), ceili(h.cd_skill2 * 60.0), ceili(h.cd_dodge * 60.0)]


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
func _lantern_arrow(sim: Sim, on_: CanvasItem) -> void:
	var to := Vector2(sim.map.end_x - sim.h.x, sim.map.end_y - sim.h.y)
	if to.length() < 2.0:
		return
	var at: Vector3 = Vector3(sim.map.end_x, 1.5, sim.map.end_y)
	if not world.camera.is_position_behind(at) and Rect2(120, 170, 1500, 640).has_point(world.camera.unproject_position(at)):
		return
	var here := Vector3(sim.h.x, 1.0, sim.h.y)
	var dir: Vector2 = (world.camera.unproject_position(here + Vector3(to.x, 0, to.y).normalized() * 2.0) - world.camera.unproject_position(here)).normalized()
	var reach := 440.0 if app.touch.enabled else 620.0        # on a phone the buttons take the right side
	var p := Vector2(960, 520) + Vector2(dir.x * reach, dir.y * 280.0)
	_arrow(on_, p, dir, 36.0, Look.GOLD)
	Look.heading(on_, p + Vector2(0, 66), "Lantern", 28, Look.GOLD)


## the others: name and life over their heads, an arrow at the edge for who is out of sight
func _friends(sim: Sim, on_: CanvasItem) -> void:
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
				Look.text(on_, p + Vector2(0, -8), "DOWN" if own else "%s: HELP" % on.names[a.slot], 30, Look.DANGER, 1)
				_bar_on(on_, Rect2(p.x - 70, p.y, 140, 22), a.help / 3.0, Color("5f9e58"))
			else:
				Look.text(on_, p + Vector2(0, -8), on.names[a.slot], 28, col, 1)
				_bar_on(on_, Rect2(p.x - 60, p.y, 120, 20), a.hp / a.max_hp, Color("b01f24"))
			continue
		var here := Vector3(sim.h.x, 1.0, sim.h.y)
		var to := Vector3(a.x - sim.h.x, 0, a.y - sim.h.y)
		if to.length() < 0.5:
			continue
		var dir: Vector2 = (world.camera.unproject_position(here + to.normalized() * 2.0) - world.camera.unproject_position(here)).normalized()
		var q := Vector2(960, 540) + Vector2(dir.x * 700.0, dir.y * 300.0)
		_arrow(on_, q, dir, 30.0, Look.DANGER if a.dead else col)
		Look.text(on_, q + Vector2(0, 56), "%s%s" % [on.names[a.slot], " IS DOWN" if a.dead else ""], 28, Look.DANGER if a.dead else col, 1)


## an arrow head with a dark edge, so that it reads on any ground
func _arrow(on_: CanvasItem, p: Vector2, dir: Vector2, r: float, col: Color) -> void:
	var side := dir.orthogonal()
	var pts := PackedVector2Array([p + dir * r, p - dir * r * 0.45 + side * r * 0.75, p - dir * r * 0.12, p - dir * r * 0.45 - side * r * 0.75])
	on_.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	on_.draw_polyline(pts, Look.INK, 4.0, true)


func _bar(r: Rect2, part: float, col: Color) -> void:
	_bar_on(self, r, part, col)


## a bar in an iron frame: the filled part is lit from above
func _bar_on(on_: CanvasItem, r: Rect2, part: float, col: Color) -> void:
	var inner := r.grow(-4.0)
	on_.draw_rect(inner, Color(0.02, 0.01, 0.01, 0.85))
	part = clampf(part, 0.0, 1.0)
	if part > 0.005:
		var a := inner.position
		var w := inner.size.x * part
		var h := inner.size.y
		var top := col.lightened(0.35)
		var low := col.darkened(0.55)
		on_.draw_polygon(PackedVector2Array([a, a + Vector2(w, 0), a + Vector2(w, h * 0.4), a + Vector2(0, h * 0.4)]), PackedColorArray([top, top, col, col]))
		on_.draw_polygon(PackedVector2Array([a + Vector2(0, h * 0.4), a + Vector2(w, h * 0.4), a + Vector2(w, h), a + Vector2(0, h)]), PackedColorArray([col, col, low, low]))
	Look.frame(on_, r.grow(3.0), "bar")


## a number or short word on a small plate
func _badge(on_: CanvasItem, at: Vector2, s: String, size_: int, col: Color) -> void:
	var w: float = maxf(size_ * 1.5, Look.font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x + size_ * 0.9)
	Look.frame(on_, Rect2(at.x - w * 0.5, at.y - size_ * 0.72, w, size_ * 1.44), "plate")
	Look.text(on_, at + Vector2(0, size_ * 0.36), s, size_, col, 1, false)


## what moves with the picture, on its own layer so that the panels need not follow
func _draw_fly() -> void:
	if app.sim == null:
		return
	var sim: Sim = app.sim
	if _hurt > 0.0 and not app.menu.prefs.video.calm:
		_fly.draw_texture_rect(Look.art("vignette"), Rect2(0, 0, 1920, 1080), false, Color(0.75, 0.03, 0.02, _hurt * 0.9))
	for n: Array in _numbers:
		var p: Vector2 = world.camera.unproject_position(Vector3(n[0], 1.6 + float(n[3]) * 1.4, n[1]))
		var grow: int = int(n[5]) + int(10.0 * maxf(0.0, 1.0 - float(n[3]) / 0.12))
		Look.heading(_fly, p, n[2], grow, Color(n[4], 1.0 - float(n[3]) / 0.7 * 0.7))

	if app.online != null:
		_friends(sim, _fly)
	_lantern_arrow(sim, _fly)


func _draw() -> void:
	if app.sim == null:
		return
	var sim: Sim = app.sim
	var touch: bool = app.touch.enabled
	_top(sim, touch)
	_map(sim, touch)
	if touch:
		_status_touch(sim)
	else:
		_status(sim)

	if app.online != null:
		var note: Array = app.online.note()
		if not note.is_empty():
			Look.heading(self, Vector2(960, 420), note[0], 64, Look.DANGER)
			Look.text(self, Vector2(960, 474), note[1], 34, Look.TEXT, 1)

	var y := 250.0 if touch else 262.0
	for m: Array in (_messages.slice(-2) if touch else _messages):   # on a phone only two fit above the hero
		Look.text(self, Vector2(960, y), m[0], 34, Color(m[2], clampf(4.0 - float(m[1]), 0.0, 1.0)), 1)
		y += 42.0 if touch else 46.0

	if _age < 14.0 and sim.depth == 1:
		var line := "Left thumb: walk.   ATTACK: hold it. The game aims for you."
		if not touch:
			line = "Left stick walks.   X attacks, the right stick aims." if pad else "WASD or click to walk.   Click an enemy (or hold Shift) to attack."
		Look.text(self, Vector2(960, 334 if touch else 818), line, 30, Color(Look.TEXT, clampf(14.0 - _age, 0.0, 1.0)), 1)
	if not _tip.is_empty() and _tip_age < 5.0:
		Look.text(self, Vector2(960, 374 if touch else 766), _tip[2 if touch else int(pad)], 34, Color(Look.GOLD, clampf(5.0 - _tip_age, 0.0, 1.0)), 1)
	if app.replay != null:
		Look.heading(self, Vector2(1890, 370) if touch else Vector2(34, 60), "REPLAY", 38, Look.GOLD, 2 if touch else 0)


## drawn over the panels, every time: the balls, and the labels that lie on them
func _draw_orbs() -> void:
	if app.sim == null:
		return
	var sim: Sim = app.sim
	if app.touch.enabled:
		_life(_orbs, sim, Vector2(116, 122), 96.0, 30)
		return
	var lx := 960.0 - 116.0 * 2.5 + 6.0 - 158.0
	var rx := 960.0 - 116.0 * 2.5 + 6.0 + 116.0 * 5.0 + 146.0
	_life(_orbs, sim, Vector2(lx, 960), 114.0, 32)
	var teas := float(sim.h.teas) / maxf(1.0, float(sim.max_teas()))
	Look.orb(_orbs, Vector2(rx, 960), 114.0, teas, "orb_green", _time + 2.0)
	Look.round_icon(_orbs, Vector2(rx, 944), 36.0, "a_tea")
	_orbs.draw_arc(Vector2(rx, 944), 37.0, 0.0, TAU, 40, Look.LINE, 3.0, true)
	Look.heading(_orbs, Vector2(rx, 1012), "%d" % sim.h.teas, 40, Look.TEXT)
	_badge(_orbs, Vector2(rx, 842), "Cross up" if pad else "Q", 24, Look.ACCENT)
	_badge(_orbs, Vector2(lx, 842), "Level %d" % sim.h.level, 28, Look.GOLD)


func _goal(sim: Sim) -> String:
	return "Cut down the guards at the lantern: %d left" % sim.guards if sim.guards > 0 else "Stand by the lantern"


func _place(sim: Sim) -> String:
	return "Province %d  ·  %s" % [sim.depth, Map.ZONE_NAMES[sim.zone]]


## the top of the picture. At a desk the place, the map and the goal hang top right and the middle is the
## boss's; on a phone the buttons have that corner, so place and goal stay in the middle
func _top(sim: Sim, touch: bool) -> void:
	var col := Look.VOID if sim.zone == Map.VOID else Look.ACCENT
	var waiting: bool = sim.lantern > 0.0 and not sim.lit
	if touch:
		draw_texture_rect(Look.art("shade"), Rect2(460, -12, 1000, 132), false)
		Look.heading(self, Vector2(960, 46), _place(sim), 36, col)
		Look.text(self, Vector2(960, 88), _goal(sim), 28, Look.TEXT, 1)
		if waiting:
			_bar(Rect2(810, 104, 300, 24), sim.lantern, Color("e89a2c"))
	else:
		var under := 62.0 + Map.H * 3.4 + 20.0
		Look.heading(self, Vector2(1886, 42), _place(sim), 30, col, 2)
		draw_texture_rect(Look.art("shade"), Rect2(1300, under + 2, 800, 118), false)
		Look.heading(self, Vector2(1886, under + 40), "Objective", 30, Look.ACCENT, 2)
		Look.text(self, Vector2(1886, under + 76), "Cut down the guards at the lantern" if sim.guards > 0 else "Stand by the lantern", 24, Look.TEXT, 2)
		if sim.guards > 0:
			Look.text(self, Vector2(1886, under + 108), "%d left" % sim.guards, 24, Look.MUTED, 2)
		if waiting:
			_bar(Rect2(1586, under + 124, 300, 22), sim.lantern, Color("e89a2c"))
	for m in sim.mobs:
		if m.kind == Sim.ECLIPSE and m.awake and not m.dead:
			var y := 138.0 if touch else 56.0            # the name sits on top of the bar
			draw_texture_rect(Look.art("shade"), Rect2(660, y - 46, 600, 64), false)
			Look.heading(self, Vector2(960, y), "THE ECLIPSE", 38, Look.VOID)
			_bar(Rect2(620, y + 16, 680, 32), m.hp / m.max_hp, Color("a3161d"))
			var crest := Look.art("crest")
			draw_texture_rect(crest, Rect2(548, y - 12, 88, 88), false)
			draw_texture_rect(crest, Rect2(1284, y - 12, 88, 88), false)


## the small map: on a phone under the life orb, else in the top right corner under the name of the place
func _map(sim: Sim, touch: bool) -> void:
	var s := 2.5 if touch else 3.4
	var mr := Rect2(Vector2.ZERO, Vector2(Map.W, Map.H) * s)
	mr.position = Vector2(34, 246) if touch else Vector2(1920.0 - mr.size.x - 34.0, 62)
	draw_rect(mr.grow(6.0), Color(0.03, 0.02, 0.02, 0.62))
	draw_texture_rect(_seen_tex, mr, false)
	Look.frame(self, mr.grow(12.0), "bar")
	var goal_at := mr.position + Vector2(sim.map.end_x, sim.map.end_y) * s
	draw_circle(goal_at, 7.0, Look.GOLD, true, -1.0, true)
	draw_arc(goal_at, 12.0, 0.0, TAU, 24, Look.GOLD, 2.0, true)
	if app.online != null:
		for a in sim.heroes:
			if a.here and a.slot != sim.h.slot:
				draw_circle(mr.position + Vector2(a.x, a.y) * s, 6.0, app.online.COLORS[a.slot % 4])
	if sim.has_trader:
		draw_circle(mr.position + Vector2(sim.trader_x, sim.trader_y) * s, 5.0, Look.OK, true, -1.0, true)
	var me := mr.position + Vector2(sim.h.x, sim.h.y) * s
	draw_circle(me, 7.0, Look.INK, true, -1.0, true)
	draw_circle(me, 5.0, Color.WHITE, true, -1.0, true)


func _xp(sim: Sim) -> float:
	return clampf(float(sim.h.xp) / sim.xp_needed(), 0.0, 1.0)


func _life(on_: CanvasItem, sim: Sim, at: Vector2, r: float, size_: int) -> void:
	var part: float = sim.h.hp / sim.h.max_hp
	if part < 0.35 and not sim.h.dead and not app.menu.prefs.video.calm:   # the ring beats when life runs low
		on_.draw_circle(at, r + 2.0 + sin(_time * 6.0) * 5.0, Color(Look.DANGER, 0.35), true, -1.0, true)
	Look.orb(on_, at, r, part, "orb_red", _time)
	Look.text(on_, at + Vector2(0, size_ * 0.36), "%d / %d" % [ceili(sim.h.hp), int(sim.h.max_hp)], size_, Look.TEXT, 1)


## on a phone the thumbs cover the bottom: life, level and gold sit top left, the skills are the touch buttons
func _status_touch(sim: Sim) -> void:
	_bar(Rect2(214, 104, 300, 28), _xp(sim), Color("c8902e"))
	Look.heading(self, Vector2(220, 86), "Level %d" % sim.h.level, 34, Look.GOLD, 0)
	draw_texture_rect(Look.icon("i_gold"), Rect2(216, 146, 46, 46), false)
	var w := Look.text(self, Vector2(268, 181), "%d" % sim.h.gold, 34, Look.GOLD)
	if not sim.h.bag.is_empty():
		Look.text(self, Vector2(268 + w + 32, 181), "Bag %d" % sim.h.bag.size(), 32, Look.TEXT)


## the bar at the bottom: life in the left orb, the skills, tea in the right orb
func _status(sim: Sim) -> void:
	var sam: bool = sim.h.cls == Sim.SAMURAI
	var names := ["Attack", "Block", "Dash", "Whirl", "Dodge"] if sam else ["Shoot", "Volley", "Rain", "Snare", "Dodge"]
	var icons: Array = ["a_attack_sam", "a_block", "a_dash", "a_whirl", "a_dodge"] if sam else ["a_attack_yum", "a_volley", "a_rain", "a_snare", "a_dodge"]
	var keys := ["X", "LB", "Y", "RB", "B"] if pad else ["Click", "Right", "1", "2", "Space"]
	var left := [0.0, sim.h.cd_alt, sim.h.cd_skill1, sim.h.cd_skill2, sim.h.cd_dodge]
	var step := 116.0
	var x := 960.0 - step * 2.5 + 6.0
	var lx := x - 158.0                                  # the middles of the two orbs
	var rx := x + step * 5.0 + 146.0
	var head: Texture2D = Look.art("dragon")             # a carved dragon rises behind each orb and looks outward
	var hs := head.get_size()
	draw_texture_rect(head, Rect2(Vector2(lx - 228.0, 1084.0 - hs.y), hs), false)
	draw_set_transform(Vector2(rx + 228.0, 1084.0 - hs.y), 0.0, Vector2(-1, 1))
	draw_texture_rect(head, Rect2(Vector2.ZERO, hs), false)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(Look.art("tray"), Rect2(x - 58, 946, step * 5.0 + 104, 142), false)
	for i in 5:
		var r := Rect2(x + i * step, 956, 104, 104)
		var at := r.get_center()
		var wait := Look.wait_part("%d/%d" % [sim.h.cls, i], left[i])
		draw_texture_rect(Look.icon(icons[i]), r.grow(-7.0), false, Color(0.75, 0.75, 0.8) if wait > 0.0 else Color(1.25, 1.22, 1.18))
		draw_rect(Rect2(r.position.x + 7, r.end.y - 31, r.size.x - 14, 24), Color(0, 0, 0, 0.62))
		Look.sweep(self, at, 45.0, wait, true)
		draw_texture_rect(Look.art("slot"), r, false)
		if wait > 0.0:
			Look.heading(self, at + Vector2(0, 12), "%.1f" % left[i], 36, Look.TEXT)
		_badge(self, Vector2(at.x, r.position.y - 4), keys[i], 24, Look.ACCENT)
		Look.text(self, Vector2(at.x, r.end.y - 9), names[i], 22, Look.TEXT if wait <= 0.0 else Look.MUTED, 1)
	_bar(Rect2(x - 4, 1064, step * 5.0 - 4, 14), _xp(sim), Color("c8902e"))

	var gx := rx + 262.0
	draw_texture_rect(Look.icon("i_gold"), Rect2(gx, 1018, 48, 48), false)
	Look.text(self, Vector2(gx + 56, 1055), "%d" % sim.h.gold, 36, Look.GOLD)
	var lines: Array = []
	if not sim.h.bag.is_empty():
		lines.append(["Bag %d  (%s)" % [sim.h.bag.size(), "Back" if pad else "I"], Look.TEXT])
	if sim.points() > 0:
		lines.append(["%s: %d to spend" % ["Cross left" if pad else "T", sim.points()], Look.OK])
	for i in lines.size():
		Look.text(self, Vector2(gx + 4, 998 - i * 40), lines[i][0], 28, lines[i][1])
	if sim.at_trader():
		Look.heading(self, Vector2(960, 880), ("Cross down" if pad else "E") + ": trade", 36, Look.OK)
