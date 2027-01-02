extends Node
## A match from the play hub: joins it, sends what this player does and shows what everybody does.
## Nothing here changes the match: every order goes to the server and counts when it comes back.
const Net := preload("res://net/net.gd")
const Party := preload("res://rules/party.gd")
const Sim := preload("res://rules/sim.gd")
const Ghost := preload("res://view/ghost.gd")
const Look := preload("res://view/look.gd")
const Bot := preload("res://tests/bot.gd")
const Coop := preload("res://tests/coop.gd")
const COLORS: Array[Color] = [Color("#ffb14a"), Color("#7dff9a"), Color("#ff86d8"), Color("#8db4ff")]
const AWAY := 20.0                       ## seconds without a connection until the others go on without a hero
const FAR := 3.0                         ## seconds behind: only catching up, nothing to be seen or heard
const OWN: Array[String] = ["slash", "slash3", "guard", "dash", "dodge", "shot", "shot_full", "whirl", "rain", "snare"]     ## shown at once, not when it comes back

var app
var net := Net.new()
var party: Party
var ghost := Ghost.new()
var names: Array[String] = []
var robot := 0.0                         ## tests: plays by itself for so many seconds
var leaving := false
var _played := 0                         ## ticks of the match that are in `party`
var _broken := false
var _repairs := 0
var _province := -1                      ## what the picture shows
var _acc := 0.0
var _last: Array = []                    ## the order sent last
var _since := 0                          ## own ticks since then
var _flags := 0                          ## pressed since then
var _aim := Vector2.ZERO
var _off: PackedFloat32Array = []
var _said := 0.0
var _again := false                      ## a wish came back: draw the open page again
var _rest_page := false
var _told := false
var _over := 0.0
var _time := 0.0
var _bot := Bot.new()
var _worst := 0.0


func join(id: String) -> void:
	net.process_priority = -10
	net.on_init = _begin
	net.on_input = _input_came
	net.on_tick = _tick
	net.on_hash = func() -> String: return str(party.state_hash()) if net.ticks == _played and net.behind() < 10.0 else ""
	net.changed.connect(_changed)
	net.finished.connect(func(_r: Variant) -> void: _changed())
	add_child(net)
	app.menu.show_wait("JOINING THE MATCH", "", net.back_to_hub)
	net.join(id)


## also after a lost connection: then the match is still here and only the missing turns are played
func _begin(st: Dictionary) -> int:
	if party == null or _broken or party.heroes.size() != st.players.size():
		var classes: Array = []
		names.clear()
		for p: Dictionary in st.players:
			classes.append(Sim.YUMI if p.pick is Dictionary and str(p.pick.get("hero", "")) == "archer" else Sim.SAMURAI)
			var n := str(p.get("name", "")).strip_edges().left(14)
			names.append(n if n != "" else "PLAYER %d" % (classes.size()))
		var length := str(st.options.get("length", "5"))
		party = Party.new()
		party.mine = clampi(net.you, 0, classes.size() - 1)
		party.begin(absi(int(st.seed)) % 1000000, classes, int(length) if length in ["3", "5", "10", "0"] else 5, str(st.options.get("level", "normal")))
		_played = 0
		_province = -1
		_broken = false
		_off.resize(classes.size())
		_off.fill(0.0)
		app.sim = party
	_last = []
	return maxi(1, roundi(st.turnMs / 1000.0 / Sim.DT))


func far() -> bool:
	return net.behind() > FAR


## the picture follows the match
func live() -> bool:
	return party != null and net.state == "running" and not far() and not leaving


func watching() -> bool:
	return net.you < 0


func _input_came(slot: int, d: Variant) -> void:
	if net.ticks < _played:
		return
	party.input(slot, d)
	if slot == net.you and d is Array and not d.is_empty():
		if d.size() == 8 and d[0] is int:
			ghost.came_back(d[0], party.ticks)
		elif d[0] is String:
			_again = true


func _tick() -> void:
	if net.ticks < _played:
		return
	party.step_all()
	_played += 1
	if robot > 0.0 and _played % 600 == 0:
		print("MP slot %d tick %d hash %d" % [net.you, _played, party.state_hash()])
	if not far():
		var hits := 0
		for i in party.events.size():
			var e: Array = party.events[i]
			var s: int = party.who[i]
			if s == net.you and OWN.has(e[0]):
				continue
			if e[0] == "hit":
				hits += 1
			_show(e, s, hits > 2)


