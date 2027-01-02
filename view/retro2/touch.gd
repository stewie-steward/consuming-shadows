extends Control
## On-screen controls for phones and tablets.
## Left half: a stick that appears under the thumb. Right: ATTACK, DODGE, the three class buttons and TEA.
## Top right: BAG and pause. The rules never see touches: Controls turns them into orders.
const Look := preload("res://view/retro2/look.gd")
const Sim := preload("res://rules/sim.gd")
const R_STICK := 140.0
const REST_STICK := Vector2(270, 830)
## name -> [place, radius]
const BUTTONS := {
	"attack": [Vector2(1735, 885), 130.0],
	"dodge": [Vector2(1490, 960), 82.0],
	"alt": [Vector2(1500, 765), 82.0],
	"skill1": [Vector2(1635, 645), 82.0],
	"skill2": [Vector2(1825, 650), 82.0],
	"tea": [Vector2(1305, 990), 62.0],
	"bag": [Vector2(1715, 140), 64.0],
	"pause": [Vector2(1852, 140), 64.0],
	"skills": [Vector2(1578, 140), 64.0],
	"trade": [Vector2(1305, 830), 76.0],
}
const NAMES := [{"alt": "BLOCK", "skill1": "DASH", "skill2": "WHIRL"}, {"alt": "VOLLEY", "skill1": "RAIN", "skill2": "SNARE"}]

var app
var enabled := false                     ## the first touch turns it on, a key or a gamepad button off
var forced := false                      ## ?touch in the address or --touch: stays on
var axis := Vector2.ZERO                 ## stick, -1 to 1, y down like the map
var held := {}                           ## button name -> finger
var tapped := {}                         ## pressed since the rules last looked
var _stick_on := false                   ## iOS finger ids can wrap to negative numbers: no id means "none"
var _stick_i := 0
var _stick_o := Vector2.ZERO
var _stick_p := Vector2.ZERO


func _ready() -> void:
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func live() -> bool:
	return enabled and app.playing()


func down(name_: String) -> bool:
	return held.has(name_) or tapped.has(name_)


func _input(e: InputEvent) -> void:
	if (e is InputEventKey or e is InputEventJoypadButton) and e.pressed and not forced:
		enabled = false
		release()
	elif e is InputEventScreenTouch:
		if e.pressed:
			enabled = true
			if live():
				_down(e.index, e.position)
		else:
			_up(e.index)
	elif e is InputEventScreenDrag and live() and _stick_on and e.index == _stick_i:
		_stick_p = e.position
		var d := _stick_p - _stick_o
		if d.length() > R_STICK:
			_stick_o = _stick_p - d.normalized() * R_STICK
		_refresh()


func _down(i: int, p: Vector2) -> void:
	var best := ""
	var near := 1.25
	for n: String in BUTTONS:
		if n == "trade" and not app.sim.at_trader():
			continue
		var d: float = p.distance_to(BUTTONS[n][0]) / float(BUTTONS[n][1])
		if d < near:
			near = d
			best = n
	if best == "pause":
		app.pause()
	elif best == "bag":
		app.show_bag()
	elif best == "skills":
		app.show_skills()
	elif best == "trade":
		app.trade()
	elif best != "":
		held[best] = i
		tapped[best] = true
	elif p.x < 960.0:                    # the newest thumb takes the stick, so a lost release cannot block it
		_stick_on = true
		_stick_i = i
		_stick_o = p
		_stick_p = p
		_refresh()


func _up(i: int) -> void:
	if _stick_on and i == _stick_i:
		_stick_on = false
	for n: String in held.keys():
		if held[n] == i:
			held.erase(n)
	_refresh()


func release() -> void:
	_stick_on = false
	held.clear()
	tapped.clear()
	_refresh()


func _refresh() -> void:
	axis = Vector2.ZERO
	if _stick_on:
		axis = ((_stick_p - _stick_o) / R_STICK).limit_length(1.0)
		if axis.length() < 0.12:
			axis = Vector2.ZERO


func _process(_dt: float) -> void:
	visible = live()
	if not visible and (_stick_on or not held.is_empty()):
		release()
	if visible:
		queue_redraw()


func _draw() -> void:
	if app.sim == null:
		return
	var sim: Sim = app.sim
	var base := Color(Look.BG2, 0.38)
	var o := _stick_o if _stick_on else REST_STICK
	var k := o + (_stick_p - _stick_o).limit_length(R_STICK) if _stick_on else REST_STICK
	draw_circle(o, R_STICK, base, true, -1.0, true)
	draw_arc(o, R_STICK, 0.0, TAU, 64, Color(Look.ACCENT, 0.55 if _stick_on else 0.28), 4.0, true)
	draw_circle(k, 54.0, Color(Look.ACCENT, 0.55 if _stick_on else 0.22), true, -1.0, true)
	var waits := {"attack": 0.0, "dodge": sim.h.cd_dodge / 0.9, "alt": sim.h.cd_alt / (1.4 if sim.h.cls == 0 else 3.0), "skill1": sim.h.cd_skill1 / (4.0 if sim.h.cls == 0 else 6.0), "skill2": sim.h.cd_skill2 / (7.0 if sim.h.cls == 0 else 8.0), "tea": 0.0}
	for n: String in BUTTONS:
		if n == "trade" and not sim.at_trader():
			continue
		var at: Vector2 = BUTTONS[n][0]
		var r: float = BUTTONS[n][1]
		var col := Look.GOLD if n == "attack" else (Look.OK if n == "dodge" or n == "tea" else Look.ACCENT)
		var on := held.has(n)
		draw_circle(at, r, Color(Look.BG2, 0.6 if on else 0.4), true, -1.0, true)
		draw_arc(at, r, 0.0, TAU, 48, Color(col, 0.95 if on else 0.55), 4.0, true)
		var wait: float = clampf(waits.get(n, 0.0), 0.0, 1.0)
		if wait > 0.0:
			draw_arc(at, r - 9.0, -PI / 2, -PI / 2 + TAU * wait, 40, Color(Look.MUTED, 0.8), 10.0, true)
		var label: String = NAMES[sim.h.cls].get(n, n.to_upper())
		var picture := "a_" + str({"alt": "block" if sim.h.cls == 0 else "volley", "skill1": "dash" if sim.h.cls == 0 else "rain", "skill2": "whirl" if sim.h.cls == 0 else "snare", "attack": "attack_sam" if sim.h.cls == 0 else "attack_yum"}.get(n, n))
		if n != "pause":
			Look.round_icon(self, at, r - 12.0, picture, 0.35 if wait > 0.0 else (1.0 if on else 0.85))
		if n == "tea":
			label = "TEA %d" % sim.h.teas
		if n == "skills" and sim.points() > 0:
			label = "SKILL %d" % sim.points()
			draw_arc(at, r + 7.0, 0.0, TAU, 48, Look.GOLD, 5.0, true)
		if n == "pause":
			draw_rect(Rect2(at + Vector2(-14, -18), Vector2(10, 36)), Color(Look.TEXT, 0.85))
			draw_rect(Rect2(at + Vector2(4, -18), Vector2(10, 36)), Color(Look.TEXT, 0.85))
		else:
			Look.text(self, at + Vector2(0, r - 8.0), label, 30 if n == "attack" else 22, Color(Look.TEXT, 0.5 if wait > 0.0 else 1.0), 1)
