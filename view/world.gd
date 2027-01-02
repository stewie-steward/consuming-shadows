extends Node3D
## The picture of the level: plain shapes under a tilted camera. Reads the rules, never changes them.
const Sim := preload("res://rules/sim.gd")
const Map := preload("res://rules/map.gd")
const Look := preload("res://view/look.gd")
const Loot := preload("res://rules/loot.gd")
const MAX_MOBS := 400
const BODY_SCALE := [0.34, 0.45, 0.42, 0.85, 0.28, 0.4, 0.8, 0.36, 1.2, 0.55, 0.6, 0.3]
const BODY_TALL := [0.75, 1.55, 1.25, 1.9, 0.6, 0.6, 1.8, 1.8, 3.0, 0.9, 1.6, 1.1]
const TARS := [Color("07050d"), Color("07050d"), Color("0b0718"), Color("0d0408"), Color("1a1040"), Color("100a10"), Color("170a26"), Color("05060c"), Color("020104"), Color("1a0a0a"), Color("0a1418"), Color("05030a")]
## floor (three patches) and wall (two) for every zone
const ZONE_FLOOR := [
	[Color("6f7f3c"), Color("8a6a45"), Color("7b7a6c")],
	[Color("5f8a45"), Color("6f7f3c"), Color("8a8a6a")],
	[Color("d8e2ee"), Color("c4d0e0"), Color("9aa2b0")],
	[Color("6a625c"), Color("7d5b42"), Color("58544f")],
	[Color("3f5a48"), Color("4a4430"), Color("2f4a4a")],
	[Color("2a2140"), Color("1c1830"), Color("382a58")],
	[Color("8a7a50"), Color("7b7a6c"), Color("9a8260")],
	[Color("4a7a6a"), Color("7a6a3a"), Color("8a7a50")],
	[Color("6a8a50"), Color("d8a8b0"), Color("b8b4ac")],
]
const ZONE_WALL := [
	[Color("2f6b45"), Color("8a3b28")],
	[Color("4f8a3a"), Color("2f6b45")],
	[Color("8fa6b8"), Color("c8d6e6")],
	[Color("3a2a24"), Color("5a3a28")],
	[Color("2a4a34"), Color("22342c")],
	[Color("3a1c70"), Color("140c28")],
	[Color("8a5a30"), Color("4f7a3a")],
	[Color("b8a040"), Color("6f8a3a")],
	[Color("d890a8"), Color("a83c30")],
]

var sim: Sim
var camera := Camera3D.new()
var eye := Vector3(0, 11.0, 7.6)          ## where the camera stands over the hero
var calm := false
var sun := DirectionalLight3D.new()
var env := Environment.new()
var bar_tall := 0.15
var _hero := Node3D.new()
var _weapon := Node3D.new()
var _lamp := OmniLight3D.new()
var _floor := MultiMeshInstance3D.new()
var _walls := MultiMeshInstance3D.new()
var _bodies: Array[MultiMeshInstance3D] = []
var _embers: MultiMeshInstance3D
var _bars: MultiMeshInstance3D           ## violet life bars over hurt creatures
var _bar_n := 0
var _arrows: MultiMeshInstance3D
var _spit: MultiMeshInstance3D
var _gold: MultiMeshInstance3D
var _loot: Array[Node3D] = []            ## dropped pieces: glow on the ground, beam of light, icon
var _lantern := Node3D.new()
var _trader := Node3D.new()
var _lantern_core: StandardMaterial3D
var _lantern_light := OmniLight3D.new()
var _fx: Array = []                      ## [node, material, age, life, grow]
var _floor_colors: PackedColorArray
var _wall_colors: PackedColorArray
var _colour := 0.0                       ## 0 drained, 1 the colour is back
var _colour_drawn := -1.0
var _swing := 0.0
var _swing_side := 1.0
var _time := 0.0
var colors: Array[Color] = []             ## a match: one colour for every hero, empty when playing alone
var _friends: Array[Friend] = []
var _own_ring: MeshInstance3D


## another player's hero in the picture
class Friend:
	var slot := 0
	var node: Node3D
	var weapon: Node3D
	var figure: Sprite3D
	var attack := 0.0
	var swing := 0.0
	var side := 1.0
	var away := false
	var left := false


