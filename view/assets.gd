extends RefCounted
## The list for the asset sheet: it reads the same pictures the game loads, so new ones appear by themselves.
const Look := preload("res://view/look.gd")
const Painted := preload("res://view/painted.gd")
const World := preload("res://view/world.gd")
const Sim := preload("res://rules/sim.gd")
const FIGURES: Array[String] = ["HEROES", "CREATURES", "THINGS"]


static func _picture(path: String, h: float) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {"size": Vector2(h, h), "missing": true}
	var tex: Texture2D = load(path)
	var size := Vector2(h * tex.get_width() / tex.get_height(), h)
	return {"size": size, "draw": func(ci: CanvasItem, at: Vector2, _t: float) -> void: ci.draw_texture_rect(tex, Rect2(at - Vector2(size.x * 0.5, size.y), size), false)}


static func _entry(group: String, name_: String, path: String, h: float) -> Dictionary:
	var e := _picture(path, h)
	e.group = group
	e.name = name_
	e.path = path
	return e


## "Retro 2": the same list with the action and skill pictures of the first painted look
static func first(entries: Array) -> Array:
	return entries.map(func(e: Dictionary) -> Dictionary:
		var then := str(e.get("path", "")).replace("res://art/icons/", "res://art/retro2/icons/")
		return _entry(e.group, e.name, then, 96.0) if then != str(e.get("path", "")) and ResourceLoader.exists(then) else e)


## the painted forest floor behind every cell, darkened so the names stay readable
static func ground(ci: CanvasItem, r: Rect2) -> void:
	var tex: Texture2D = load("res://art/%s.webp" % Painted.GROUNDS[0][0][0])
	ci.draw_texture_rect_region(tex, r, Rect2(Vector2.ZERO, r.size.min(tex.get_size())), Color(0.55, 0.55, 0.6))


static func entries() -> Array:
	var out: Array = []
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/sprites.json"))
	var tall := {"sam": Painted.HERO_TALL, "yum": Painted.HERO_TALL}
	for i in Painted.NAMES.size():
		tall[Painted.NAMES[i]] = Painted.TALL[i]
	for b: Array in Painted.BLOCKS:
		tall[b[0]] = b[1]
	for n: String in info:
		var key := n.get_slice("_", 0)
		var group := "HEROES" if key in ["sam", "yum"] else ("CREATURES" if Painted.NAMES.has(n) else "THINGS")
		# about the size on a 1080 high screen: 100 pixels to a metre
		out.append(_entry(group, n, "res://art/%s.webp" % n, clampf(float(tall.get(key, tall.get(n, 2.8))) * 100.0, 100.0, 480.0)))
	var seen := {}
	for zone: Array in Painted.GROUNDS:
		for g: Array in zone:
			if not seen.has(g[0]):
				seen[g[0]] = true
				out.append(_entry("GROUND", g[0], "res://art/%s.webp" % g[0], 256.0))
	var files: Array = Array(ResourceLoader.list_directory("res://art/icons"))
	files.sort()
	for f: String in files:
		if f.ends_with(".webp"):
			var group: String = {"i": "ITEMS AND GOLD", "a": "ACTIONS", "s": "SKILLS"}.get(f.left(1), "ICONS")
			out.append(_entry(group, f.trim_suffix(".webp").substr(2), "res://art/icons/" + f, 96.0))
	var order := ["HEROES", "CREATURES", "THINGS", "GROUND", "ITEMS AND GOLD", "ACTIONS", "SKILLS"]
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return order.find(a.group) < order.find(b.group))
	return out


## the retro look: its figures are meshes, so each one gets a small stage of its own under `host`
static func retro(host: Node) -> Array:
	var out: Array = []
	var w := World.new()
	for c in 2:
		var s := Sim.new()
		s.cls = c
		w.sim = s
		var figure := Node3D.new()
		w._hero = figure
		w._build_hero()
		figure.rotation.y = PI - 0.5           # the face towards the camera
		out.append(_staged(host, "HEROES", "samurai" if c == Sim.SAMURAI else "archer", figure, 2.4))
	for k in Sim.KIND_COUNT:
		var figure := Node3D.new()
		var r: float = World.BODY_SCALE[k]
		var tall: float = World.BODY_TALL[k]
		var sy := tall * 0.5
		var skin := w._mat(World.TARS[k])
		skin.emission_enabled = true
		skin.emission = Color("2a1050")
		skin.emission_energy_multiplier = 0.55
		skin.rim_enabled = true
		skin.rim = 1.0
		skin.rim_tint = 1.0
		var body := w._part(figure, w._blob(), skin, Vector3(0, sy * 0.92, 0))
		body.scale = Vector3(r, sy, r * (1.25 if k == Sim.CREEPER else 1.0))
		var eye := SphereMesh.new()
		eye.radius = 0.24 if k == Sim.BRUTE or k == Sim.MOTHER else (0.34 if k == Sim.ECLIPSE else 0.11)
		eye.height = eye.radius * 2.0
		w._part(figure, eye, w._glow(Look.VOID), Vector3(0, sy * 1.25, r * 0.95))
		figure.rotation.y = -0.4
		out.append(_staged(host, "CREATURES", Painted.NAMES[k].get_slice("_", 0), figure, maxf(1.2, tall * 1.45)))
	var trader := Node3D.new()
	w._trader.free()
	w._trader = trader
	w._build_trader()
	out.append(_staged(host, "THINGS", "trader", trader, 2.0))
	for n: Node in [w._floor, w._walls, w._lamp, w.camera]:
		n.free()
	w.free()
	return out


static func _staged(host: Node, group: String, name_: String, figure: Node3D, metres: float) -> Dictionary:
	var side := clampf(metres * 150.0, 200.0, 480.0)
	var view := SubViewport.new()
	view.size = Vector2i(int(side), int(side))
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(view)
	view.add_child(figure)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("9fb4d8")
	env.environment.ambient_light_energy = 0.8
	view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_color = Color("cfd8ff")
	view.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = metres
	view.add_child(camera)
	var middle := Vector3(0, metres * 0.38, 0)
	camera.look_at_from_position(middle + Vector3(0, 2.6, 6.0), middle)
	var tex := view.get_texture()
	return {"group": group, "name": name_, "size": Vector2(side, side), "draw": func(ci: CanvasItem, at: Vector2, _t: float) -> void: ci.draw_texture_rect(tex, Rect2(at - Vector2(side * 0.5, side), Vector2(side, side)), false)}


## the forest floor of the retro look
static func retro_ground(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_rect(r, (World.ZONE_FLOOR[0][0] as Color).darkened(0.15))

