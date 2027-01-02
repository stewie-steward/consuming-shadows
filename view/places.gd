extends RefCounted
## What people built in a land: retaining walls and parapets round the courtyards, fences and stairs
## above the drops, roofed gates, and braziers that light their corner. Decoration only: it reads the
## rules' map and never the rules' chance, and nothing of it stands on floor a hero can walk.
const Map := preload("res://rules/map.gd")

## per land: tint of the stone, how much of the courtyards is paved, fences above the drops
const LANDS := [
	[Color(1.0, 0.95, 0.86), 0.9, true],     # autumn forest
	[Color(0.86, 1.0, 0.86), 0.75, true],    # bamboo grove
	[Color(1.15, 1.25, 1.45), 0.55, true],   # snow pass
	[Color(0.9, 0.75, 0.66), 0.85, true],    # burnt village
	[Color(0.72, 0.9, 0.72), 0.35, false],   # black marsh
	[Color(0.72, 0.74, 0.86), 0.95, false],    # the Void
	[Color(1.05, 0.98, 0.95), 0.5, true],    # lantern village
	[Color(1.0, 0.92, 0.72), 0.3, true],     # rice fields
	[Color(1.1, 0.95, 0.95), 0.9, true],     # blossom shrine
]

const WOOD := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 tone = vec3(0.13, 0.085, 0.065);
varying vec3 at;
#include "res://view/light.gdshaderinc"
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float grain = fract(sin(floor(UV.y * 23.0) * 91.7 + floor(UV.x * 1.3) * 7.3) * 4375.85);
	ALBEDO = cs_lit(tone * (0.75 + 0.5 * grain) * COLOR.rgb, at);
}
"""
const TILES := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 tone = vec3(0.09, 0.1, 0.13);
varying vec3 at;
#include "res://view/light.gdshaderinc"
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// rows of rounded roof tiles: UV.x along the ridge, UV.y down the slope, both in metres
	float row = fract(UV.y / 0.34);
	float roll = abs(sin(UV.x * 9.5 + floor(UV.y / 0.34) * 1.6));
	vec3 c = tone * (0.55 + 0.75 * roll) * (0.6 + 0.55 * row) * COLOR.rgb;
	ALBEDO = cs_lit(c, at);
}
"""
const STONE := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(1.0);
varying vec3 at;
#include "res://view/light.gdshaderinc"
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 c = texture(tex, UV / vec2(3.8, 1.9)).rgb * tint;
	c *= mix(0.55, 1.0, smoothstep(-0.05, 0.55, at.y));          // dark at the foot
	ALBEDO = cs_lit(c * COLOR.rgb, at);
}
"""
const FLAME := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float moving = 1.0;
varying flat float seed;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	seed = fract(o.x * 0.37 + o.z * 0.61) * 20.0;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);                      // y 0 at the bowl, 1 at the top
	float t = TIME * moving;
	float n = noise(vec2(p.x * 7.0 + seed, p.y * 5.0 - t * 4.0));
	float shape = 1.0 - length(vec2((p.x + (n - 0.5) * 0.28 * p.y) * (2.3 + p.y * 2.5), (p.y - 0.22) * 1.35));
	float a = smoothstep(0.0, 0.55, shape + (n - 0.5) * 0.35);
	float glow = pow(max(0.0, 1.0 - length(vec2(p.x * 2.0, (p.y - 0.28) * 1.6))), 2.0);
	ALBEDO = mix(vec3(1.0, 0.24, 0.02), vec3(1.0, 0.85, 0.45), smoothstep(0.35, 0.9, shape)) * a + vec3(0.5, 0.17, 0.03) * glow * 0.6;
}
"""

var _w                   ## the painted world: its map helpers and materials
var _lists := {}         ## one mesh per material: [points, colours, uv]
var lamps: Array[Vector3] = []     ## where braziers burn
var taken := {}                    ## cells (Vector2i) that the ground keeps free of growth


