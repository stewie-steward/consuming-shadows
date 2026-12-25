extends "res://view/world.gd"
## The painted theme: cut-out figures and scenery on painted ground, in the light of the hero's lantern.
## It only swaps what is shown; everything about the game stays in the rules.
const NAMES := ["creeper", "husk", "spitter", "brute", "wisp", "crawler", "mother", "stalker", "eclipse"]
const TALL := [1.25, 2.3, 1.75, 3.4, 1.1, 1.3, 3.2, 2.6, 4.8]     ## metres
## ground of every zone: two kinds under open sky and the path, as [picture, light, calming]
const GROUNDS := [
	[["grass", 1.6, 0.4], ["earth", 1.2, 0.15], ["path", 1.15, 0.0]],
	[["earth", 1.15, 0.2], ["grass", 1.5, 0.4], ["path", 1.1, 0.0]],
	[["snow", 0.42, 0.35], ["snow", 0.34, 0.6], ["path", 1.05, 0.0]],
	[["ash", 0.8, 0.3], ["earth", 0.9, 0.2], ["path", 0.95, 0.0]],
	[["marsh", 1.5, 0.2], ["marsh", 1.2, 0.55], ["earth", 1.0, 0.3]],
	[["void", 1.15, 0.2], ["void", 0.9, 0.5], ["void", 1.4, 0.0]],
]
## what stands around: three kinds of tall things, then the low one
const PROPS := [
	["bamboo", "pine", "maple", "rock"],
	["bamboo", "bamboo", "bamboo", "rock"],
	["snowpine", "snowpine", "deadtree", "snowrock"],
	["deadtree", "ruin", "deadtree", "rock"],
	["reeds", "deadtree", "reeds", "rock"],
	["crystal", "pillar", "crystal", "crystal"],
]
## what stands inside a room, and how tall
const BLOCKS := [["rock", 2.0], ["rock", 2.0], ["snowrock", 2.2], ["ruin", 3.3], ["deadtree", 2.8], ["pillar", 3.0]]
const HERO_TALL := 2.5
const POOL := 160

