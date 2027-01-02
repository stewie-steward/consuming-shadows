extends Node
## Menus, the run (level after level), saving, and the clock that drives the rules.
const Sim := preload("res://rules/sim.gd")
const Loot := preload("res://rules/loot.gd")
const Skills := preload("res://rules/skills.gd")
const Map := preload("res://rules/map.gd")
const Lacquer := preload("res://view/look.gd")
const World := preload("res://view/world.gd")
const Painted := preload("res://view/painted.gd")
const THEMES := {"samurai": "FUTURE SAMURAI", "retro": "RETRO", "retro2": "RETRO 2"}
const Hud := preload("res://view/hud.gd")
const Touch := preload("res://view/touch.gd")
const Controls := preload("res://view/controls.gd")
const Sounds := preload("res://view/sounds.gd")
const Menu := preload("res://menu/menu.gd")
const Row := preload("res://menu/row.gd")
const Sheet := preload("res://assetsheet/sheet.gd")
const Online := preload("res://view/online.gd")
const Assets := preload("res://view/assets.gd")
const Code := preload("res://view/code.gd")
const MenuStyle := preload("res://menu/style.gd")
## "Retro 2" is the first painted look: frozen copies of world, interface and colours in view/retro2
const Painted2 := preload("res://view/retro2/painted.gd")
const Hud2 := preload("res://view/retro2/hud.gd")
const Touch2 := preload("res://view/retro2/touch.gd")
const Look2 := preload("res://view/retro2/look.gd")
const Pages := preload("res://view/pages.gd")
const CLASSES := ["SAMURAI", "ARCHER"]
const SLIDERS := [["speed", "Game speed", 0.6, 1.4], ["hit", "Your damage", 0.5, 2.0], ["hurt", "Enemy damage", 0.3, 2.0], ["foe", "Enemy speed", 0.6, 1.5]]

class Settings:
	var v := {"theme": "samurai", "speed": 1.0}

var cfg := Settings.new()
var snd := Sounds.new()
var world: Node3D
var hud: Control = Hud.new()
var touch: Control = Touch.new()
var look: GDScript = Lacquer              ## colours, letters and frames of the look that is on
var old := false                         ## "Retro 2" is on
var _plain_font := ThemeDB.fallback_font
var controls := Controls.new()
var sim: Sim
var menu := Menu.new()                    ## the shared menu of the family (menu/)
var _page := ""                          ## the game's own pages: bag, skills, shop, cleared, death
var page: String:
	get:
		return _page if _page != "" else menu.page
var away := true                         ## no run in the picture: main menu, or one waits behind it
var held := false                        ## a run waits behind the main menu
var demo := ""                           ## "1": the asset sheet, "scene": one frozen moment
var demo_theme := ""
var record:  Code.Record                  ## what is being played, for the replay code
var replay: Code.Record                  ## what is being watched
var _replay_step := 0
var _replay_times := 0
var _replay_code := ""                   ## the last province that ended, as a code
var _start: Array = [0, 1, {}]           ## hero, province and what was carried into it
var _run_id := 0
var _cleared := 0
var _hero_pick := 0
var _sheet_node: Sheet
var _art_sam: Texture2D
var _art_yum: Texture2D
var keep := true                         ## tests do not touch the files
var new_pages := true                     ## view/pages.gd; off in Retro 2, which shows the plain pages below
var match_id := ""                       ## a match of the play hub
var robot := 0.0                         ## tests: seconds this program plays a match by itself
var online: Online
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
	Lacquer.setup()
	Look2.setup(_plain_font)
	if keep:
		_load_settings()
	if demo_theme != "" and THEMES.has(demo_theme):
		cfg.v.theme = demo_theme
	tune.speed = float(cfg.v.speed)
	add_child(snd)
	_wear()
	_make_world()
	add_child(_layer)
	hud.app = self
	_layer.add_child(hud)
	touch.app = self
	_layer.add_child(touch)
	controls.app = self
	controls.touch = touch
	add_child(controls)
	_art_sam = load("res://art/sam_idle.webp")
	_art_yum = load("res://art/yum_idle.webp")
	menu.game = _entries()
	menu.sound = func(n: String) -> void: snd.play("pick", 0.5 if n == "move" else 0.6)
	menu.touch_mode = func() -> bool: return touch.enabled or (_web and DisplayServer.is_touchscreen_available())
	menu.prefs.keep = keep and demo == ""
	menu.board.keep = keep and demo == ""
	if keep:
		menu.prefs.load_all()
	else:
		menu.board.file = "user://test-board.json"
	menu.prefs_changed.connect(_apply_settings)
	_layer.add_child(menu)
	if not keep:
		menu.board.list.clear()
	menu.apply_prefs()
	DisplayServer.window_set_title(look.TITLE)
	if demo == "scene":
		_demo_scene()
	elif demo != "":
		show_sheet(Callable())
	elif match_id != "":
		online = Online.new()
		online.app = self
		online.robot = robot
		away = false
		add_child(online)
		online.join(match_id)
	else:
		show_main()


# ---------------------------------------------------------------- what this game puts into the shared menu