## one event of the rules in picture and sound. `s`: the hero it belongs to, -1 = nobody
func _show(e: Array, s: int, quiet := false) -> void:
	var own := s == party.mine or s < 0
	if not own and (e[0] in ["take", "loot", "learn", "equip"]):
		return
	var a := ghost.shown
	var far_ := absf(e[1] - a.x) > 18.0 or absf(e[2] - a.y) > 14.0
	if far_ and e[0] != "lit":
		return
	app.world.event_of(e, s if s >= 0 else party.mine, own)
	if own or e[0] != "level":
		app.hud.event(e, own)
	if not quiet:
		app.snd.play(str(e[0]), 0.7 if own else 0.3)


# ---------------------------------------------------------------- what this player does

func wish(k: String, v: Variant) -> void:
	if live():
		net.input(["do", k, v])


func _order() -> Sim.Order:
	if robot > 0.0:
		var o := Coop.wish(_bot, party, net.you)
		if o.learn != "" and ghost._now % 30 == 0:
			wish("learn", o.learn)
		if ghost._now % 600 == 0:
			wish("best", true)
		if party.lit and party.rest > 60 and not party.ready[net.you] and ghost._now % 30 == 0:
			net.input(["ready"])
		return o
	return app.controls.order() if app.playing() else Sim.Order.new()


## one own tick: ask the controls, show it at once, send it when it is new
func _press() -> void:
	party.h = ghost.shown                    # the controls aim from where the hero is seen
	var o := _order()
	var stamp := ghost.press(_rounded(o))
	for e: Array in ghost.events:
		if OWN.has(e[0]):
			_show(e, net.you)
	party.h = party.heroes[party.mine]
	_since += 1
	var d := Party.pack(o, stamp)
	if int(d[1]) & 62 != 0:                  # a press that is over before the next message goes out must not be lost
		_flags |= int(d[1]) & 63
		_aim = Vector2(d[4], d[5])
	elif int(d[1]) & 1 != 0:
		_flags |= 1
	if _flags & 62 != 0:
		d[1] = int(d[1]) | _flags
		d[4] = int(_aim.x)
		d[5] = int(_aim.y)
	else:
		d[1] = int(d[1]) | _flags
	var idle: bool = d[1] == 0 and d[2] == 0 and d[3] == 0
	if _since >= 3 and (d.slice(1) != _last or _since > (240 if idle else 50)):
		if net.input(d):
			_last = d.slice(1)
			_since = 0
			_flags = 0


## the rules get rounded numbers, so the copy ahead gets the same
func _rounded(o: Sim.Order) -> Sim.Order:
	o.mx = roundi(clampf(o.mx, -1.0, 1.0) * 100.0) / 100.0
	o.my = roundi(clampf(o.my, -1.0, 1.0) * 100.0) / 100.0
	return o


# ---------------------------------------------------------------- every frame, called by the app

func step(dt: float) -> void:
	_time += dt
	if robot > 0.0 and _time > robot:
		_finish_robot()
		return
	if net.st.is_empty():
		return
	var t := Time.get_ticks_usec()
	if live() and not watching() and party.started == _province:
		_acc = minf(_acc + dt, 0.1)
		while _acc >= Sim.DT:
			_acc -= Sim.DT
			_press()
	var was := party.ticks
	net.pump(dt)
	if party.started != _province and not far():
		_province = party.started
		party.h = party.heroes[party.mine]
		ghost.jump(party, party.h)
		app.province()
		_rest_page = false
	elif party.ticks != was:
		ghost.correct(party, party.heroes[party.mine], party.ticks)
	ghost.frame(dt)
	if _province >= 0:
		party.h = ghost.shown
		app.world.update(dt)
		party.h = party.heroes[party.mine]
	_worst = maxf(_worst * 0.995, (Time.get_ticks_usec() - t) / 1000.0)
	app.hud.step_ms = lerpf(app.hud.step_ms, (Time.get_ticks_usec() - t) / 1000.0, 0.05)
	_care(dt)
	_pages(dt)


## who is gone steps out, who is back comes in again
func _care(dt: float) -> void:
	if watching() or net.state != "running" or leaving or party.over or far():
		return
	_said += dt
	for s in _off.size():
		_off[s] = 0.0 if s == net.you or net.online[s] else _off[s] + dt
	if _said < 2.0:
		return
	if not party.heroes[net.you].here and not party.left[net.you]:
		_said = 0.0
		net.input(["here"])
	elif net.online.find(true) == net.you:       # the first one who is there says it for all
		for s in _off.size():
			if _off[s] > AWAY and party.heroes[s].here:
				_said = 0.0
				net.input(["gone", s])
				return


