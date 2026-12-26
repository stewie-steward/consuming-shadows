extends RefCounted
## The list for the asset sheet: it reads the same pictures the game loads, so new ones appear by themselves.
const Look := preload("res://view/look.gd")
const Painted := preload("res://view/painted.gd")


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
	return e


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