func _entries() -> Dictionary:
	return {
		"title": Array(look.TITLE.to_upper().split(" ")),
		"version": look.VERSION,
		"art": _art,
		"multiplayer": true,
		"in_match": func() -> bool: return sim != null,
		"can_continue": func() -> bool: return held or not saved_run().is_empty(),
		"continue": _continue,
		"play_hint": "The Unlit drink the colour from the land. Cut it back.",
		"play": _play_rows,
		"pause": _pause_rows,
		"resume": resume,
		"restart": _restart,
		"main_menu": _to_main,
		"game_rows": _game_rows,
		"general_rows": _general_rows,
		"controls": _controls,
		"check_code": _check_code,
		"watch": _watch_text,
		"entry_text": func(e: Dictionary) -> String: return "%s, PROVINCE %d%s" % [str(e.get("hero", "")), int(e.get("province", 1)), "" if str(e.get("diff", "")) == "normal" else ", TUNED"],
		"themes": THEMES.values(),
		"theme": func() -> int: return THEMES.keys().find(cfg.v.theme),
		"set_theme": _set_theme,
		"audio": true,
		"music": false,
		"wipe": _wipe,
		"cloud": {"id": "consuming-shadows", "slots": _cloud_slots, "busy": func() -> bool: return held or (sim != null and menu.page != "main"),
			"score": _cloud_score, "filters": [["hero", "HERO"]]},
		"empty_board": "NO ENTRY YET. LIGHT A LANTERN.",
	}


func _art(ci: CanvasItem, on: String) -> void:
	if on == "main" or (on == "play" and not menu.big()):
		for a: Array in [[_art_yum, 1440.0, 700.0], [_art_sam, 1000.0, 780.0]]:
			var tex: Texture2D = a[0]
			var h: float = a[2]
			ci.draw_texture_rect(tex, Rect2(a[1], 1040.0 - h, h * tex.get_width() / tex.get_height(), h), false)
	elif on == "tuning":
		look.text(ci, Vector2(960, 214), _tuning_text(), 24, look.GOLD, 1)


func show_main(focus := 0) -> void:
	if not held:
		sim = null
		record = null
	replay = null
	away = true
	_close()
	menu.show_main(focus)


## leaving a run keeps it: CONTINUE leads back
func _to_main() -> void:
	if sim != null and not sim.h.dead and not sim.lit:
		held = true
		away = true
		_close()
		menu.show_main(1)
	else:
		held = false
		show_main()


func _continue() -> void:
	if held:
		held = false
		away = false
		_close()
		pause()
	else:
		continue_run()


func _play_rows(_menu: Menu) -> Callable:
	var n := menu.items.size()
	menu.choice("HERO", ["SAMURAI", "ARCHER"], _hero_pick, func() -> void: _hero_pick = menu.items[n].index, [
		"Katana, close in: block, dash and whirl.", "Long bow, far off: volley, arrow rain and snare."])
	menu.label("A new run begins at province 1. CONTINUE in the main menu goes on with the saved one.", look.MUTED)
	return func() -> void:
		if held or not saved_run().is_empty():
			menu.confirm("START A NEW RUN?", "The saved run is lost.", func() -> void: new_run(_hero_pick), show_main)
		else:
			new_run(_hero_pick)


func _pause_rows(_menu: Menu) -> void:
	var p := sim.points()
	menu.add(Row.BUTTON, "SKILLS (%d TO SPEND)" % p if p > 0 else "SKILLS", show_skills)
	menu.add(Row.BUTTON, "BAG", show_bag)
	if sim.at_trader():
		menu.add(Row.BUTTON, "TRADER", show_shop)


func resume() -> void:
	_close()


## the province again, with what the hero brought into it
func _restart() -> void:
	held = false
	_level(_start[0], _start[1], _start[2].duplicate(true))


func _game_rows(_menu: Menu) -> void:
	if online != null:
		return
	var n := menu.items.size()
	menu.slider("GAME SPEED", 0.6, 1.4, 0.05, tune.speed, func() -> void:
		tune.speed = menu.items[n].value
		cfg.v.speed = tune.speed
		_save_settings(), "100% is normal. Lower is easier: everything slows down together.")


func _general_rows(_menu: Menu) -> void:
	if online != null:
		return
	var back := func() -> void: menu.show_settings(show_pause_page if sim != null and not held else show_main)
	menu.add(Row.BUTTON, "TUNING SLIDERS", func() -> void: show_tuning(back))
	menu.add(Row.BUTTON, "ASSET SHEET", func() -> void: show_sheet(back), "Every picture of the game on one page")


func show_pause_page() -> void:
	if new_pages:
		Pages.pause(self)
	else:
		menu.show_pause()


func _controls() -> Array:
	if touch.enabled or menu.big():
		return ["Left thumb: walk. ATTACK: hold it, the game aims for you.",
			"BLOCK or VOLLEY, DASH or RAIN, WHIRL or SNARE, DODGE, TEA.",
			"SKILLS, BAG and pause are top right. TRADE shows next to the trader.",
			"The archer draws by holding the attack. The samurai who blocks just before a hit throws the attacker back."]
	return ["WASD or left click: walk. Left click on an enemy: attack. Shift + click: attack where you point.",
		"Right click: block / volley. 1 and 2: skills. Space: dodge. Q: tea.",
		"I: bag. T: skills. E: trade. Esc: pause. F1: tuning. F3: frames per second.",
		"Gamepad: left stick walks, right stick aims, X or right trigger attacks, B dodges, LB Y RB skills.",
		"The archer draws by holding the attack. The samurai who blocks just before a hit throws the attacker back."]


