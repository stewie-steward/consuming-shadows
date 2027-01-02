extends "res://view/retro2/world.gd"
## "Retro 2": the painted look as first released, kept as it was (no mipmaps on the ground, as then).
## The painted theme: cut-out figures and scenery on painted ground, in the light of the hero's lantern.
## It only swaps what is shown; everything about the game stays in the rules.
const NAMES := ["creeper", "husk", "spitter", "brute", "wisp", "crawler", "mother", "stalker", "eclipse", "boar", "shield", "crow"]
const TALL := [1.25, 2.3, 1.75, 3.4, 1.1, 1.7, 3.2, 2.6, 4.8, 1.8, 2.5, 1.5]     ## metres
## ground of every zone: two kinds under open sky and the path, as [picture, light, calming]
const GROUNDS := [
	[["grass", 1.6, 0.4], ["earth", 1.2, 0.15], ["path", 1.15, 0.0]],
	[["earth", 1.15, 0.2], ["grass", 1.5, 0.4], ["path", 1.1, 0.0]],
	[["snow", 0.42, 0.35], ["snow", 0.34, 0.6], ["earth", 0.95, 0.4]],
	[["ash", 0.8, 0.3], ["earth", 0.9, 0.2], ["path", 0.95, 0.0]],
	[["marsh", 1.5, 0.2], ["marsh", 1.2, 0.55], ["earth", 1.0, 0.3]],
	[["void", 1.15, 0.2], ["void", 0.9, 0.5], ["void", 1.4, 0.0]],
	[["mud", 1.0, 0.25], ["cobble", 0.8, 0.1], ["street", 0.75, 0.2]],
	[["paddy", 0.95, 0.0], ["mud", 0.95, 0.2], ["street", 0.65, 0.3]],
	[["moss", 0.85, 0.2], ["moss", 0.7, 0.55], ["gravel", 0.62, 0.15]],
]
## what stands around: three kinds of tall things, then the low one
const PROPS := [
	["bamboo", "pine", "maple", "rock"],
	["bamboo", "bamboo", "bamboo", "rock"],
	["snowpine", "snowpine", "deadtree", "snowrock"],
	["deadtree", "ruin", "deadtree", "rock"],
	["reeds", "deadtree", "reeds", "rock"],
	["crystal", "pillar", "crystal", "crystal"],
	["pine", "minka", "machiya", "cart"],
	["ricetuft", "ricetuft", "bamboo", "paddyrock"],
	["sakura", "pine", "sakura", "azalea"],
]
## size of a thing beside a tree
const SIZE := {"minka": 0.95, "machiya": 0.95, "cart": 0.9, "ricetuft": 0.42, "paddyrock": 0.8, "azalea": 0.9}
const WIDE := ["ruin", "minka", "machiya"]     ## houses are wide: fewer of them
## what stands inside a room, and how tall
const BLOCKS := [["rock", 2.0], ["rock", 2.0], ["snowrock", 2.2], ["ruin", 3.3], ["deadtree", 2.8], ["pillar", 3.0], ["well", 2.6], ["scarecrow", 2.6], ["torii", 3.2]]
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
uniform sampler2D tex0 : source_color, filter_linear, repeat_enable;
uniform sampler2D tex1 : source_color, filter_linear, repeat_enable;
uniform sampler2D tex2 : source_color, filter_linear, repeat_enable;
uniform sampler2D where : filter_linear, repeat_disable;     // red, green, blue: which ground lies where
uniform vec2 size = vec2(96.0, 64.0);
uniform vec3 gain;
uniform vec3 soft;
uniform float ragged = 1.0;
""" + LIGHT + """
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec3 ground(sampler2D t, vec2 uv, float calm) { return mix(texture(t, uv).rgb, textureLod(t, uv, 7.0).rgb, calm); }
void fragment() {
	vec2 p = at.xz;
	vec2 bent = p + (vec2(noise(p * 0.9), noise(p * 0.9 + 17.0)) - 0.5) * 1.5 * ragged + (vec2(noise(p * 3.1), noise(p * 3.1 + 5.0)) - 0.5) * 0.45 * ragged;
	vec3 w = texture(where, bent / size).rgb;
	w = pow(w, vec3(3.0));
	w /= max(w.r + w.g + w.b, 0.001);
	vec2 uv = p / 8.0;
	vec3 c = ground(tex0, uv, soft.x) * gain.x * w.r + ground(tex1, uv, soft.y) * gain.y * w.g + ground(tex2, uv, soft.z) * gain.z * w.b;
	ALBEDO = lit(c * (0.86 + 0.28 * noise(p * 0.17)) * COLOR.rgb);
}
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
	ALBEDO = lit(c.rgb) * mix(0.4, 1.0, smoothstep(0.0, 0.24, 1.0 - UV.y));       // darker towards the foot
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
var _disc_mesh: PlaneMesh
var _disc_mat: StandardMaterial3D
var _brush_tex: ImageTexture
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
	_shadows = _multi(disc, m, POOL + 4, true)
	_disc_mesh = disc
	_disc_mat = m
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


