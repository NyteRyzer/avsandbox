shader_type spatial;
render_mode cull_disabled;
// Cloth for the garments cut by tools/tailor.gd. CUSTOM0 = rest position on the
// body + part (0 cloth, 1 trim, 2 metal, 3 sole); UV.x = metres to the edge.
uniform vec3 color : source_color = vec3(0.4);
uniform vec3 trim : source_color = vec3(0.2);
uniform vec3 metal : source_color = vec3(0.7, 0.68, 0.62);
uniform vec3 mark : source_color = vec3(0.9);
uniform int fabric = 0;     // 0 knit 1 twill 2 leather 3 suit 4 plate 6 hair
uniform int emblem = 0;     // 0 none 1 diamond 2 ring 3 wave 4 bars
uniform float neck_y = 1.5;
uniform float glow = 0.0;
uniform float sway = 0.0;
uniform float lamp = 0.0;           // lenses that shine
uniform sampler2D badge_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float badge_size = 0.0;     // > 0: cut to the emblem's outline
uniform bool badge_flip = false;
uniform float lift = 0.0;
varying vec3 rest;
varying flat float part;

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.99, 78.23, 37.72))) * 43758.5); }
float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	rest = CUSTOM0.xyz;
	part = CUSTOM0.w;
	VERTEX += NORMAL * lift;
	if (sway > 0.0) {
		float v = clamp((neck_y - rest.y - 0.1) / 1.1, 0.0, 1.0);
		VERTEX.z -= sway * v * v * (0.09 + 0.06 * sin(TIME * 2.3 + rest.x * 6.0 + v * 3.0));
		VERTEX.x += sway * v * v * 0.03 * sin(TIME * 1.7 + v * 4.0);
	}
}

void fragment() {
	int id = int(part + 0.5);
	vec3 c = id == 1 ? trim : (id == 2 ? metal : (id == 3 ? vec3(0.05) : color));
	float near = 1.0 - smoothstep(1.2, 3.2, length(VERTEX));   // threads only up close
	float rough = 0.88, shine = 0.0;
	vec3 bend = vec3(0.0);
	if (id < 2) {
		// Soft creases, then the weave.
		vec3 q = rest * vec3(16.0, 24.0, 16.0);
		float h = noise(q);
		float deep = fabric == 3 ? 0.05 : (fabric == 2 ? 0.2 : 0.28);
		bend = (vec3(noise(q + vec3(0.3,0,0)), noise(q + vec3(0,0.3,0)), noise(q + vec3(0,0,0.3))) - h) * deep * 2.0;
		c *= 0.93 + 0.14 * h;
		vec2 w = vec2(rest.x + rest.z, rest.y) * 900.0;
		if (fabric == 0) c *= 1.0 + near * 0.10 * sin(w.x) * sin(w.y);
		if (fabric == 1) c *= 1.0 + near * 0.13 * sin(w.x + w.y);
		if (fabric == 2) { rough = 0.48 + 0.2 * h; c *= 1.0 - near * 0.15 * noise(rest * 420.0); }
		if (fabric == 3) {
			rough = 0.55;
			vec2 g = abs(fract(vec2(w.x + w.y * 0.58, w.x - w.y * 0.58) / 16.0) - 0.5);
			c *= 1.0 - near * 0.16 * smoothstep(0.40, 0.48, max(g.x, g.y));
		}
		if (fabric == 4) {
			// Painted plate: satin, with worn bright edges and small scuffs.
			rough = 0.34 + 0.18 * h; shine = 0.55; bend *= 0.15;
			c = mix(c * 1.5 + 0.10, c, smoothstep(0.002, 0.009, UV.x));
			c *= 1.0 - 0.12 * smoothstep(0.72, 0.95, noise(rest * 340.0)) * noise(rest * 25.0);
		}
		if (fabric == 5) { rough = 0.2 + 0.14 * h; shine = 0.92; bend *= 0.08; c *= 1.25; }
		if (fabric == 6) {
			float s = noise(vec3(rest.x * 260.0, rest.y * 9.0, rest.z * 260.0));
			float lock = noise(vec3(rest.x * 60.0, rest.y * 5.0, rest.z * 60.0));
			c *= 0.55 + 0.5 * s + 0.35 * lock; rough = 0.5; bend *= 0.6;
		}
		if (fabric == 7) {
			vec3 k = rest * 150.0;
			float s = noise(k) * 0.65 + noise(k * 2.3) * 0.35;
			c *= 0.35 + 1.3 * s; rough = 0.85;
			bend = (vec3(noise(k + vec3(0.4,0,0)), noise(k + vec3(0,0.4,0)), noise(k + vec3(0,0,0.4))) - noise(k)) * 1.6;
		}
		// Seam crease and a line of stitches just inside every edge.
		float e = UV.x;
		if (fabric < 4) c *= 0.72 + 0.28 * smoothstep(0.0, 0.004, e);
		if (fabric < 4 && badge_size == 0.0 && e > 0.0055 && e < 0.0078 && fract((rest.x + rest.y + rest.z) * 90.0) < 0.62) c = mix(c, c * 1.6 + 0.06, 0.6 * near);
	} else if (id == 2) {
		rough = 0.32; shine = 0.75;
	}
	float lit = 0.0;
	if (emblem > 0 && id == 0 && rest.z > 0.0) {
		vec2 e = vec2(rest.x, rest.y - (neck_y - 0.2)) / 0.055;
		bool on = false;
		if (emblem == 1) on = abs(e.x) + abs(e.y) < 1.0 && abs(e.x) + abs(e.y) > 0.4;
		if (emblem == 2) on = abs(length(e) - 0.8) < 0.18 || length(e) < 0.25;
		if (emblem == 3) on = abs(e.x) < 1.2 && abs(mod(e.y + 0.3 * sin(e.x * 4.0), 0.6) - 0.3) < 0.13 && abs(e.y) < 0.9;
		if (emblem == 4) on = abs(e.x) < 1.0 && abs(e.y) < 0.4 + 0.5 * abs(e.x) && fract(e.x * 1.5 + 0.25) < 0.5;
		if (on) { c = mark; rough = 0.4; lit = glow; }
	}
	if (id == 1 && lamp > 0.0) { lit = lamp; rough = 0.2; }
	if (badge_size > 0.0) {
		vec2 b = vec2(rest.x * (badge_flip ? -1.0 : 1.0), (neck_y - 0.17 - rest.y) * (badge_flip ? -1.0 : 1.0)) / badge_size + 0.5;
		vec4 t = texture(badge_tex, b);
		if (t.a < 0.5 || rest.z < 0.0) discard;
		c = t.rgb; rough = 0.42; shine = 0.15;
	}
	if (!FRONT_FACING) c *= 0.45;
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = shine;
	NORMAL = normalize(NORMAL - (VIEW_MATRIX * vec4(bend, 0.0)).xyz);
	EMISSION = c * lit;
}