func _wipe() -> void:
	held = false
	sim = null
	if keep:
		for f in ["user://run.sav", "user://settings.cfg"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	cfg = Settings.new()
	tune = {"speed": 1.0, "hit": 1.0, "hurt": 1.0, "foe": 1.0}


# ---------------------------------------------------------------- replay

func _check_code(text: String) -> Dictionary:
	var r := Code.read(text)
	if r == null:
		if text == "":
			return {"err": "NOTHING TO PASTE"}
		if text.begins_with(Code.PREFIX):
			return {"err": "THIS CODE IS BROKEN OR FROM ANOTHER VERSION"}
		return {"err": "NOT A %s CODE" % look.TITLE.to_upper()}
	return {"label": "%s, PROVINCE %d, %d SECONDS" % [CLASSES[r.cls], r.depth, maxi(1, roundi(r.count * Sim.DT))]}


func _watch_text(text: String) -> void:
	var r := Code.read(text)
	if r != null:
		watch(r)


## plays a recorded province; nothing is saved while it runs
func watch(r: Code.Record) -> void:
	held = false
	replay = r
	record = null
	_replay_step = 0
	_replay_times = 0
	away = false
	sim = Code.begin(r)
	_close()
	world.start(sim)
	hud.start()
	hud.say("REPLAY  -  tap or press a key to leave", look.GOLD)
	controls.clear()
	touch.release()
	_end_in = 0.0
	_acc = 0.0


func _end_replay() -> void:
	replay = null
	sim = null
	show_main()


func _set_theme(i: int) -> void:
	cfg.v.theme = THEMES.keys()[i]
	_save_settings()
	_wear()
	_make_world()


## colours, letters, head-up display and touch controls of the chosen theme
func _wear() -> void:
	old = cfg.v.theme == "retro2"
	new_pages = not old                   # Retro 2 keeps its plain pages
	look = Look2 if old else Lacquer
	# the shared menu writes with the engine's font, which the newer look replaces
	ThemeDB.fallback_font = _plain_font if old else Lacquer.font
	MenuStyle.font().base_font = ThemeDB.fallback_font
	_make_theme()
	var hud_kind: GDScript = Hud2 if old else Hud
	if hud.get_script() != hud_kind:
		var next: Control = hud_kind.new()
		if hud.is_inside_tree():
			next.app = self
			for k in ["pad", "_seen", "_seen_tex", "_seen_at", "_age", "_told"]:   # the explored map stays
				next.set(k, hud.get(k))
		_swap(hud, next)
		hud = next
	var touch_kind: GDScript = Touch2 if old else Touch
	if touch.get_script() != touch_kind:
		var next: Control = touch_kind.new()
		next.app = self
		next.enabled = touch.enabled
		next.forced = touch.forced
		_swap(touch, next)
		touch = next
		controls.touch = next


## `next` takes the place of `node` in the picture
func _swap(node: Control, next: Control) -> void:
	if not node.is_inside_tree():
		node.free()
		return
	var at := node.get_index()
	node.get_parent().add_child(next)
	next.get_parent().move_child(next, at)
	node.get_parent().remove_child(node)
	node.queue_free()


## the theme changes what is shown, never the rules
func _make_world() -> void:
	if world != null:
		world.queue_free()
		remove_child(world)
	world = Painted2.new() if old else (Painted.new() if cfg.v.theme == "samurai" else World.new())
	add_child(world)
	move_child(world, 0)
	hud.world = world
	controls.world = world
	world.calm = menu.prefs.video.calm
	if sim != null:
		world.start(sim)


func playing() -> bool:
	if online != null and not online.live():
		return false
	return sim != null and page == "" and not away and demo == ""


# ---------------------------------------------------------------- the run

func new_run(cls: int) -> void:
	_seed = fixed_seed if fixed_seed > 0 else int(Time.get_unix_time_from_system()) % 1000000
	_run_id = int(Time.get_unix_time_from_system() * 1000.0)
	_cleared = 0
	held = false
	_level(cls, 1, {})


func _level(cls: int, depth: int, carry: Dictionary) -> void:
	replay = null
	away = false
	_start = [cls, depth, carry.duplicate(true)]
	sim = Sim.new()
	sim.setup(_seed, cls, depth, carry.duplicate(true))
	_apply_tune()
	record = Code.Record.new()
	record.seed_value = _seed
	record.cls = cls
	record.depth = depth
	record.carry = _start[2].duplicate(true)
	record.tune = [float(tune.hit), float(tune.hurt), float(tune.foe)]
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
	if record != null and (record.tune != [float(tune.hit), float(tune.hurt), float(tune.foe)]):
		record = null                    # tuned in the middle of a province: no code for this one
	if sim != null:
		sim.tune_hit = tune.hit
		sim.tune_hurt = tune.hurt
		sim.tune_foe_speed = tune.foe


func _process(dt: float) -> void:
	if online != null:
		online.step(dt)
		return
	if playing():
		_acc = minf(_acc + dt * (1.0 if replay != null else float(tune.speed)), 0.1)
		while _acc >= Sim.DT and playing():
			_acc -= Sim.DT
			for i in turbo:
				_one_step()
		if _end_in > 0.0:
			_end_in -= dt * turbo
			if _end_in <= 0.0:
				if replay != null:
					_end_replay()
				elif sim.lit:
					show_cleared()
				else:
					show_death()
	if sim != null:
		world.update(dt if playing() else 0.0)


func _one_step() -> void:
	if not playing():
		return
	if replay != null:
		_replay_one()
		return
	var o: Sim.Order = bot.order(sim) if bot != null else controls.order()
	for k: String in _pending:
		o.set(k, _pending[k])
	_pending.clear()
	var p := Code.pack(o, false)
	if record != null and record.count < Code.LONGEST:
		Code.note(record, p)
	var t := Time.get_ticks_usec()
	Code.step(sim, p)
	hud.step_ms = lerpf(hud.step_ms, (Time.get_ticks_usec() - t) / 1000.0, 0.05)
	_show_events()
	if (sim.lit or sim.h.dead) and _end_in <= 0.0:
		_end_in = 2.2
		_finished()


func _replay_one() -> void:
	while _replay_step < replay.steps.size():
		var s: Array = replay.steps[_replay_step]
		var p: Array = s[0]
		_replay_times += 1
		if _replay_times >= int(s[1]):
			_replay_step += 1
			_replay_times = 0
		Code.step(sim, p)
		_show_events()
		if not Code.paused(p):           # a change made in a menu takes no time
			break
	if (sim.lit or sim.h.dead or _replay_step >= replay.steps.size()) and _end_in <= 0.0:
		_end_in = 2.2


## a province is over: its code, and after a lantern a line in the leaderboard
func _finished() -> void:
	_replay_code = ""
	if record != null and record.count < Code.LONGEST:
		record.end_hash = sim.state_hash()
		_replay_code = Code.write(record)
	if not sim.lit:
		return
	_cleared += 1
	var factor := float(tune.speed) * float(tune.hurt) * float(tune.foe) / float(tune.hit)
	var plain := is_equal_approx(factor, 1.0)
	menu.board.list = menu.board.list.filter(func(e: Dictionary) -> bool: return int(e.get("run", -1)) != _run_id)
	menu.board.add({"name": Menu.Board.player_name(), "score": roundi((sim.depth * 1000 + sim.h.kills * 2) * factor), "t": roundi(sim.tick * Sim.DT),
		"diff": "normal" if plain else "tuned", "won": true, "run": _run_id, "hero": CLASSES[sim.h.cls], "province": sim.depth, "code": _replay_code, "v": look.VERSION})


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
	if online != null:                       # counts when it comes back, then the page is drawn again
		online.wish(k, value)
		return
	var o := Sim.Order.new()
	o.set(k, value)
	var p := Code.pack(o, true)
	if record != null:
		Code.note(record, p)
	Code.step(sim, p)
	_show_events()
	_save_run()
	again.call()


func _bag_action(k: String, value: Variant) -> void:
	_act(k, value, show_bag)


## back to where the page was opened from
func _resume() -> void:
	if sim.lit:
		if online != null:
			show_rest()
		else:
			show_cleared()
	else:
		_close()


func trade() -> void:
	if playing() and sim.at_trader():
		show_shop()


func show_skills() -> void:
	if sim == null:
		return
	if new_pages:
		Pages.skills(self)
		return
	var p := sim.points()
	var box := _open("skills", "SKILLS  -  level %d, %d point%s" % [sim.h.level, p, "" if p == 1 else "s"], 1800.0 if old else 1776.0, 0.94 if old else 0.9)
	get_tree().paused = online == null
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	box.add_child(cols)
	var lists: Array[VBoxContainer] = []
	for i in 3:
		var v := VBoxContainer.new()
		v.custom_minimum_size.x = 588 if old else 580
		v.add_theme_constant_override("separation", 10)
		cols.add_child(v)
		_label(v, Skills.BRANCHES[sim.h.cls][i], 34, look.GOLD)
		lists.append(v)
	var all := Skills.of(sim.h.cls)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.row < b.row)
	for s: Dictionary in all:
		var have := sim.rank(s.id)
		var open := Skills.open(sim.h.cls, sim.h.ranks, s)
		var id: String = s.id
		var up := Skills.above(sim.h.cls, s)
		var line: String = s.text if open else "first learn: %s" % up.name
		var b := _button(lists[s.col], "%s   %d/%d\n%s" % [s.name, have, s.max, line], func() -> void: _act("learn", id, show_skills))
		b.custom_minimum_size.y = 118
		b.add_theme_font_size_override("font_size", 25)
		b.icon = look.icon("s_" + id)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 88)
		b.disabled = p <= 0 or not open or have >= int(s.max)
		if not old:
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a long line must not widen its column
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if have > 0:
			if not old:
				b.add_theme_stylebox_override("normal", look.box("button_have"))
			b.add_theme_stylebox_override("disabled", look.box("button_have"))
			b.add_theme_color_override("font_disabled_color", look.TEXT)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_button(row, "RESET SKILLS (free)", func() -> void: _act("forget", true, show_skills)).custom_minimum_size.x = 480
	_button(row, "CONTINUE", _resume, true).custom_minimum_size.x = 480


