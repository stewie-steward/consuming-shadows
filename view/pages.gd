extends RefCounted
## The pages one acts in during a run: bag, trader, skills, pause and the two ends of a province.
## Bag and trader: what is worn around the hero, a grid of pieces, and one pane that tells about the chosen piece
## and holds its buttons (a finger has no hover). Skills: three branches as a tree, with the same pane.
const Loot := preload("res://rules/loot.gd")
const Skills := preload("res://rules/skills.gd")
const Sim := preload("res://rules/sim.gd")
const Look := preload("res://view/look.gd")

const CELL := 150.0
const HIGH := 676.0                      ## room between the title and the bottom row
const BETTER := Color("8fe07a")
const WORSE := Color("ff6a5c")

static var _chosen := {}                 ## page -> id of the chosen piece or skill
static var _focus := {}                  ## page -> what had the focus, so that a redrawn page keeps it
static var _scroll := {}                 ## page -> how far the grid is scrolled
static var _hero: Array = [null, null]
static var _by_pad := false              ## the press in hand comes from a gamepad


## one square or one line that can be chosen; it draws itself
class Cell extends Button:
	var it := {}                         ## the piece, or {} for an empty place
	var word := ""                       ## empty place: what belongs here
	var tag := ""                        ## a price under the picture
	var tag_col := Look.GOLD
	var mark := 0                        ## 1: better than what is worn
	var dim := false
	var chosen := false
	var skill := {}                      ## a skill instead of a piece: {id, name, rank, max, open, can}

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_PASS           # a drag that starts here scrolls the list
		for s in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		if skill.is_empty():
			_draw_item()
		else:
			_draw_skill()

	func _draw_item() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_texture_rect(Look.art("slot"), r, false)
		if it.is_empty():
			Look.text(self, Vector2(size.x / 2, size.y / 2 + 10), word, 28, Color(Look.MUTED, 0.55), 1)
		else:
			var col: Color = Look.RANK_COLORS[int(it.rank)]
			draw_rect(r.grow(-9), Color(col, 0.10 + 0.04 * int(it.rank)))
			var tex := Look.item(Loot.icon(it))        # the painting without its outer rim, so the piece shows large
			draw_texture_rect_region(tex, r.grow(-11), Rect2(Vector2.ZERO, tex.get_size()).grow(-tex.get_width() * 0.08), Color(0.45, 0.45, 0.45) if dim else Color.WHITE)
			draw_rect(r.grow(-9), Color(col, 0.95 if int(it.rank) > 0 else 0.45), false, 3.0)
		if tag != "":
			draw_rect(Rect2(9, size.y - 43, size.x - 18, 34), Color(Look.INK, 0.82))
			Look.text(self, Vector2(size.x / 2, size.y - 16), tag, 28, tag_col, 1)
		if mark > 0:
			var a := Vector2(size.x - 28, 14)
			var pts := PackedVector2Array([a + Vector2(0, 0), a + Vector2(15, 20), a + Vector2(-15, 20)])
			draw_colored_polygon(pts, BETTER)
			pts.append(pts[0])
			draw_polyline(pts, Look.INK, 2.0, true)
		_ring(r)

	func _draw_skill() -> void:
		var r := Rect2(0, 0, size.y, size.y)
		var have: int = skill.rank
		var open: bool = skill.open
		var can: bool = skill.can
		draw_style_box(Look.box("button_have" if have > 0 else ("button" if open else "button_off")), Rect2(size.y * 0.5, 10, size.x - size.y * 0.5, size.y - 20))
		draw_texture_rect(Look.art("slot"), r, false)
		draw_texture_rect(Look.icon("s_" + str(skill.id)), r.grow(-11), false, Color.WHITE if open else Color(0.32, 0.3, 0.34))
		if have > 0:
			draw_rect(r.grow(-9), Look.ACCENT, false, 3.0)
		elif can:
			draw_rect(r.grow(-9), Color(BETTER, 0.9), false, 3.0)
		var x := size.y + 14.0
		var words: PackedStringArray = str(skill.name).split(" ")
		var lines: Array[String] = [words[0]]
		for i in range(1, words.size()):
			if Look.font.get_string_size(lines[-1] + " " + words[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x > size.x - x - 8:
				lines.append(words[i])
			else:
				lines[-1] += " " + words[i]
		var y := 44.0 if lines.size() == 1 else 36.0
		for l in lines:
			Look.text(self, Vector2(x, y), l, 30, Look.TEXT if open else Color(Look.MUTED, 0.7))
			y += 31
		var max_: int = skill.max
		for i in max_:                     # one pip for each rank
			var c := Vector2(x + 10 + i * 24, size.y - 28)
			draw_circle(c, 9.0, Look.INK)
			draw_circle(c, 6.5, Look.ACCENT if i < have else Color(Look.MUTED, 0.28))
		_ring(Rect2(Vector2.ZERO, size))

	func _ring(r: Rect2) -> void:
		if chosen:
			draw_rect(r.grow(2), Color.WHITE, false, 4.0)
		elif is_hovered() or has_focus():
			draw_rect(r.grow(2), Color(Look.ACCENT, 0.7), false, 3.0)


# ---------------------------------------------------------------- shared parts

## the board, and the page's name with what the hero has at the right
static func _board(app, name_: String, title: String, right: String) -> VBoxContainer:
	var old: Variant = app._sheet.find_child("grid_scroll", true, false) if app._sheet != null and app._page == name_ else null
	if old != null:
		_scroll[name_] = (old as ScrollContainer).scroll_vertical
	else:
		_scroll.erase(name_)
		_focus.erase(name_)
		_chosen.erase(name_)
	var box: VBoxContainer = app._open(name_, title, 1776.0, 0.9)
	app.get_tree().paused = app.online == null
	if right != "":
		var head: Label = box.get_child(0)
		var r := Label.new()
		r.text = right
		r.add_theme_font_override("font", Look.title_font)
		r.add_theme_font_size_override("font_size", 40)
		r.add_theme_color_override("font_color", Look.GOLD)
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		head.add_child(r)
	return box


static func _row(box: Container, gap := 16) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", gap)
	box.add_child(h)
	return h


static func _button(app, box: Container, page: String, key: String, text: String, act: Callable, wide := 420.0) -> Button:
	var b: Button = app._button(box, text, act)
	b.name = key
	b.custom_minimum_size = Vector2(wide, 112)
	b.focus_entered.connect(func() -> void: _focus[page] = key)
	return b


static func _words(box: Container, text: String, size: int, col := Look.TEXT, centre := false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centre else HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(l)
	return l


## the dark pane at the right: what is told scrolls, the buttons stay at its foot
static func _pane(row: Container, wide: float) -> Array:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(Look.INK, 0.62)
	s.border_color = Color(Look.LINE, 0.8)
	s.set_border_width_all(2)
	s.set_content_margin_all(20)
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size = Vector2(wide, HIGH)
	row.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 6)
	sc.add_child(text)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 14)
	v.add_child(foot)
	return [text, foot]


static func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


## chosen by a finger, the mouse or the focus; `enter` with a key or pad button goes on to the first button
static func _link(cell: Cell, page: String, id: Variant, cells: Array, show: Callable, foot: Container) -> void:
	cells.append([id, cell])
	var pick := func() -> void:
		_chosen[page] = id
		_focus[page] = "cell"
		if cell.get_parent() is GridContainer:       # its place, for the neighbour once it is gone
			_scroll[page + "_at"] = cell.get_index()
		for c: Array in cells:
			c[1].chosen = c[0] == id
			c[1].queue_redraw()
		show.call(id)
	cell.focus_entered.connect(pick)
	cell.pressed.connect(func() -> void:
		pick.call()
		if _by_pad or Input.is_action_pressed("ui_accept"):
			for b: Button in foot.get_children():
				if not b.disabled:
					b.grab_focus()
					break)


## after building: the chosen cell again (or the one that took its place), and the focus where it was
static func _restore(page: String, cells: Array, order: Array, show: Callable, foot: Container, box: Container, fallback: Control) -> void:
	var id: Variant = _chosen.get(page)
	var at := -1
	for i in cells.size():
		if cells[i][0] == id:
			at = i
	if at < 0 and not cells.is_empty():          # gone (sold, worn, bought): its neighbour in the grid
		var was: int = _scroll.get(page + "_at", 0)
		var left: Array = order.filter(func(k: Variant) -> bool: return cells.any(func(c: Array) -> bool: return c[0] == k))
		var want: Variant = left[clampi(was, 0, left.size() - 1)] if not left.is_empty() else cells[0][0]
		for i in cells.size():
			if cells[i][0] == want:
				at = i
	var focus: String = _focus.get(page, "cell")
	var target: Control = fallback
	if at >= 0:
		id = cells[at][0]
		_chosen[page] = id
		if order.has(id):
			_scroll[page + "_at"] = order.find(id)
		cells[at][1].chosen = true
		show.call(id)
		target = cells[at][1]
	if focus != "cell":
		var b: Node = box.find_child(focus, true, false)
		if b is Button and not (b as Button).disabled:
			target = b
	if target != null:
		target.grab_focus.call_deferred()


## pad A presses what has the focus (the input map gives "ui_accept" to keys only)
static func accept(app) -> void:
	var b := app.get_viewport().gui_get_focus_owner() as Button
	if b == null or b.disabled:
		return
	_by_pad = true
	b.pressed.emit()
	_by_pad = false


## pad B, Esc: from the buttons of the pane back to the grid, from there out of the page
static func back(app) -> void:
	var f: Control = app.get_viewport().gui_get_focus_owner()
	if f != null and f.has_meta("cell"):
		var c: Variant = f.get_meta("cell")
		if is_instance_valid(c):
			(c as Control).grab_focus()
			return
	app._resume()


# ---------------------------------------------------------------- what is told about a piece

static func _compare(text: VBoxContainer, it: Dictionary, worn: Dictionary) -> void:
	for p in Loot.PROPS:
		var v := int(it.get(p, 0))
		var w := int(worn.get(p, 0)) if not worn.is_empty() else v
		if v == 0 and w == 0:
			continue
		var line := HBoxContainer.new()
		text.add_child(line)
		var a := _words(line, "+%d %s" % [v, Loot.PROP_NAMES[p]] if v > 0 else "no %s" % Loot.PROP_NAMES[p].trim_suffix(" %"), 30, Look.TEXT if v > 0 else Color(Look.MUTED, 0.6))
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not worn.is_empty() and v != w:
			var d := _words(line, "%+d" % (v - w), 30, BETTER if v > w else WORSE)
			d.autowrap_mode = TextServer.AUTOWRAP_OFF
	var power := str(it.get("power", ""))
	var had := str(worn.get("power", ""))
	if power != "":
		_words(text, str(Loot.POWER_TEXT.get(power, power)), 30, Look.RANK_COLORS[3])
	if had != "" and had != power:
		_words(text, "you lose: %s" % Loot.POWER_TEXT.get(had, had), 28, WORSE)


static func _about(text: VBoxContainer, app, it: Dictionary, worn_now: bool) -> void:
	var col: Color = Look.RANK_COLORS[int(it.rank)]
	var name_ := _words(text, str(it.name), 40, col)
	name_.add_theme_font_override("font", Look.title_font)
	_words(text, "%s %s%s" % [Loot.RANKS[int(it.rank)], it.slot, "" if int(it.cls) == app.sim.h.cls else ", for the %s" % ["samurai", "archer"][int(it.cls)]], 28, Look.MUTED)
	var line := ColorRect.new()
	line.color = Color(col, 0.6)
	line.custom_minimum_size.y = 3
	text.add_child(line)
	var worn: Dictionary = {} if worn_now else app.sim.h.gear.get(it.slot, {})
	_compare(text, it, worn)
	if worn_now:
		_words(text, "You wear this.", 28, Look.MUTED)
	elif worn.is_empty():
		_words(text, "Nothing worn there yet.", 28, BETTER)
	else:
		_words(text, "against your %s" % worn.name, 28, Look.MUTED)


## the hero between the six places
static func _doll(row: Container, app, page: String, cells: Array, show: Callable, foot: Container) -> void:
	var sim: Sim = app.sim
	var doll := Control.new()
	doll.custom_minimum_size = Vector2(540, HIGH)
	row.add_child(doll)
	if _hero[sim.h.cls] == null:
		_hero[sim.h.cls] = load("res://art/%s_idle.webp" % ["sam", "yum"][sim.h.cls])
	var tex: Texture2D = _hero[sim.h.cls]
	doll.draw.connect(func() -> void:
		var mid := Vector2(270, HIGH - 118)
		doll.draw_set_transform(mid, 0.0, Vector2(1.0, 0.3))
		doll.draw_circle(Vector2.ZERO, 120.0, Color(Look.INK, 0.6))
		doll.draw_arc(Vector2.ZERO, 120.0, 0.0, TAU, 60, Color(Look.LINE, 0.8), 4.0, true)
		doll.draw_set_transform(Vector2.ZERO)
		var tall := 420.0
		var wide := tall * tex.get_width() / tex.get_height()
		doll.draw_texture_rect(tex, Rect2(mid.x - wide / 2, mid.y - tall + 16, wide, tall), false))
	for i in Loot.SLOTS.size():
		var slot: String = Loot.SLOTS[i]
		var c := Cell.new()
		c.word = slot
		c.position = Vector2(0 if i < 3 else 540 - CELL, 60 + (i % 3) * 196)
		c.size = Vector2(CELL, CELL)
		doll.add_child(c)
		if sim.h.gear.has(slot):
			c.it = sim.h.gear[slot]
			_link(c, page, -1 - i, cells, show, foot)
		else:
			c.focus_mode = Control.FOCUS_NONE


static func _grid(row: Container, page: String, columns: int) -> GridContainer:
	var sc := ScrollContainer.new()
	sc.name = "grid_scroll"
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(columns * (CELL + 14) + 8, HIGH)
	row.add_child(sc)
	var pad := MarginContainer.new()             # room for the ring round the chosen one
	for side in ["left", "top", "right", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 6)
	sc.add_child(pad)
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 14)
	pad.add_child(g)
	sc.set_deferred("scroll_vertical", int(_scroll.get(page, 0)))
	return g