## builds everything under `parent`
func build(w: Node3D, parent: Node3D) -> void:
	_w = w
	_lists = {"stone": [PackedVector3Array(), PackedColorArray(), PackedVector2Array()],
		"wood": [PackedVector3Array(), PackedColorArray(), PackedVector2Array()],
		"roof": [PackedVector3Array(), PackedColorArray(), PackedVector2Array()],
		"cloth": [PackedVector3Array(), PackedColorArray(), PackedVector2Array()],
		"iron": [PackedVector3Array(), PackedColorArray(), PackedVector2Array()]}
	lamps.clear()
	var map: Map = w.sim.map
	var land: Array = LANDS[w.sim.zone]
	var done := {}                       # edges built already, rooms overlap
	var stairs := _stair_heads(map)
	for s: Vector2i in stairs:           # no fence or parapet across a stair
		done[[s.x, s.y, Vector2i(0, 1)]] = true
		done[[s.x + 1, s.y, Vector2i(0, 1)]] = true
	for i in map.rooms.size():
		var room: Array = map.rooms[i]
		_edges(room, land, done)
		_braziers(room)
		if int(room[4]) == 0 or int(room[4]) == 3:
			_gate(room)
	for s: Vector2i in stairs:
		_stair(s.x, s.y)
	_finish(parent, land)


## walls behind and beside the courtyard, fences or a low parapet above the drop in front
func _edges(room: Array, land: Array, done: Dictionary) -> void:
	var map: Map = _w.sim.map
	for y in range(int(room[1]) - int(room[3]) - 1, int(room[1]) + int(room[3]) + 2):
		for x in range(int(room[0]) - int(room[2]) - 1, int(room[0]) + int(room[2]) + 2):
			if not map.open_cell(x, y):
				continue
			for side: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
				var nx := x + side.x
				var ny := y + side.y
				if map.open_cell(nx, ny) or done.has([x, y, side]):
					continue
				done[[x, y, side]] = true
				# the two corners of this edge, as the ground has them
				var a := Vector2i(x + (1 if side.x > 0 else 0), y + (1 if side.y > 0 else 0))
				var b := a + (Vector2i(1, 0) if side.y != 0 else Vector2i(0, 1))
				var out := Vector2(side)
				var from := Vector2(a) - out * 0.12      # built straight, over the ground's ragged edge
				var to := Vector2(b) - out * 0.12
				var h: float = _w._high(nx, ny)
				var n: float = _w._noise(x * 5 + side.x, y * 5 + side.y)
				var run: float = _w._noise((x + y) / 4 + side.x * 7, (x - y) / 4 + side.y * 3)
				if h > 0.3:                                  # a retaining wall, broken here and there
					if run < 0.8:
						var up := minf(h, 1.5)
						var whole := n < 0.86
						_box("stone", from, to, out, 0.45, 0.0, up + 0.1 if whole else up * (0.3 + (1.0 - n) * 3.0))
						if whole:
							_box("stone", from, to, out, 0.6, up + 0.1, up + 0.3)        # its coping
					if (x * 3 + y) % 7 == 0 and side.y < 0:
						_post("stone", from, 0.55, 0.0, h + 1.1)
						_post("stone", from, 0.68, h + 1.1, h + 1.28)
				elif h < -0.2:                               # above a drop
					if land[2] and run < 0.55:
						_post("wood", from + out * 0.12, 0.14, 0.0, 0.95)
						_post("wood", from.lerp(to, 0.5) + out * 0.12, 0.11, 0.0, 0.85)
						for rail: float in [0.4, 0.75]:
							_box("wood", from, to, out, 0.07, rail, rail + 0.09, 0.09)
					elif run > 0.62:
						_box("stone", from, to, out, 0.35, -0.3, 0.22 if n < 0.75 else 0.5)
						if n > 0.88:
							_post("stone", from + out * 0.18, 0.45, -0.3, 0.75)


## two to four fire bowls on stone pillars at the corners of a courtyard
func _braziers(room: Array) -> void:
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
	for i in 4:
		if int(room[4]) != 3 and _w._noise(int(room[0]) + i * 13, int(room[1])) < 0.3:
			continue
		# from the middle towards the corner until the floor ends
		var x := float(room[0]) + 0.5
		var y := float(room[1]) + 0.5
		var step := Vector2(corners[i].x * float(room[2]), corners[i].y * float(room[3])).normalized() * 0.5
		for k in 40:
			if not _w.sim.map.open_cell(floori(x), floori(y)):
				break
			x += step.x
			y += step.y
		var at := Vector2(x, y) + step * 0.7
		var h: float = _w._high(floori(at.x), floori(at.y))
		var top := 1.25 if h <= 0.0 else h + 0.7
		var base := h - 0.4 if h < 0.0 else 0.0
		_post("stone", at, 0.7, base, top - 0.18)
		_post("stone", at, 0.92, top - 0.18, top)
		_post("iron", at, 0.7, top, top + 0.22)
		lamps.append(Vector3(at.x, top + 0.22, at.y))
		_keep(at.x, at.y, 1, 2)


