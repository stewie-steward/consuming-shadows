extends "res://rules/sim.gd"
## The own hero, a moment ahead of the match: it runs the orders that are on their way to the server on a copy,
## with the same walls and the same rules for walking, dodging and striking. It never touches a creature.
const Sim := preload("res://rules/sim.gd")
const MOST := 45                         ## ticks it may be ahead

var err_x := 0.0                         ## the picture is pulled gently to the right place
var err_y := 0.0
var shown := Hero.new()                  ## for the picture
var _orders: Array[Order] = []           ## one per own tick
var _first := 0                          ## number of the first of them
var _now := 0                            ## own ticks so far
var _offset := 0                         ## own tick minus tick of the match, known from the orders that came back
var _known := false


func _hit(_m: Mob, _amount: float, _dx: float, _dy: float, _stun: float) -> void:
	pass


func _damage(_base: float) -> float:
	return 0.0


func _arrow(_dx: float, _dy: float, _base: float, _pierce: bool) -> void:
	pass


func _zone(_z: Array) -> void:
	pass


static func take(to: Hero, a: Hero) -> void:
	for k: String in ["slot", "cls", "x", "y", "fx", "fy", "hp", "max_hp", "moving", "level", "ranks", "gear", "teas", "gold", "xp", "bag", "shop", "kills", "here", "help",
		"thorn_time", "cd_attack", "cd_alt", "cd_skill1", "cd_skill2", "cd_dodge", "cd_tea", "combo", "combo_time", "charge", "drawn", "parry", "safe", "dash", "dash_x", "dash_y", "dash_cut", "whirl", "arrows_loosed", "dead"]:
		to.set(k, a.get(k))


## a province begins, or the hero was put somewhere else
func jump(p: Sim, a: Hero) -> void:
	map = p.map
	mobs = p.mobs
	depth = p.depth
	h.goto_cell = -1
	take(h, a)
	take(shown, a)
	err_x = 0.0
	err_y = 0.0
	_orders.clear()
	_first = _now
	_known = false


## one own tick: what the player holds now counts at once in the picture. Returns its number
func press(o: Order) -> int:
	_now += 1
	_orders.append(o)
	if _orders.size() > 240:
		_orders = _orders.slice(120)
		_first += 120
	events.clear()
	if not h.dead and h.here:
		_clocks()
		_hero(o)
	return _now


## an order came back: it counts from the next tick of the match on
func came_back(stamp: int, ticks: int) -> void:
	_offset = stamp - ticks - 1
	_known = true


## the match has moved on: start again from what is certain and play what is still on its way
func correct(p: Sim, a: Hero, ticks: int) -> void:
	mobs = p.mobs
	var ox := h.x + err_x
	var oy := h.y + err_y
	take(h, a)
	if _known and not a.dead and a.here:
		var from := maxi(ticks + _offset - _first, _orders.size() - MOST)
		for i in range(maxi(0, from), _orders.size()):
			_clocks()
			_hero(_orders[i])
		events.clear()
	err_x = ox - h.x
	err_y = oy - h.y
	if err_x * err_x + err_y * err_y > 9.0:
		err_x = 0.0
		err_y = 0.0


func frame(dt: float) -> void:
	var k := exp(-dt * 11.0)
	err_x *= k
	err_y *= k
	take(shown, h)
	shown.x += err_x
	shown.y += err_y