## a cell in the grid; empty places up to `at_least` only show that there is room
static func _fill(g: GridContainer, count: int, at_least: int) -> void:
	for i in range(count, maxi(at_least, ceili(count / float(g.columns)) * g.columns)):
		var c := Cell.new()
		c.custom_minimum_size = Vector2(CELL, CELL)
		c.focus_mode = Control.FOCUS_NONE
		c.modulate = Color(1, 1, 1, 0.5)
		g.add_child(c)


# ---------------------------------------------------------------- bag

static func bag(app) -> void:
	var sim: Sim = app.sim
	var box := _board(app, "bag", "BAG", "%d GOLD" % sim.h.gold)
	var row := _row(box, 20)
	var cells: Array = []
	var parts: Array = []
	var items := sim.h.bag.duplicate()
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Loot.score(a) > Loot.score(b))
	var show := func(id: Variant) -> void:
		var text: VBoxContainer = parts[0]
		var foot: HBoxContainer = parts[1]
		_clear(text)
		_clear(foot)
		var worn_now: bool = int(id) < 0          # a worn place: -1 - its slot
		var it: Dictionary = sim.h.gear[Loot.SLOTS[-1 - int(id)]] if worn_now else items.filter(func(e: Dictionary) -> bool: return int(e.id) == int(id))[0]
		_about(text, app, it, worn_now)
		if not worn_now:
			if int(it.cls) == sim.h.cls:
				_button(app, foot, "bag", "wear", "WEAR", func() -> void:
					_focus["bag"] = "cell"
					app._bag_action("equip", int(id)), 250)
			_button(app, foot, "bag", "sell", "SELL %d" % Loot.value(it), func() -> void:
				_focus["bag"] = "cell"
				app._bag_action("sell", int(id)), 270)
		for b: Button in foot.get_children():
			for c: Array in cells:
				if c[0] == id:
					b.set_meta("cell", c[1])
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 20)
	row.add_child(holder)
	parts.append_array(_pane(row, 560))
	var foot: HBoxContainer = parts[1]
	_doll(holder, app, "bag", cells, show, foot)
	var g := _grid(holder, "bag", 4)
	var order: Array = []
	for it: Dictionary in items:
		var c := Cell.new()
		c.it = it
		c.custom_minimum_size = Vector2(CELL, CELL)
		c.dim = int(it.cls) != sim.h.cls
		c.mark = 1 if not c.dim and (not sim.h.gear.has(it.slot) or Loot.score(it) > Loot.score(sim.h.gear[it.slot])) else 0
		g.add_child(c)
		order.append(int(it.id))
		_link(c, "bag", int(it.id), cells, show, foot)
	_fill(g, items.size(), 16)
	if cells.is_empty():
		_words(parts[0], "The bag is empty. Gear you find lands here.", 30, Look.MUTED, true)
	var bottom := _row(box)
	_button(app, bottom, "bag", "best", "WEAR THE BEST", func() -> void: app._bag_action("best", true))
	var go := _button(app, bottom, "bag", "go", "CONTINUE", app._resume)
	# the grid comes first for the eye and the pad: choose there before the worn places
	var ordered: Array = cells.filter(func(c: Array) -> bool: return int(c[0]) > 0)
	ordered.append_array(cells.filter(func(c: Array) -> bool: return int(c[0]) < 0))
	_restore("bag", ordered, order, show, foot, box, go)