func _ready() -> void:
	var world_env := WorldEnvironment.new()
	var e := env
	e.background_mode = Environment.BG_COLOR
	e.background_color = Look.BG2
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("9fb4d8")
	e.ambient_light_energy = 0.8
	world_env.environment = e
	add_child(world_env)
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 0.95
	sun.light_color = Color("cfd8ff")
	add_child(sun)
	camera.fov = 40.0
	add_child(camera)
	_lamp.light_color = Color("ffc977")
	_lamp.light_energy = 1.8
	_lamp.omni_range = 8.0
	add_child(_lamp)
	add_child(_floor)
	add_child(_walls)
	add_child(_hero)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 10
	ball.rings = 6
	var tar := _blob()
	for k in Sim.KIND_COUNT:
		var m := _mat(TARS[k])
		m.emission_enabled = true
		m.emission = Color("2a1050")
		m.emission_energy_multiplier = 0.55
		m.rim_enabled = true
		m.rim = 1.0
		m.rim_tint = 1.0
		_bodies.append(_multi(tar, m, MAX_MOBS, false))
	_embers = _multi(ball, _glow(Color.WHITE), MAX_MOBS, true)
	_bars = _multi(_bar_mesh(), _bar_mat(), MAX_MOBS, true)
	_arrows = _multi(_box(0.07, 0.07, 0.8), _glow(Color.WHITE), 120, true)
	_spit = _multi(ball, _glow(Color.WHITE), 120, true)
	_gold = _multi(_flat_icon(0.62), _icon_mat("i_gold"), 200, false)
	_build_loot()
	_build_lantern()
	_build_trader()
	add_child(_trader)


const BEAM := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 colour : source_color = vec4(1.0);
uniform float moving = 1.0;
void fragment() {
	float side = 1.0 - abs(UV.x - 0.5) * 2.0;
	float up = smoothstep(0.0, 0.85, UV.y);                       // 1 at the foot
	float core = pow(side, 6.0);
	float veil = pow(side, 2.0) * 0.45;
	float wave = 1.0 + moving * 0.25 * sin(UV.y * 22.0 + TIME * 6.0) * (1.0 - core);
	float spark = moving * step(0.985, fract(sin(floor(UV.x * 14.0) * 91.7) * 43.3 + UV.y * 1.7 + TIME * 0.6)) * side;
	ALBEDO = mix(colour.rgb, vec3(1.0), core * up * 0.7);
	ALPHA = clamp((core + veil * wave) * up + spark * up, 0.0, 1.0) * colour.a;
}
"""
const RING := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform vec4 colour : source_color = vec4(1.0);
uniform float moving = 1.0;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float glow = pow(max(0.0, 1.0 - d), 2.0);
	float pulse = 0.78 + moving * 0.08 * sin(TIME * 4.0);
	float ring = smoothstep(0.09, 0.0, abs(d - pulse)) * 0.8;
	ALBEDO = colour.rgb;
	ALPHA = clamp(glow + ring, 0.0, 1.0) * colour.a;
}
"""


