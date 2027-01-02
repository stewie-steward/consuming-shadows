extends RefCounted
## "Retro 2": colours and helpers of the first painted look, kept as it was. The app reads the same names here
## as from view/look.gd, whichever look is on.
const TITLE := "Consuming Shadows"
const VERSION := "0.4"

const BG0 := Color("0c3a44")
const BG1 := Color("06222a")
const BG2 := Color("020c10")
const TEXT := Color("e6fffd")
const MUTED := Color("7fb8bd")
const ACCENT := Color("5ff3ff")
const LINE := Color("2fd0e0")
const DANGER := Color("ff6a6a")
const OK := Color("7dffcf")
const GOLD := Color("ffc04d")
const VOID := Color("a862ff")
const RANK_COLORS: Array[Color] = [Color("d8e2e2"), Color("7db4ff"), Color("ffd45a"), Color("ff8a3d")]

const INK := Color(0, 0, 0, 0)            ## no edge round letters

static var font: FontVariation
static var title_font: FontVariation


## base: the engine's own font, which the newer look replaces while it is on
static func setup(base: Font) -> void:
	font = FontVariation.new()
	font.base_font = base
	font.variation_embolden = 0.7
	font.spacing_glyph = 1
	title_font = font


static var _icons := {}


## the skill and action pictures of then lie in art/retro2; item pictures are the same in both looks
static func icon(name_: String) -> Texture2D:
	if not _icons.has(name_):
		var then := "res://art/retro2/icons/%s.webp" % name_
		_icons[name_] = load(then if ResourceLoader.exists(then) else "res://art/icons/%s.webp" % name_)
	return _icons[name_]


## the flat frames of the pages, by the names view/look.gd uses
static func box(name_: String) -> StyleBox:
	match name_:
		"panel":
			return StyleBoxEmpty.new()          # pages had no board behind them
		"button":
			return flat(BG1, LINE, 2)
		"button_hover":
			return flat(BG0, ACCENT, 2)
		"button_pressed":
			return flat(BG0, ACCENT, 3)
		"button_focus":
			return flat(Color(0, 0, 0, 0), OK, 3)
		"button_off":
			return flat(BG2, Color(MUTED, 0.4), 2)
	return flat(BG0, OK, 3)                      # a skill that is learned


static func flat(fill: Color, ring: Color, width: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = ring
	s.set_border_width_all(width)
	s.corner_radius_top_left = 12
	s.corner_radius_bottom_right = 12
	s.corner_detail = 1
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


## a square icon cut to a circle
static func round_icon(ci: CanvasItem, at: Vector2, r: float, name_: String, light := 1.0) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 32:
		var d := Vector2.from_angle(TAU * i / 32.0)
		pts.append(at + d * r)
		uvs.append(Vector2(0.5, 0.5) + d * 0.5)
	ci.draw_colored_polygon(pts, Color(light, light, light), uvs, icon(name_))


## one line of text. align: 0 left, 1 centre, 2 right; at = that point of the base line
static func text(ci: CanvasItem, at: Vector2, s: String, size: int, col: Color, align := 0, shadow := true) -> float:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at - Vector2(w * 0.5 * align, 0)
	if shadow:
		ci.draw_string(font, p + Vector2(0, maxf(2.0, size * 0.07)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(BG2, 0.9 * col.a))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return w


## panel with two cut corners: top left and bottom right
static func panel(ci: CanvasItem, r: Rect2, fill: Color, ring: Color, width := 2.0, cut := 14.0) -> void:
	var a := r.position
	var b := r.end
	var pts := PackedVector2Array([Vector2(a.x + cut, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - cut), Vector2(b.x - cut, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + cut)])
	ci.draw_colored_polygon(pts, fill)
	if ring.a > 0.0:
		pts.append(pts[0])
		ci.draw_polyline(pts, ring, width, true)