# ---------------------------------------------------------------- trader

static func shop(app) -> void:
	var sim: Sim = app.sim
	var box := _board(app, "shop", "THE TRADER", "%d GOLD" % sim.h.gold)
	_words(box, "\"You came back out of the Void? Then you can pay.\"", 28, Look.MUTED, true)
	var row := _row(box, 20)
	var cells: Array = []
	var parts: Array = []
	var show := func(id: Variant) -> void:
		var text: VBoxContainer = parts[0]
		var foot: HBoxContainer = parts[1]
		_clear(text)
		_clear(foot)
		var worn_now: bool = int(id) < 0          # a worn place: -1 - its slot
		var it: Dictionary = sim.h.gear[Loot.SLOTS[-1 - int(id)]] if worn_now else sim.h.shop.filter(func(e: Dictionary) -> bool: return int(e.id) == int(id))[0]
		_about(text, app, it, worn_now)
		if not worn_now:
			var b := _button(app, foot, "shop", "buy", "BUY  %d" % Loot.price(it), func() -> void: app._act("buy", int(id), app.show_shop), 360)
			b.disabled = sim.h.gold < Loot.price(it)
			for c: Array in cells:
				if c[0] == id:
					b.set_meta("cell", c[1])
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 20)
	row.add_child(holder)
	parts.append_array(_pane(row, 560))
	var foot: HBoxContainer = parts[1]
	_doll(holder, app, "shop", cells, show, foot)
	var g := _grid(holder, "shop", 4)
	var order: Array = []
	for it: Dictionary in sim.h.shop:
		var c := Cell.new()
		c.it = it
		c.custom_minimum_size = Vector2(CELL, CELL)
		c.dim = int(it.cls) != sim.h.cls
		c.mark = 1 if not c.dim and (not sim.h.gear.has(it.slot) or Loot.score(it) > Loot.score(sim.h.gear[it.slot])) else 0
		c.tag = str(Loot.price(it))
		c.tag_col = Look.GOLD if sim.h.gold >= Loot.price(it) else WORSE
		g.add_child(c)
		order.append(int(it.id))
		_link(c, "shop", int(it.id), cells, show, foot)
	_fill(g, sim.h.shop.size(), 16)
	if sim.h.shop.is_empty():
		_words(parts[0], "Nothing left on the blanket.", 30, Look.MUTED, true)
	var bottom := _row(box)
	var gamble := _button(app, bottom, "shop", "gamble", "UNSEEN PIECE  %d" % sim.gamble_price(), func() -> void: app._act("gamble", true, app.show_shop), 470)
	gamble.disabled = sim.h.gold < sim.gamble_price()
	var tea := _button(app, bottom, "shop", "refill", "FILL TEA  %d" % sim.refill_price(), func() -> void: app._act("refill", true, app.show_shop), 360)
	tea.disabled = sim.h.gold < sim.refill_price() or sim.h.teas >= sim.max_teas()
	_button(app, bottom, "shop", "to_bag", "BAG", app.show_bag, 360)
	var go := _button(app, bottom, "shop", "go", "CONTINUE", app._resume, 420)
	var ordered: Array = cells.filter(func(c: Array) -> bool: return int(c[0]) > 0)
	ordered.append_array(cells.filter(func(c: Array) -> bool: return int(c[0]) < 0))
	_restore("shop", ordered, order, show, foot, box, go)


