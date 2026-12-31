extends Node
## Keys, mouse, gamepad and touch become one Order for the rules.
const Sim := preload("res://rules/sim.gd")

var app
var touch
var world
var _tap := {}                           ## pressed since the last step, so that a short press is never lost
var _goto := Vector2.ZERO
var _has_goto := false
var _target := 0                         ## the clicked enemy
var _mouse_left := false
var _mouse_at := Vector2(960, 540)       ## taken from the events: right also when the pointer is outside the window


func clear() -> void:
	_tap.clear()
	_has_goto = false
	_target = 0
	_mouse_left = false


func _input(e: InputEvent) -> void:
	if e is InputEventMouse and e.device != InputEvent.DEVICE_ID_EMULATION:
		_mouse_at = e.position


func _unhandled_input(e: InputEvent) -> void:
	if not app.playing() or touch.enabled:
		return
	if e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_mouse_left = e.pressed
			if e.pressed:
				_tap["click"] = true
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			_tap["alt"] = true
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_1:
				_tap["skill1"] = true
			KEY_2:
				_tap["skill2"] = true
			KEY_SPACE:
				_tap["dodge"] = true
			KEY_Q:
				_tap["tea"] = true
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_B:
				_tap["dodge"] = true
			JOY_BUTTON_LEFT_SHOULDER:
				_tap["alt"] = true
			JOY_BUTTON_Y:
				_tap["skill1"] = true
			JOY_BUTTON_RIGHT_SHOULDER:
				_tap["skill2"] = true
			JOY_BUTTON_DPAD_UP:
				_tap["tea"] = true


func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


func order() -> Sim.Order:
	var o := Sim.Order.new()
	var sim: Sim = app.sim
	if touch.enabled:
		o.mx = touch.axis.x
		o.my = touch.axis.y
		o.attack = touch.down("attack")
		o.alt = touch.down("alt")
		o.skill1 = touch.down("skill1")
		o.skill2 = touch.down("skill2")
		o.dodge = touch.down("dodge")
		o.tea = touch.down("tea")
		touch.tapped.clear()
		_has_goto = false
		return o
	var move := Vector2(float(_key(KEY_D) or _key(KEY_RIGHT)) - float(_key(KEY_A) or _key(KEY_LEFT)), float(_key(KEY_S) or _key(KEY_DOWN)) - float(_key(KEY_W) or _key(KEY_UP)))
	var aim := Vector2.ZERO
	var pad_attack := false
	for d in Input.get_connected_joypads():
		var stick := Vector2(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), Input.get_joy_axis(d, JOY_AXIS_LEFT_Y))
		if stick.length() > 0.25:
			move = stick
		var right := Vector2(Input.get_joy_axis(d, JOY_AXIS_RIGHT_X), Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y))
		if right.length() > 0.35:
			aim = right.normalized() * 6.0
		pad_attack = pad_attack or Input.is_joy_button_pressed(d, JOY_BUTTON_X) or Input.get_joy_axis(d, JOY_AXIS_TRIGGER_RIGHT) > 0.4
	o.mx = move.x
	o.my = move.y
	o.attack = pad_attack or _key(KEY_J)
	o.alt = _tap.has("alt")
	o.skill1 = _tap.has("skill1")
	o.skill2 = _tap.has("skill2")
	o.dodge = _tap.has("dodge")
	o.tea = _tap.has("tea")

	# the mouse
	var point: Vector2 = world.ground_at(_mouse_at)
	var to_point := point - Vector2(sim.h.x, sim.h.y)
	var left := _mouse_left or _tap.has("click")
	var shift := _key(KEY_SHIFT)
	if move != Vector2.ZERO:
		_has_goto = false
		_target = 0
	if o.alt or o.skill1 or o.skill2:
		aim = to_point
	if left:
		if shift or move != Vector2.ZERO:
			o.attack = true
			aim = to_point
			_has_goto = false
			_target = 0
		else:
			if _tap.has("click"):
				_target = 0
				var near := 1.1
				for m in sim.mobs:
					var d := Vector2(m.x, m.y).distance_to(point)
					if d < near:
						near = d
						_target = m.id
			if _target == 0:
				_goto = point
				_has_goto = true
	if _target != 0:
		var found: Sim.Mob = null
		for m in sim.mobs:
			if m.id == _target:
				found = m
		if found == null or not _mouse_left and not _tap.has("click"):
			_target = 0
			_has_goto = false
		else:
			var at := Vector2(found.x, found.y)
			var far := at.distance_to(Vector2(sim.h.x, sim.h.y))
			var reach := 1.8 if sim.h.cls == Sim.SAMURAI else 10.0
			if far <= reach and sim.map.sees(sim.h.x, sim.h.y, found.x, found.y):
				o.attack = true
				aim = at - Vector2(sim.h.x, sim.h.y)
				_has_goto = false
			else:
				_goto = at
				_has_goto = true
	if _has_goto:
		o.has_goto = true
		o.gx = _goto.x
		o.gy = _goto.y
		if Vector2(sim.h.x, sim.h.y).distance_to(_goto) < 0.3:
			_has_goto = false
	o.ax = aim.x
	o.ay = aim.y
	_tap.clear()
	return o
