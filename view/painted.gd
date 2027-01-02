extends "res://view/world.gd"
## The painted theme: cut-out figures and scenery on painted ground, in the light of the hero's lantern.
## It only swaps what is shown; everything about the game stays in the rules.
const Figures := preload("res://view/figures.gd")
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

## per land: drained colour, light far away, light near the hero, mist
const LIGHTS := [
	[Color(0.92, 0.93, 1.02), Color(0.55, 0.61, 0.86), Color(1.45, 0.95, 0.42), Color(0.055, 0.055, 0.09)],
	[Color(0.84, 1.0, 0.92), Color(0.5, 0.68, 0.74), Color(1.3, 1.0, 0.48), Color(0.04, 0.08, 0.07)],
	[Color(0.9, 0.97, 1.12), Color(0.62, 0.72, 0.96), Color(1.15, 0.9, 0.55), Color(0.16, 0.19, 0.27)],
	[Color(1.1, 0.92, 0.82), Color(0.68, 0.55, 0.6), Color(1.5, 0.82, 0.32), Color(0.09, 0.055, 0.05)],
	[Color(0.85, 1.02, 0.84), Color(0.46, 0.66, 0.58), Color(1.15, 1.05, 0.45), Color(0.045, 0.085, 0.065)],
	[Color(0.95, 0.85, 1.18), Color(0.6, 0.5, 0.95), Color(1.15, 0.78, 0.9), Color(0.035, 0.012, 0.075)],
	[Color(0.95, 0.9, 1.02), Color(0.54, 0.55, 0.86), Color(1.5, 0.95, 0.4), Color(0.065, 0.045, 0.095)],
	[Color(0.88, 0.98, 1.02), Color(0.5, 0.66, 0.84), Color(1.35, 1.0, 0.45), Color(0.05, 0.08, 0.1)],
	[Color(1.08, 0.9, 1.02), Color(0.72, 0.6, 0.84), Color(1.35, 0.92, 0.6), Color(0.11, 0.065, 0.1)],
]
## per land how deep it falls away towards the camera, how high the banks behind stand (metres),
## where water stands (99 = none), its colour, and the colour of the rock
const LIE := [
	[2.8, 1.2, 99.0, Color.BLACK, Color(1.25, 1.05, 0.88)],
	[2.2, 0.9, 99.0, Color.BLACK, Color(0.95, 1.1, 0.9)],
	[3.8, 1.6, 99.0, Color.BLACK, Color(1.25, 1.4, 1.75)],
	[1.8, 1.0, 99.0, Color.BLACK, Color(1.15, 0.9, 0.75)],
	[0.7, 0.6, -0.28, Color(0.05, 0.1, 0.08), Color(0.8, 1.0, 0.8)],
	[7.0, 2.2, 99.0, Color.BLACK, Color(0.95, 0.75, 1.5)],
	[1.4, 0.7, -0.7, Color(0.06, 0.08, 0.16), Color(1.2, 1.1, 1.1)],
	[0.9, 0.5, -0.32, Color(0.07, 0.12, 0.14), Color(1.1, 0.95, 0.7)],
	[1.6, 1.0, -0.85, Color(0.12, 0.08, 0.14), Color(1.2, 1.0, 1.05)],
]
const SKIRT := 18          ## cells of ground and thicket drawn around the map, beyond what the camera sees
const Places := preload("res://view/places.gd")