# ---------------------------------------------------------------- skills

## what n ranks of a skill do, with the numbers of rules/sim.gd; thorns and reflection without gear
static func _effect(sim: Sim, id: String, n: int) -> String:
	var deep := 1.0 + 0.25 * (sim.depth - 1)
	match id:
		"damage": return "+%d%% damage" % (8 * n)
		"life": return "+%d life" % (18 * n)
		"swift": return "+%d%% walking speed" % (5 * n)
		"leech": return "+%d life for each kill" % (2 * n)
		"tea": return "carry %d teas" % (3 + n)
		"haste": return "skills come back %d%% faster" % (8 * n)
		"whirl_time": return "the whirl lasts %.2f s" % (0.9 + 0.35 * n)
		"whirl_size": return "the whirl reaches %.2f m" % (2.3 + 0.35 * n)
		"reach": return "cuts reach %.2f m" % (2.0 + 0.25 * n)
		"volley": return "%d arrows in a volley" % (3 + 2 * n)
		"pierce": return "arrows pass through %d more" % n
		"draw": return "full draw %d%% faster" % (15 * n)
		"thorns": return "%d back at melee attackers, before gear" % roundi(8.0 * n * deep)
		"reflect": return "%d back at ranged attackers, before gear" % roundi(16.0 * n * deep)
		"parry": return "the block holds %.2f s" % (0.35 + 0.1 * n)
		"dash": return "dash cuts %d%% harder and goes %d%% further" % [20 * n, 20 * n]
		"rain": return "arrow rain %.2f m wide for %.1f s" % [2.6 + 0.35 * n, 1.6 + 0.4 * n]
		"snare": return "snare %.1f m wide, holds %.1f s" % [2.4 + 0.4 * n, 2.2 + 0.5 * n]
	return ""


