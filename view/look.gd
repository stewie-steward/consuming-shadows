extends RefCounted
## Title, colours and small helpers of the picture.
const TITLE := "Consuming Shadows"       ## the only place for the name of the game
const VERSION := "0.2"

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

static var font: FontVariation


static func setup() -> void:
	font = FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.7
	font.spacing_glyph = 1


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