func show_shop() -> void:
	if sim == null or not sim.has_trader:
		return
	if new_pages:
		Pages.shop(self)
		return
	var box := _open("shop", "THE TRADER  -  %d GOLD" % sim.h.gold, 1500.0, 0.92)
	get_tree().paused = online == null
	_label(box, "\"You came back out of the Void? Then you can pay.\"", 26, look.MUTED)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 500
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for it: Dictionary in sim.h.shop:
		var line := HBoxContainer.new()
		list.add_child(line)
		_item_picture(line, it, 92)
		var worn := ""
		if sim.h.gear.has(it.slot):
			worn = "     now: %s" % Loot.describe(sim.h.gear[it.slot])
		var l := _label(line, "%s  [%s %s]\n%s%s" % [it.name, Loot.RANKS[it.rank], it.slot, Loot.describe(it), worn], 24, look.RANK_COLORS[it.rank])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var id: int = it.id
		var b := _button(line, "BUY %d" % Loot.price(it), func() -> void: _act("buy", id, show_shop))
		b.custom_minimum_size.x = 260
		b.disabled = sim.h.gold < Loot.price(it)
	if sim.h.shop.is_empty():
		_label(list, "Nothing left on the blanket.", 28, look.MUTED)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var g := _button(row, "UNSEEN PIECE  %d" % sim.gamble_price(), func() -> void: _act("gamble", true, show_shop))
	g.custom_minimum_size.x = 520
	g.disabled = sim.h.gold < sim.gamble_price()
	var t := _button(row, "FILL TEA  %d" % sim.refill_price(), func() -> void: _act("refill", true, show_shop))
	t.custom_minimum_size.x = 380
	t.disabled = sim.h.gold < sim.refill_price() or sim.h.teas >= sim.max_teas()
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row2)
	_button(row2, "BAG", show_bag).custom_minimum_size.x = 450
	_button(row2, "CONTINUE", _resume, true).custom_minimum_size.x = 450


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


