extends RefCounted
## Title, colours and small helpers of the picture: lacquer, iron and old gold.
const TITLE := "Consuming Shadows"       ## the only place for the name of the game
const VERSION := "0.4"

const BG0 := Color("2a1d18")
const BG1 := Color("140f10")
const BG2 := Color("020c10")             ## also the empty sky of the world
const TEXT := Color("f1e6d0")
const MUTED := Color("b3a48a")
const ACCENT := Color("e9c579")
const LINE := Color("8c6a3a")
const DANGER := Color("ff6a5c")
const OK := Color("a8d8a0")
const GOLD := Color("ffc04d")
const VOID := Color("b47cff")
const RANK_COLORS: Array[Color] = [Color("d8e2e2"), Color("7db4ff"), Color("ffd45a"), Color("ff8a3d")]
const INK := Color("0a0606")             ## the edge round letters

static var font: Font                    ## everything that is read
static var title_font: Font              ## names and headings


static func setup() -> void:
	if font != null:
		return
	var plain := ThemeDB.fallback_font
	var body: FontFile = load("res://art/ui/mincho-bold.ttf")
	var head: FontFile = load("res://art/ui/mincho-extrabold.ttf")
	body.fallbacks = [plain]             # names of other players may need other letters
	head.fallbacks = [plain]
	font = body
	title_font = head
	ThemeDB.fallback_font = body         # the shared menu builds its letters from this one


static var _icons := {}
static var _art := {}
static var _boxes := {}


## a painted icon from art/icons; kept, because a picture drawn by hand is gone without an owner
static func icon(name_: String) -> Texture2D:
	if not _icons.has(name_):
		_icons[name_] = load("res://art/icons/%s.webp" % name_)
	return _icons[name_]


## the painted picture of a piece of gear, by the name the rules give it
static func item(name_: String) -> Texture2D:
	var key := "item/" + name_
	if not _icons.has(key):
		var path := "res://art/items/%s.webp" % name_
		_icons[key] = load(path) if ResourceLoader.exists(path) else icon(name_)
	return _icons[key]


## a picture of the interface from art/ui
static func art(name_: String) -> Texture2D:
	if not _art.has(name_):
		_art[name_] = load("res://art/ui/%s.webp" % name_)
	return _art[name_]


## name -> [edge that does not stretch, room inside left and right, above and below]
const BOXES := {
	"panel": [96, 52, 40], "button": [30, 30, 10], "button_hover": [30, 30, 10], "button_pressed": [30, 30, 10],
	"button_off": [30, 30, 10], "button_have": [30, 30, 10], "button_focus": [30, 30, 10], "bar": [10, 8, 8], "plate": [10, 12, 4],
}


static func box(name_: String) -> StyleBoxTexture:
	if not _boxes.has(name_):
		var b: Array = BOXES[name_]
		var s := StyleBoxTexture.new()
		s.texture = art(name_)
		s.set_texture_margin_all(b[0])
		s.content_margin_left = b[1]
		s.content_margin_right = b[1]
		s.content_margin_top = b[2]
		s.content_margin_bottom = b[2]
		if name_ == "panel":             # the grain of the lacquer is laid in tiles, not pulled long
			s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
			s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		_boxes[name_] = s
	return _boxes[name_]


static func frame(ci: CanvasItem, r: Rect2, name_: String) -> void:
	ci.draw_style_box(box(name_), r)


static func _circle(at: Vector2, r: float, n := 40) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(at + Vector2.from_angle(TAU * i / n) * r)
	return pts


## a square picture cut to a circle
static func disc(ci: CanvasItem, at: Vector2, r: float, tex: Texture2D, tint := Color.WHITE) -> void:
	var pts := _circle(at, r)
	var uvs := PackedVector2Array()
	for p in pts:
		uvs.append(Vector2(0.5, 0.5) + (p - at) / (r * 2.0))
	ci.draw_colored_polygon(pts, tint, uvs, tex)


static func round_icon(ci: CanvasItem, at: Vector2, r: float, name_: String, light := 1.0) -> void:
	disc(ci, at, r, icon(name_), Color(light, light, light))


## the dark part of a skill that is not ready: what is left of the wait, clockwise from the top
static func sweep(ci: CanvasItem, at: Vector2, r: float, part: float, square := false) -> void:
	if part <= 0.005:
		return
	var from := -PI / 2 + TAU * (1.0 - clampf(part, 0.0, 1.0))
	var n := maxi(2, ceili(part * 48.0))
	var pts := PackedVector2Array([at])
	for i in n + 1:
		var d := Vector2.from_angle(lerpf(from, PI * 1.5, float(i) / n))
		if square:
			d /= maxf(absf(d.x), absf(d.y))
		pts.append(at + d * r)
	ci.draw_colored_polygon(pts, Color(0.01, 0.0, 0.02, 0.72))
	ci.draw_line(at, pts[1], Color(GOLD, 0.9), 3.0, true)


static var _waits := {}                  ## skill -> [last seen, longest of this wait]


## part of the wait still to come; the rules shorten waits with gear, so the longest value seen counts
static func wait_part(key: String, left: float) -> float:
	var w: Array = _waits.get(key, [0.0, 0.0])
	if left > w[0] + 0.001:
		w[1] = left
	w[0] = left
	_waits[key] = w
	return clampf(left / w[1], 0.0, 1.0) if left > 0.0 and w[1] > 0.0 else 0.0


## a glass ball in an iron ring, filled to part (0 to 1)
static func orb(ci: CanvasItem, at: Vector2, r: float, part: float, liquid: String, time := 0.0) -> void:
	var inner := r * 0.74
	disc(ci, at, inner, art("orb_empty"))
	part = clampf(part, 0.0, 1.0)
	if part > 0.01:
		var level := 1.0 - part * 2.0    # height of the surface, -1 top, 1 bottom
		var a := asin(clampf(level, -0.999, 0.999))
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i in 33:
			var d := Vector2.from_angle(lerpf(a, PI - a, i / 32.0))
			pts.append(d)
		var left := pts[pts.size() - 1]
		var right := pts[0]
		for i in range(1, 12):           # the surface moves a little
			var t := i / 12.0
			var p := left.lerp(right, t)
			p.y += sin(t * 9.0 + time * 2.2) * 0.022 * sin(t * PI)
			pts.append(p)
		for i in pts.size():
			uvs.append(Vector2(0.5, 0.5) + pts[i] * 0.5)
			pts[i] = at + pts[i] * inner
		ci.draw_colored_polygon(pts, Color.WHITE, uvs, art(liquid))
	disc(ci, at, inner, art("orb_glass"))
	ci.draw_texture_rect(art("orb_ring"), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false)


## one line of text. align: 0 left, 1 centre, 2 right; at = that point of the base line
static func text(ci: CanvasItem, at: Vector2, s: String, size: int, col: Color, align := 0, shadow := true, face: Font = null) -> float:
	var f := face if face != null else font
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at - Vector2(w * 0.5 * align, 0)
	if shadow:
		var edge := Color(INK, 0.85 * col.a * col.a)
		ci.draw_string_outline(f, p + Vector2(0, maxf(2.0, size * 0.06)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(4, size / 5), edge)
	ci.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return w


static func heading(ci: CanvasItem, at: Vector2, s: String, size: int, col: Color, align := 1) -> float:
	return text(ci, at, s, size, col, align, true, title_font)