func _build_figure(f: Friend) -> void:
	var own := _figure
	_build_hero()
	f.figure = _figure
	_figure = own


func _show_friend(f: Friend, a: Sim.Hero) -> void:
	if a.fy < -0.35:
		f.away = true
	elif a.fy > -0.1:
		f.away = false
	if a.fx < -0.15:
		f.left = true
	elif a.fx > 0.15:
		f.left = false
	f.node.position.y = absf(sin(_time * 11.0 + f.slot)) * 0.1 if a.moving else 0.0
	_pose(f.figure, a, f.attack, f.away, f.left)


## one picture for what a hero does
func _pose(figure: Sprite3D, a: Sim.Hero, attack: float, back: bool, left: bool) -> void:
	var who := "sam" if a.cls == Sim.SAMURAI else "yum"
	var pose := "idle"
	if attack > 0.0 or a.drawn or a.parry > 0.0 or a.whirl > 0.0:
		pose = "attack"
	elif back:
		pose = "back"
	elif a.moving and fposmod(_time * 5.0, 2.0) < 1.0:
		pose = "walk"
	var flip := left
	if a.whirl > 0.0:
		flip = fposmod(_time * 12.0, 2.0) < 1.0
	_show(figure, who + "_" + pose, HERO_TALL, flip, who + "_idle")
	figure.modulate = Color(1.6, 1.6, 1.9) if a.safe > 0.0 else Color.WHITE
	figure.scale = Vector3.ONE
	if a.dead:                           # lies on the ground
		_show(figure, who + "_idle", HERO_TALL, left, who + "_idle")
		figure.modulate = Color(0.45, 0.42, 0.6)
		figure.scale = Vector3(1.15, 0.32, 1.0)


func _ground_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = GROUND
	var m := ShaderMaterial.new()
	m.shader = sh
	var looks: Array = GROUNDS[sim.zone]
	for i in 3:
		m.set_shader_parameter("tex%d" % i, load("res://art/%s.webp" % looks[i][0]))
	m.set_shader_parameter("gain", Vector3(looks[0][1], looks[1][1], looks[2][1]))
	m.set_shader_parameter("soft", Vector3(looks[0][2], looks[1][2], looks[2][2]))
	m.set_shader_parameter("size", Vector2(Map.W, Map.H))
	m.set_shader_parameter("ragged", 0.45 if sim.zone == Map.PADDY or sim.zone == Map.HAMLET else 1.0)
	m.set_shader_parameter("where", _where())
	_ground_mats.append(m)
	return m


## which ground lies in which cell: the path runs along the middle of the ways, the rest in soft patches
func _where() -> ImageTexture:
	var img := Image.create(Map.W, Map.H, false, Image.FORMAT_RGB8)
	for y in Map.H:
		for x in Map.W:
			var patch := _noise(x / 6, y / 6) * 0.65 + _noise(x / 3 + 31, y / 3 + 7) * 0.35
			var col := Color(1, 0, 0) if patch < 0.55 else Color(0, 1, 0)
			if sim.zone == Map.PADDY:                  # plots of water between earth banks
				col = Color(0, 1, 0) if x % 7 == 0 or y % 6 == 0 or not _open_around(x, y) else Color(1, 0, 0)
			elif sim.zone == Map.HAMLET:               # cobbled yards
				col = Color(0, 1, 0) if patch > 0.62 else Color(1, 0, 0)
			img.set_pixel(x, y, col)
	var half := 0 if sim.zone == Map.BAMBOO or sim.zone == Map.PADDY else 1
	for q: Array in sim.map.paths:
		for y in range(mini(q[1], q[3]), maxi(q[1], q[3]) + half + 1):
			for x in range(mini(q[0], q[2]), maxi(q[0], q[2]) + half + 1):
				if x < Map.W and y < Map.H:
					img.set_pixel(x, y, Color(0, 0, 1))
	return ImageTexture.create_from_image(img)


