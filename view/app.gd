extends Node
## Menus, the run (level after level), saving, and the clock that drives the rules.
const Sim := preload("res://rules/sim.gd")
const Loot := preload("res://rules/loot.gd")
const Skills := preload("res://rules/skills.gd")
const Map := preload("res://rules/map.gd")
const Look := preload("res://view/look.gd")
const World := preload("res://view/world.gd")
const Painted := preload("res://view/painted.gd")
const THEMES := {"samurai": "Samurai (painted)", "retro": "Retro"}
const Hud := preload("res://view/hud.gd")
const Touch := preload("res://view/touch.gd")
const Controls := preload("res://view/controls.gd")
const Sounds := preload("res://view/sounds.gd")
const CLASSES := ["SAMURAI", "ARCHER"]
const SLIDERS := [["speed", "Game speed", 0.6, 1.4], ["hit", "Your damage", 0.5, 2.0], ["hurt", "Enemy damage", 0.3, 2.0], ["foe", "Enemy speed", 0.6, 1.5]]

class Settings:
	var v := {"volume": 0.8, "full": false, "calm": false, "battery": false, "fps": false, "theme": "samurai"}

var cfg := Settings.new()
var snd := Sounds.new()
var world: World
var hud := Hud.new()
var touch := Touch.new()
var controls := Controls.new()
var sim: Sim
var page := ""
var keep := true                         ## tests do not touch the files
var bot                                  ## a test player instead of the controls
var turbo := 1
var fixed_seed := 0
var tune := {"speed": 1.0, "hit": 1.0, "hurt": 1.0, "foe": 1.0}
var _layer := CanvasLayer.new()
var _sheet: Control
var _seed := 1
var _acc := 0.0
var _end_in := 0.0
var _pending := {}                       ## bag actions for the next step
var _theme := Theme.new()
var _web := OS.has_feature("web")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Look.setup()
	if keep:
		_load_settings()
	add_child(snd)
	_make_world()
	add_child(_layer)
	hud.app = self
	_layer.add_child(hud)
	touch.app = self
	_layer.add_child(touch)
	controls.app = self
	controls.touch = touch
	add_child(controls)
	_make_theme()
	_apply_settings()
	DisplayServer.window_set_title(Look.TITLE)
	show_main()


## the theme changes what is shown, never the rules
func _make_world() -> void:
	if world != null:
		world.queue_free()
		remove_child(world)
	world = Painted.new() if cfg.v.theme == "samurai" else World.new()
	add_child(world)
	move_child(world, 0)
	hud.world = world
	controls.world = world
	world.calm = cfg.v.calm
	if sim != null:
		world.start(sim)


func playing() -> bool:
	return sim != null and page == ""


# ---------------------------------------------------------------- the run

func new_run(cls: int) -> void:
	_seed = fixed_seed if fixed_seed > 0 else int(Time.get_unix_time_from_system()) % 1000000
	_level(cls, 1, {})


func _level(cls: int, depth: int, carry: Dictionary) -> void:
	sim = Sim.new()
	sim.setup(_seed, cls, depth, carry)
	_apply_tune()
	_save_run()
	_close()
	world.start(sim)
	hud.start()
	controls.clear()
	touch.release()
	_end_in = 0.0
	_acc = 0.0
	if sim.has_trader and bot == null:
		show_shop()


func _apply_tune() -> void:
	if sim != null:
		sim.tune_hit = tune.hit
		sim.tune_hurt = tune.hurt
		sim.tune_foe_speed = tune.foe


func _process(dt: float) -> void:
	if playing():
		_acc = minf(_acc + dt * float(tune.speed), 0.1)
		while _acc >= Sim.DT and playing():
			_acc -= Sim.DT
			for i in turbo:
				_one_step()
		if _end_in > 0.0:
			_end_in -= dt * turbo
			if _end_in <= 0.0:
				if sim.lit:
					show_cleared()
				else:
					show_death()
	if sim != null:
		world.update(dt if playing() else 0.0)


func _one_step() -> void:
	if not playing():
		return
	var o: Sim.Order = bot.order(sim) if bot != null else controls.order()
	for k: String in _pending:
		o.set(k, _pending[k])
	_pending.clear()
	var t := Time.get_ticks_usec()
	sim.step(o)
	hud.step_ms = lerpf(hud.step_ms, (Time.get_ticks_usec() - t) / 1000.0, 0.05)
	_show_events()
	if (sim.lit or sim.dead) and _end_in <= 0.0:
		_end_in = 2.2