static func skills(app) -> void:
	var sim: Sim = app.sim
	var p := sim.points()
	var box := _board(app, "skills", "SKILLS", "Level %d  ·  %d point%s" % [sim.h.level, p, "" if p == 1 else "s"])
	var row := _row(box, 22)
	var cells: Array = []
	var parts: Array = []
	var all := Skills.of(sim.h.cls)
	var show := func(id: Variant) -> void:
		var text: VBoxContainer = parts[0]
		var foot: HBoxContainer = parts[1]
		_clear(text)
		_clear(foot)
		var s: Dictionary = all.filter(func(e: Dictionary) -> bool: return e.id == id)[0]
		var have := sim.rank(s.id)
		var open := Skills.open(sim.h.cls, sim.h.ranks, s)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 18)
		text.add_child(head)
		var pic := TextureRect.new()
		pic.texture = Look.icon("s_" + str(s.id))
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.custom_minimum_size = Vector2(132, 132)
		head.add_child(pic)
		var names := VBoxContainer.new()
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.alignment = BoxContainer.ALIGNMENT_CENTER
		head.add_child(names)
		var n := _words(names, str(s.name), 38, Look.ACCENT)
		n.add_theme_font_override("font", Look.title_font)
		_words(names, "%s  ·  rank %d of %d" % [Skills.BRANCHES[sim.h.cls][int(s.col)], have, s.max], 28, Look.MUTED)
		_words(text, "Each rank: %s" % s.text, 28, Look.MUTED)
		_words(text, "Now", 28, Look.MUTED)
		_words(text, _effect(sim, s.id, have) if have > 0 else "not learned", 32, Look.TEXT if have > 0 else Look.MUTED)
		if have < int(s.max):
			_words(text, "Next rank", 28, Look.MUTED)
			_words(text, _effect(sim, s.id, have + 1), 32, BETTER)
		else:
			_words(text, "Mastered.", 32, Look.ACCENT)
		if not open:
			_words(text, "First learn: %s" % Skills.above(sim.h.cls, s).name, 30, WORSE)
		var b := _button(app, foot, "skills", "learn", "LEARN", func() -> void: app._act("learn", str(s.id), app.show_skills), 360)
		b.disabled = p <= 0 or not open or have >= int(s.max)
		for c: Array in cells:
			if c[0] == id:
				b.set_meta("cell", c[1])
	var tree := Control.new()
	tree.custom_minimum_size = Vector2(3 * 378 + 2 * 14, HIGH + 60)
	row.add_child(tree)
	parts.append_array(_pane(row, 560))
	var foot: HBoxContainer = parts[1]
	var lines: Array = []
	var order: Array = []
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.col * 10 + a.row < b.col * 10 + b.row)
	for i in 3:
		var h := Label.new()
		h.text = Skills.BRANCHES[sim.h.cls][i]
		h.add_theme_font_override("font", Look.title_font)
		h.add_theme_font_size_override("font_size", 34)
		h.add_theme_color_override("font_color", Look.GOLD)
		h.position = Vector2(i * 392, -6)
		h.size.x = 378
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tree.add_child(h)
	for s: Dictionary in all:
		var have := sim.rank(s.id)
		var open := Skills.open(sim.h.cls, sim.h.ranks, s)
		var c := Cell.new()
		c.skill = {"id": s.id, "name": s.name, "rank": have, "max": s.max, "open": open, "can": p > 0 and open and have < int(s.max)}
		c.position = Vector2(int(s.col) * 392, 52 + int(s.row) * 136)
		c.size = Vector2(378, 120)
		tree.add_child(c)
		var up := Skills.above(sim.h.cls, s)
		if not up.is_empty():
			lines.append([c.position + Vector2(60, -16), sim.rank(up.id) > 0])
		order.append(s.id)
		_link(c, "skills", s.id, cells, show, foot)
	tree.draw.connect(func() -> void:
		for l: Array in lines:
			tree.draw_line(l[0], l[0] + Vector2(0, 16), Look.INK, 12.0)
			tree.draw_line(l[0], l[0] + Vector2(0, 16), Look.ACCENT if l[1] else Color(Look.MUTED, 0.3), 6.0))
	var bottom := _row(box)
	_button(app, bottom, "skills", "forget", "RESET SKILLS (free)", func() -> void: app._act("forget", true, app.show_skills), 480)
	var go := _button(app, bottom, "skills", "go", "CONTINUE", app._resume, 480)
	# first choice: something that can be learned now
	if not _chosen.has("skills"):
		for c: Array in cells:
			if c[1].skill.can:
				_chosen["skills"] = c[0]
				break
	_restore("skills", cells, order, show, foot, box, go)