const LIGHT := "#include \"res://view/light.gdshaderinc\"\n"
const GROUND := """shader_type spatial;
render_mode unshaded;
uniform sampler2D tex0 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex1 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex2 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D where : filter_linear, repeat_disable;     // red, green, blue: which ground lies where
uniform vec2 size = vec2(96.0, 64.0);
uniform vec3 gain;
uniform vec3 soft;
uniform float ragged = 1.0;
uniform sampler2D paving : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 stone = vec3(1.0);
uniform vec2 shrine = vec2(-100.0);
varying vec3 at;
""" + LIGHT + """
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// two turns of the same picture, so the tiles do not show; calmed towards its mean colour
vec3 ground(sampler2D t, vec2 uv, vec2 dx, vec2 dy, float two, float calm) {
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * 0.83;
	vec3 a = two < 1.0 ? textureGrad(t, uv, dx, dy).rgb : vec3(0.0);
	vec3 b = two > 0.0 ? textureGrad(t, turn * uv + vec2(0.37, 0.61), turn * dx, turn * dy).rgb : vec3(0.0);
	return mix(mix(a, b, two), textureLod(t, uv, 6.0).rgb, min(calm + 0.12, 0.65));
}
void fragment() {
	vec2 p = at.xz;
	vec2 bent = p + (vec2(noise(p * 0.9), noise(p * 0.9 + 17.0)) - 0.5) * 1.5 * ragged + (vec2(noise(p * 3.1), noise(p * 3.1 + 5.0)) - 0.5) * 0.45 * ragged;
	vec4 lie = texture(where, bent / size);
	vec3 w = pow(lie.rgb, vec3(3.0));
	w /= max(w.r + w.g + w.b, 0.001);
	vec2 uv = p / 5.6;
	float two = smoothstep(0.42, 0.58, noise(p * 0.31 + 9.0));
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec3 c = vec3(0.0);                      // only the kinds that lie here are looked up
	if (w.r > 0.01) c += ground(tex0, uv, dx, dy, two, soft.x) * gain.x * w.r;
	if (w.g > 0.01) c += ground(tex1, uv, dx, dy, two, soft.y) * gain.y * w.g;
	if (w.b > 0.01) c += ground(tex2, uv, dx, dy, two, soft.z) * gain.z * w.b;
	c *= 0.86 + 0.28 * noise(p * 0.17);
	// paved courtyards: flagstones with broken edges, earth showing where stones are gone
	float paved = smoothstep(0.35, 0.65, lie.a + (noise(p * 1.4 + 3.0) - 0.5) * 0.9 + (noise(p * 4.0) - 0.5) * 0.35);
	float ring = length(p - shrine);
	if (paved > 0.0 || ring < 5.0) {
		vec3 slab = texture(paving, p / 4.2).rgb;
		slab = mix(slab, textureLod(paving, p / 4.2, 6.0).rgb, 0.25) * stone * (0.85 + 0.3 * noise(p * 0.45 + 31.0));
		c = mix(c, slab, paved);
		if (ring < 5.0) {                    // the carved circle the lantern stands in
			float a = atan(p.y - shrine.y, p.x - shrine.x);
			float band = max(smoothstep(0.13, 0.05, abs(ring - 2.3)), smoothstep(0.16, 0.07, abs(ring - 4.3)));
			float marks = step(3.05, ring) * step(ring, 3.55) * step(0.6, noise(vec2(a * 11.0, ring * 4.0)));
			float spoke = step(abs(fract(a / 6.2832 * 8.0) - 0.5), 0.025 * 4.0 / max(ring, 1.0)) * step(2.4, ring) * step(ring, 4.2);
			c = mix(c, slab * 1.25, step(ring, 5.0) * step(4.45, ring) + step(ring, 2.15));
			c *= 1.0 - 0.6 * max(band, max(marks, spoke));
		}
	}
	ALBEDO = cs_lit(c * 0.92 * COLOR.rgb, at);
}
"""
const CARD := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
varying vec3 at;
varying vec3 up_at;          // the same, raised along the card: tall things come up out of the mist below
varying flat float veil;     // how much of it is left out because it stands before the hero
""" + LIGHT + """
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float side = sign(dot(MODEL_MATRIX[0].xyz, vec3(1.0, 0.0, 0.0)));
	at = origin;
	up_at = vec3(origin.x, origin.y + max(VERTEX.y, 0.0) * sy * 0.8, origin.z);
	vec2 d = origin.xz - cs_hero.xz;
	float tall = sy + origin.y;          // what stands out above the floor
	veil = smoothstep(0.2, 1.2, d.y) * smoothstep(1.3 * sy + 2.0, 1.3 * sy, d.y) * smoothstep(5.0, 3.0, abs(d.x)) * step(1.4, tall);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(INV_VIEW_MATRIX[0].xyz * sx * side, 0.0), vec4(INV_VIEW_MATRIX[1].xyz * sy, 0.0), vec4(INV_VIEW_MATRIX[2].xyz, 0.0), vec4(origin, 1.0));
}
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5) discard;
	if (veil > 0.0 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy / 2.0), vec2(0.06711056, 0.00583715)))) < veil * 0.65) discard;
	ALBEDO = cs_lit(c.rgb, up_at) * mix(0.4, 1.0, smoothstep(0.0, 0.24, 1.0 - UV.y));       // darker towards the foot
}
"""
## the rock under a raised edge; UV: along the edge, metres below the top; UV2.x: its whole height
const FACE := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D rock : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D over : source_color, filter_linear_mipmap, repeat_enable;     // the ground hanging over the edge
uniform vec3 tint = vec3(1.0);
uniform float gain = 1.0;
varying vec3 at;
""" + LIGHT + """
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 c = texture(rock, vec2(UV.x / 6.5, UV.y / 3.25)).rgb * tint;
	float hang = 0.1 + 0.22 * texture(rock, vec2(UV.x / 1.7, 0.37)).r;
	float lip = smoothstep(hang + 0.04, hang - 0.04, UV.y);
	c = mix(c, textureLod(over, vec2(UV.x, UV.y) / 5.6, 4.0).rgb * gain * 1.15, lip);
	c *= 1.0 - 0.45 * smoothstep(hang + 0.35, hang, UV.y) * (1.0 - lip);          // shade under the overhang
	c *= 1.0 - 0.4 * smoothstep(0.55, 0.0, UV2.x - UV.y);                           // dark at the foot
	c *= mix(1.0, 0.62, smoothstep(0.0, 2.5, UV.y));
	ALBEDO = cs_lit(c * COLOR.rgb, at);
}
"""
const WATER := """shader_type spatial;
render_mode unshaded;
uniform vec3 tone : source_color;
uniform float moving = 1.0;
varying vec3 at;
""" + LIGHT + """
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float wave(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float t = TIME * moving * 0.35;
	// long flat ripples
	float a = wave(at.xz * vec2(0.5, 1.1) + vec2(t, t * 0.6));
	float b = wave(at.xz * vec2(1.1, 4.2) - vec2(t * 1.3, t * 0.4));
	float glint = smoothstep(0.62, 0.92, b) * smoothstep(0.35, 0.7, a);
	float near = cs_near(at);
	vec3 c = tone * (0.75 + 0.5 * a);
	c += glint * mix(vec3(0.07, 0.09, 0.16), vec3(0.4, 0.24, 0.08), near);
	ALBEDO = cs_fog(c * (1.0 + cs_colour * 0.4), vec3(at.x, 0.0, at.z), 0.75);
}
"""
## a hero or creature: a card that faces the camera, lit like the ground around it
const FIGURE := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec3 tint = vec3(1.0);
uniform vec3 flash = vec3(0.0);     // warning and hurt: on top of the light, so they always show
uniform float mirrored = 1.0;
uniform vec4 frame = vec4(0.0, 0.0, 1.0, 1.0);     // the box of the picture in its sheet
uniform float closer = 0.0;                           // drawn nearer, same size: the ground does not cut the feet
varying vec3 at;
""" + LIGHT + """
void vertex() {
	at = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 v = at + INV_VIEW_MATRIX[0].xyz * VERTEX.x * sx + INV_VIEW_MATRIX[1].xyz * VERTEX.y * sy;
	// The picture leans back to face the camera, into walls behind it. Same place on screen, but the
	// depth of a picture standing upright at the feet: slid along the line of sight.
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float t = clamp((at.z + 0.25 - cam.z) / (v.z - cam.z), 0.0, 1.0);
	t *= 1.0 - closer / length(at - cam);
	VERTEX = cam + (v - cam) * t;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.4) discard;
	vec2 step_ = vec2(1.6 * mirrored, 1.6) / vec2(textureSize(tex, 0)) * (frame.z < 1.0 ? 0.8 : 2.0);     // frames are smaller pictures: a thinner edge
	float rim = 1.0 - smoothstep(0.1, 0.6, textureLod(tex, UV - step_, 0.0).a);
	ALBEDO = cs_lit_figure(c.rgb * tint, at, 1.0 - (UV.y - frame.y) / frame.w, rim) + flash * (0.35 + c.rgb);
}
"""
## the shadow the sun throws: the same picture laid down on the ground, away from the upper left
const CAST := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float strength = 0.45;
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float x = VERTEX.x * length(MODEL_MATRIX[0].xyz);
	float y = max(VERTEX.y, 0.0) * length(MODEL_MATRIX[1].xyz);
	VERTEX = vec3(origin.x + x + y * 0.6, 0.04, origin.z - y * 0.55);
	MODELVIEW_MATRIX = VIEW_MATRIX;
}
void fragment() {
	ALBEDO = vec3(0.0, 0.0, 0.02);
	ALPHA = texture(tex, UV).a * strength;
}
"""
## the same for the scenery, which lies on ground of its own height
const CARD_CAST := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float strength = 0.4;
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float x = VERTEX.x * length(MODEL_MATRIX[0].xyz) * sign(MODEL_MATRIX[0].x);
	float y = max(VERTEX.y, 0.0) * length(MODEL_MATRIX[1].xyz);
	VERTEX = vec3(origin.x + x + y * 0.6, origin.y + 0.03, origin.z - y * 0.55);
	MODELVIEW_MATRIX = VIEW_MATRIX;
}
void fragment() {
	ALBEDO = vec3(0.0, 0.0, 0.02);
	ALPHA = texture(tex, UV).a * strength;
}
"""

var _info: Dictionary
var _figures := Figures.new()
var _merchant: Sprite3D
var _tex := {}
var _shaders := {}
static var _globals := false
var _scenery: Array[Node] = []
var _taken := {}          ## cells that something built stands on: nothing grows there
var _dist := PackedInt32Array()          ## see _distances
var _heights := PackedFloat32Array()     ## of the ground, for the same cells
var _gaps := PackedInt32Array()          ## see _fronts
var _inside := {}                        ## cells under the things that stand in rooms
var _figure: Sprite3D
var _pool: Array[Sprite3D] = []
var _of := {}             ## creature id -> its sprite: a death does not move everyone else to another one
var _idle: Array[Sprite3D] = []
var _shadows: MultiMeshInstance3D
var _disc_mesh: PlaneMesh
var _disc_mat: StandardMaterial3D
var _brush_tex: ImageTexture
var _lantern_card: Sprite3D
var _attack := 0.0
var _beat := 0
var _away := false
var _left := false


func _ready() -> void:
	_add_globals()
	# further back than the shapes of the retro look; a bit closer on small touch screens
	eye = Vector3(0, 9.4, 6.6) * (1.45 if DisplayServer.is_touchscreen_available() else 1.7)
	bar_tall = 0.19
	super._ready()
	sun.rotation_degrees = Vector3(-50, -35, 0)        # upper left front, as the painted shadows fall
	_info = JSON.parse_string(FileAccess.get_file_as_string("res://art/sprites.json"))
	for i in POOL:
		var s := _creature()
		s.visible = false
		_pool.append(s)
		add_child(s)
	_idle = _pool.duplicate()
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
	for i in POOL + 4:                 # all alike: set once, not with every drawn picture
		_shadows.multimesh.set_instance_color(i, Color.WHITE)
	_disc_mesh = disc
	_disc_mat = m
	for c in _lantern.get_children():
		if c is MeshInstance3D:
			c.visible = false
	(_gold.multimesh.mesh as QuadMesh).size *= 1.25
	(_gold.multimesh.mesh as QuadMesh).center_offset *= 1.25
	for node in _loot:
		(node.get_child(2) as MeshInstance3D).scale = Vector3.ONE * 1.3
	_lantern_card = _sprite()
	_lantern.add_child(_lantern_card)
	for c in _trader.get_children():
		c.queue_free()
	var merchant := _sprite()
	_show(merchant, "trader", 2.4, false)
	_merchant = merchant
	_trader.add_child(merchant)


## the values every painted material reads (view/light.gdshaderinc)
static func _add_globals() -> void:
	if _globals:
		return
	_globals = true
	RenderingServer.global_shader_parameter_add("cs_colour", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	for n: String in ["cs_hero", "cs_grey", "cs_cool", "cs_warm", "cs_mist", "cs_area"]:
		RenderingServer.global_shader_parameter_add(n, RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ONE)
	RenderingServer.global_shader_parameter_add("cs_flicker", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0)
	RenderingServer.global_shader_parameter_add("cs_lamps", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, PlaceholderTexture2D.new())


func _material(code: String, tex: Texture2D = null) -> ShaderMaterial:
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code
		_shaders[code] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	if tex != null:
		m.set_shader_parameter("tex", tex)
	return m


## a sprite for a creature or its body. On phones it keeps the soft shadow at its feet and drops the
## thrown one: half the cards to sort and draw in a crowd
func _creature() -> Sprite3D:
	var s := _sprite()
	if DisplayServer.is_touchscreen_available():
		(s.get_child(0) as Node3D).visible = false
	return s


## a standing figure; its first child is its shadow
func _sprite() -> Sprite3D:
	var s := _plain_sprite()
	s.material_override = _material(FIGURE)
	var cast := _plain_sprite()
	cast.material_override = _material(CAST)
	s.add_child(cast)
	return s


func _plain_sprite() -> Sprite3D:
	var s := Sprite3D.new()
	s.centered = false
	s.extra_cull_margin = 4.0        # the shaders turn and lay down the card
	return s


## a still picture, loaded when first shown: a land only holds what it uses in video memory
func _pic(name_: String) -> Texture2D:
	if not _tex.has(name_):
		_tex[name_] = load("res://art/%s.webp" % name_)
	return _tex[name_]


## puts a picture on a sprite with its feet on the node's place
func _show(s: Sprite3D, name_: String, tall: float, flip: bool, ref := "") -> void:
	Figures.still(s)
	var v: Array = _info[name_]
	for part: Sprite3D in [s, s.get_child(0)]:
		part.texture = _pic(name_)
		part.pixel_size = tall / float(_info[name_ if ref == "" else ref][1])
		part.flip_h = flip
		part.offset = Vector2(-(float(v[0]) - float(v[2])) if flip else -float(v[2]), -float(v[1]) * 0.03)
		var m: ShaderMaterial = part.material_override
		m.set_shader_parameter("tex", _pic(name_))
	(s.material_override as ShaderMaterial).set_shader_parameter("mirrored", -1.0 if flip else 1.0)


## writing a material value costs, also when it stays the same: a crowd mostly keeps its colours
func _tint(s: Sprite3D, tint: Color, flash := Color.BLACK) -> void:
	if s.get_meta("tint", Color.WHITE) == tint and s.get_meta("flash", Color.BLACK) == flash:
		return
	s.set_meta("tint", tint)
	s.set_meta("flash", flash)
	var m: ShaderMaterial = s.material_override
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("flash", Vector3(flash.r, flash.g, flash.b))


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
	f.node.position.y = 0.0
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
	if _figures.has(who):
		_figures.hero(figure, who, a, attack, _time, HERO_TALL)
		_tint(figure, Color(1.4, 1.4, 1.7) if a.safe > 0.0 else (Color(0.7, 0.66, 0.85) if a.dead else Color.WHITE))
		figure.scale = Vector3.ONE
		return
	var flip := left
	if a.whirl > 0.0:
		flip = fposmod(_time * 12.0, 2.0) < 1.0
	_show(figure, who + "_" + pose, HERO_TALL, flip, who + "_idle")
	_tint(figure, Color(1.4, 1.4, 1.7) if a.safe > 0.0 else Color.WHITE)
	figure.scale = Vector3.ONE
	if a.dead:                           # lies on the ground
		_show(figure, who + "_idle", HERO_TALL, left, who + "_idle")
		_tint(figure, Color(0.45, 0.42, 0.6))
		figure.scale = Vector3(1.15, 0.32, 1.0)


func _ground_mat() -> ShaderMaterial:
	var m := _material(GROUND)
	var looks: Array = GROUNDS[sim.zone]
	for i in 3:
		m.set_shader_parameter("tex%d" % i, load("res://art/%s.webp" % looks[i][0]))
	m.set_shader_parameter("gain", Vector3(looks[0][1], looks[1][1], looks[2][1]))
	m.set_shader_parameter("soft", Vector3(looks[0][2], looks[1][2], looks[2][2]))
	m.set_shader_parameter("size", Vector2(Map.W, Map.H))
	m.set_shader_parameter("ragged", 0.45 if sim.zone == Map.PADDY or sim.zone == Map.HAMLET else 1.0)
	m.set_shader_parameter("where", _where())
	m.set_shader_parameter("paving", load("res://art/paving.webp"))
	var tint: Color = Places.LANDS[sim.zone][0]
	m.set_shader_parameter("stone", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("shrine", Vector2(sim.map.end_x, sim.map.end_y))
	return m


## which ground lies in which cell: the path runs along the middle of the ways, the rest in soft patches
func _where() -> ImageTexture:
	var img := Image.create(Map.W, Map.H, false, Image.FORMAT_RGBA8)
	for y in Map.H:
		for x in Map.W:
			var patch := _noise(x / 6, y / 6) * 0.65 + _noise(x / 3 + 31, y / 3 + 7) * 0.35
			var col := Color(1, 0, 0) if patch < 0.55 else Color(0, 1, 0)
			if sim.zone == Map.PADDY:                  # plots of water between earth banks
				col = Color(0, 1, 0) if x % 7 == 0 or y % 6 == 0 or not _open_around(x, y) else Color(1, 0, 0)
			elif sim.zone == Map.HAMLET:               # cobbled yards
				col = Color(0, 1, 0) if patch > 0.62 else Color(1, 0, 0)
			col.a = 0.0
			img.set_pixel(x, y, col)
	var half := 0 if sim.zone == Map.BAMBOO or sim.zone == Map.PADDY else 1
	for q: Array in sim.map.paths:
		for y in range(mini(q[1], q[3]), maxi(q[1], q[3]) + half + 1):
			for x in range(mini(q[0], q[2]), maxi(q[0], q[2]) + half + 1):
				if x < Map.W and y < Map.H:
					img.set_pixel(x, y, Color(0, 0, 1, 0))
	# the courtyards: most of each room, more of them in the first and the last
	for room: Array in sim.map.rooms:
		var kind := int(room[4])
		var much: float = 1.0 if kind == 3 else Places.LANDS[sim.zone][1]
		if kind != 0 and kind != 3 and _noise(int(room[0]), int(room[1]) + 9) > much:
			continue
		for y in range(maxi(0, int(room[1]) - int(room[3])), mini(Map.H, int(room[1]) + int(room[3]) + 1)):
			for x in range(maxi(0, int(room[0]) - int(room[2])), mini(Map.W, int(room[0]) + int(room[2]) + 1)):
				var d := Vector2((x - int(room[0])) / (float(room[2]) + 0.5), (y - int(room[1])) / (float(room[3]) + 0.5))
				if pow(d.x, 4) + pow(d.y, 4) < 0.75 and sim.map.open_cell(x, y) and (kind == 3 or _noise(x + 3, y + 11) < 0.97):
					var at := img.get_pixel(x, y)
					at.a = 1.0
					img.set_pixel(x, y, at)
	return ImageTexture.create_from_image(img)


func _open_around(x: int, y: int) -> bool:
	for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if not sim.map.open_cell(x + o.x, y + o.y):
			return false
	return true


## for every cell of the map and the skirt around it: how many steps to the nearest floor (0 on it)
func _distances() -> PackedInt32Array:
	var wide := Map.W + SKIRT * 2
	var high := Map.H + SKIRT * 2
	var far := PackedInt32Array()
	far.resize(wide * high)
	far.fill(99)
	var queue := PackedInt32Array()
	for y in Map.H:
		for x in Map.W:
			if sim.map.open_cell(x, y):
				far[(y + SKIRT) * wide + x + SKIRT] = 0
				queue.append((y + SKIRT) * wide + x + SKIRT)
	var at := 0
	while at < queue.size():
		var i := queue[at]
		at += 1
		var x := i % wide
		var y := i / wide
		for j in range(maxi(0, y - 1), mini(high, y + 2)):
			for k in range(maxi(0, x - 1), mini(wide, x + 2)):
				var n := j * wide + k
				if far[n] > far[i] + 1:
					far[n] = far[i] + 1
					queue.append(n)
	return far


func _far(x: int, y: int) -> int:
	var i := x + SKIRT
	var j := y + SKIRT
	if i < 0 or j < 0 or i >= Map.W + SKIRT * 2 or j >= Map.H + SKIRT * 2:
		return 99
	return _dist[j * (Map.W + SKIRT * 2) + i]


## the height of the ground on a cell: the floor and what stands in rooms at 0, a drop towards the camera,
## banks in steps behind and beside
func _height_of(x: int, y: int) -> float:
	var far := _far(x, y)
	if far == 0 or (x >= 0 and y >= 0 and x < Map.W and y < Map.H and _inside.has(y * Map.W + x)):
		return 0.0
	var lie: Array = LIE[sim.zone]
	var n := _noise(x / 3 + 5, y / 3 + 2)
	if _front(x, y) < 99:
		# water is a ditch or a pool, not a flood: land again behind it (the marsh only in islands)
		if float(lie[2]) < 50.0 and far >= 3 and (sim.zone != Map.MARSH or n > 0.55):
			return 0.06
		return -float(lie[0]) * (0.85 + 0.3 * n)
	var steps := 1.0 + (0.9 if far >= 5 else 0.0) + (0.9 if far >= 10 else 0.0)
	return float(lie[1]) * (steps + (n - 0.5) * 0.6)


func _high(x: int, y: int) -> float:
	var i := clampi(x + SKIRT, 0, Map.W + SKIRT * 2 - 1)
	var j := clampi(y + SKIRT, 0, Map.H + SKIRT * 2 - 1)
	return _heights[j * (Map.W + SKIRT * 2) + i]


## where the corner between four cells stands: pushed about a little so that no edge is ruler-straight
func _bend(x: int, y: int) -> Vector2:
	var at := Vector2(x + (_noise(x * 3 + 1, y) - 0.5) * 0.5, y + (_noise(x, y * 3 + 2) - 0.5) * 0.5)
	# cut the steps of the floor's outline: where one or three of the four cells here are floor,
	# the corner moves towards the floor's side of the step
	var floors := 0
	var pull := Vector2.ZERO
	for c: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
		var on := _far(x + c.x, y + c.y) == 0
		floors += 1 if on else 0
		pull += (Vector2(c) + Vector2(0.5, 0.5)) * (1.0 if on else -1.0)
	if floors == 1 or floors == 3:
		at += pull * 0.28
	return at


## for every cell: how many cells to the north the floor is (within two columns, up to ten), 99 if it
## is not: such a cell lies on the camera's side of the floor
func _fronts() -> PackedInt32Array:
	var wide := Map.W + SKIRT * 2
	var high := Map.H + SKIRT * 2
	var north := PackedInt32Array()          # the same in the own column only
	north.resize(wide * high)
	north.fill(99)
	for i in wide:
		var last := -99
		for j in high:
			if j - last <= 10:
				north[j * wide + i] = j - last
			if _dist[j * wide + i] == 0:
				last = j
	var out := north.duplicate()
	for j in high:
		for i in wide:
			var n := j * wide + i
			for k in range(maxi(0, i - 2), mini(wide, i + 3)):
				if north[j * wide + k] < out[n]:
					out[n] = north[j * wide + k]
	return out


func _front(x: int, y: int) -> int:
	var i := x + SKIRT
	var j := y + SKIRT
	if i < 0 or j < 0 or i >= Map.W + SKIRT * 2 or j >= Map.H + SKIRT * 2:
		return 99
	return _gaps[j * (Map.W + SKIRT * 2) + i]


## how light the ground is at a corner between four cells
func _shade(x: int, y: int) -> float:
	var n := 0
	var near := 99
	for c: Vector2i in [Vector2i(x - 1, y - 1), Vector2i(x, y - 1), Vector2i(x - 1, y), Vector2i(x, y)]:
		var d := _far(c.x, c.y)
		n += 1 if d == 0 else 0
		near = mini(near, d)
	if n > 0:
		return 0.68 + 0.08 * n
	return clampf(0.72 - near * 0.09, 0.36, 0.64)


func _build_level() -> void:
	_figures.forget()
	_figures.use("trader")
	for a in sim.heroes:
		_figures.use("sam" if a.cls == Sim.SAMURAI else "yum")
	_of.clear()                          # creature numbers start again
	_idle = _pool.duplicate()
	for s in _pool:
		s.visible = false
		if s.has_meta("who"):
			s.remove_meta("who")
	for m: Sim.Mob in sim.mobs:
		_figures.use(NAMES[m.kind])
	_figures.use("creeper")              # these two are also born in the middle of a fight
	_figures.use("wisp")
	_floor.multimesh = null
	_walls.multimesh = null
	for n in _scenery:
		n.queue_free()
	_scenery.clear()
	_dist = _distances()
	_gaps = _fronts()
	var light: Array = LIGHTS[sim.zone]
	for i in 4:
		var c: Color = light[i]
		RenderingServer.global_shader_parameter_set(["cs_grey", "cs_cool", "cs_warm", "cs_mist"][i], Vector3(c.r, c.g, c.b))
	env.background_color = light[3]
	var props: Array = PROPS[sim.zone]
	var spots := {}
	for name_: String in props + [BLOCKS[sim.zone][0]]:
		spots[name_] = []
	_inside = {}                         # cells under the things that stand in rooms
	for q: Array in sim.map.blocks:
		for j in range(int(q[1]), int(q[1]) + int(q[3])):
			for i in range(int(q[0]), int(q[0]) + int(q[2])):
				_inside[j * Map.W + i] = true
		spots[BLOCKS[sim.zone][0]].append([Vector3(int(q[0]) + float(q[2]) * 0.5, 0.0, int(q[1]) + float(q[3]) * 0.8), float(BLOCKS[sim.zone][1])])
	var wide := Map.W + SKIRT * 2
	var high := Map.H + SKIRT * 2
	_heights = PackedFloat32Array()
	_heights.resize(wide * high)
	for j in high:
		for i in wide:
			_heights[j * wide + i] = _height_of(i - SKIRT, j - SKIRT)
	var ground := Node3D.new()
	add_child(ground)
	_scenery.append(ground)
	_build_ground(ground)
	var places := Places.new()
	var built := Node3D.new()
	add_child(built)
	_scenery.append(built)
	places.build(self, built)
	_taken = places.taken
	RenderingServer.global_shader_parameter_set("cs_area", Vector3(1.0 / wide, 1.0 / high, SKIRT))
	RenderingServer.global_shader_parameter_set("cs_lamps", places.light_map(Rect2(-SKIRT, -SKIRT, wide, high)))
	for y in range(-SKIRT, Map.H + SKIRT):
		for x in range(-SKIRT, Map.W + SKIRT):
			var far := _far(x, y)
			if far > 0 and far <= SKIRT and not (x >= 0 and y >= 0 and x < Map.W and y < Map.H and _inside.has(y * Map.W + x)) and not _taken.has(Vector2i(x, y)):
				_plant(spots, x, y, far)
	_scenery_shadows(spots)
	for kind: String in spots:
		var list: Array = spots[kind]
		if list.is_empty():
			continue
		var v: Array = _info[kind]
		var quad := QuadMesh.new()
		quad.size = Vector2(float(v[0]) / float(v[1]), 1.0)     # one metre tall, the foot at the origin
		quad.center_offset = Vector3(0, 0.47, 0)
		var card := _multi(quad, _material(CARD, _pic(kind)), list.size(), false)
		var near := list.filter(_casts)
		var cast := _multi(quad, _material(CARD_CAST, _pic(kind)), maxi(1, near.size()), false)
		for pair: Array in [[card, list], [cast, near]]:
			var part: MultiMeshInstance3D = pair[0]
			var of: Array = pair[1]
			part.multimesh.visible_instance_count = of.size()
			for i in of.size():
				var tall: float = of[i][1]
				var side := -1.0 if int(of[i][0].x) % 2 == 0 else 1.0
				part.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(tall * side, tall, tall)), of[i][0]))
			_scenery.append(part)


## the floor and the land around it as one piece, the rock faces between two heights, and water
func _build_ground(parent: Node3D) -> void:
	var wide := Map.W + SKIRT * 2
	var shade := PackedFloat32Array()                # one per corner
	shade.resize((wide + 1) * (Map.H + SKIRT * 2 + 1))
	var bend := PackedVector2Array()                 # where each corner stands
	bend.resize(shade.size())
	for y in range(-SKIRT, Map.H + SKIRT + 1):
		for x in range(-SKIRT, Map.W + SKIRT + 1):
			shade[(y + SKIRT) * (wide + 1) + x + SKIRT] = _shade(x, y)
			bend[(y + SKIRT) * (wide + 1) + x + SKIRT] = _bend(x, y)
	var points := PackedVector3Array()
	var colors_ := PackedColorArray()
	var face := PackedVector3Array()
	var face_colors := PackedColorArray()
	var face_uv := PackedVector2Array()
	var face_tall := PackedVector2Array()
	var order := PackedInt32Array([0, 1, 2, 0, 2, 3])
	for y in range(-SKIRT, Map.H + SKIRT):
		for x in range(-SKIRT, Map.W + SKIRT):
			if _far(x, y) > SKIRT:
				continue
			var h := _high(x, y)
			var over := h + 0.2
			var quad: Array[Vector3] = []
			var lights: Array[Color] = []
			for k in 4:
				var cx := x + (1 if k == 1 or k == 2 else 0)
				var cy := y + (1 if k >= 2 else 0)
				var light := shade[(cy + SKIRT) * (wide + 1) + cx + SKIRT]
				# a bank throws its shadow to the right and away, and darkens the ground at its foot
				var up_left := _high(cx - 1, cy - 1)
				var left := _high(cx - 1, cy)
				if up_left > over or left > over:
					light *= 0.55
				elif _high(cx, cy) > over or _high(cx, cy - 1) > over:
					light *= 0.72
				var at := bend[(cy + SKIRT) * (wide + 1) + cx + SKIRT]
				quad.append(Vector3(at.x, h, at.y))
				lights.append(Color(light, light, light))
			for k in order:
				points.append(quad[k])
				colors_.append(lights[k])
			# the edges to the right and towards the camera
			for side in 2:
				var other := _high(x + 1, y) if side == 0 else _high(x, y + 1)
				if absf(other - h) < 0.05:
					continue
				var top := maxf(h, other)
				var low := minf(h, other)
				var a := Vector2i(x + 1, y + side * 0) if side == 0 else Vector2i(x, y + 1)
				var b := Vector2i(x + 1, y + 1)
				# faces towards the camera and towards the sun are the light ones
				var bright := (1.0 if h > other else 0.75) if side == 1 else (0.6 if h > other else 1.05)
				var u0 := float(a.y if side == 0 else a.x)
				var corners: Array = [[a, top, u0], [b, top, u0 + 1.0], [b, low, u0 + 1.0], [a, top, u0], [b, low, u0 + 1.0], [a, low, u0]]
				for c: Array in corners:
					var at := bend[(c[0].y + SKIRT) * (wide + 1) + c[0].x + SKIRT]
					face.append(Vector3(at.x, c[1], at.y))
					face_colors.append(Color(bright, bright, bright))
					face_uv.append(Vector2(c[2], top - float(c[1])))
					face_tall.append(Vector2(top - low, 0.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors_
	_mesh_part(parent, arrays, _ground_mat())
	var lie: Array = LIE[sim.zone]
	var looks: Array = GROUNDS[sim.zone]
	if not face.is_empty():
		arrays[Mesh.ARRAY_VERTEX] = face
		arrays[Mesh.ARRAY_COLOR] = face_colors
		arrays[Mesh.ARRAY_TEX_UV] = face_uv
		arrays[Mesh.ARRAY_TEX_UV2] = face_tall
		var m := _material(FACE)
		var tint: Color = lie[4]
		m.set_shader_parameter("rock", load("res://art/cliff.webp"))
		m.set_shader_parameter("over", load("res://art/%s.webp" % looks[0][0]))
		m.set_shader_parameter("gain", looks[0][1])
		m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		_mesh_part(parent, arrays, m)
	if float(lie[2]) < 50.0:
		var plane := PlaneMesh.new()
		plane.size = Vector2(wide, Map.H + SKIRT * 2)
		var water := _material(WATER)
		water.set_shader_parameter("tone", lie[3])
		water.set_shader_parameter("moving", 0.0 if calm else 1.0)
		_part(parent, plane, water, Vector3(Map.W * 0.5, lie[2], Map.H * 0.5))


func _mesh_part(parent: Node3D, arrays: Array, mat: Material) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_part(parent, mesh, mat, Vector3.ZERO)


## what grows on a closed cell
func _plant(spots: Dictionary, x: int, y: int, far: int) -> void:
	var props: Array = PROPS[sim.zone]
	var n := _noise(x, y)
	var h := _high(x, y)
	var at := Vector3(x + 0.5 + (_noise(y, x) - 0.5) * 0.7, h, y + 0.5 + (_noise(x + 7, y + 3) - 0.5) * 0.7)
	# a card h tall hides about 1.3 h of the ground behind it: towards the camera nothing taller than that
	var gap := _front(x, y)
	var most := 99.0 if gap >= 99 else (gap - 0.5) / 1.3 - h        # down in a drop there is more room
	if n >= (0.5 if far <= 3 else 0.24):
		return
	# what stands in water is cut off flat: nothing there, in the marsh only stones and reeds at its surface
	var water: float = LIE[sim.zone][2]
	if water < 50.0 and h < water:
		if sim.zone == Map.MARSH and n < 0.16:
			at.y = water
			spots[props[0] if n < 0.09 else props[3]].append([at, (1.0 + n * 6.0) * SIZE.get(props[0], 1.0) if n < 0.09 else 0.5 + n])
		return
	var region := _noise(x / 8 + 3, y / 8 + 11)
	var kind := ""
	var tall := 0.0
	if n < 0.1:
		kind = props[3]
		tall = 0.9 + n * 4.0
	elif region < 0.45:
		kind = props[0]
		tall = 2.6 + n * 3.0
	elif region < 0.72:
		if not WIDE.has(props[1]) or n < (0.22 if far <= 3 else 0.15):
			kind = props[1]
			tall = 2.6 + n * 3.0
	elif n < 0.3:
		kind = props[2]
		tall = 2.2 + n * 3.0
	if kind == "":
		return
	tall *= SIZE.get(kind, 1.0) * (1.0 + 0.25 * clampf((far - 3) / 6.0, 0.0, 1.0))
	if tall > most:
		if most < 1.6 or WIDE.has(kind):          # a low one in front of the floor
			if n > 0.3:
				return
			kind = props[3]
			tall = minf((0.6 + n) * SIZE.get(kind, 1.0), maxf(0.5, most))
		else:
			tall = most
	spots[kind].append([at, tall])


## whether a thing stands close enough to the floor that its shadow shows
func _near_floor(spot: Array) -> bool:
	return _far(floori(spot[0].x), floori(spot[0].z)) <= 3


## whether its shadow has ground to fall on: to the right and away it may not be lower than its own foot
func _casts(spot: Array) -> bool:
	if not _near_floor(spot):
		return false
	var at: Vector3 = spot[0]
	var long: float = spot[1]
	for part: float in [0.4, 0.8]:
		if _high(floori(at.x + long * part * 0.6), floori(at.z - long * part * 0.55)) < at.y - 0.4:
			return false
	return true


## one soft shadow at the foot of every standing thing
func _scenery_shadows(spots: Dictionary) -> void:
	var list: Array = []
	for kind: String in spots:
		var v: Array = _info[kind]
		var wide := float(v[0]) / float(v[1])
		for spot: Array in spots[kind].filter(_near_floor):
			list.append([spot[0], float(spot[1]) * wide * 0.5])
	if list.is_empty():
		return
	var node := _multi(_disc_mesh, _disc_mat, list.size(), true)
	node.multimesh.visible_instance_count = list.size()
	for i in list.size():
		var r: float = list[i][1]
		var at: Vector3 = list[i][0]
		node.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(r, 1, r * 0.55)), at + Vector3(0, 0.015, 0)))
		node.multimesh.set_instance_color(i, Color(1, 1, 1, 0.8))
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
	RenderingServer.global_shader_parameter_set("cs_colour", _colour)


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
	_hero.position.y = 0.0               # the walk frames carry the bob
	_figures.corpses(dt)
	if _merchant != null and is_instance_valid(_merchant) and _figures.has("trader"):
		_figures.stand(_merchant, "trader", _time, 2.4)
	RenderingServer.global_shader_parameter_set("cs_hero", Vector3(sim.h.x, 0, sim.h.y))
	RenderingServer.global_shader_parameter_set("cs_flicker", 1.0 if calm else 0.95 + 0.07 * sin(_time * 9.0) + 0.04 * sin(_time * 23.0))
	if sim.lit or sim.lantern > 0.5:
		_show(_lantern_card, "lantern_lit", 3.0, false)
	else:
		_show(_lantern_card, "lantern_dark", 3.0, false)


func _draw_mobs() -> void:
	_beat += 1
	var s := 0
	_shadows.multimesh.set_instance_transform(s, Transform3D(Basis().scaled(Vector3(0.75, 1, 0.55)), Vector3(sim.h.x, 0.02, sim.h.y)))
	s += 1
	for f in _friends:
		var a := sim.heroes[f.slot]
		if a.here:
			_shadows.multimesh.set_instance_transform(s, Transform3D(Basis().scaled(Vector3(0.75, 1, 0.55)), Vector3(a.x, 0.02, a.y)))
			s += 1
	var near: Array[Sim.Mob] = []
	var kept := {}
	for m in sim.mobs:
		if near.size() >= POOL or absf(m.x - sim.h.x) > 22.0 or absf(m.y - sim.h.y) > 18.0:
			continue
		near.append(m)
		var had: Sprite3D = _of.get(m.id)
		if had != null:
			kept[m.id] = had
			_of.erase(m.id)
	for id: int in _of:                       # dead or out of sight
		var gone: Sprite3D = _of[id]
		gone.visible = false
		_idle.append(gone)
	_of = kept
	for m in near:
		var k := m.kind
		var sprite: Sprite3D = _of.get(m.id)
		if sprite == null:
			sprite = _idle.pop_back()
			_of[m.id] = sprite
		var t := _time * (7.0 if m.awake else 2.0) + m.id * 1.7
		var breathe := sin(t) * 0.07
		var swell := 1.0
		var tint := Color(1.08, 1.04, 1.2)
		var flash := Color.BLACK
		if m.wind > 0.0:
			swell = 1.18
			tint = Color(1.9, 0.55, 0.55)
			flash = Color(0.3, 0.02, 0.02)
		if m.hurt > 0.0:
			swell = 0.9
			flash = Color(0.75, 0.75, 0.85)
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
		if _figures.has(NAMES[k]):
			# the frames change eleven times a second at most: half the crowd is looked at per drawn
			# picture, and at once who winds up, is hit or has just been given this sprite
			if (m.id + _beat) & 1 == 0 or m.wind > 0.0 or m.hurt > 0.0 or int(sprite.get_meta("who", -1)) != m.id:
				var prey: Sim.Hero = sim.heroes[m.prey] if m.prey >= 0 and m.prey < sim.heroes.size() else sim.h
				_figures.mob(sprite, NAMES[k], m, Vector2(prey.x, prey.y), float(Sim.KINDS[k][5]), _time, tall)
			breathe = 0.0
		else:
			_show(sprite, NAMES[k], tall, sim.h.x < m.x)
		_tint(sprite, tint, flash)
		# one write, and none for who stands still: each moves the shadow as well
		var stand := Transform3D(Basis.from_scale(Vector3(swell * (1.0 - breathe), swell * (1.0 + breathe), 1.0)), Vector3(m.x, high, m.y))
		if sprite.transform != stand:
			sprite.transform = stand
		sprite.visible = true
		_life_bar(m, high + tall * swell * (1.0 + breathe), tall * 0.45)
		var r: float = float(Sim.KINDS[k][2]) * 2.1
		_shadows.multimesh.set_instance_transform(s, Transform3D(Basis.from_scale(Vector3(r, 1, r * 0.75)), Vector3(m.x, 0.03, m.y)))
		s += 1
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
		"hurt":
			_figures.struck(e[1], e[2], _time)
			super.event(e)
		"die":                           # the body falls, in a burst of black smoke with a violet heart
			if _figures.has(NAMES[int(e[3])]):
				_figures.fall(self, _creature, NAMES[int(e[3])], e[1], e[2])
			var big: float = 2.2 if int(e[3]) == Sim.BRUTE or int(e[3]) == Sim.MOTHER else (3.2 if int(e[3]) == Sim.ECLIPSE else 1.0)
			for i in 3:
				_smoke(Vector3(e[1], 0.25 + i * 0.12 * big, e[2]) + Vector3(sin(i * 2.4), 0, cos(i * 2.4)) * 0.4 * big, Color(0.07, 0.02, 0.12, 0.5), 0.55 * big, 0.4)
			_smoke(Vector3(e[1], 0.7 * big, e[2]), Color(0.72, 0.4, 1.0, 0.6), 0.45 * big, 0.2)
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
	_fx.append([node, m, 0.0, life, 0.8, color.a])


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