func _show_events() -> void:
	var hits := 0
	for e: Array in sim.events:
		world.event(e)
		hud.event(e)
		if e[0] == "hit":
			hits += 1
			if hits > 2:
				continue
		snd.play(str(e[0]), 0.7)


## a change of gear or skill happens at once, also while a page is open
func _act(k: String, value: Variant, again: Callable) -> void:
	var o := Sim.Order.new()
	o.set(k, value)
	var was_lit := sim.lit
	sim.lit = true                       # only the bag moves, no time passes
	sim.step(o)
	sim.lit = was_lit
	_show_events()
	_save_run()
	again.call()


func _bag_action(k: String, value: Variant) -> void:
	_act(k, value, show_bag)


## back to where the page was opened from
func _resume() -> void:
	if sim.lit:
		show_cleared()
	else:
		_close()


func trade() -> void:
	if playing() and sim.at_trader():
		show_shop()


func show_skills() -> void:
	if sim == null:
		return
	var p := sim.points()
	var box := _open("skills", "SKILLS  -  level %d, %d point%s" % [sim.level, p, "" if p == 1 else "s"], 1800.0, 0.94)
	get_tree().paused = true
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	box.add_child(cols)
	var lists: Array[VBoxContainer] = []
	for i in 3:
		var v := VBoxContainer.new()
		v.custom_minimum_size.x = 588
		v.add_theme_constant_override("separation", 10)
		cols.add_child(v)
		_label(v, Skills.BRANCHES[sim.cls][i], 34, Look.GOLD)
		lists.append(v)
	var all := Skills.of(sim.cls)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.row < b.row)
	for s: Dictionary in all:
		var have := sim.rank(s.id)
		var open := Skills.open(sim.cls, sim.ranks, s)
		var id: String = s.id
		var up := Skills.above(sim.cls, s)
		var line: String = s.text if open else "first learn: %s" % up.name
		var b := _button(lists[s.col], "%s   %d/%d\n%s" % [s.name, have, s.max, line], func() -> void: _act("learn", id, show_skills))
		b.custom_minimum_size.y = 118
		b.add_theme_font_size_override("font_size", 25)
		b.icon = Look.icon("s_" + id)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 88)
		b.disabled = p <= 0 or not open or have >= int(s.max)
		if have > 0:
			b.add_theme_stylebox_override("disabled", _style(Look.BG0, Look.OK, 3))
			b.add_theme_color_override("font_disabled_color", Look.TEXT)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_button(row, "START OVER (free)", func() -> void: _act("forget", true, show_skills)).custom_minimum_size.x = 480
	_button(row, "GO ON", _resume, true).custom_minimum_size.x = 480


func show_shop() -> void:
	if sim == null or not sim.has_trader:
		return
	var box := _open("shop", "THE TRADER  -  %d GOLD" % sim.gold, 1500.0, 0.92)
	get_tree().paused = true
	_label(box, "\"You came back out of the Void? Then you can pay.\"", 26, Look.MUTED)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 500
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for it: Dictionary in sim.shop:
		var line := HBoxContainer.new()
		list.add_child(line)
		_item_picture(line, it, 92)
		var worn := ""
		if sim.gear.has(it.slot):
			worn = "     now: %s" % Loot.describe(sim.gear[it.slot])
		var l := _label(line, "%s  [%s %s]\n%s%s" % [it.name, Loot.RANKS[it.rank], it.slot, Loot.describe(it), worn], 24, Look.RANK_COLORS[it.rank])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var id: int = it.id
		var b := _button(line, "BUY %d" % Loot.price(it), func() -> void: _act("buy", id, show_shop))
		b.custom_minimum_size.x = 260
		b.disabled = sim.gold < Loot.price(it)
	if sim.shop.is_empty():
		_label(list, "Nothing left on the blanket.", 28, Look.MUTED)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var g := _button(row, "UNSEEN PIECE  %d" % sim.gamble_price(), func() -> void: _act("gamble", true, show_shop))
	g.custom_minimum_size.x = 520
	g.disabled = sim.gold < sim.gamble_price()
	var t := _button(row, "FILL TEA  %d" % sim.refill_price(), func() -> void: _act("refill", true, show_shop))
	t.custom_minimum_size.x = 380
	t.disabled = sim.gold < sim.refill_price() or sim.teas >= sim.max_teas()
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row2)
	_button(row2, "BAG", show_bag).custom_minimum_size.x = 450
	_button(row2, "GO ON", _resume, true).custom_minimum_size.x = 450


