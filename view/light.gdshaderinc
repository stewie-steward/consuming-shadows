// One light for the painted world, shared by ground, scenery and figures.
// The sun stands upper left in front (elevation about 50 degrees), a warm lantern goes with the hero,
// far away it is cool and misty, and the colour is drained until the lantern of the province burns.
// The global values are set by view/painted.gd.
global uniform vec3 cs_hero;      // where the own hero stands
global uniform float cs_colour;   // 0 drained, 1 the colour is back
global uniform vec3 cs_grey;      // the drained colour of this land
global uniform vec3 cs_cool;      // light far from the hero
global uniform vec3 cs_warm;      // light of the lantern near the hero
global uniform vec3 cs_mist;      // what the distance fades into
global uniform sampler2D cs_lamps : filter_linear, repeat_disable;  // the braziers' light, seen from above
global uniform vec3 cs_area;      // that picture: 1 / width, 1 / depth in metres, cells beyond the map
global uniform float cs_flicker;  // how high the fires stand just now, about 1

float cs_near(vec3 p) { return smoothstep(10.0, 1.0, distance(p.xz, cs_hero.xz)); }

// warm light of the fires at a point; none down in the drops
float cs_lamp(vec3 p) {
	float l = textureLod(cs_lamps, (p.xz + vec2(cs_area.z)) * cs_area.xy, 0.0).r;
	return l * cs_flicker * smoothstep(-2.0, -0.2, p.y);
}

vec3 cs_drain(vec3 c, float keep) {
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(g * cs_grey, c, clamp(keep + cs_colour, 0.0, 1.0));
}

// mist: thicker with the distance from the hero (most to the far side) and below the ground
vec3 cs_fog(vec3 c, vec3 p, float most) {
	vec2 d = p.xz - cs_hero.xz;
	float far = smoothstep(6.0, 19.0, length(vec2(d.x * 0.75, d.y < 0.0 ? d.y * 1.25 : d.y * 0.8)));
	float deep = smoothstep(-0.2, -3.2, p.y);
	return mix(c, cs_mist, max(far, deep) * most);
}

// ground and scenery
vec3 cs_lit(vec3 c, vec3 p) {
	float near = cs_near(p);
	float lamp = cs_lamp(p);
	vec3 v = cs_drain(c, 0.25 + 0.6 * max(near, min(lamp * 1.5, 1.0)));
	v *= cs_cool + near * cs_warm * 0.7 + lamp * vec3(1.7, 0.88, 0.38) + cs_colour * 0.35;
	return cs_fog(v, p, 0.85 - 0.5 * min(lamp, 1.0));
}

// figures: the same light with a floor under it, so black creatures stay readable on dark ground;
// height runs from 0 at the feet to 1 at the head, rim is the lit upper left edge (0 or 1)
vec3 cs_lit_figure(vec3 c, vec3 p, float height, float rim) {
	float near = cs_near(p);
	float lamp = cs_lamp(p);
	vec3 v = cs_drain(c, 0.6 + 0.3 * near);
	vec3 light = max(cs_cool * 1.45, vec3(0.8)) + near * cs_warm * 0.3 + lamp * vec3(0.75, 0.38, 0.12) + cs_colour * 0.15;
	v *= light * mix(0.62, 1.08, smoothstep(0.0, 0.55, height));
	vec3 edge = mix(cs_cool * vec3(0.55, 0.62, 0.8), cs_warm * vec3(0.55, 0.5, 0.45), near);
	v += rim * edge * 0.4 + v * rim * 0.45;
	return cs_fog(v, p, 0.55);
}