## the shared audio and video settings, as the menu has them
func _apply_settings() -> void:
	snd.volume = menu.prefs.volume("sfx")
	world.calm = menu.prefs.video.calm


## the run as the play server keeps it
func _cloud_slots() -> Dictionary:
	return {"run": {
		"read": func() -> PackedByteArray: return FileAccess.get_file_as_bytes("user://run.sav") if FileAccess.file_exists("user://run.sav") else PackedByteArray(),
		"write": func(b: PackedByteArray) -> void:
			if b.is_empty():
				DirAccess.remove_absolute(ProjectSettings.globalize_path("user://run.sav"))
			else:
				var f := FileAccess.open("user://run.sav", FileAccess.WRITE)
				if f != null:
					f.store_buffer(b)}}


## tuned runs do not go on the shared leaderboard; a run stays one entry there
func _cloud_score(e: Dictionary) -> Dictionary:
	if str(e.get("diff", "")) != "normal":
		return {}
	return {"filters": {"hero": str(e.get("hero", ""))}, "detail": {"province": int(e.get("province", 1))}, "run": str(int(e.get("run", 0)))}


## the run is kept at the start of every province
func _save_run() -> void:
	if not keep or replay != null or online != null:
		return
	var f := FileAccess.open("user://run.sav", FileAccess.WRITE)
	if f != null:
		f.store_var({"version": look.VERSION, "seed": _seed, "cls": sim.h.cls, "depth": sim.depth, "carry": sim.carry()})


func saved_run() -> Dictionary:
	if not keep or not FileAccess.file_exists("user://run.sav"):
		return {}
	var f := FileAccess.open("user://run.sav", FileAccess.READ)
	var v: Variant = f.get_var() if f != null else null
	if v is Dictionary and v.get("version") in ["0.1", "0.2", "0.3", look.VERSION]:
		return v
	return {}


func continue_run() -> void:
	var r := saved_run()
	if r.is_empty():
		return
	_seed = r.seed
	_run_id = _seed
	_cleared = 0
	held = false
	_level(r.cls, r.depth, r.carry.duplicate(true))


# ---------------------------------------------------------------- pages

func _make_theme() -> void:
	_theme = Theme.new()
	_theme.default_font = look.font
	_theme.default_font_size = 40
	for t in ["Button", "CheckButton"]:
		_theme.set_stylebox("normal", t, look.box("button"))
		_theme.set_stylebox("hover", t, look.box("button_hover"))
		_theme.set_stylebox("pressed", t, look.box("button_pressed"))
		_theme.set_stylebox("focus", t, look.box("button_focus"))
		_theme.set_stylebox("disabled", t, look.box("button_off"))
		_theme.set_color("font_color", t, look.TEXT)
		if not old:
			_theme.set_color("font_hover_color", t, Color.WHITE)
			_theme.set_color("font_focus_color", t, Color.WHITE)
			_theme.set_color("font_disabled_color", t, Color(look.MUTED, 0.6))
	_theme.set_color("font_color", "Label", look.TEXT)
	if old:
		return
	_theme.set_color("font_outline_color", "Label", look.INK)
	_theme.set_constant("outline_size", "Label", 4)