# ---------------------------------------------------------------- saving

func _load_settings() -> void:
	var f := ConfigFile.new()
	if f.load("user://settings.cfg") == OK:
		for k: String in cfg.v:
			cfg.v[k] = f.get_value("s", k, cfg.v[k])


func _save_settings() -> void:
	if not keep:
		return
	var f := ConfigFile.new()
	for k: String in cfg.v:
		f.set_value("s", k, cfg.v[k])
	f.save("user://settings.cfg")


func _apply_settings() -> void:
	snd.volume = cfg.v.volume
	hud.show_fps = cfg.v.fps
	world.calm = cfg.v.calm
	Engine.max_fps = 30 if cfg.v.battery else 0
	if not _web:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if cfg.v.full else DisplayServer.WINDOW_MODE_WINDOWED)


## the run is kept at the start of every province
func _save_run() -> void:
	if not keep:
		return
	var f := FileAccess.open("user://run.sav", FileAccess.WRITE)
	if f != null:
		f.store_var({"version": Look.VERSION, "seed": _seed, "cls": sim.cls, "depth": sim.depth, "carry": sim.carry()})


func saved_run() -> Dictionary:
	if not keep or not FileAccess.file_exists("user://run.sav"):
		return {}
	var f := FileAccess.open("user://run.sav", FileAccess.READ)
	var v: Variant = f.get_var() if f != null else null
	if v is Dictionary and v.get("version") in ["0.1", "0.2", Look.VERSION]:
		return v
	return {}


func continue_run() -> void:
	var r := saved_run()
	if r.is_empty():
		return
	_seed = r.seed
	_level(r.cls, r.depth, r.carry.duplicate(true))


# ---------------------------------------------------------------- pages

