extends RefCounted
## Animated figures: pre-rendered frames shown on the Sprite3D that held the still picture.
## Only reads the rules; which way a creature looks and where it is in a swing is worked out here, for the picture.
## frames.json holds per clip either 8 directions, 5 (the other three are mirrored) or 1 (mirrored for the left half).
const Sim := preload("res://rules/sim.gd")
const FRAMES := "res://art/anim/frames.json"
const SCALE := 0.74            ## standing figure against the height of the old still picture
const SCALES := {"sam": 0.76, "husk": 0.7}
const STRIKE := 0.4            ## seconds a creature follows through after its wind-up
const CUT := 0.22              ## seconds a hero's cut is on screen (painted.gd holds the same number)
const STRIDE := 1.5            ## metres in one walk cycle of a figure two metres tall
const FALL := 0.6              ## seconds a death takes
const LIE := 0.9               ## seconds the body stays
const SINK := 0.6              ## seconds it takes to sink into the ground

class State:
	var name := ""
	var x := 0.0
	var y := 0.0
	var t := 0.0
	var walk := 0.0
	var go := 0.0
	var wind := 0.0
	var strike := 0.0
	var dir := -1
	var tall := 2.0
	var died := -1.0
	var sprite: Sprite3D              ## what shows this creature, and what it shows: nothing is written twice
	var shown := -1
	var size := 0.0
	var count := {}                   ## frames in each of its clips

class Corpse:
	var sprite: Sprite3D
	var name := ""
	var dir := 4
	var tall := 2.0
	var age := 0.0

var _data: Dictionary
var _tex := {}                 ## figure name -> atlas, loaded when a level needs it
var _seen := {}                ## creature id or hero sprite -> State
var _corpses: Array[Corpse] = []
var _spare: Array[Sprite3D] = []      ## sprites of sunken bodies, for the next ones
var _struck := Vector2(-99, -99)
var _struck_until := 0.0


func _init() -> void:
	_data = JSON.parse_string(FileAccess.get_file_as_string(FRAMES))


func has(name_: String) -> bool:
	return _data.has(name_)


## loads a figure's picture now, so that it does not stall the game when it first shows
func use(name_: String) -> void:
	if _data.has(name_) and not _tex.has(name_):
		_tex[name_] = load("res://art/anim/%s.webp" % name_)


## back to a still picture (a pooled sprite changes what it shows)
static func still(s: Sprite3D) -> void:
	if not s.region_enabled:
		return
	s.remove_meta("who")
	for part: Sprite3D in [s, s.get_child(0)]:
		part.region_enabled = false
		var m: ShaderMaterial = part.material_override
		m.set_shader_parameter("frame", Vector4(0, 0, 1, 1))
		m.set_shader_parameter("closer", 0.0)


## a new level: nothing remembered, and only the pictures it asks for again stay loaded
func forget() -> void:
	_seen.clear()
	_tex.clear()
	for c in _corpses:
		c.sprite.queue_free()
	_corpses.clear()
	for s in _spare:
		s.queue_free()
	_spare.clear()


## eight directions, 0 = up the screen, clockwise; stays until the turn is clearly past the border
func _dir(state: State, x: float, y: float) -> int:
	if absf(x) + absf(y) > 0.001:
		var at := atan2(x, -y) / (PI / 4.0)
		if state.dir < 0 or absf(wrapf(at - float(state.dir), -4.0, 4.0)) > 0.65:
			state.dir = posmod(roundi(at), 8)
	return state.dir if state.dir >= 0 else 4


func _frames(name_: String, clip: String) -> int:
	return (_data[name_].clips[clip][0] as Array).size()


