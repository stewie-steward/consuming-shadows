extends Node
## Plays the running game. --play=input presses real keys and touches the real screen places.
## --play=demo lets the test player fight and saves pictures.
const Sim := preload("res://rules/sim.gd")
const Bot := preload("res://tests/bot.gd")
const Map := preload("res://rules/map.gd")
const Loot := preload("res://rules/loot.gd")

var app
var mode := "input"
var shots := ""
var _bad := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	app.fixed_seed = 5
	_run()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(name_: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(name_ + ".png"))


func _check(good: bool, what: String) -> void:
	print(("ok   " if good else "FAIL ") + what)
	if not good:
		_bad += 1


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _mouse(at: Vector2, down: bool) -> void:
	var p := get_viewport().get_final_transform() * at
	var move := InputEventMouseMotion.new()
	move.position = p
	move.global_position = p
	Input.parse_input_event(move)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = p
	e.global_position = p
	e.pressed = down
	Input.parse_input_event(e)


func _finger(i: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = get_viewport().get_final_transform() * at
	e.pressed = down
	Input.parse_input_event(e)


func _drag(i: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = get_viewport().get_final_transform() * at
	Input.parse_input_event(e)


func _run() -> void:
	await _wait(1.0)
	if mode == "input":
		await _input_test()
	elif mode == "crowd":
		await _crowd()
	elif mode == "ember":
		await _ember()
	elif mode == "zones":
		await _zones()
	else:
		await _demo()
	print("ROBOT OK" if _bad == 0 else "ROBOT FAIL %d" % _bad)
	get_tree().quit(0 if _bad == 0 else 1)


func _input_test() -> void:
	await _shot("menu")
	for cls in 2:
		app.new_run(cls)
		await _wait(0.5)
		var x0: float = app.sim.h.x
		_key(KEY_D, true)
		await _wait(0.6)
		_key(KEY_D, false)
		_check(app.sim.h.x > x0 + 1.0, "hero %d walks with D" % cls)
		x0 = app.sim.h.x
		_key(KEY_SPACE, true)
		await _wait(0.3)
		_key(KEY_SPACE, false)
		_check(app.sim.h.cd_dodge > 0.0, "hero %d dodges with Space" % cls)
		_key(KEY_1, true)
		await _wait(0.1)
		_key(KEY_1, false)
		_check(app.sim.h.cd_skill1 > 0.0, "hero %d uses skill 1" % cls)
		_key(KEY_I, true)
		await _wait(0.2)
		_key(KEY_I, false)
		_check(app.page == "bag", "I opens the bag")
		await _shot("bag%d" % cls)
		_key(KEY_ESCAPE, true)
		await _wait(0.2)
		_key(KEY_ESCAPE, false)
		_check(app.page == "", "Esc closes it")

		# mouse: click on the ground to walk there, click on an enemy to attack it
		app.new_run(cls)
		await _wait(0.5)
		var start := Vector2(app.sim.h.x, app.sim.h.y)
		var goal: Vector2 = start + Vector2(2.5, 1.0)
		_mouse(app.world.camera.unproject_position(Vector3(goal.x, 0.7, goal.y)), true)
		await _wait(0.1)
		_mouse(app.world.camera.unproject_position(Vector3(goal.x, 0.7, goal.y)), false)
		await _wait(1.2)
		_check(Vector2(app.sim.h.x, app.sim.h.y).distance_to(goal) < 0.8, "hero %d walks to a mouse click" % cls)
		var foe: Sim.Mob = app.sim.mobs[0]
		foe.x = app.sim.h.x + 3.0
		foe.y = app.sim.h.y
		foe.stun = 30.0
		var life := foe.hp
		await _wait(0.2)
		var at: Vector2 = app.world.camera.unproject_position(Vector3(foe.x, 0.7, foe.y))
		_mouse(at, true)
		await _wait(1.2)
		_mouse(at, false)
		await _wait(0.5)                    # the archer looses when the button is let go
		_check(foe.hp < life or foe.dead, "hero %d attacks the clicked enemy" % cls)

		# touch
		await _wait(1.0)
		_finger(0, Vector2(300, 800), true)
		await _wait(0.1)
		_check(app.touch.enabled, "a touch turns the on-screen controls on")
		x0 = app.sim.h.x
		_drag(0, Vector2(150, 800))
		await _wait(0.6)
		_check(app.sim.h.x < x0 - 0.8, "hero %d walks with the left thumb" % cls)
		app.sim.h.cd_skill2 = 0.0
		_finger(1, Vector2(1825, 650), true)
		await _wait(0.15)
		_check(app.sim.h.cd_skill2 > 0.0, "skill 2 by touch while walking")
		_finger(1, Vector2(1825, 650), false)
		_finger(2, Vector2(1735, 885), true)
		await _wait(1.3)
		_check(app.sim.h.combo_time > 0.0 or app.sim.h.drawn or app.sim.h.arrows_loosed > 0, "hero %d attacks by touch" % cls)
		await _shot("touch%d" % cls)
		_finger(2, Vector2(1735, 885), false)
		_finger(0, Vector2(150, 800), false)
		var x1: float = app.sim.h.x
		var y1: float = app.sim.h.y
		_finger(-1837465, Vector2(300, 800), true)
		await _wait(0.1)
		_drag(-1837465, Vector2(450, 800))
		await _wait(0.5)
		_check(Vector2(app.sim.h.x, app.sim.h.y).distance_to(Vector2(x1, y1)) > 0.5, "hero %d walks with a negative finger id" % cls)
		_finger(-1837465, Vector2(450, 800), false)
		_finger(3, Vector2(1852, 140), true)
		await _wait(0.2)
		_finger(3, Vector2(1852, 140), false)
		_check(app.page == "pause", "pause by touch")
		await _shot("pause%d" % cls)
		await _tap_row("MAIN MENU")
		_check(app.page == "main" and app.held, "MAIN MENU by touch keeps the run")
		await _tap_row("CONTINUE")
		_check(app.page == "pause", "CONTINUE by touch leads back")
		await _tap_row("CONTINUE")
		_check(app.page == "", "and on into the fight")
		app.held = false
		app.show_main()
		await _wait(0.2)
	await _pages_test()
	await _menu_test()


## the pages of a run, used as a finger and as a gamepad would
func _pages_test() -> void:
	app.fixed_seed = 12
	app._seed = 12
	app._level(0, 6, {"gold": 900, "level": 9, "ranks": {}})
	await _wait(0.4)
	var sim: Sim = app.sim
	sim.h.gear.clear()
	sim.h.bag.clear()
	for i in 30:
		sim.h.bag.append(Loot.roll(sim.rng, 7000 + i, 0, 6, 0.25))
	app.show_bag()
	await _wait(0.4)
	var cell: Button = _cells()[3]
	var id: int = cell.it.id
	var slot: String = cell.it.slot
	await _tap(cell)
	await _tap(_named("wear"))
	_check(sim.h.gear.has(slot) and int(sim.h.gear[slot].id) == id, "bag: a piece chosen by touch is worn")
	var gold := sim.h.gold
	var count := sim.h.bag.size()
	await _tap(_cells()[1])
	await _tap(_named("sell"))
	_check(sim.h.bag.size() == count - 1 and sim.h.gold > gold and app.page == "bag", "bag: sold by touch")
	var shown := _cells()
	var best: int = shown[0].it.id
	var next_one: int = shown[8].it.id
	await _tap(shown[7])
	await _tap(_named("sell"))
	var focused: Control = get_viewport().gui_get_focus_owner()
	_check(focused in _cells() and focused.it.id == next_one and focused.it.id != best, "bag: after a sale the neighbour is chosen, not the best piece")
	var scroll: ScrollContainer = app._sheet.find_child("grid_scroll", true, false)
	var from: Vector2 = _cells()[5].get_global_rect().get_center()
	count = sim.h.bag.size()
	var down := InputEventScreenTouch.new()      # handed to the interface itself: a scroll box follows screen touches
	down.position = from
	down.pressed = true
	get_viewport().push_input(down, true)
	for i in 10:
		await _wait(0.03)
		var move := InputEventScreenDrag.new()
		move.position = from - Vector2(0, 30 * (i + 1))
		move.relative = Vector2(0, -30)
		get_viewport().push_input(move, true)
	var up := InputEventScreenTouch.new()
	up.position = from - Vector2(0, 300)
	get_viewport().push_input(up, true)
	await _wait(0.3)
	_check(scroll.scroll_vertical > 100 and sim.h.bag.size() == count, "bag: a drag on a piece scrolls the grid (%d)" % scroll.scroll_vertical)
	# gamepad: A goes to the buttons, B back to the grid, B again closes
	app._close()
	app.show_bag()
	await _wait(0.4)
	var first: Control = get_viewport().gui_get_focus_owner()
	_check(first in _cells(), "bag: a piece has the focus")
	await _pad(JOY_BUTTON_A)
	_check(get_viewport().gui_get_focus_owner() == _named("wear") or get_viewport().gui_get_focus_owner() == _named("sell"), "bag: pad A goes to the buttons")
	await _pad(JOY_BUTTON_B)
	_check(get_viewport().gui_get_focus_owner() == first and app.page == "bag", "bag: pad B goes back to the piece")
	count = sim.h.bag.size()
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_A)
	_check(sim.h.bag.size() <= count and get_viewport().gui_get_focus_owner() != null, "bag: pad A acts and keeps a focus")
	_check(get_viewport().gui_get_focus_owner() in _cells(), "bag: after that the focus is on a piece again")
	await _pad(JOY_BUTTON_B)
	_check(app.page == "", "bag: pad B closes")
	_check(sim.h.cd_dodge == 0.0, "and that press is no dodge")

	app.show_skills()
	await _wait(0.4)
	await _tap(_named_cell("life"))
	await _tap(_named("learn"))
	_check(sim.rank("life") == 1, "skills: learned by touch")
	app._close()
	if sim.has_trader and not sim.h.shop.is_empty():
		sim.h.gold = 5000
		app.show_shop()
		await _wait(0.4)
		count = sim.h.bag.size()
		await _tap(_cells()[0])
		await _tap(_named("buy"))
		_check(sim.h.bag.size() == count + 1, "trader: bought by touch")
		app._close()
	else:
		_check(false, "trader: this province has one")

	app.pause()
	await _wait(0.3)
	await _tap_row("SETTINGS")
	_check(app.page == "settings", "pause: settings by touch")
	_key(KEY_ESCAPE, true)
	await _wait(0.2)
	_key(KEY_ESCAPE, false)
	await _wait(0.2)
	_check(app.page == "pause" and app._sheet != null, "pause: and back to the pause page")
	for b: JoyButton in [JOY_BUTTON_B, JOY_BUTTON_START]:
		for i in 12:                               # down to SETTINGS and press it
			var f: Control = get_viewport().gui_get_focus_owner()
			if f is Button and f.text == "SETTINGS":
				break
			await _pad(JOY_BUTTON_DPAD_DOWN if i % 2 == 0 else JOY_BUTTON_DPAD_RIGHT)
		await _pad(JOY_BUTTON_A)
		_check(app.page == "settings", "pause: settings by pad")
		await _pad(b)
		_check(app.page == "pause" and app._sheet != null, "pause: and pad %s leads back" % ("B" if b == JOY_BUTTON_B else "Start"))
	await _pad(JOY_BUTTON_A)
	_check(app.page == "", "pause: pad A presses CONTINUE")
	app.pause()
	await _wait(0.3)
	await _pad(JOY_BUTTON_B)
	_check(app.page == "", "pause: pad B goes on")
	app.held = false
	app.show_main()
	await _wait(0.2)


func _cells() -> Array:
	return app._sheet.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return b.get("it") is Dictionary and not b.it.is_empty() and b.get_parent() is GridContainer)