## a roofed gate behind the far side of a courtyard, with two banners
func _gate(room: Array) -> void:
	var x := float(room[0]) + 0.5
	var y := int(room[1])
	while _w.sim.map.open_cell(floori(x), y - 1) and y > 1:
		y -= 1
	var z := y - 0.9
	var h: float = maxf(0.0, _w._high(floori(x), y - 1))
	var top := h + 2.8
	_keep(x, z, 3, 3)
	for side: float in [-1.0, 1.0]:
		_post("stone", Vector2(x + side * 2.1, z), 0.72, 0.0, h + 0.45)
		_post("wood", Vector2(x + side * 2.1, z), 0.38, h + 0.45, top)
		_quad("cloth", [Vector3(x + side * 1.35 - 0.3, top - 0.35, z + 0.22), Vector3(x + side * 1.35 + 0.3, top - 0.35, z + 0.22),
			Vector3(x + side * 1.35 + 0.3, top - 1.75, z + 0.22), Vector3(x + side * 1.35 - 0.3, top - 1.9, z + 0.22)], 1.0)
	_box("wood", Vector2(x - 2.6, z), Vector2(x + 2.6, z), Vector2(0, -1), 0.3, top - 0.35, top)
	# the roof: two slopes with turned up ends
	var ridge := top + 0.95
	for half: Array in [[-1.0, 0.0], [0.0, 1.0]]:
		var x0: float = x + half[0] * 3.1
		var x1: float = x + half[1] * 3.1
		var lift0: float = 0.28 if half[0] < 0.0 else 0.0
		var lift1: float = 0.28 if half[1] > 0.0 else 0.0
		_quad("roof", [Vector3(x0, ridge + lift0, z - 0.15), Vector3(x1, ridge + lift1, z - 0.15), Vector3(x1, top + lift1, z + 0.95), Vector3(x0, top + lift0, z + 0.95)], 1.1)
		_quad("roof", [Vector3(x0, ridge + lift0, z - 0.15), Vector3(x1, ridge + lift1, z - 0.15), Vector3(x1, top + lift1, z - 1.25), Vector3(x0, top + lift0, z - 1.25)], 0.6)
	_box("stone", Vector2(x - 3.15, z - 0.05), Vector2(x + 3.15, z - 0.05), Vector2(0, -1), 0.2, ridge, ridge + 0.2)
	lamps.append(Vector3(x, top - 0.6, z + 0.6))


## the cells from which steps lead down: the left one of two on the near side of some courtyards
func _stair_heads(map: Map) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in map.rooms.size():
		var room: Array = map.rooms[i]
		if i % 2 != 0:
			continue
		# from the middle of the room outwards: the first two cells side by side with a drop below them
		for off: int in [-2, 1, -4, 3, -6, 5, -1, 0]:
			var x := int(room[0]) + off
			var y := int(room[1])
			if not map.open_cell(x, y) or not map.open_cell(x + 1, y):
				continue
			while map.open_cell(x, y + 1) and y < Map.H - 1:
				y += 1
			if map.open_cell(x + 1, y) and not map.open_cell(x + 1, y + 1) and _w._high(x, y + 1) <= -0.5 and _w._high(x + 1, y + 1) <= -0.5:
				out.append(Vector2i(x, y))
				break
	return out


## broad steps down into the mist, between two posts
func _stair(x: int, y: int) -> void:
	_keep(x + 1.0, y + 3.0, 2, 3)
	# seen from above, steps only show by their light treads, bright edges and dark risers
	for k in 8:
		var z := y + 1.0 + k * 0.45
		var top := -0.06 - 0.26 * k
		var dim := 1.0 - 0.07 * k
		for part: Array in [[z, z + 0.35, top, top, 1.35], [z + 0.35, z + 0.45, top, top, 2.0], [z + 0.45, z + 0.45, top, top - 0.26, 0.22]]:
			_quad("stone", [Vector3(x, part[2], part[0]), Vector3(x + 2.0, part[2], part[0]),
				Vector3(x + 2.0, part[3], part[1]), Vector3(x, part[3], part[1])], float(part[4]) * dim, Vector2(x, k * 0.7))
	for side: float in [-0.25, 2.25]:
		_post("stone", Vector2(x + side, y + 1.15), 0.45, -2.0, 0.6)


## nothing grows on these cells or on those up to `south` of them, which would hide what stands there
func _keep(x: float, z: float, wide: int, south: int) -> void:
	for j in range(-1, south + 1):
		for i in range(-wide, wide + 1):
			taken[Vector2i(floori(x) + i, floori(z) + j)] = true