func _close() -> void:
	_page = ""
	menu.close()
	if _sheet != null:
		_sheet.queue_free()
		_sheet = null
	get_tree().paused = false


func _open(name_: String, title: String, width := 700.0, dim := 0.72) -> VBoxContainer:
	_close()
	_page = name_
	touch.release()
	controls.clear()
	_sheet = ColorRect.new()
	_sheet.color = Color(look.BG2, dim)
	_sheet.size = Vector2(1920, 1080)
	_sheet.theme = _theme
	_layer.add_child(_sheet)
	var center := CenterContainer.new()
	center.size = Vector2(1920, 1080)
	_sheet.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = width
	box.add_theme_constant_override("separation", 14)
	if old:
		center.add_child(box)
		_label(box, title, 68, look.ACCENT)
		return box
	var panel := PanelContainer.new()          # every page lies on a lacquer board
	panel.add_theme_stylebox_override("panel", look.box("panel"))
	center.add_child(panel)
	panel.add_child(box)
	var head := _label(box, title, 64, look.ACCENT)
	head.add_theme_font_override("font", look.title_font)
	head.add_theme_constant_override("outline_size", 10)
	return box


func _label(box: Container, text: String, size := 30, col: Color = look.TEXT) -> Label:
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


func pause() -> void:
	if not playing():
		return
	if online != null:                       # nothing stops, it only asks
		touch.release()
		controls.clear()
		online.pause()
		return
	if replay != null:
		_end_replay()
		return
	get_tree().paused = online == null
	touch.release()
	controls.clear()
	show_pause_page()


func _tuning_text() -> String:
	return "speed %.2f   hit %.2f   hurt %.2f   foes %.2f" % [tune.speed, tune.hit, tune.hurt, tune.foe]


func show_tuning(back := Callable()) -> void:
	if online != null:
		return
	if not back.is_valid():
		back = show_main
		if page == "pause":
			back = show_pause_page
		elif sim != null and not away:
			back = resume
	if _page == "pause":                   # our own pause page lies above the shared menu
		_close()
	if sim != null:
		get_tree().paused = online == null
	var cols := 2 if menu.big() else 1
	menu.open("tuning", "TUNING", back, {"dim": sim != null, "area": Rect2(145 if cols == 2 else 560, 236, 1630 if cols == 2 else 800, 820), "cols": cols, "width": 800.0, "title_at": Vector2(960, 150), "tip_at": Vector2(960, 1062), "tip_align": 1})
	for row: Array in SLIDERS:
		var n := menu.items.size()
		var i := menu.slider(row[1], row[2], row[3], 0.05, tune[row[0]], func() -> void:
			tune[row[0]] = menu.items[n].value
			_apply_tune()
			menu.queue_redraw())
		i.percent = false
		i.digits = 2
	menu.add(Row.BUTTON, "COPY THE VALUES AS TEXT", func() -> void:
		DisplayServer.clipboard_set(_tuning_text())
		menu.say("COPIED"))
	menu.add(Row.BUTTON, "DONE", back, "", look.OK)
	menu.ready_page(0)


func show_bag() -> void:
	if sim == null:
		return
	if new_pages:
		Pages.bag(self)
		return
	var box := _open("bag", "BAG  -  %d GOLD" % sim.h.gold, 1500.0, 0.92)
	get_tree().paused = online == null
	_label(box, "You wear" if not sim.h.gear.is_empty() else "You wear nothing yet", 24, look.MUTED)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	box.add_child(grid)
	for slot in Loot.SLOTS:
		if sim.h.gear.has(slot):
			var it: Dictionary = sim.h.gear[slot]
			var cell := HBoxContainer.new()
			cell.custom_minimum_size.x = 730
			grid.add_child(cell)
			_item_picture(cell, it, 72)
			var w := _label(cell, "%s\n%s" % [it.name, Loot.describe(it)], 20 if old else 22, look.RANK_COLORS[it.rank])
			w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			w.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 340
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var items := sim.h.bag.duplicate()
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Loot.score(a) > Loot.score(b))
	for it: Dictionary in items:
		var line := HBoxContainer.new()
		list.add_child(line)
		_item_picture(line, it, 92)
		var l := _label(line, "%s  [%s %s]\n%s" % [it.name, Loot.RANKS[it.rank], it.slot, Loot.describe(it)], 24, look.RANK_COLORS[it.rank])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var id: int = it.id
		if int(it.cls) == sim.h.cls:
			_button(line, "WEAR", func() -> void: _bag_action("equip", id)).custom_minimum_size.x = 190
		_button(line, "SELL %d" % Loot.value(it), func() -> void: _bag_action("sell", id)).custom_minimum_size.x = 220
	if items.is_empty():
		_label(list, "The bag is empty. Gear you find lands here.", 28, look.MUTED)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_button(row, "WEAR THE BEST", func() -> void: _bag_action("best", true)).custom_minimum_size.x = 420
	_button(row, "CONTINUE", _resume, true).custom_minimum_size.x = 420


