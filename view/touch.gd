extends Control
## On-screen controls for phones and tablets.
## Left half: a stick that appears under the thumb. Right: ATTACK, DODGE, the three class buttons and TEA.
## Top right: BAG and pause. The rules never see touches: Controls turns them into orders.
const Look := preload("res://view/look.gd")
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
const NAMES := [{"alt": "Block", "skill1": "Dash", "skill2": "Whirl"}, {"alt": "Volley", "skill1": "Rain", "skill2": "Snare"}]
const SLOTS := {"alt": 1, "skill1": 2, "skill2": 3, "dodge": 4}   ## as the skill bar counts them, for the wait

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
	var o := _stick_o if _stick_on else REST_STICK
	var k := o + (_stick_p - _stick_o).limit_length(R_STICK) if _stick_on else REST_STICK
	var lit := 1.0 if _stick_on else 0.6
	draw_circle(o, R_STICK, Color(Look.BG1, 0.34), true, -1.0, true)
	draw_texture_rect(Look.art("slot_round"), Rect2(o - Vector2(R_STICK, R_STICK) * 1.06, Vector2(R_STICK, R_STICK) * 2.12), false, Color(1, 1, 1, 0.75 * lit))
	Look.disc(self, k, 62.0, Look.art("orb_empty"), Color(1.6, 1.4, 1.2, lit))
	draw_texture_rect(Look.art("slot_round"), Rect2(k - Vector2(70, 70), Vector2(140, 140)), false, Color(1, 1, 1, lit))
	var left := {"alt": sim.h.cd_alt, "skill1": sim.h.cd_skill1, "skill2": sim.h.cd_skill2, "dodge": sim.h.cd_dodge}
	for n: String in BUTTONS:
		if n == "trade" and not sim.at_trader():
			continue
		var at: Vector2 = BUTTONS[n][0]
		var r: float = BUTTONS[n][1]
		var on := held.has(n)
		var wait := Look.wait_part("%d/%d" % [sim.h.cls, SLOTS[n]], left[n]) if SLOTS.has(n) else 0.0
		var picture := "a_" + str({"alt": "block" if sim.h.cls == 0 else "volley", "skill1": "dash" if sim.h.cls == 0 else "rain", "skill2": "whirl" if sim.h.cls == 0 else "snare", "attack": "attack_sam" if sim.h.cls == 0 else "attack_yum"}.get(n, n))
		draw_circle(at + Vector2(0, 5), r, Color(0, 0, 0, 0.4), true, -1.0, true)
		if on:                                 # a held button glows round the thumb that covers it
			draw_circle(at, r + 18.0, Color(1.0, 0.66, 0.2, 0.28), true, -1.0, true)
			draw_arc(at, r + 10.0, 0.0, TAU, 64, Color(1.0, 0.85, 0.5, 0.95), 7.0, true)
		if n == "pause":
			Look.disc(self, at, r - 6.0, Look.art("orb_empty"), Color(1.3, 1.2, 1.1))
		else:
			Look.round_icon(self, at, r - 7.0, picture, 0.65 if wait > 0.0 else (1.25 if on else 1.0))
		Look.sweep(self, at, r - 8.0, wait)
		var tint := Color(1.6, 1.4, 1.0) if on else Color.WHITE
		draw_texture_rect(Look.art("slot_round"), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, tint)
		var label: String = NAMES[sim.h.cls].get(n, n.capitalize())
		if n == "tea":
			label = "Tea %d" % sim.h.teas
		if n == "skills" and sim.points() > 0:
			label = "Skill %d" % sim.points()
			draw_arc(at, r + 6.0, 0.0, TAU, 48, Look.GOLD, 5.0, true)
		if n == "pause":
			for x in [-17.0, 5.0]:
				draw_rect(Rect2(at + Vector2(x, -20), Vector2(12, 40)), Look.TEXT)
		else:
			var size_ := 36 if n == "attack" else 30
			var w := Look.font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x + 26.0
			Look.frame(self, Rect2(at.x - w * 0.5, at.y + r - 4.0 - size_ * 0.95, w, size_ * 1.3), "plate")   # dark under the name: the rim is bright
			Look.text(self, at + Vector2(0, r - 4.0), label, size_, Color(Look.TEXT, 0.6 if wait > 0.0 else 1.0), 1)
		if wait > 0.0 and r > 70.0:
			Look.heading(self, at + Vector2(0, 14), "%.1f" % left[n], 40, Look.TEXT)