## ground and scenery share the light around the hero and the drained colour
const LIGHT := """
uniform vec3 hero;
uniform float colour = 0.0;
varying vec3 at;
vec3 lit(vec3 c) {
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 grey = vec3(g * 0.88, g * 0.94, g * 1.12);
	float near = smoothstep(9.0, 1.0, distance(at.xz, hero.xz));
	vec3 v = mix(grey, c, clamp(0.2 + 0.65 * near + colour, 0.0, 1.0));
	return v * (vec3(0.55, 0.62, 0.9) + near * vec3(1.45, 0.95, 0.4) + colour * 0.35);
}
"""
const GROUND := """shader_type spatial;
render_mode unshaded;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float gain = 1.0;
uniform float soft = 0.0;           // calms a busy picture
""" + LIGHT + """
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() { ALBEDO = lit(mix(texture(tex, at.xz / 8.0).rgb, textureLod(tex, at.xz / 8.0, 7.0).rgb, soft) * gain * COLOR.rgb); }
"""
const CARD := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
""" + LIGHT + """
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float side = sign(dot(MODEL_MATRIX[0].xyz, vec3(1.0, 0.0, 0.0)));
	at = origin;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(INV_VIEW_MATRIX[0].xyz * sx * side, 0.0), vec4(INV_VIEW_MATRIX[1].xyz * sy, 0.0), vec4(INV_VIEW_MATRIX[2].xyz, 0.0), vec4(origin, 1.0));
}
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5) discard;
	ALBEDO = lit(c.rgb);
}
"""

var _info: Dictionary
var _tex := {}
var _ground_mats: Array[ShaderMaterial] = []
var _card_mats: Array[ShaderMaterial] = []
var _scenery: Array[Node] = []
var _figure: Sprite3D
var _pool: Array[Sprite3D] = []
var _shadows: MultiMeshInstance3D
var _lantern_card: Sprite3D
var _attack := 0.0
var _away := false
var _left := false


func _ready() -> void:
	super._ready()
	eye = Vector3(0, 9.4, 6.6)
	_info = JSON.parse_string(FileAccess.get_file_as_string("res://art/sprites.json"))
	for n: String in _info:
		_tex[n] = load("res://art/%s.webp" % n)
	for i in POOL:
		var s := _sprite()
		s.visible = false
		_pool.append(s)
		add_child(s)
	var disc := PlaneMesh.new()
	disc.size = Vector2(2, 2)
	var shade := GradientTexture2D.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0.75), Color(0, 0, 0, 0.5), Color(0, 0, 0, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	shade.gradient = g
	shade.fill = GradientTexture2D.FILL_RADIAL
	shade.fill_from = Vector2(0.5, 0.5)
	shade.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = shade
	m.vertex_color_use_as_albedo = true
	_shadows = _multi(disc, m, POOL + 1, true)
	for c in _lantern.get_children():
		if c is MeshInstance3D:
			c.visible = false
	_lantern_card = _sprite()
	_lantern.add_child(_lantern_card)
	for c in _trader.get_children():
		c.queue_free()
	var merchant := _sprite()
	_show(merchant, "trader", 2.4, false)
	_trader.add_child(merchant)


func _sprite() -> Sprite3D:
	var s := Sprite3D.new()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.centered = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.alpha_scissor_threshold = 0.4
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return s


## puts a picture on a sprite with its feet on the node's place
func _show(s: Sprite3D, name_: String, tall: float, flip: bool, ref := "") -> void:
	var v: Array = _info[name_]
	s.texture = _tex[name_]
	s.pixel_size = tall / float(_info[name_ if ref == "" else ref][1])
	s.flip_h = flip
	s.offset = Vector2(-(float(v[0]) - float(v[2])) if flip else -float(v[2]), -float(v[1]) * 0.03)


func _build_hero() -> void:
	for c in _hero.get_children():
		_hero.remove_child(c)
		c.queue_free()
	_weapon = Node3D.new()
	_hero.add_child(_weapon)
	_figure = _sprite()
	_hero.add_child(_figure)
	_lamp.light_energy = 0.0


func _ground_mat(name_: String, gain: float, soft: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = GROUND
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tex", load("res://art/%s.webp" % name_))
	m.set_shader_parameter("gain", gain)
	m.set_shader_parameter("soft", soft)
	_ground_mats.append(m)
	return m


func _near_floor(x: int, y: int, r: int) -> bool:
	for oy in range(-r, r + 1):
		for ox in range(-r, r + 1):
			if sim.map.open_cell(x + ox, y + oy):
				return true
	return false


## how light the ground is at a corner between four cells
func _shade(x: int, y: int) -> float:
	var n := 0
	for c: Vector2i in [Vector2i(x - 1, y - 1), Vector2i(x, y - 1), Vector2i(x - 1, y), Vector2i(x, y)]:
		n += 1 if sim.map.open_cell(c.x, c.y) else 0
	if n > 0:
		return 0.7 + 0.075 * n
	return 0.5 if _near_floor(x, y, 2) else 0.25


func _build_level() -> void:
	_floor.multimesh = null
	_walls.multimesh = null
	for n in _scenery:
		n.queue_free()
	_scenery.clear()
	_ground_mats.clear()
	_card_mats.clear()
	# ground: three kinds of floor and the dark earth between the trees
	var tools: Array[SurfaceTool] = []
	for i in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools.append(st)
	var props: Array = PROPS[sim.zone]
	var spots := {}
	for name_: String in props + [BLOCKS[sim.zone][0]]:
		spots[name_] = []
	var inside := {}                     # cells under the things that stand in rooms
	for q: Array in sim.map.blocks:
		for j in range(int(q[1]), int(q[1]) + int(q[3])):
			for i in range(int(q[0]), int(q[0]) + int(q[2])):
				inside[j * Map.W + i] = true
		spots[BLOCKS[sim.zone][0]].append([Vector3(int(q[0]) + float(q[2]) * 0.5, 0.0, int(q[1]) + float(q[3]) * 0.8), float(BLOCKS[sim.zone][1])])
	for y in Map.H:
		for x in Map.W:
			var open := sim.map.open_cell(x, y)
			if not open and not _near_floor(x, y, 4):
				continue
			var patch := _noise(x / 6, y / 6)
			# under the trees the ground is the same as beside them, only darker towards the thicket
			var kind := 0 if patch < 0.45 else (1 if patch < 0.8 else (2 if open else 0))
			var h := 0.0
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var shade := _shade(x + int(q.x), y + int(q.y))
				tools[kind].set_color(Color(shade, shade, shade))
				tools[kind].add_vertex(Vector3(x + q.x, h, y + q.y))
			if open or not _near_floor(x, y, 3) or inside.has(y * Map.W + x):
				continue
			var n := _noise(x, y)
			var at := Vector3(x + 0.5 + (_noise(y, x) - 0.5) * 0.7, 0.0, y + 0.5 + (_noise(x + 7, y + 3) - 0.5) * 0.7)
			# what stands between the camera and the floor stays low
			var front := false
			for ox in range(-1, 2):
				for oy in range(1, 4):
					front = front or sim.map.open_cell(x + ox, y - oy)
			if front:
				if n < 0.3:
					spots[props[3]].append([at, 0.6 + n])
			elif n < 0.5:
				var region := _noise(x / 8 + 3, y / 8 + 11)
				if n < 0.1:
					spots[props[3]].append([at, 0.9 + n * 4.0])
				elif region < 0.45:
					spots[props[0]].append([at, 2.6 + n * 3.0])
				elif region < 0.72:
					if props[1] != "ruin" or n < 0.22:        # houses are wide: fewer of them
						spots[props[1]].append([at, 2.6 + n * 3.0])
				elif n < 0.3:
					spots[props[2]].append([at, 2.2 + n * 3.0])
	var ground := Node3D.new()
	add_child(ground)
	_scenery.append(ground)
	var looks: Array = GROUNDS[sim.zone]
	for i in 3:
		var mesh := tools[i].commit()
		if mesh.get_surface_count() == 0:
			continue
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = _ground_mat(looks[i][0], looks[i][1], looks[i][2])
		ground.add_child(node)
	for kind: String in spots:
		var list: Array = spots[kind]
		if list.is_empty():
			continue
		var v: Array = _info[kind]
		var quad := QuadMesh.new()
		quad.size = Vector2(float(v[0]) / float(v[1]), 1.0)     # one metre tall, the foot at the origin
		quad.center_offset = Vector3(0, 0.47, 0)
		var sh := Shader.new()
		sh.code = CARD
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("tex", _tex[kind])
		_card_mats.append(mat)
		var card := _multi(quad, mat, list.size(), false)
		card.multimesh.visible_instance_count = list.size()
		for i in list.size():
			var tall: float = list[i][1]
			var side := -1.0 if i % 2 == 0 else 1.0
			card.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(tall * side, tall, tall)), list[i][0]))
		_scenery.append(card)


func _paint() -> void:
	_colour_drawn = _colour
	for m in _ground_mats + _card_mats:
		m.set_shader_parameter("colour", _colour)


func update(dt: float) -> void:
	if sim == null:
		return
	super.update(dt)
	_attack = maxf(0.0, _attack - dt)
	if sim.fy < -0.35:
		_away = true
	elif sim.fy > -0.1:
		_away = false
	if sim.fx < -0.15:
		_left = true
	elif sim.fx > 0.15:
		_left = false
	var who := "sam" if sim.cls == Sim.SAMURAI else "yum"
	var pose := "idle"
	var attacking := _attack > 0.0 or sim.drawn or sim.parry > 0.0 or sim.whirl > 0.0
	if attacking:
		pose = "attack"
	elif _away:
		pose = "back"
	elif sim.moving and fposmod(_time * 5.0, 2.0) < 1.0:
		pose = "walk"
	var flip := _left
	if sim.whirl > 0.0:
		flip = fposmod(_time * 12.0, 2.0) < 1.0
	_show(_figure, who + "_" + pose, HERO_TALL, flip, who + "_idle")
	_hero.rotation.y = 0.0
	_hero.position.y = absf(sin(_time * 11.0)) * 0.1 if sim.moving else 0.0
	_figure.modulate = Color(1.6, 1.6, 1.9) if sim.safe > 0.0 else Color.WHITE
	for m in _ground_mats + _card_mats:
		m.set_shader_parameter("hero", Vector3(sim.x, 0, sim.y))
	if sim.lit or sim.lantern > 0.5:
		_show(_lantern_card, "lantern_lit", 3.0, false)
	else:
		_show(_lantern_card, "lantern_dark", 3.0, false)


func _draw_mobs() -> void:
	var used := 0
	var s := 0
	_shadows.multimesh.set_instance_transform(s, Transform3D(Basis().scaled(Vector3(0.75, 1, 0.55)), Vector3(sim.x, 0.02, sim.y)))
	_shadows.multimesh.set_instance_color(s, Color.WHITE)
	s += 1
	for m in sim.mobs:
		if used >= POOL or absf(m.x - sim.x) > 22.0 or absf(m.y - sim.y) > 18.0:
			continue
		var k := m.kind
		var sprite := _pool[used]
		used += 1
		var t := _time * (7.0 if m.awake else 2.0) + m.id * 1.7
		var breathe := sin(t) * 0.07
		var swell := 1.0
		var tint := Color(1.15, 1.1, 1.3)
		if m.wind > 0.0:
			swell = 1.18
			tint = Color(2.6, 0.8, 0.8)
		if m.hurt > 0.0:
			swell = 0.9
			tint = Color(3.5, 3.5, 4.0)
		var tall: float = TALL[k] * (0.9 + fposmod(m.id * 0.137, 0.2))
		var high := absf(sin(t * 0.7)) * 0.08
		if k == Sim.WISP:
			high = 0.55 + sin(t * 0.6) * 0.2
		if m.leap > 0.0:
			var part := clampf(m.leap / 0.32, 0.0, 1.0)
			high = part * (1.0 - part) * 5.0
		_show(sprite, NAMES[k], tall, sim.x < m.x)
		sprite.modulate = tint
		sprite.scale = Vector3(swell * (1.0 - breathe), swell * (1.0 + breathe), 1.0)
		sprite.position = Vector3(m.x, high, m.y)
		sprite.visible = true
		var r: float = float(Sim.KINDS[k][2]) * 2.1
		_shadows.multimesh.set_instance_transform(s, Transform3D(Basis().scaled(Vector3(r, 1, r * 0.75)), Vector3(m.x, 0.03, m.y)))
		_shadows.multimesh.set_instance_color(s, Color.WHITE)
		s += 1
	for i in range(used, POOL):
		_pool[i].visible = false
	_shadows.multimesh.visible_instance_count = s


func event(e: Array) -> void:
	if str(e[0]) in ["slash", "slash3", "shot", "shot_full", "dash"]:
		_attack = 0.22
	match str(e[0]):
		"die":                           # the body bursts into black smoke with a violet heart
			var big: float = 2.2 if int(e[3]) == Sim.BRUTE or int(e[3]) == Sim.MOTHER else (3.2 if int(e[3]) == Sim.ECLIPSE else 1.0)
			for i in 6:
				_smoke(Vector3(e[1], 0.5 + i * 0.16 * big, e[2]) + Vector3(sin(i * 2.4), 0, cos(i * 2.4)) * 0.35 * big, Color(0.05, 0.01, 0.09, 0.95), 0.8 * big, 0.6)
			_smoke(Vector3(e[1], 0.9 * big, e[2]), Color(0.72, 0.4, 1.0, 0.9), 0.7 * big, 0.25)
		"slash", "slash3":
			_swing = 1.0
			var reach := 2.6 if str(e[0]) == "slash3" else 2.1
			_fx_mesh(_arc(reach - 0.22, reach, 1.7 if str(e[0]) == "slash3" else 1.15), Color(1.0, 0.9, 0.65, 0.9), Vector3(e[1], 0.9, e[2]), 0.16, 0.12, atan2(-float(e[3]), -float(e[4])))
			_fx_mesh(_arc(reach - 0.9, reach - 0.22, 1.0), Color(1.0, 0.7, 0.35, 0.22), Vector3(e[1], 0.9, e[2]), 0.14, 0.1, atan2(-float(e[3]), -float(e[4])))
		_:
			super.event(e)


func _smoke(at: Vector3, color: Color, size: float, life: float) -> void:
	if _fx.size() > 60:
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_color = color
	m.albedo_texture = _white_puff()
	var node := _part(self, quad, m, at)
	_fx.append([node, m, 0.0, life, 1.2, color.a])


var _white: GradientTexture2D


func _white_puff() -> GradientTexture2D:
	if _white == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		_white = GradientTexture2D.new()
		_white.gradient = g
		_white.fill = GradientTexture2D.FILL_RADIAL
		_white.fill_from = Vector2(0.5, 0.5)
		_white.fill_to = Vector2(0.5, 0.0)
	return _white