func _post(kind: String, at: Vector2, wide: float, y0: float, y1: float) -> void:
	_box(kind, at + Vector2(-wide * 0.5, -wide * 0.5), at + Vector2(wide * 0.5, -wide * 0.5), Vector2(0, 1), wide, y0, y1)


## a block from a to b on the ground, `thick` towards `out`, from y0 up to y1; `inset` moves it outwards
func _box(kind: String, a: Vector2, b: Vector2, out: Vector2, thick: float, y0: float, y1: float, inset := 0.0) -> void:
	if y1 - y0 < 0.02:
		return
	var c := a + out * (thick + inset)
	var d := b + out * (thick + inset)
	a += out * inset
	b += out * inset
	var ring: Array[Vector2] = [a, b, d, c]
	var mid := (a + b + c + d) / 4.0
	for i in 4:
		var p := ring[i]
		var q := ring[(i + 1) % 4]
		var face := ((p + q) / 2.0 - mid).normalized()
		# the sun stands upper left in front: left and front sides are light, right and back dark
		var bright := clampf(0.78 - face.x * 0.3 + face.y * 0.2, 0.4, 1.15)
		var u := absf(p.x) + absf(p.y)
		_quad(kind, [Vector3(p.x, y1, p.y), Vector3(q.x, y1, q.y), Vector3(q.x, y0, q.y), Vector3(p.x, y0, p.y)], bright, Vector2(u, 0.0))
	_quad(kind, [Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(d.x, y1, d.y), Vector3(c.x, y1, c.y)], 1.25, Vector2(a.x, a.y))


## four corners clockwise from the upper left; UV in metres
func _quad(kind: String, p: Array, bright: float, uv := Vector2.ZERO) -> void:
	var list: Array = _lists[kind]
	var wide: float = (p[1] - p[0]).length()
	var high: float = (p[3] - p[0]).length()
	var uvs: Array = [uv, uv + Vector2(wide, 0), uv + Vector2(wide, high), uv + Vector2(0, high)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		list[0].append(p[i])
		list[1].append(Color(bright, bright, bright))
		list[2].append(uvs[i])


func _finish(parent: Node3D, land: Array) -> void:
	var tint: Color = land[0]
	var stone: ShaderMaterial = _w._material(STONE, load("res://art/masonry.webp"))
	stone.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	var wood: ShaderMaterial = _w._material(WOOD)
	var roof: ShaderMaterial = _w._material(TILES)
	var cloth: ShaderMaterial = _w._material(WOOD)
	cloth.set_shader_parameter("tone", Vector3(0.42, 0.03, 0.04))
	var iron: ShaderMaterial = _w._material(WOOD)
	iron.set_shader_parameter("tone", Vector3(0.035, 0.03, 0.032))
	var mats := {"stone": stone, "wood": wood, "roof": roof, "cloth": cloth, "iron": iron}
	for kind: String in _lists:
		var list: Array = _lists[kind]
		if list[0].is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = list[0]
		arrays[Mesh.ARRAY_COLOR] = list[1]
		arrays[Mesh.ARRAY_TEX_UV] = list[2]
		_w._mesh_part(parent, arrays, mats[kind])
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.5)
	quad.center_offset = Vector3(0, 0.76, 0)
	var flame: ShaderMaterial = _w._material(FLAME)
	flame.set_shader_parameter("moving", 0.0 if _w.calm else 1.0)
	for at in lamps:
		_w._part(parent, quad, flame, at)


## the warm light of the braziers, painted once into a picture seen from above (two points a metre)
func light_map(area: Rect2) -> ImageTexture:
	var w := int(area.size.x) * 2
	var h := int(area.size.y) * 2
	var light := PackedFloat32Array()
	light.resize(w * h)
	for lamp in lamps:
		var cx := (lamp.x - area.position.x) * 2.0
		var cy := (lamp.z - area.position.y) * 2.0
		for y in range(maxi(0, int(cy) - 13), mini(h, int(cy) + 14)):
			for x in range(maxi(0, int(cx) - 13), mini(w, int(cx) + 14)):
				var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length() / 13.0
				if d < 1.0:
					light[y * w + x] += (1.0 - d) * (1.0 - d)
	var bytes := PackedByteArray()
	bytes.resize(w * h)
	for i in light.size():
		bytes[i] = int(minf(light[i], 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_L8, bytes))