# ---------------------------------------------------------------- pause and the ends of a province

static func pause(app) -> void:
	var box: VBoxContainer = app._open("pause", "PAUSE", 900.0, 0.78)
	app.get_tree().paused = app.online == null
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 16)
	box.add_child(g)
	var sim: Sim = app.sim
	var rows: Array = [["CONTINUE", app.resume], ["SKILLS  (%d)" % sim.points() if sim.points() > 0 else "SKILLS", app.show_skills], ["BAG", app.show_bag]]
	if sim.at_trader():
		rows.append(["TRADER", app.show_shop])
	rows.append(["RESTART", app._restart])
	rows.append(["SETTINGS", func() -> void:
		app._close()
		app.get_tree().paused = app.online == null
		app.menu.show_settings(app.show_pause_page, 0)])
	rows.append(["MAIN MENU", app._to_main])
	for r: Array in rows:
		var b: Button = app._button(g, r[0], r[1], r[0] == "CONTINUE")
		b.custom_minimum_size = Vector2(442, 128)


## three numbers side by side
static func _tiles(box: Container, tiles: Array) -> void:
	var row := _row(box, 16)
	for t: Array in tiles:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Look.box("plate"))
		p.custom_minimum_size = Vector2(288, 128)
		row.add_child(p)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		p.add_child(v)
		var n := _words(v, str(t[0]), 56, t[2], true)
		n.add_theme_font_override("font", Look.title_font)
		_words(v, str(t[1]), 28, Look.MUTED, true)