## the camera never turns, so a flat card tilted once faces it for good
func _flat_icon(side: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(side, side)
	q.center_offset = Vector3(0, side * 0.42, 0)
	return q


func _icon_mat(name_: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.albedo_texture = Look.icon(name_)
	return m


func _shader_mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _build_loot() -> void:
	for i in 60:
		var node := Node3D.new()
		var ground := PlaneMesh.new()
		ground.size = Vector2(1.7, 1.7)
		_part(node, ground, _shader_mat(RING), Vector3(0, 0.05, 0))
		var beam := QuadMesh.new()
		beam.size = Vector2(0.9, 1.0)
		beam.center_offset = Vector3(0, 0.5, 0)
		_part(node, beam, _shader_mat(BEAM), Vector3(0, 0.05, -0.05))
		var card := _part(node, _flat_icon(0.85), _icon_mat("i_charm"), Vector3(0, 0.08, 0.05))
		card.rotation.x = -atan2(eye.y, eye.z) * 0.7
		node.visible = false
		add_child(node)
		_loot.append(node)


func _show_loot(node: Node3D, d: Array) -> void:
	var it: Dictionary = d[3]
	var rank := int(it.rank)
	node.position = Vector3(d[0], 0.0, d[1])
	node.visible = true
	var col: Color = Look.RANK_COLORS[rank]
	for i in 2:
		var m: ShaderMaterial = (node.get_child(i) as MeshInstance3D).material_override
		m.set_shader_parameter("colour", Color(col, 0.55 + 0.15 * rank))
		m.set_shader_parameter("moving", 0.0 if calm else 1.0)
	node.get_child(1).scale = Vector3(1.0 + 0.18 * rank, 2.6 + 0.7 * rank, 1.0)
	var card: MeshInstance3D = node.get_child(2)
	var icon := Look.icon(Loot.icon(it))
	var mat: StandardMaterial3D = card.material_override
	if mat.albedo_texture != icon:
		mat.albedo_texture = icon
	card.position.y = 0.1 + (0.0 if calm else sin(_time * 3.0 + float(it.id)) * 0.05)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.vertex_color_use_as_albedo = true
	return m


## a lumpy body of tar with arms and two tendrils, one mesh for all of them
func _blob() -> ArrayMesh:
	var st := SurfaceTool.new()
	var part := SphereMesh.new()
	part.radius = 1.0
	part.height = 2.0
	part.radial_segments = 8
	part.rings = 5
	# centre x, y, z and size x, y, z; the front is +z
	for q: Array in [[0.0, -0.15, 0.0, 0.9, 0.85, 0.8], [0.0, 0.55, 0.1, 0.55, 0.5, 0.55], [0.85, -0.2, 0.35, 0.28, 0.6, 0.28], [-0.85, -0.3, 0.3, 0.3, 0.55, 0.3], [0.4, 0.75, -0.3, 0.14, 0.55, 0.14], [0.55, 1.15, -0.5, 0.09, 0.3, 0.09], [-0.45, 0.6, -0.45, 0.12, 0.5, 0.12], [0.3, -0.7, -0.35, 0.45, 0.3, 0.45], [-0.4, -0.75, 0.2, 0.4, 0.25, 0.4]]:
		st.append_from(part, 0, Transform3D(Basis().scaled(Vector3(q[3], q[4], q[5])), Vector3(q[0], q[1], q[2])))
	return st.commit()


func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = mat
	i.position = at
	i.rotation_degrees = rot
	parent.add_child(i)
	return i


func _multi(mesh: Mesh, mat: Material, count: int, colors: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var i := MultiMeshInstance3D.new()
	i.multimesh = mm
	i.material_override = mat
	i.custom_aabb = AABB(Vector3(-25, -10, -25), Vector3(146, 35, 114))
	add_child(i)
	return i


func _build_lantern() -> void:
	var stone := _mat(Color("6d7280"))
	_part(_lantern, _box(1.1, 0.3, 1.1), stone, Vector3(0, 0.15, 0))
	_part(_lantern, _box(0.4, 1.1, 0.4), stone, Vector3(0, 0.85, 0))
	_part(_lantern, _box(0.95, 0.14, 0.95), stone, Vector3(0, 1.45, 0))
	_lantern_core = StandardMaterial3D.new()
	_lantern_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_part(_lantern, _box(0.5, 0.55, 0.5), _lantern_core, Vector3(0, 1.8, 0))
	var roof := CylinderMesh.new()
	roof.top_radius = 0.05
	roof.bottom_radius = 0.85
	roof.height = 0.5
	roof.radial_segments = 4
	_part(_lantern, roof, stone, Vector3(0, 2.32, 0), Vector3(0, 45, 0))
	_lantern_light.light_color = Color("ffc977")
	_lantern_light.omni_range = 14.0
	_lantern_light.position = Vector3(0, 2.4, 0)
	_lantern.add_child(_lantern_light)
	add_child(_lantern)


func _build_trader() -> void:
	var coat := CylinderMesh.new()
	coat.top_radius = 0.25
	coat.bottom_radius = 0.45
	coat.height = 1.0
	_part(_trader, coat, _mat(Color("8a6a3a")), Vector3(0, 0.6, 0))
	var hat := CylinderMesh.new()
	hat.top_radius = 0.02
	hat.bottom_radius = 0.6
	hat.height = 0.35
	_part(_trader, hat, _mat(Color("d8b060")), Vector3(0, 1.45, 0))
	_part(_trader, _box(0.7, 0.8, 0.4), _mat(Color("5a4030")), Vector3(0, 0.9, -0.45))
	_part(_trader, _box(0.22, 0.3, 0.22), _glow(Look.GOLD), Vector3(0.55, 0.8, 0.15))


func _build_hero() -> void:
	for c in _hero.get_children():
		_hero.remove_child(c)
		c.queue_free()
	_weapon = Node3D.new()
	var sam := sim.h.cls == Sim.SAMURAI
	var cloth := _mat(Color("b3262f") if sam else Color("2f55b8"))
	var dark := _mat(Color("1d1a24"))
	var skin := _mat(Color("e8bd98"))
	var steel := _glow(Color("eaf6ff"))
	var body := CylinderMesh.new()
	body.top_radius = 0.26
	body.bottom_radius = 0.42
	body.height = 0.95
	body.radial_segments = 8
	_part(_hero, body, cloth, Vector3(0, 0.62, 0))
	_part(_hero, _box(0.62, 0.34, 0.4), dark, Vector3(0, 1.0, 0))
	var head := SphereMesh.new()
	head.radius = 0.23
	head.height = 0.46
	_part(_hero, head, skin, Vector3(0, 1.38, 0))
	if sam:
		var helm := CylinderMesh.new()
		helm.top_radius = 0.1
		helm.bottom_radius = 0.4
		helm.height = 0.22
		_part(_hero, helm, dark, Vector3(0, 1.57, 0))
		_part(_hero, _box(0.44, 0.06, 0.06), _glow(Look.GOLD), Vector3(0, 1.68, -0.24), Vector3(0, 0, 0))
		_part(_weapon, _box(0.06, 0.03, 1.15), steel, Vector3(0, 0, -0.85))
		_part(_weapon, _box(0.09, 0.09, 0.32), dark, Vector3(0, 0, -0.12))
		_weapon.position = Vector3(0.2, 0.95, 0)
	else:
		_part(_hero, _box(0.2, 0.2, 0.45), dark, Vector3(0, 1.45, 0.25))
		var wood := _glow(Color("c98a4b"))
		# the yumi: long above the hand, short below
		for seg: Array in [[0.95, -28.0, 0.55], [0.45, -12.0, 0.55], [0.0, 0.0, 0.5], [-0.4, 16.0, 0.4]]:
			var z: float = absf(float(seg[0])) * 0.25
			_part(_weapon, _box(0.06, float(seg[2]), 0.06), wood, Vector3(0, float(seg[0]), z), Vector3(-float(seg[1]), 0, 0))
		_weapon.position = Vector3(0.12, 0.95, -0.55)
	_hero.add_child(_weapon)


func start(s: Sim) -> void:
	sim = s
	_colour = 0.0
	_colour_drawn = -1.0
	for f: Array in _fx:
		f[0].queue_free()
	_fx.clear()
	_build_hero()
	_build_friends()
	_build_level()
	_lantern.position = Vector3(s.map.end_x, 0, s.map.end_y - 0.9)
	_trader.visible = s.has_trader
	_trader.position = Vector3(s.trader_x, 0, s.trader_y)
	update(0.0)


## the same figure once for every other hero, each on a ring of his colour
func _build_friends() -> void:
	for f in _friends:
		f.node.queue_free()
	_friends.clear()
	if _own_ring != null:
		_own_ring.queue_free()
		_own_ring = null
	if colors.is_empty():
		return
	_own_ring = _ring(self, sim.h.slot)
	var own := sim.h
	var node := _hero
	var weapon := _weapon
	for a in sim.heroes:
		if a.slot == own.slot:
			continue
		var f := Friend.new()
		f.slot = a.slot
		f.node = Node3D.new()
		add_child(f.node)
		sim.h = a
		_hero = f.node
		_build_figure(f)
		f.weapon = _weapon
		_ring(f.node, a.slot)
		_friends.append(f)
	sim.h = own
	_hero = node
	_weapon = weapon


func _build_figure(_f: Friend) -> void:
	_build_hero()


func _ring(parent: Node3D, slot: int) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = colors[slot % colors.size()]
	return _part(parent, _arc(0.62, 0.74, PI), m, Vector3(0, 0.05, 0))


func _show_friends(dt: float) -> void:
	if _own_ring != null:
		_own_ring.position = Vector3(sim.h.x, 0.05, sim.h.y)
	for f in _friends:
		var a := sim.heroes[f.slot]
		f.node.visible = a.here
		f.attack = maxf(0.0, f.attack - dt)
		f.swing = maxf(0.0, f.swing - dt * 5.0)
		if a.here:
			f.node.position = Vector3(a.x, 0.0, a.y)
			_show_friend(f, a)


func _show_friend(f: Friend, a: Sim.Hero) -> void:
	f.node.rotation = Vector3(PI * 0.5 if a.dead else 0.0, atan2(-a.fx, -a.fy), 0.0)
	f.node.position.y = 0.25 if a.dead else (absf(sin(_time * 11.0)) * 0.07 if a.moving else 0.0)
	if a.cls == Sim.SAMURAI:
		f.weapon.rotation.y = _time * 22.0 if a.whirl > 0.0 else (1.5 if a.parry > 0.0 else (0.9 - f.swing * 2.6 if f.swing > 0.0 else 0.25) * f.side)
	else:
		f.weapon.position.z = -0.55 + a.charge * 0.12


## an event of a match: only the own hero moves with it, a friend has his own figure
func event_of(e: Array, slot: int, own: bool) -> void:
	if own:
		event(e)
		return
	var kept := [_swing, _swing_side]
	event(e)
	_swing = kept[0]
	_swing_side = kept[1]
	if str(e[0]) in ["slash", "slash3", "shot", "shot_full", "dash"]:
		for f in _friends:
			if f.slot == slot:
				f.attack = 0.22
				f.swing = 1.0
				f.side = -f.side


func _noise(x: int, y: int) -> float:
	return fposmod(sin(float(x) * 12.9898 + float(y) * 78.233) * 43758.5453, 1.0)


func _build_level() -> void:
	var floors: Array[Vector2i] = []
	var walls: Array[Vector2i] = []
	for y in Map.H:
		for x in Map.W:
			if sim.map.open_cell(x, y):
				floors.append(Vector2i(x, y))
			else:
				for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
					if sim.map.open_cell(x + o.x, y + o.y):
						walls.append(Vector2i(x, y))
						break
	var fm := _mat(Color.WHITE)
	fm.vertex_color_use_as_albedo = true
	_floor.material_override = fm
	_walls.material_override = fm
	_floor.multimesh = _tiles(floors.size(), _box(1.0, 0.2, 1.0))
	_walls.multimesh = _tiles(walls.size(), _box(0.96, 1.0, 0.96))
	_floor_colors = PackedColorArray()
	_wall_colors = PackedColorArray()
	for i in floors.size():
		var c := floors[i]
		var n := _noise(c.x, c.y)
		_floor.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(c.x + 0.5, -0.1 - n * 0.05, c.y + 0.5)))
		var patch := _noise(c.x / 7, c.y / 7)
		var col: Color = ZONE_FLOOR[sim.zone][0 if patch < 0.45 else (1 if patch < 0.75 else 2)]
		_floor_colors.append(col.darkened(n * 0.22))
	for i in walls.size():
		var c := walls[i]
		var n := _noise(c.y, c.x)
		# walls in front of the hero (towards the camera) stay low
		var front := false
		for ox in range(-1, 2):
			front = front or sim.map.open_cell(c.x + ox, c.y - 1) or sim.map.open_cell(c.x + ox, c.y - 2)
		var h := 0.3 + n * 0.3 if front else 0.9 + n * 1.3
		_walls.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(1, h, 1)), Vector3(c.x + 0.5, h * 0.5 - 0.1, c.y + 0.5)))
		var col: Color = ZONE_WALL[sim.zone][0 if _noise(c.x / 5, c.y / 5) < 0.55 else 1]
		_wall_colors.append(col.darkened(n * 0.35))
	_paint()


