extends RefCounted
## Animated figures: pre-rendered frames in eight directions, shown on the Sprite3D that held the still picture.
## Only reads the rules; which way a creature looks and where it is in a swing is worked out here, for the picture.
const FRAMES := "res://art/anim/frames.json"
const SCALE := {"sam": 0.76, "husk": 0.7}     ## standing figure against the height of the old still picture
const STRIKE := 0.4            ## seconds a creature follows through after its wind-up
const CUT := 0.22              ## seconds a hero's cut is on screen (painted.gd holds the same number)
const STRIDE := 1.5            ## metres in one walk cycle

var _data: Dictionary
var _tex := {}
var _seen := {}                ## creature id or hero sprite -> how it looked last time


func _init() -> void:
	_data = JSON.parse_string(FileAccess.get_file_as_string(FRAMES))
	for n: String in _data:
		_tex[n] = load("res://art/anim/%s.webp" % n)


func has(name_: String) -> bool:
	return _data.has(name_)


## back to a still picture (a pooled sprite changes what it shows)
static func still(s: Sprite3D) -> void:
	if not s.region_enabled:
		return
	for part: Sprite3D in [s, s.get_child(0)]:
		part.region_enabled = false
		var m: ShaderMaterial = part.material_override
		m.set_shader_parameter("frame", Vector4(0, 0, 1, 1))
		m.set_shader_parameter("closer", 0.0)


func forget() -> void:
	_seen.clear()


## eight directions, 0 = up the screen, clockwise; stays until the turn is clearly past the border
func _dir(state: Dictionary, x: float, y: float) -> int:
	if absf(x) + absf(y) > 0.001:
		var at := atan2(x, -y) / (PI / 4.0)
		if not state.has("dir") or absf(wrapf(at - float(state.dir), -4.0, 4.0)) > 0.65:
			state.dir = posmod(roundi(at), 8)
	return int(state.get("dir", 4))


## puts one frame on the sprite and on its shadow (its first child)
func _put(s: Sprite3D, name_: String, clip: String, dir: int, frame: int, tall: float) -> void:
	var list: Array = _data[name_].clips[clip][dir]
	var f: Array = list[clampi(frame, 0, list.size() - 1)]
	# frames change about ten times a second: do not touch the sprite on the draws in between
	if s.region_enabled and s.texture == _tex[name_] and s.region_rect.position == Vector2(f[0], f[1]) and s.get_meta("tall", 0.0) == tall:
		return
	s.set_meta("tall", tall)
	var atlas: Texture2D = _tex[name_]
	var size := tall * float(SCALE.get(name_, 1.0)) / float(_data[name_].ref)
	var whole := atlas.get_size()
	var uv := Vector4(f[0] / whole.x, f[1] / whole.y, f[2] / whole.x, f[3] / whole.y)
	# the part below the foot point (a forward foot, a low blade) must not sink into the ground
	var closer := minf(maxf(0.0, float(f[3]) - float(f[5])) * size * 0.72 + 0.05, 1.6)
	for part: Sprite3D in [s, s.get_child(0)]:
		part.texture = atlas
		part.region_enabled = true
		part.region_rect = Rect2(f[0], f[1], f[2], f[3])
		part.flip_h = false
		part.pixel_size = size
		part.offset = Vector2(-float(f[4]), float(f[5]) - float(f[3]))
		var m: ShaderMaterial = part.material_override
		m.set_shader_parameter("tex", atlas)
		m.set_shader_parameter("frame", uv)
		m.set_shader_parameter("closer", closer)
	(s.material_override as ShaderMaterial).set_shader_parameter("mirrored", 1.0)


## a hero: cut is the time left of the swing on screen, time the picture's clock
func hero(s: Sprite3D, name_: String, a, cut: float, time: float, tall: float) -> void:
	var state: Dictionary = _seen.get_or_add(s.get_instance_id(), {})
	var dir := _dir(state, a.fx, a.fy)
	var clip := "idle"
	var frame := int(time * 5.0) % 6
	if a.dead:
		frame = 0
	elif a.whirl > 0.0:                 # spinning: every direction in turn, blade out
		clip = "attack"
		frame = 2
		dir = int(time * 24.0) % 8
	elif cut > 0.0:
		clip = "attack"
		frame = int((1.0 - cut / CUT) * 8.0)
	elif a.parry > 0.0:
		clip = "attack"
		frame = 0
	elif a.moving:
		clip = "walk"
		frame = int(time * 11.0) % 8
	_put(s, name_, clip, dir, frame, tall)


## a creature: windup is how long its rules wind-up lasts, prey where it is looking when it stands
func mob(s: Sprite3D, name_: String, m, prey: Vector2, windup: float, time: float, tall: float) -> void:
	var state: Dictionary = _seen.get_or_add(m.id, {"x": m.x, "y": m.y, "t": time, "walk": m.id * 2.7, "go": 0.0, "wind": 0.0, "strike": 0.0})
	var dt := clampf(time - float(state.t), 0.0, 0.1)
	var dx: float = m.x - float(state.x)
	var dy: float = m.y - float(state.y)
	var step := Vector2(dx, dy).length()
	if float(state.wind) > 0.0 and m.wind <= 0.0 and m.stun <= 0.0:
		state.strike = STRIKE
	state.strike = maxf(0.0, float(state.strike) - dt)
	# the rules step slower than some screens draw: keep walking for a moment between two steps
	state.go = 0.12 if step > 0.004 and step < 1.0 else maxf(0.0, float(state.go) - dt)
	if step < 1.0:
		state.walk = float(state.walk) + step / STRIDE * 8.0
	var dir: int
	if m.wind > 0.0 or float(state.strike) > 0.0 or (m.awake and float(state.go) <= 0.0):
		dir = _dir(state, prey.x - m.x, prey.y - m.y)
	elif step > 0.004 and m.hurt <= 0.0:                     # a knock back does not turn it round
		dir = _dir(state, dx, dy)
	else:
		dir = _dir(state, 0.0, 0.0)
	var clip := "idle"
	var frame := int(time * 3.5 + m.id) % 4
	if m.wind > 0.0:                      # raise the blade while the rules wind up
		clip = "attack"
		frame = mini(int((1.0 - m.wind / windup) * 3.0), 2)
	elif float(state.strike) > 0.0:
		clip = "attack"
		frame = 3 + int((1.0 - float(state.strike) / STRIKE) * 5.0)
	elif float(state.go) > 0.0:
		clip = "walk"
		frame = int(state.walk) % 8
	state.x = m.x
	state.y = m.y
	state.t = time
	state.wind = m.wind
	_put(s, name_, clip, dir, frame, tall)