static func _crest(box: Container) -> void:
	var t := TextureRect.new()
	t.texture = Look.art("crest")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size.y = 120
	box.add_child(t)
	box.move_child(t, 0)


static func _last_row(app, box: Container, main_menu: Callable) -> void:
	var row := _row(box)
	app._copy_button(row)
	for b: Button in row.get_children():
		b.custom_minimum_size.x = 490
	var wide := 390.0 if row.get_child_count() > 0 else 900.0
	app._button(row, "MAIN MENU", main_menu).custom_minimum_size.x = wide


static func cleared(app) -> void:
	var sim: Sim = app.sim
	var box: VBoxContainer = app._open("cleared", "THE LANTERN BURNS", 900.0)
	_crest(box)
	_words(box, "Province %d is yours again." % sim.depth, 32, Look.TEXT, true)
	_tiles(box, [[sim.h.kills, "Unlit cut down", Look.TEXT], [sim.h.gold, "gold", Look.GOLD], [sim.h.level, "level", Look.ACCENT]])
	if app.menu.cloud.available:
		app._shared_line(box)
	var on: Button = app._button(box, "ON TO PROVINCE %d" % (sim.depth + 1), func() -> void: app._level(sim.h.cls, sim.depth + 1, sim.carry()), true)
	on.custom_minimum_size.y = 120
	var two := _row(box)
	var p := sim.points()
	app._button(two, "SKILLS  (%d)" % p if p > 0 else "SKILLS", app.show_skills).custom_minimum_size.x = 442
	app._button(two, "BAG", app.show_bag).custom_minimum_size.x = 442
	_last_row(app, box, func() -> void:
		var carry := sim.carry()
		var cls := sim.h.cls
		var depth := sim.depth + 1
		app._level(cls, depth, carry)
		app.show_main())


static func death(app) -> void:
	var sim: Sim = app.sim
	var box: VBoxContainer = app._open("death", "THE DARK TAKES YOU", 1000.0, 0.82)
	var head: Label = box.get_child(0)
	head.add_theme_color_override("font_color", Look.DANGER)
	_crest(box)
	var lost := sim.h.gold / 5
	_words(box, "You wake at the last lantern. Your gear stays.", 32, Look.TEXT, true)
	_tiles(box, [[sim.h.kills, "Unlit cut down", Look.TEXT], ["-%d" % lost, "gold", WORSE], [sim.h.gold - lost, "gold left", Look.GOLD]])
	var again: Button = app._button(box, "TRY THIS PROVINCE AGAIN", func() -> void:
		var c := sim.carry()
		c.gold = sim.h.gold - lost
		app._level(sim.h.cls, sim.depth, c), true)
	again.custom_minimum_size.y = 120
	_last_row(app, box, app.show_main)