## the item's icon in a frame of its rank colour
func _item_picture(box: Container, it: Dictionary, side: int) -> void:
	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = look.BG1
	style.border_color = look.RANK_COLORS[int(it.rank)].darkened(0.15)
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.shadow_color = Color(look.RANK_COLORS[int(it.rank)], 0.25)
	style.shadow_size = 6
	style.set_content_margin_all(6)
	if old:
		style = Look2.flat(look.BG1, look.RANK_COLORS[int(it.rank)], 3)
		style.set_content_margin_all(4)
	frame.add_theme_stylebox_override("panel", style)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var picture := TextureRect.new()
	picture.texture = look.icon(Loot.icon(it))
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(side, side)
	frame.add_child(picture)
	box.add_child(frame)


func show_cleared() -> void:
	if new_pages:
		Pages.cleared(self)
		return
	var box := _open("cleared", "THE LANTERN BURNS", 700.0 if old else 900.0)
	_label(box, "Province %d is yours again.\n%d Unlit cut down, %d gold." % [sim.depth, sim.h.kills, sim.h.gold], 32)
	if menu.cloud.available:
		_shared_line(box)
	_button(box, "ON TO PROVINCE %d" % (sim.depth + 1), func() -> void: _level(sim.h.cls, sim.depth + 1, sim.carry()), true)
	_button(box, "SKILLS  (%d to spend)" % sim.points(), show_skills)
	_button(box, "BAG", show_bag)
	_copy_button(box)
	_button(box, "MAIN MENU", func() -> void:
		var carry := sim.carry()
		var cls := sim.h.cls
		var depth := sim.depth + 1
		_level(cls, depth, carry)
		show_main())


## the place on the shared leaderboard, which may arrive after the page
func _shared_line(box: Control) -> void:
	var l := _label(box, menu.cloud.line, 24)
	var update := func() -> void:
		if is_instance_valid(l):
			l.text = menu.cloud.line
	menu.cloud.line_changed.connect(update)
	l.tree_exiting.connect(func() -> void: menu.cloud.line_changed.disconnect(update))


## a match: a province begins for everybody
func province() -> void:
	_close()
	world.colors = Online.COLORS
	world.start(sim)
	hud.start()
	controls.clear()
	touch.release()
	if sim.depth > 1 or sim.tries > 0:
		hud.say("Province %d" % sim.depth, look.GOLD)


## a match: a wish of this player has come back, the open page shows the new state
func page_again() -> void:
	match _page:
		"bag":
			show_bag()
		"skills":
			show_skills()
		"shop":
			show_shop()


## a match: the lantern burns, and the group goes on when everybody has said so
func show_rest() -> void:
	if not sim.lit:
		return
	var box := _open("cleared", "THE LANTERN BURNS", 900.0, 0.55)
	var text := _label(box, "", 32)
	var go := _button(box, "ON TO PROVINCE %d" % (sim.depth + 1), online.ready)
	_button(box, "SKILLS  (%d to spend)" % sim.points(), show_skills)
	_button(box, "BAG", show_bag)
	_button(box, "LOOK AROUND", _close)
	var tell := func() -> void:
		var waiting: Array[String] = []
		for a in sim.heroes:
			if a.here and not sim.ready[a.slot]:
				waiting.append(online.names[a.slot])
		text.text = "%d Unlit cut down by you, %d gold.\nWaiting for %s: %d" % [sim.h.kills, sim.h.gold, ", ".join(waiting), maxi(0, ceili((sim.REST - sim.rest) / 60.0))]
		go.disabled = sim.ready[sim.mine]
	tell.call()
	var clock := Timer.new()
	clock.wait_time = 0.25
	clock.autostart = true
	clock.timeout.connect(func() -> void:
		if sim.lit:
			tell.call())
	box.add_child(clock)


func show_death() -> void:
	if new_pages:
		Pages.death(self)
		return
	var box := _open("death", "THE DARK TAKES YOU", 1000.0)
	var lost := sim.h.gold / 5
	_label(box, "You wake at the last lantern. %d gold is gone, your gear stays." % lost, 30)
	_button(box, "TRY THIS PROVINCE AGAIN", func() -> void:
		var c := sim.carry()
		c.gold = sim.h.gold - lost
		_level(sim.h.cls, sim.depth, c), true)
	_copy_button(box)
	_button(box, "MAIN MENU", show_main)


func _copy_button(box: Container) -> void:
	if _replay_code == "":
		return
	var b := _button(box, "COPY THE REPLAY CODE", func() -> void: DisplayServer.clipboard_set(_replay_code))
	b.pressed.connect(func() -> void: b.text = "COPIED")


# ---------------------------------------------------------------- the asset sheet and the demo scene