func _tiles(count: int, mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	return mm


## the land is drained until the lantern burns
func _paint() -> void:
	_colour_drawn = _colour
	for pair: Array in [[_floor, _floor_colors], [_walls, _wall_colors]]:
		var mm: MultiMesh = pair[0].multimesh
		var cols: PackedColorArray = pair[1]
		for i in cols.size():
			var c := cols[i]
			var g := c.get_luminance()
			mm.set_instance_color(i, Color(g * 1.05, g * 1.1, g * 1.2, 1).lerp(c, 0.4 + 0.6 * _colour))


func update(dt: float) -> void:
	if sim == null:
		return
	_time += dt
	var p := Vector3(sim.h.x, 0, sim.h.y)
	_hero.position = p
	_hero.rotation.y = atan2(-sim.h.fx, -sim.h.fy)
	_hero.visible = not sim.h.dead or not colors.is_empty()
	_hero.rotation.x = PI * 0.5 if sim.h.dead else 0.0
	_hero.position.y = absf(sin(_time * 11.0)) * 0.07 if sim.h.moving else 0.0
	_lamp.position = p + Vector3(0, 2.4, 0.6)
	camera.position = p + eye
	camera.look_at(p + Vector3(0, 0.4, -0.6))
	_swing = maxf(0.0, _swing - dt * 5.0)
	if sim.h.cls == Sim.SAMURAI:
		var a := 0.9 - _swing * 2.6 if _swing > 0.0 else 0.25
		if sim.h.whirl > 0.0:
			_weapon.rotation.y = _time * 22.0
		elif sim.h.parry > 0.0:
			_weapon.rotation.y = 1.5
		else:
			_weapon.rotation.y = a * _swing_side
	else:
		_weapon.position.z = -0.55 + sim.h.charge * 0.12
	_bar_n = 0
	if not colors.is_empty():
		_show_friends(dt)
	_draw_mobs()
	_bars.multimesh.visible_instance_count = _bar_n
	_draw_things()
	var lit := 1.0 if sim.lit else sim.lantern
	_colour = move_toward(_colour, 1.0 if sim.lit else 0.0, dt * 0.6)
	if absf(_colour - _colour_drawn) > 0.04 or (_colour != _colour_drawn and (_colour == 0.0 or _colour == 1.0)):
		_paint()
	_lantern_core.albedo_color = Color("241a3a").lerp(Color("ffd98a"), lit)
	_lantern_light.light_energy = lit * 3.0 + 0.001
	_step_fx(dt)


const BAR := """shader_type spatial;
render_mode unshaded, cull_disabled;
varying float frac;
void vertex() {
	frac = COLOR.r;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(INV_VIEW_MATRIX[0].xyz * sx, 0.0), vec4(INV_VIEW_MATRIX[1].xyz * sy, 0.0), vec4(INV_VIEW_MATRIX[2].xyz, 0.0), vec4(origin, 1.0));
}
void fragment() {
	float bx = 0.035;
	float by = 0.2;
	bool inside = UV.x > bx && UV.x < 1.0 - bx && UV.y > by && UV.y < 1.0 - by;
	float at = (UV.x - bx) / (1.0 - 2.0 * bx);
	vec3 c = vec3(0.04, 0.02, 0.07);
	if (inside) {
		c = at <= frac ? vec3(0.66, 0.28, 1.0) : vec3(0.17, 0.1, 0.25);
	}
	ALBEDO = c;
}
"""


func _bar_mesh() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	return q


func _bar_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = BAR
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


## a violet life bar above a creature that has lost life (none at full life); `top` is the height of its head
func _life_bar(m: Sim.Mob, top: float, width: float) -> void:
	if m.dead or m.hp <= 0.0 or m.hp >= m.max_hp or _bar_n >= MAX_MOBS:
		return
	var w := clampf(width, 0.7, 1.8)
	_bars.multimesh.set_instance_transform(_bar_n, Transform3D(Basis().scaled(Vector3(w, bar_tall, 1.0)), Vector3(m.x, top + 0.22, m.y)))
	_bars.multimesh.set_instance_color(_bar_n, Color(clampf(m.hp / m.max_hp, 0.0, 1.0), 0, 0, 1))
	_bar_n += 1


func _draw_mobs() -> void:
	var counts := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
	var n := 0
	for m in sim.mobs:
		var k := m.kind
		var i: int = counts[k]
		if i >= MAX_MOBS or n >= MAX_MOBS or absf(m.x - sim.h.x) > 22.0 or absf(m.y - sim.h.y) > 18.0:
			continue
		counts[k] = i + 1
		var r: float = BODY_SCALE[k]
		var tall: float = BODY_TALL[k]
		var t := _time * (7.0 if m.awake else 2.0) + m.id * 1.7
		var breathe := sin(t) * 0.1
		var swell := 1.0
		if m.wind > 0.0:
			swell = 1.25
		if m.hurt > 0.0:
			swell = 0.82
		var sx := r * swell * (1.0 - breathe * 0.6)
		var sy := tall * 0.5 * swell * (1.0 + breathe)
		var turn := atan2(sim.h.x - m.x, sim.h.y - m.y)
		var basis := Basis(Vector3.UP, turn) * Basis().scaled(Vector3(sx, sy, sx * (1.25 if k == Sim.CREEPER else 1.0)))
		_bodies[k].multimesh.set_instance_transform(i, Transform3D(basis, Vector3(m.x, sy * 0.92, m.y)))
		var front := Vector3(sin(turn), 0, cos(turn)) * sx * 0.95
		var er := 0.24 if k == Sim.BRUTE or k == Sim.MOTHER else (0.34 if k == Sim.ECLIPSE else 0.11)
		var col := Look.VOID
		if m.wind > 0.0:
			col = Color("ff4a4a")
			er *= 1.7
		if m.hurt > 0.0:
			col = Color.WHITE
		elif m.scorch > 0.0:
			col = Color("ff9a3a")
		_embers.multimesh.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * er), Vector3(m.x, sy * 1.25, m.y) + front))
		_embers.multimesh.set_instance_color(n, col)
		_life_bar(m, sy * 1.92, tall * 0.5)
		n += 1
	for k in Sim.KIND_COUNT:
		_bodies[k].multimesh.visible_instance_count = counts[k]
	_embers.multimesh.visible_instance_count = n