func _open_around(x: int, y: int) -> bool:
	for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if not sim.map.open_cell(x + o.x, y + o.y):
			return false
	return true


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
	# one ground for all of it; the shader blends the kinds into each other
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
			# under the trees the ground is the same as beside them, only darker towards the thicket
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var shade := _shade(x + int(q.x), y + int(q.y))
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(Vector3(x + q.x, 0.0, y + q.y))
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
					spots[props[3]].append([at, (0.6 + n) * SIZE.get(props[3], 1.0)])
			elif n < 0.5:
				var region := _noise(x / 8 + 3, y / 8 + 11)
				if n < 0.1:
					spots[props[3]].append([at, (0.9 + n * 4.0) * SIZE.get(props[3], 1.0)])
				elif region < 0.45:
					spots[props[0]].append([at, (2.6 + n * 3.0) * SIZE.get(props[0], 1.0)])
				elif region < 0.72:
					if not WIDE.has(props[1]) or n < 0.22:
						spots[props[1]].append([at, (2.6 + n * 3.0) * SIZE.get(props[1], 1.0)])
				elif n < 0.3:
					spots[props[2]].append([at, (2.2 + n * 3.0) * SIZE.get(props[2], 1.0)])
	var ground := Node3D.new()
	add_child(ground)
	_scenery.append(ground)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = _ground_mat()
	ground.add_child(node)
	_scenery_shadows(spots)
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


## one soft shadow under every standing thing
func _scenery_shadows(spots: Dictionary) -> void:
	var list: Array = []
	for kind: String in spots:
		var v: Array = _info[kind]
		var wide := float(v[0]) / float(v[1])
		for spot: Array in spots[kind]:
			list.append([spot[0], float(spot[1]) * wide * 0.55])
	if list.is_empty():
		return
	var node := _multi(_disc_mesh, _disc_mat, list.size(), true)
	node.multimesh.visible_instance_count = list.size()
	for i in list.size():
		var r: float = list[i][1]
		var at: Vector3 = list[i][0]
		node.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(r, 1, r * 0.55)), at + Vector3(0, 0.015, 0)))
		node.multimesh.set_instance_color(i, Color(1, 1, 1, 0.85))
	_scenery.append(node)


## rings and cuts look brushed on: soft at both edges, with streaks along the stroke
func _fx_mesh(mesh: Mesh, color: Color, at: Vector3, life: float, grow: float, turn := 0.0) -> void:
	var before := _fx.size()
	super._fx_mesh(mesh, color, at, life, grow, turn)
	if mesh is ArrayMesh and _fx.size() > before:
		var m: StandardMaterial3D = _fx.back()[1]
		m.albedo_texture = _brush()


func _brush() -> ImageTexture:
	if _brush_tex != null:
		return _brush_tex
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 1.0
	var img := Image.create(256, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var v := y / 63.0
		var edge := smoothstep(0.0, 0.12, v) * (1.0 - smoothstep(0.35, 1.0, v))       # bright near the outer edge
		for x in 256:
			var u := x / 255.0
			var ends := smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.86, 1.0, u))
			var streak := 0.55 + 0.75 * noise.get_noise_2d(u * 5.0, v * 17.0) + 0.3 * noise.get_noise_2d(u * 23.0, v * 41.0)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(edge * ends * streak * 1.5, 0.0, 1.0)))
	img.generate_mipmaps()
	_brush_tex = ImageTexture.create_from_image(img)
	return _brush_tex


func _paint() -> void:
	_colour_drawn = _colour
	for m in _ground_mats + _card_mats:
		m.set_shader_parameter("colour", _colour)