func show_sheet(back: Callable) -> void:
	_close()
	_page = "sheet"
	away = true
	world.visible = false
	hud.visible = false
	_sheet_node = Sheet.new()
	var sheet := _sheet_node
	var painted := Assets.entries()
	var plain: Array = []                    ## retro: built when first asked for
	sheet.themes = THEMES.values()
	sheet.set_theme = func(i: int) -> void:
		if i == 1 and plain.is_empty():
			plain.append_array(Assets.retro(sheet))
			plain.append_array(painted.filter(func(e: Dictionary) -> bool: return not e.group in Assets.FIGURES and e.group != "GROUND"))
		sheet.entries = plain if i == 1 else (Assets.first(painted) if i == 2 else painted)
		sheet.ground = Assets.retro_ground if i == 1 else Assets.ground
	sheet.theme = THEMES.keys().find(demo_theme if demo_theme != "" else cfg.v.theme)
	sheet.set_theme.call(sheet.theme)
	if back.is_valid():
		_sheet_node.closed = func() -> void:
			_sheet_node.queue_free()
			_sheet_node = null
			_page = ""
			world.visible = true
			away = sim == null or held
			back.call()
	_layer.add_child(_sheet_node)


## one composed moment from the real game, the same on every load: fixed seed, creatures set by hand, frozen
func _demo_scene() -> void:
	away = false
	sim = Sim.new()
	sim.setup(12, Sim.SAMURAI, 1, {})
	world.start(sim)
	hud.start()
	var places := [[Sim.CREEPER, 2.6, 1.2], [Sim.CREEPER, 3.3, -0.4], [Sim.HUSK, -2.8, -1.0], [Sim.BRUTE, 4.2, -2.6], [Sim.SPITTER, -4.2, 1.6], [Sim.CROW, 1.2, -3.0], [Sim.BOAR, -3.6, -3.0], [Sim.CREEPER, -2.0, 2.2]]
	for i in sim.mobs.size():
		var m: Sim.Mob = sim.mobs[i]
		if i < places.size():
			m.kind = places[i][0]
			m.x = sim.h.x + float(places[i][1])
			m.y = sim.h.y + float(places[i][2])
			m.awake = true
		else:
			m.x = -90.0
	var it := Loot.roll(sim.rng, 999, 0, 3, 1.0)
	sim.drops.append([sim.h.x + 1.5, sim.h.y + 2.2, 0, it])
	sim.drops.append([sim.h.x - 1.2, sim.h.y + 1.6, 9, null])
	sim.h.fx = 1.0
	sim.h.fy = 0.0
	world.calm = true                        # nothing moves with the clock
	for n in 3:
		world.update(0.0)


# ---------------------------------------------------------------- keys that work everywhere

func _input(e: InputEvent) -> void:
	if demo == "scene" or _sheet_node != null:
		return
	if replay != null and page == "" and e.is_pressed() and not e.is_echo() and (e is InputEventKey or e is InputEventJoypadButton or e is InputEventMouseButton or e is InputEventScreenTouch):
		_end_replay()
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if demo != "" or _sheet_node != null:
		return
	if menu.page != "" and e.is_action_pressed("ui_cancel"):
		menu.back()
		return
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
				elif _page in ["bag", "skills", "shop"]:
					if new_pages:
						Pages.back(self)
					elif not sim.lit:
						_close()
				elif _page == "pause":
					resume()
				elif page == "pause":
					menu.back()
			KEY_I, KEY_B:
				if playing():
					show_bag()
				elif page == "bag" and not sim.lit:
					_close()
			KEY_F1, KEY_K:
				if page == "tuning":
					menu.back()
				elif playing() or page == "pause" or page == "main":
					show_tuning()
			KEY_F3, KEY_L:
				menu.prefs.video.fps = not menu.prefs.video.fps
				menu.prefs.save()
				menu.apply_prefs()
	elif e is InputEventJoypadButton and e.pressed:
		if new_pages and _page == "" and menu.page != "" and sim != null and not away and e.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]:
			_pad_in_settings(e.button_index)       # settings opened from the pause page: the pad must get out again
			get_viewport().set_input_as_handled()
		elif e.button_index == JOY_BUTTON_START:
			if page == "":
				pause()
			elif _page == "pause":
				resume()
			elif page == "pause":
				menu.back()
		elif e.button_index == JOY_BUTTON_A and new_pages and _page != "" and menu.page == "":
			Pages.accept(self)
			get_viewport().set_input_as_handled()
		elif e.button_index == JOY_BUTTON_B and new_pages and _page in ["bag", "skills", "shop"]:
			Pages.back(self)
			get_viewport().set_input_as_handled()
		elif e.button_index == JOY_BUTTON_B and _page == "pause":
			resume()
		elif e.button_index == JOY_BUTTON_BACK and playing():
			show_bag()
		elif e.button_index == JOY_BUTTON_DPAD_LEFT and playing():
			show_skills()
		elif e.button_index == JOY_BUTTON_DPAD_DOWN and playing():
			trade()


## the shared menu reads "ui_accept" and "ui_cancel", which the input map gives to keys only
func _pad_in_settings(button: JoyButton) -> void:
	if button != JOY_BUTTON_A:
		menu.back()
		return
	for down in [true, false]:
		var press := InputEventAction.new()
		press.action = "ui_accept"
		press.pressed = down
		Input.parse_input_event(press)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and online == null and keep and replay == null and playing() and bot == null and not touch.forced:
		pause()