func _draw_things() -> void:
	var a := 0
	var s := 0
	for q: Array in sim.shots:
		var at := Vector3(q[0], 0.95, q[1])
		if q[6] and a < 120:
			var basis := Basis(Vector3.UP, atan2(q[2], q[3]))
			if int(q[9]) == 1:
				basis = basis * Basis().scaled(Vector3(2.0, 2.0, 1.5))
			_arrows.multimesh.set_instance_transform(a, Transform3D(basis, at))
			_arrows.multimesh.set_instance_color(a, Color("8fe8ff") if int(q[9]) == 1 else Color("f2e6c8"))
			a += 1
		elif not q[6] and s < 120:
			_spit.multimesh.set_instance_transform(s, Transform3D(Basis().scaled(Vector3.ONE * 0.22), at))
			_spit.multimesh.set_instance_color(s, Color("c060ff"))
			s += 1
	_arrows.multimesh.visible_instance_count = a
	_spit.multimesh.visible_instance_count = s
	var g := 0
	var b := 0
	var tilt := Basis(Vector3(1, 0, 0), -atan2(eye.y, eye.z) * 0.7)
	for d: Array in sim.drops:
		if d[3] == null and g < 200:
			_gold.multimesh.set_instance_transform(g, Transform3D(tilt, Vector3(d[0], 0.06, d[1])))
			g += 1
		elif d[3] != null and b < _loot.size():
			_show_loot(_loot[b], d)
			b += 1
	_gold.multimesh.visible_instance_count = g
	for i in range(b, _loot.size()):
		_loot[i].visible = false