## puts one frame on the sprite and on its shadow (its first child)
func _put(s: Sprite3D, name_: String, clip: String, dir: int, frame: int, tall: float) -> void:
	var dirs: Array = _data[name_].clips[clip]
	var flip := false
	var d := dir
	if dirs.size() == 1:
		flip = dir > 4
		d = 0
	elif dir >= dirs.size():
		flip = true
		d = 8 - dir
	var list: Array = dirs[d]
	var f: Array = list[clampi(frame, 0, list.size() - 1)]
	use(name_)
	var atlas: Texture2D = _tex[name_]
	# frames change about ten times a second: do not touch the sprite on the draws in between
	var key := Vector4(f[0], f[1], tall, 1.0 if flip else 0.0)
	if s.region_enabled and s.texture == atlas and s.get_meta("frame", Vector4.ZERO) == key:
		return
	s.set_meta("frame", key)
	var size := tall * float(SCALES.get(name_, SCALE)) / float(_data[name_].ref)
	var whole := atlas.get_size()
	var uv := Vector4(f[0] / whole.x, f[1] / whole.y, f[2] / whole.x, f[3] / whole.y)
	# the part below the foot point (a forward foot, a low blade) must not sink into the ground
	var closer := minf(maxf(0.0, float(f[3]) - float(f[5])) * size * 0.72 + 0.05, 1.6)
	var left := float(f[2]) - float(f[4]) if flip else float(f[4])
	# a material value costs to write: the picture and the side it faces seldom change
	var other := not s.region_enabled or s.texture != atlas
	var turned := other or s.flip_h != flip
	var cast: Sprite3D = s.get_child(0)
	for part: Sprite3D in ([s, cast] if cast.visible else [s]):
		var m: ShaderMaterial = part.material_override
		if other:
			part.texture = atlas
			part.region_enabled = true
			m.set_shader_parameter("tex", atlas)
		part.region_rect = Rect2(f[0], f[1], f[2], f[3])
		part.flip_h = flip
		part.pixel_size = size
		part.offset = Vector2(-left, float(f[5]) - float(f[3]))
		m.set_shader_parameter("frame", uv)
		m.set_shader_parameter("closer", closer)
	if turned:
		(s.material_override as ShaderMaterial).set_shader_parameter("mirrored", -1.0 if flip else 1.0)


## a hero was hurt at this place
func struck(x: float, y: float, time: float) -> void:
	_struck = Vector2(x, y)
	_struck_until = time + 0.16


## a hero: cut is the time left of the swing on screen, time the picture's clock
func hero(s: Sprite3D, name_: String, a, cut: float, time: float, tall: float) -> void:
	var state: State = _seen.get(s.get_instance_id())
	if state == null:
		state = State.new()
		_seen[s.get_instance_id()] = state
	var dir := _dir(state, a.fx, a.fy)
	var bow := name_ == "yum"
	var clip := "idle"
	var frame := int(time * 5.0) % _frames(name_, "idle")
	if a.dead:
		if state.died < 0.0:
			state.died = time
		clip = "death"
		frame = int((time - state.died) / FALL * _frames(name_, clip))
	elif a.whirl > 0.0:                 # spinning: every direction in turn, blade out
		clip = "attack"
		frame = 2
		dir = int(time * 24.0) % 8
	elif cut > 0.0:
		clip = "attack"
		var part := 1.0 - cut / CUT
		frame = 3 + int(part * 3.0) if bow else int(part * _frames(name_, clip))
	elif a.drawn:
		clip = "attack"
		frame = 2
	elif a.parry > 0.0:
		clip = "attack"
		frame = 0
	elif time < _struck_until and _struck.distance_to(Vector2(a.x, a.y)) < 0.8:
		clip = "hit"
		frame = 0 if _struck_until - time > 0.08 else 1
	elif a.moving:
		clip = "walk"
		frame = int(time * 11.0) % _frames(name_, clip)
	if not a.dead:
		state.died = -1.0
	_put(s, name_, clip, dir, frame, tall)


## someone who only stands there, facing the camera
func stand(s: Sprite3D, name_: String, time: float, tall: float) -> void:
	_put(s, name_, "idle", 4, int(time * 3.0) % _frames(name_, "idle"), tall)