func _named_cell(skill: String) -> Button:
	for b: Node in app._sheet.find_children("*", "Button", true, false):
		if b.get("skill") is Dictionary and b.skill.get("id") == skill:
			return b
	return null


func _named(name_: String) -> Button:
	return app._sheet.find_child(name_, true, false)


func _tap(c: Control) -> void:
	await _wait(0.15)
	var at := c.get_global_rect().get_center()
	_finger(5, at, true)
	_mouse(at, true)
	await _wait(0.08)
	_finger(5, at, false)
	_mouse(at, false)
	await _wait(0.25)


func _pad(b: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(0.12)


## taps the menu line with this text, as a finger would
func _tap_row(text: String) -> void:
	await _wait(0.15)
	var rows: Array = app.menu.items.duplicate() if app._sheet == null else app._sheet.find_children("*", "Button", true, false)
	for row in rows:
		if row.text == text and not (row.disabled if row is Button else row.dead):
			var at: Vector2 = row.get_global_rect().get_center()
			_finger(5, at, true)
			_mouse(at, true)
			await _wait(0.08)
			_finger(5, at, false)
			_mouse(at, false)
			await _wait(0.2)
			return
	_check(false, "a menu line " + text)


func _menu_test() -> void:
	app.show_main()
	await _wait(0.2)
	await _shot("menu_main")
	await _tap_row("SETTINGS")
	_check(app.page == "settings", "settings by touch")
	for tab in ["CONTROLS", "REPLAY", "GENERAL", "AUDIO", "VIDEO", "GAME"]:
		await _tap_row(tab)
		await _shot("menu_" + tab.to_lower())
	await _tap_row("BACK")
	await _tap_row("LEADERBOARD")
	_check(app.page == "board", "leaderboard by touch")
	await _shot("menu_board")
	await _tap_row("BACK")
	await _tap_row("PLAY")
	await _shot("menu_play")
	await _tap_row("START")
	_check(app.page == "" and app.sim != null, "PLAY and START by touch")

	# a province played by the test player is recorded, watched again and ends the same
	app.fixed_seed = 12
	app.new_run(0)
	app.bot = Bot.new()
	app.tune.hurt = 0.3
	app._apply_tune()
	app._level(0, 1, {})
	app.turbo = 8
	var n := 0
	while app.page == "" and n < 120:
		await _wait(0.5)
		n += 1
	app.turbo = 1
	app.bot = null
	_check(app.page == "cleared" and app._replay_code != "", "a province is cleared and gives a code (%d letters)" % app._replay_code.length())
	await _shot("cleared")
	var hash_: int = app.sim.state_hash()
	_check(app.menu.board.list.size() > 0, "the cleared province is in the leaderboard")
	var r = app.Code.read(app._replay_code)
	_check(r != null, "the code can be read back")
	_check(app.Code.read(app._replay_code + "x") == null, "a broken code is refused")
	if r != null:
		app.watch(r)
		var watched: Sim = app.sim
		app.turbo = 8
		n = 0
		while app.sim == watched and not watched.lit and n < 120:
			await _wait(0.5)
			n += 1
		app.turbo = 1
		_check(watched.lit and watched.state_hash() == hash_, "the replay ends in the same state")
	await _wait(0.5)
	app.held = false
	app.tune.hurt = 1.0
	app.show_main()
	await _wait(0.2)


## one picture of every zone with its creatures, then the trader and the skill tree
func _zones() -> void:
	for z in Map.ZONE_NAMES.size():
		var depth := 5 if z == 5 else 1
		var found := false
		for seed_ in range(1, 400):
			for d in ([5] if z == 5 else [1, 2, 3, 4, 6, 7, 8]):
				if Sim.zone_of(seed_, d) == z:
					app._seed = seed_
					depth = d
					found = true
					break
			if found:
				break
		app._level(0, depth, {})
		app._close()
		var sim: Sim = app.sim
		var n := 0
		var kinds := {}
		for m in sim.mobs:
			if n >= 8 or kinds.has(m.kind) and n >= 5:
				continue
			kinds[m.kind] = true
			var a := n * TAU / 8.0 + 0.4
			var x := sim.h.x + cos(a) * (3.4 + (n % 2))
			var y := sim.h.y + sin(a) * (2.8 + (n % 2))
			if not sim.map.fits(x, y, 0.3):
				continue
			m.x = x
			m.y = y
			m.stun = 60.0
			n += 1
		if z == 5:                      # show the lord of the Void too
			for m in sim.mobs:
				if m.kind == Sim.ECLIPSE:
					m.x = sim.h.x + 1.0
					m.y = sim.h.y - 4.0
					m.stun = 60.0
					m.awake = true
		if z == 6:
			for m in sim.mobs:          # an empty yard, to see the ground and what lies on it
				m.stun = 60.0
				if absf(m.x - sim.h.x) < 8.0 and absf(m.y - sim.h.y) < 6.0:
					m.x = -50.0
			for i in 4:
				var it := Loot.roll(sim.rng, 950 + i, 0, 3, 0.0)
				it.rank = i
				sim.drops.append([sim.h.x - 3.0 + i * 2.0, sim.h.y - 1.5, 0, it])
			sim.drops.append([sim.h.x + 3.0, sim.h.y + 0.5, 12, null])
			sim.drops.append([sim.h.x - 3.0, sim.h.y + 0.8, 12, null])
		if z == 0:
			for i in mini(6, sim.mobs.size()):
				var m: Sim.Mob = sim.mobs[i]
				m.kind = [1, 3, 5, 9, 10, 11][i]
				m.x = sim.h.x + cos(i * TAU / 6.0 + 0.5) * 3.8
				m.y = sim.h.y + sin(i * TAU / 6.0 + 0.5) * 3.0
				m.stun = 60.0
		await _wait(0.7)
		await _shot("zone%d" % z)
	app.fixed_seed = 12
	app._seed = 12
	app._level(0, 6, {"gold": 900, "level": 9, "ranks": {"damage": 2, "life": 1, "thorns": 2}})
	await _wait(0.3)
	app.show_shop()
	await _wait(0.3)
	await _shot("shop")
	app.show_skills()
	await _wait(0.3)
	await _shot("skills")
	app.sim.h.bag.append(Loot.roll(app.sim.rng, 990, 0, 6, 1.0))
	app.show_bag()
	await _wait(0.3)
	await _shot("bagfull")
	app._close()
	await _wait(0.6)
	await _shot("trader")
	app.touch.enabled = true
	await _wait(0.4)
	await _shot("touchui")


## pictures of a crowd around the hero, to judge the look
## a sword with Ember Tongue: the third cut leaves fire; enemies standing in it must not flash white again and again
func _ember() -> void:
	app.fixed_seed = 12
	app.new_run(0)
	var sim: Sim = app.sim
	sim.h.gear["weapon"] = {"name": "Ember Tongue", "cls": 0, "slot": "weapon", "icon": "i_nodachi", "power": "ember", "rank": 0}
	var foes: Array = []
	for i in 4:
		var m: Sim.Mob = sim.mobs[i]
		m.x = sim.h.x + 1.3 + (i % 2) * 0.6
		m.y = sim.h.y + (i - 1.5) * 0.45
		m.stun = 60.0
		m.max_hp = 100000.0
		m.hp = 80000.0
		foes.append(m)
	await _wait(0.3)
	var at: Vector2 = app.world.camera.unproject_position(Vector3(foes[1].x, 0.7, foes[1].y))
	sim.h.combo = 1                               # the next cut is the third
	sim.h.combo_time = 5.0
	_mouse(at, true)
	var fire := false
	var warm := 0
	var shot_n := 0
	for f in 360:
		await get_tree().process_frame
		if not fire and sim.h.combo_time < 4.0:
			sim.h.combo_time = 5.0
		if not sim.zones.is_empty():
			fire = true
		for m: Sim.Mob in foes:
			if m.scorch > 0.0:
				warm += 1
		if fire and not sim.zones.is_empty() and f % 25 == 0 and shot_n < 3:
			await _shot("ember%d" % shot_n)
			shot_n += 1
	_mouse(at, false)
	_check(fire, "the third cut of Ember Tongue leaves a fire zone")
	_check(warm > 0, "enemies in the fire glow warm (%d frames)" % warm)
	await _wait(0.3)


func _crowd() -> void:
	for cls in 2:
		app.fixed_seed = 12
		app.new_run(cls)
		var sim: Sim = app.sim
		var n := 0
		for m in sim.mobs:
			if n >= 11:
				break
			var a := n * TAU / 11.0 + 0.3
			var d := 3.2 + (n % 3) * 0.9
			var x := sim.h.x + cos(a) * d
			var y := sim.h.y + sin(a) * d * 0.8
			if not sim.map.fits(x, y, 0.3):
				continue
			m.x = x
			m.y = y
			m.stun = 60.0
			if n == 4:
				m.kind = Sim.BRUTE
			m.max_hp = maxf(m.max_hp, 1.0)
			m.hp = m.max_hp * [1.0, 0.75, 0.5, 0.25, 0.6, 1.0, 0.9, 0.35][n % 8]   # full ones get no life bar
			n += 1
		await _wait(0.6)
		_check(app.world._bar_n > 0 and app.world._bar_n < n, "hurt creatures show a life bar, full ones do not (%d of %d)" % [app.world._bar_n, n])
		await _shot("crowd%d" % cls)


func _demo() -> void:
	for cls in 2:
		app.fixed_seed = 12
		app.new_run(cls)
		app.bot = Bot.new()
		app.tune.hurt = 0.3
		app._apply_tune()
		await _wait(0.4)
		await _shot("start%d" % cls)
		app.turbo = 3
		var n := 0
		while app.sim != null and app.page == "" and n < 40:
			await _wait(1.0)
			n += 1
			if n % 3 == 1 and n < 16:
				app.turbo = 1
				await _wait(0.15)
				await _shot("fight%d_%02d" % [cls, n])
				app.turbo = 3
		await _wait(1.0)
		app.turbo = 1
		print("demo hero %d: page %s, kills %d, gold %d, step %.2f ms" % [cls, app.page, app.sim.h.kills, app.sim.h.gold, app.hud.step_ms])
		await _shot("end%d" % cls)
		app.bot = null
		app.show_main()
		await _wait(0.3)