func _style(fill: Color, ring: Color, width: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = ring
	s.set_border_width_all(width)
	s.corner_radius_top_left = 12
	s.corner_radius_bottom_right = 12
	s.corner_detail = 1
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _make_theme() -> void:
	_theme.default_font = Look.font
	_theme.default_font_size = 40
	for t in ["Button", "CheckButton"]:
		_theme.set_stylebox("normal", t, _style(Look.BG1, Look.LINE, 2))
		_theme.set_stylebox("hover", t, _style(Look.BG0, Look.ACCENT, 2))
		_theme.set_stylebox("pressed", t, _style(Look.BG0, Look.ACCENT, 3))
		_theme.set_stylebox("focus", t, _style(Color(0, 0, 0, 0), Look.OK, 3))
		_theme.set_stylebox("disabled", t, _style(Look.BG2, Color(Look.MUTED, 0.4), 2))
		_theme.set_color("font_color", t, Look.TEXT)
	_theme.set_color("font_color", "Label", Look.TEXT)


func _close() -> void:
	page = ""
	if _sheet != null:
		_sheet.queue_free()
		_sheet = null
	get_tree().paused = false


func _open(name_: String, title: String, width := 700.0, dim := 0.72) -> VBoxContainer:
	_close()
	page = name_
	touch.release()
	controls.clear()
	_sheet = ColorRect.new()
	_sheet.color = Color(Look.BG2, dim)
	_sheet.size = Vector2(1920, 1080)
	_sheet.theme = _theme
	_layer.add_child(_sheet)
	var center := CenterContainer.new()
	center.size = Vector2(1920, 1080)
	_sheet.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = width
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	_label(box, title, 68, Look.ACCENT)
	return box


func _label(box: Container, text: String, size := 30, col := Look.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	box.add_child(l)
	return l


func _button(box: Container, text: String, act: Callable, focus := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 112
	b.pressed.connect(func() -> void:
		snd.play("pick", 0.6)
		act.call())
	box.add_child(b)
	if focus:
		b.grab_focus.call_deferred()
	return b


func show_main() -> void:
	sim = null
	var box := _open("main", Look.TITLE.to_upper(), 960.0, 1.0)
	_label(box, "The Unlit drink the colour from the land. Cut it back.", 28, Look.MUTED)
	var has := not saved_run().is_empty()
	if has:
		var r := saved_run()
		_button(box, "CONTINUE  (%s, province %d)" % [CLASSES[r.cls], r.depth], continue_run, true)
	_button(box, "PLAY SAMURAI  -  katana, close", func() -> void: new_run(Sim.SAMURAI), not has)
	_button(box, "PLAY ARCHER  -  long bow, far", func() -> void: new_run(Sim.YUMI))
	_button(box, "CONTROLS", show_help)
	_button(box, "SETTINGS", func() -> void: show_settings(show_main))
	if not _web:
		_button(box, "QUIT", func() -> void: get_tree().quit())
	_label(box, "test version %s" % Look.VERSION, 22, Look.MUTED)


func show_help() -> void:
	var box := _open("help", "CONTROLS", 1500.0, 1.0)
	_label(box, "KEYBOARD AND MOUSE\nWASD or left click: walk.  Left click on an enemy: attack.  Shift + click: attack where you point.\nRight click: block / volley.  1 and 2: skills.  Space: dodge.  Q: tea.  I: bag.  T: skills.  E: trade.  Esc: pause.\n\nTOUCH\nLeft thumb: walk.  ATTACK (hold), BLOCK or VOLLEY, DASH or RAIN, WHIRL or SNARE, DODGE, TEA.\nThe game aims for you. SKILLS, BAG and pause are top right.\n\nGAMEPAD\nLeft stick: walk.  Right stick: aim.  X or right trigger: attack.  B: dodge.  LB, Y, RB: skills.  Cross up: tea, left: skills, down: trade.\n\nThe archer draws by holding the attack: a full draw goes through several enemies.\nThe samurai who blocks just before a hit throws the attacker back.", 30)
	_button(box, "BACK", show_main, true)


func pause() -> void:
	if not playing():
		return
	var box := _open("pause", "PAUSE")
	get_tree().paused = true
	_button(box, "GO ON", _close, true)
	_button(box, "SKILLS", show_skills)
	_button(box, "BAG", show_bag)
	_button(box, "TUNING", show_tuning)
	_button(box, "SETTINGS", func() -> void: show_settings(_back_to_pause))
	_button(box, "MAIN MENU", show_main)


func _back_to_pause() -> void:
	_close()
	pause()


func show_settings(back: Callable) -> void:
	var box := _open("settings", "SETTINGS", 800.0, 0.9)
	_label(box, "Volume", 28, Look.MUTED)
	var s := HSlider.new()
	s.max_value = 1.0
	s.step = 0.05
	s.value = cfg.v.volume
	s.custom_minimum_size.y = 60
	s.value_changed.connect(func(v: float) -> void:
		cfg.v.volume = v
		_apply_settings()
		_save_settings()
		snd.play("pick", 0.8))
	box.add_child(s)
	var rows := [["calm", "Calm mode (no flashes)"], ["battery", "Battery saver (30 pictures a second)"], ["fps", "Show pictures a second"]]
	if not _web:
		rows.append(["full", "Full screen"])
	var theme_button := _button(box, "THEME: %s" % THEMES[cfg.v.theme], func() -> void:
		cfg.v.theme = "retro" if cfg.v.theme == "samurai" else "samurai"
		_save_settings()
		_make_world()
		show_settings(back))
	theme_button.custom_minimum_size.y = 96
	for row: Array in rows:
		var c := CheckButton.new()
		c.text = row[1]
		c.button_pressed = cfg.v[row[0]]
		c.custom_minimum_size.y = 96
		c.toggled.connect(func(on: bool) -> void:
			cfg.v[row[0]] = on
			_apply_settings()
			_save_settings())
		box.add_child(c)
	_button(box, "BACK", back, true)


func show_tuning() -> void:
	if sim == null:
		return
	var box := _open("tuning", "TUNING", 900.0, 0.6)
	var copy := _label(box, "", 28, Look.GOLD)
	var text := func() -> String:
		return "speed %.2f   hit %.2f   hurt %.2f   foes %.2f" % [tune.speed, tune.hit, tune.hurt, tune.foe]
	copy.text = text.call()
	for row: Array in SLIDERS:
		_label(box, row[1], 28, Look.MUTED)
		var s := HSlider.new()
		s.min_value = row[2]
		s.max_value = row[3]
		s.step = 0.05
		s.value = tune[row[0]]
		s.custom_minimum_size.y = 56
		s.value_changed.connect(func(v: float) -> void:
			tune[row[0]] = v
			_apply_tune()
			copy.text = text.call())
		box.add_child(s)
	_button(box, "COPY THE VALUES AS TEXT", func() -> void: DisplayServer.clipboard_set(text.call()))
	_button(box, "GO ON", _close, true)


func show_bag() -> void:
	if sim == null:
		return
	var box := _open("bag", "BAG  -  %d GOLD" % sim.gold, 1500.0, 0.92)
	get_tree().paused = true
	_label(box, "You wear" if not sim.gear.is_empty() else "You wear nothing yet", 24, Look.MUTED)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	box.add_child(grid)
	for slot in Loot.SLOTS:
		if sim.gear.has(slot):
			var it: Dictionary = sim.gear[slot]
			var cell := HBoxContainer.new()
			cell.custom_minimum_size.x = 730
			grid.add_child(cell)
			_item_picture(cell, it, 72)
			var w := _label(cell, "%s\n%s" % [it.name, Loot.describe(it)], 20, Look.RANK_COLORS[it.rank])
			w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			w.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 340
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var items := sim.bag.duplicate()
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Loot.score(a) > Loot.score(b))
	for it: Dictionary in items:
		var line := HBoxContainer.new()
		list.add_child(line)
		_item_picture(line, it, 92)
		var l := _label(line, "%s  [%s %s]\n%s" % [it.name, Loot.RANKS[it.rank], it.slot, Loot.describe(it)], 24, Look.RANK_COLORS[it.rank])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var id: int = it.id
		if int(it.cls) == sim.cls:
			_button(line, "WEAR", func() -> void: _bag_action("equip", id)).custom_minimum_size.x = 190
		_button(line, "SELL %d" % Loot.value(it), func() -> void: _bag_action("sell", id)).custom_minimum_size.x = 220
	if items.is_empty():
		_label(list, "The bag is empty. Gear you find lands here.", 28, Look.MUTED)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_button(row, "WEAR THE BEST", func() -> void: _bag_action("best", true)).custom_minimum_size.x = 420
	_button(row, "GO ON", _resume, true).custom_minimum_size.x = 420


## the item's icon in a frame of its rank colour
func _item_picture(box: Container, it: Dictionary, side: int) -> void:
	var frame := PanelContainer.new()
	var style := _style(Look.BG1, Look.RANK_COLORS[int(it.rank)], 3)
	style.set_content_margin_all(4)
	frame.add_theme_stylebox_override("panel", style)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var picture := TextureRect.new()
	picture.texture = Look.icon(Loot.icon(it))
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(side, side)
	frame.add_child(picture)
	box.add_child(frame)


func show_cleared() -> void:
	var box := _open("cleared", "THE LANTERN BURNS")
	_label(box, "Province %d is yours again.\n%d Unlit cut down, %d gold." % [sim.depth, sim.kills, sim.gold], 32)
	_button(box, "ON TO PROVINCE %d" % (sim.depth + 1), func() -> void: _level(sim.cls, sim.depth + 1, sim.carry()), true)
	_button(box, "SKILLS  (%d to spend)" % sim.points(), show_skills)
	_button(box, "BAG", show_bag)
	_button(box, "MAIN MENU", func() -> void:
		_level(sim.cls, sim.depth + 1, sim.carry())
		show_main())


func show_death() -> void:
	var box := _open("death", "THE DARK TAKES YOU")
	var lost := sim.gold / 5
	_label(box, "You wake at the last lantern. %d gold is gone, your gear stays." % lost, 30)
	_button(box, "TRY THIS PROVINCE AGAIN", func() -> void:
		var c := sim.carry()
		c.gold = sim.gold - lost
		_level(sim.cls, sim.depth, c), true)
	_button(box, "MAIN MENU", show_main)


# ---------------------------------------------------------------- keys that work everywhere

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_T:
				if playing():
					show_skills()
				elif page == "skills" and not sim.lit:
					_close()
			KEY_E:
				if playing():
					trade()
				elif page == "shop":
					_close()
			KEY_ESCAPE, KEY_P:
				if page == "":
					pause()
				elif page in ["pause", "bag", "tuning", "skills", "shop"] and not sim.lit:
					_close()
				elif page == "help":
					show_main()
			KEY_I, KEY_B:
				if playing():
					show_bag()
				elif page == "bag" and not sim.lit:
					_close()
			KEY_F1, KEY_K:
				if playing():
					show_tuning()
					get_tree().paused = true
				elif page == "tuning":
					_close()
			KEY_F3, KEY_L:
				cfg.v.fps = not cfg.v.fps
				_apply_settings()
	elif e is InputEventJoypadButton and e.pressed:
		if e.button_index == JOY_BUTTON_START:
			if page == "":
				pause()
			elif page == "pause":
				_close()
		elif e.button_index == JOY_BUTTON_BACK and playing():
			show_bag()
		elif e.button_index == JOY_BUTTON_DPAD_LEFT and playing():
			show_skills()
		elif e.button_index == JOY_BUTTON_DPAD_DOWN and playing():
			trade()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and playing() and bot == null and not touch.forced:
		pause()