# ---------------------------------------------------------------- short-lived effects

func _fx_mesh(mesh: Mesh, color: Color, at: Vector3, life: float, grow: float, turn := 0.0) -> void:
	if _fx.size() > 60:
		return
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	var node := _part(self, mesh, m, at)
	node.rotation.y = turn
	_fx.append([node, m, 0.0, life, grow, color.a])


## a flat piece of a ring around the hero, pointing along -z
func _arc(inner: float, outer: float, half: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()                  ## along the arc, and from the outer to the inner edge
	for i in 33:
		var a := -half + 2.0 * half * i / 32.0
		var d := Vector3(sin(a), 0, -cos(a))
		v.append(d * outer)
		v.append(d * inner)
		uv.append(Vector2(i / 32.0, 0.0))
		uv.append(Vector2(i / 32.0, 1.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return mesh


func event(e: Array) -> void:
	var at := Vector3(e[1], 0.8, e[2])
	match str(e[0]):
		"slash", "slash3":
			_swing = 1.0
			_swing_side = -_swing_side
			var big: bool = e[0] == "slash3"
			_fx_mesh(_arc(0.9, 2.5 if big else 2.0, 1.7 if big else 1.15), Color(1.0, 0.85, 0.55, 0.75), at, 0.18, 0.15, atan2(-float(e[3]), -float(e[4])))
		"whirl":
			_fx_mesh(_arc(1.2, 2.3, PI), Color(1.0, 0.8, 0.5, 0.5), at, 0.2, 0.1)
		"guard":
			_fx_mesh(_arc(0.75, 0.95, 1.0), Color(0.5, 0.95, 1.0, 0.8), at, 0.35, 0.0, atan2(-float(e[3]), -float(e[4])))
		"parry":
			_fx_mesh(_arc(0.3, 1.6, PI), Color(0.85, 1.0, 1.0, 0.25 if calm else 0.85), at, 0.25, 1.2)
		"rain":
			_fx_mesh(_arc(float(e[3]) - 0.12, float(e[3]), PI), Color(0.6, 0.9, 1.0, 0.7), Vector3(e[1], 0.1, e[2]), 1.8, 0.0)
		"burst":                                  # each pulse of a zone: a soft ripple on the ground (no upright bars)
			var fire := int(e[4]) == 1
			var ripple := Color(1.0, 0.45, 0.12, 0.2 if calm else 0.38) if fire else Color(0.6, 0.85, 1.0, 0.14 if calm else 0.24)
			_fx_mesh(_arc(float(e[3]) - 0.18, float(e[3]), PI), ripple, Vector3(e[1], 0.1, e[2]), 0.2, 0.0)
		"snare":
			_fx_mesh(_arc(0.4, float(e[3]), PI), Color(0.45, 1.0, 0.75, 0.45), Vector3(e[1], 0.12, e[2]), 0.7, 0.05)
		"slam":
			_fx_mesh(_arc(1.0, 2.0, PI), Color(0.66, 0.38, 1.0, 0.6), Vector3(e[1], 0.15, e[2]), 0.35, 0.4)
		"pop":
			_fx_mesh(_arc(0.3, float(e[3]), PI), Color(0.75, 0.4, 1.0, 0.35 if calm else 0.75), Vector3(e[1], 0.2, e[2]), 0.3, 0.5)
		"birth":
			_fx_mesh(_arc(0.3, float(e[3]), PI), Color(0.45, 0.15, 0.7, 0.7), Vector3(e[1], 0.15, e[2]), 0.5, 0.4)
		"blink":
			_fx_mesh(_arc(0.1, 0.9, PI), Color(0.8, 0.7, 1.0, 0.7), Vector3(e[1], 0.2, e[2]), 0.3, 0.8)
		"reflect":
			_fx_mesh(_arc(0.2, float(e[3]), PI), Color(0.75, 0.5, 1.0, 0.75), Vector3(e[1], 0.5, e[2]), 0.3, 0.4)
		"thorns":
			_fx_mesh(_arc(float(e[3]) - 0.25, float(e[3]), PI), Color(0.45, 1.0, 0.6, 0.55), Vector3(e[1], 0.12, e[2]), 0.3, 0.1)
		"up":
			_fx_mesh(_arc(0.5, 0.9, PI), Color(0.6, 1.0, 0.7, 0.8), Vector3(e[1], 0.2, e[2]), 0.7, 1.4)
		"level":
			_fx_mesh(_arc(0.7, 1.1, PI), Color(1.0, 0.85, 0.4, 0.8), Vector3(e[1], 0.2, e[2]), 0.9, 2.0)
		"die":
			for i in 6:
				var o := Vector3(sin(i * 1.9) * 0.4, 0.2 + i * 0.12, cos(i * 1.9) * 0.4)
				_fx_mesh(_box(0.16, 0.16, 0.16), Color(0.12, 0.03, 0.22, 0.95), Vector3(e[1], 0.3, e[2]) + o, 0.45, 2.0)
		"lit":
			_fx_mesh(_arc(2.0, 2.6, PI), Color(1.0, 0.85, 0.5, 0.3 if calm else 0.7), Vector3(e[1], 0.2, e[2]), 1.4, 5.0)


func _step_fx(dt: float) -> void:
	var keep: Array = []
	for f: Array in _fx:
		f[2] += dt
		var t: float = f[2] / f[3]
		if t >= 1.0:
			f[0].queue_free()
			continue
		f[0].scale = Vector3.ONE * (1.0 + float(f[4]) * t)
		var m: StandardMaterial3D = f[1]
		m.albedo_color.a = float(f[5]) * (1.0 - t * t)
		keep.append(f)
	_fx = keep


## where the pointer meets the ground at the height of a body
func ground_at(screen: Vector2) -> Vector2:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if dir.y > -0.01:
		return Vector2(sim.h.x, sim.h.y)
	var t := (0.7 - from.y) / dir.y
	return Vector2(from.x + dir.x * t, from.z + dir.z * t)