func _pages(dt: float) -> void:
	if party.over or (net.state == "ended" and net.behind() <= 0.0):
		if not _told:
			_told = true
			net.end(result())
		_over += dt
		if _over > 0.4 and app.menu.page != "result" and not leaving:
			_show_result()
		return
	if party.lit and party.rest > 110 and not _rest_page and party.depth != party.goal and robot <= 0.0:
		_rest_page = true
		app.show_rest()
	if _again:
		_again = false
		app.page_again()


func ready() -> void:
	net.input(["ready"])


func leave() -> void:
	if leaving:
		return
	var alone := true
	for s in party.heroes.size():
		if s != net.you and net.online[s] and not party.left[s]:
			alone = false
	leaving = true
	if net.state == "running" and not watching():
		net.input(["leave"])
		if alone and not party.over:
			net.end(result())
	_show_result()


# ---------------------------------------------------------------- pages

func _changed() -> void:
	var page: String = app.menu.page
	if net.desync and not _broken and _repairs < 3 and not leaving:
		_broken = true                       # read the match again from its first order
		_repairs += 1
		print("MP slot %d reads the match again" % net.you)
		net.join.call_deferred(net._mid)
		return
	if leaving or page == "result":
		return
	match net.state:
		"waiting":
			var missing: Array[String] = []
			for s in names.size():
				if not net.online[s]:
					missing.append(names[s])
			app.menu.show_wait("WAITING FOR %s" % ", ".join(missing).to_upper() if not missing.is_empty() else "THE MATCH BEGINS", "It starts as soon as everybody has the game open.", net.back_to_hub)
		"running":
			if page == "wait":
				app.menu.close()
		"lost":
			app.menu.show_wait("SERVER IS UPDATING" if net.updating else "CONNECTION LOST", "The match continues in a moment." if net.updating else "Connecting again. Your friends go on.", net.back_to_hub)
		"failed":
			app.menu.show_wait("NO MATCH", net.message, net.back_to_hub)
		"ended":
			if page == "wait":
				app.menu.close()


func result() -> Dictionary:
	return {"won": party.won, "province": party.depth, "cleared": _cleared(), "felled": party.felled, "tries": party.tries, "seconds": party.ticks / 60,
		"heroes": party.heroes.map(func(a: Sim.Hero) -> Array: return [a.cls, a.level, a.kills])}


func _cleared() -> int:
	return party.depth if party.lit else party.depth - 1


func _show_result() -> void:
	var rows: Array = [["Lanterns lit", "%d%s" % [_cleared(), " of %d" % party.goal if party.goal > 0 else ""]], ["Time", "%d:%02d" % [party.ticks / 3600, party.ticks / 60 % 60]]]
	if party.tries > 0:
		rows.append(["Provinces lost to the dark", str(party.tries)])
	for a in party.heroes:
		rows.append(["%s, %s, level %d" % [names[a.slot], "samurai" if a.cls == Sim.SAMURAI else "archer", a.level], "%d cut down" % a.kills])
	app._close()
	app.menu.show_result("THE LAND HAS ITS COLOUR BACK" if party.won else "THE JOURNEY ENDS", rows, net.back_to_hub)


func pause() -> void:
	var others := 0
	for s in party.heroes.size():
		others += 1 if s != net.you and party.heroes[s].here else 0
	app.menu.show_leave("The game goes on while this page is open. %s" % ("Your friends play on without you." if others > 0 else "You are the last one: the match ends."), leave)


## one line over the picture: somebody is missing, or the own hero lies on the ground
func note() -> Array:
	var a := party.heroes[party.mine]
	if a.dead and party.standing() > 0:
		return ["YOU ARE DOWN", "A friend who stands beside you for 3 seconds helps you up."]
	if party.fallen > 0:
		return ["THE DARK TAKES YOU ALL", "The province begins again. A fifth of the gold is gone."]
	if watching():
		return ["", "You are watching"]
	return []


# ---------------------------------------------------------------- tests

func _finish_robot() -> void:
	if leaving:
		return
	leaving = true
	if party == null:
		print("FAIL no match")
		get_tree().quit(1)
		return
	print("COOP slot %d: province %d, lanterns %d, tries %d, felled %d, level %d, frame %.1f ms (at most %.1f), own hero put right by %.2f m, desync %s, repairs %d" % [net.you, party.depth, _cleared(), party.tries, party.felled, party.heroes[party.mine].level, app.hud.step_ms, _worst, sqrt(ghost.err_x * ghost.err_x + ghost.err_y * ghost.err_y), net.desync, _repairs])
	get_tree().quit(1 if net.desync or _repairs > 0 else 0)