## a creature: windup is how long its rules wind-up lasts, prey where it is looking when it stands.
## This runs for the whole crowd: typed throughout, and the sprite is only touched for a new picture.
func mob(s: Sprite3D, name_: String, m: Sim.Mob, prey: Vector2, windup: float, time: float, tall: float) -> void:
	var state: State = _seen.get(m.id)
	if state == null:
		state = State.new()
		state.name = name_
		state.x = m.x
		state.y = m.y
		state.t = time
		state.walk = m.id * 2.7
		for clip: String in _data[name_].clips:
			state.count[clip] = _frames(name_, clip)
		_seen[m.id] = state
	var dt := clampf(time - state.t, 0.0, 0.1)
	var dx: float = m.x - state.x
	var dy: float = m.y - state.y
	var step := sqrt(dx * dx + dy * dy)
	var wind: float = m.wind
	var hurt: float = m.hurt
	if state.wind > 0.0 and wind <= 0.0 and m.stun <= 0.0:
		state.strike = STRIKE
	var strike := maxf(0.0, state.strike - dt)
	state.strike = strike
	# the rules step slower than some screens draw: keep walking for a moment between two steps
	var go := 0.12 if step > 0.004 and step < 1.0 else maxf(0.0, state.go - dt)
	state.go = go
	var walk: int = state.count["walk"]
	if step < 1.0:
		state.walk += step / (STRIDE * maxf(0.6, tall * 0.5)) * walk
	var dir: int
	if wind > 0.0 or strike > 0.0 or (go <= 0.0 and m.awake):
		dir = _dir(state, prey.x - m.x, prey.y - m.y)
	elif step > 0.004 and hurt <= 0.0:                       # a knock back does not turn it round
		dir = _dir(state, dx, dy)
	else:
		dir = state.dir if state.dir >= 0 else 4
	var clip := "idle"
	var kind := 0
	var frame := 0
	if wind > 0.0:                        # raise the blade while the rules wind up
		clip = "attack"
		kind = 1
		frame = mini(int((1.0 - wind / windup) * 3.0), 2)
	elif hurt > 0.0:
		clip = "hit"
		kind = 2
		frame = 0 if hurt > 0.06 else 1
	elif strike > 0.0:
		clip = "attack"
		kind = 1
		frame = 3 + int((1.0 - strike / STRIKE) * (int(state.count[clip]) - 3))
	elif go > 0.0:
		clip = "walk"
		kind = 3
		frame = int(state.walk) % walk
	else:
		frame = int(time * 3.5 + m.id) % int(state.count["idle"])
	state.x = m.x
	state.y = m.y
	state.t = time
	state.wind = wind
	state.tall = tall
	var picture := (kind * 8 + dir) * 64 + frame
	# a pooled sprite may have shown another creature since: then its own mark is gone
	if picture == state.shown and state.sprite == s and tall == state.size and int(s.get_meta("who", -1)) == m.id:
		return
	state.shown = picture
	state.sprite = s
	state.size = tall
	s.set_meta("who", m.id)
	_put(s, name_, clip, dir, frame, tall)


## a creature died there: its body falls, lies and sinks. make gives a new figure sprite.
func fall(parent: Node3D, make: Callable, name_: String, x: float, y: float) -> void:
	var best: State = null
	var id = null
	var near := 1.5
	for k in _seen:
		var s: State = _seen[k]
		var d := Vector2(s.x - x, s.y - y).length()
		if s.name == name_ and d < near:
			best = s
			id = k
			near = d
	if best == null or _corpses.size() >= 24:
		return
	_seen.erase(id)
	var c := Corpse.new()
	var fresh := _spare.is_empty()
	c.sprite = make.call() if fresh else _spare.pop_back()
	c.name = name_
	c.dir = maxi(best.dir, 0)
	c.tall = best.tall
	if fresh:
		parent.add_child(c.sprite)
	c.sprite.visible = true
	c.sprite.scale = Vector3.ONE
	c.sprite.position = Vector3(x, 0.0, y)
	_put(c.sprite, name_, "death", c.dir, 0, c.tall)
	_corpses.append(c)


## moves the bodies on
func corpses(dt: float) -> void:
	var i := 0
	while i < _corpses.size():
		var c := _corpses[i]
		c.age += dt
		if c.age > FALL + LIE + SINK:
			c.sprite.visible = false
			_spare.append(c.sprite)
			_corpses.remove_at(i)
			continue
		_put(c.sprite, c.name, "death", c.dir, int(c.age / FALL * _frames(c.name, "death")), c.tall)
		var gone := clampf((c.age - FALL - LIE) / SINK, 0.0, 1.0)
		c.sprite.position.y = -gone * 0.5
		c.sprite.scale = Vector3(1.0, 1.0 - gone * 0.7, 1.0)
		i += 1