func update(dt: float) -> void:
	if sim == null:
		return
	super.update(dt)
	_attack = maxf(0.0, _attack - dt)
	if sim.h.fy < -0.35:
		_away = true
	elif sim.h.fy > -0.1:
		_away = false
	if sim.h.fx < -0.15:
		_left = true
	elif sim.h.fx > 0.15:
		_left = false
	_pose(_figure, sim.h, _attack, _away, _left)
	_hero.rotation = Vector3.ZERO
	_hero.position.y = absf(sin(_time * 11.0)) * 0.1 if sim.h.moving else 0.0
	for m in _ground_mats + _card_mats:
		m.set_shader_parameter("hero", Vector3(sim.h.x, 0, sim.h.y))
	if sim.lit or sim.lantern > 0.5:
		_show(_lantern_card, "lantern_lit", 3.0, false)
	else:
		_show(_lantern_card, "lantern_dark", 3.0, false)


func _draw_mobs() -> void:
	var used := 0
	var s := 0
	_shadows.multimesh.set_instance_transform(s, Transform3D(Basis().scaled(Vector3(0.75, 1, 0.55)), Vector3(sim.h.x, 0.02, sim.h.y)))
	_shadows.multimesh.set_instance_color(s, Color.WHITE)
	s += 1
	for f in _friends:
		var a := sim.heroes[f.slot]
		if a.here:
			_shadows.multimesh.set_instance_transform(s, Transform3D(Basis().scaled(Vector3(0.75, 1, 0.55)), Vector3(a.x, 0.02, a.y)))
			_shadows.multimesh.set_instance_color(s, Color.WHITE)
			s += 1
	for m in sim.mobs:
		if used >= POOL or absf(m.x - sim.h.x) > 22.0 or absf(m.y - sim.h.y) > 18.0:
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
		elif m.scorch > 0.0:                # burning in a zone: a warm glow, never white
			tint = Color(1.9, 1.0, 0.55)
		var tall: float = TALL[k] * (0.9 + fposmod(m.id * 0.137, 0.2))
		var high := absf(sin(t * 0.7)) * 0.08
		if k == Sim.WISP:
			high = 0.55 + sin(t * 0.6) * 0.2
		if k == Sim.CROW:
			high = 0.45 + sin(t * 0.9) * 0.15
		if m.leap > 0.0:
			var part := clampf(m.leap / 0.32, 0.0, 1.0)
			high = part * (1.0 - part) * 5.0
		_show(sprite, NAMES[k], tall, sim.h.x < m.x)
		sprite.modulate = tint
		sprite.scale = Vector3(swell * (1.0 - breathe), swell * (1.0 + breathe), 1.0)
		sprite.position = Vector3(m.x, high, m.y)
		sprite.visible = true
		_life_bar(m, high + tall * swell * (1.0 + breathe), tall * 0.45)
		var r: float = float(Sim.KINDS[k][2]) * 2.1
		_shadows.multimesh.set_instance_transform(s, Transform3D(Basis().scaled(Vector3(r, 1, r * 0.75)), Vector3(m.x, 0.03, m.y)))
		_shadows.multimesh.set_instance_color(s, Color.WHITE)
		s += 1
	for i in range(used, POOL):
		_pool[i].visible = false
	_shadows.multimesh.visible_instance_count = s


func event_of(e: Array, slot: int, own: bool) -> void:
	var kept := _attack
	super.event_of(e, slot, own)
	if not own:
		_attack = kept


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


var _white: ImageTexture


## a ragged puff of smoke, not a round dot
func _white_puff() -> ImageTexture:
	if _white == null:
		var noise := FastNoiseLite.new()
		noise.seed = 3
		noise.frequency = 0.045
		noise.fractal_octaves = 4
		var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
		for y in 96:
			for x in 96:
				var d := Vector2(x - 47.5, y - 47.5).length() / 47.5
				var ragged := d + noise.get_noise_2d(x, y) * 0.55
				var a := (1.0 - smoothstep(0.35, 0.95, ragged)) * (1.0 - smoothstep(0.85, 1.0, d))
				img.set_pixel(x, y, Color(1, 1, 1, a))
		img.generate_mipmaps()
		_white = ImageTexture.create_from_image(img)
	return _white
