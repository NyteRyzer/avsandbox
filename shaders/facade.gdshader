// Building walls seen from any distance. Every building gets whole bays and
// floors fitted to its own size and turned with it; the wall is real brick or
// stone and there are rooms behind the glass, some lit at night.
shader_type spatial;

uniform vec4 tint : source_color = vec4(1.0);
uniform int style = 0;        // 0 brick, 1 stone piers, 2 curtain wall, 3 ribbon windows
uniform sampler2D brick : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night = 0.0;
uniform float neon = 0.0;
uniform float roughness_value = 0.8;
uniform float metallic_value = 0.0;

varying vec2 at;              // metres along the wall and up from its foot
varying flat vec2 extent;
varying flat float seed;
varying flat float roof;
varying vec3 ray;             // eye to surface: along, up, outward

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 n = abs(NORMAL);
	roof = n.y > 0.7 ? 1.0 : 0.0;
	bool side = n.x > n.z;
	vec3 q = (VERTEX + 0.5) * size;
	at = roof > 0.5 ? q.xz : vec2(side ? q.z : q.x, q.y);
	extent = roof > 0.5 ? size.xz : vec2(side ? size.z : size.x, size.y);
	vec3 o = MODEL_MATRIX[3].xyz;
	seed = hash(floor(o.xz * 0.5) + 3.0);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	vec3 along = normalize(side ? MODEL_MATRIX[2].xyz : MODEL_MATRIX[0].xyz);
	ray = vec3(dot(w, along), w.y, dot(w, normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz)));
}

// 1 inside the box from a to b, with soft edges about a pixel wide
float box(vec2 p, vec2 a, vec2 b, vec2 soft) {
	vec2 s = smoothstep(a - soft, a + soft, p) * (1.0 - smoothstep(b - soft, b + soft, p));
	return s.x * s.y;
}

void fragment() {
	vec3 paint = tint.rgb * (0.86 + 0.28 * seed);
	vec3 rock = texture(stone, at / 5.0 + seed).rgb / max(textureLod(stone, vec2(0.5), 12.0).rgb, vec3(0.05));
	if (roof > 0.5) {
		ALBEDO = vec3(0.16, 0.165, 0.17) * rock;
		ROUGHNESS = 0.95;
	} else {
		float bay_w = style == 0 ? 2.6 : (style == 1 ? 3.0 : (style == 2 ? 1.7 : 4.2));
		vec2 count = max(vec2(1.0), round(extent / vec2(bay_w, 3.2)));
		vec2 cell = extent / count;
		vec2 g = at / cell;
		vec2 id = min(floor(g), count - 1.0);
		vec2 p = (g - id) * cell;                         // metres inside this bay
		vec2 soft = max(fwidth(at) * 0.7, vec2(0.004));
		float far = smoothstep(0.25, 0.8, max(soft.x / cell.x, soft.y / cell.y));

		vec2 lo; vec2 hi;
		if (style == 0) { lo = vec2(cell.x * 0.5 - 0.62, 0.85); hi = vec2(cell.x * 0.5 + 0.62, 2.65); }
		else if (style == 1) { lo = vec2(0.5, 0.75); hi = vec2(cell.x - 0.5, cell.y - 0.12); }
		else if (style == 2) { lo = vec2(0.05, 0.5); hi = vec2(cell.x - 0.05, cell.y - 0.05); }
		else { lo = vec2(0.06, 1.0); hi = vec2(cell.x - 0.06, 2.65); }
		float open = box(p, lo, hi, soft);

		// The wall
		vec3 tex_b = texture(brick, at / 2.6).rgb;
		vec3 mean_b = max(textureLod(brick, vec2(0.5), 12.0).rgb, vec3(0.04));
		float grain = dot(tex_b, vec3(0.333)) / dot(mean_b, vec3(0.333));
		vec3 wall = style == 0 ? paint * mix(vec3(grain), tex_b / mean_b, 0.35) : paint * mix(vec3(1.0), rock, 0.8);
		vec3 trim = mix(paint, vec3(0.62, 0.6, 0.55), 0.55) * rock;
		if (style == 0) {
			float dress = box(p, vec2(lo.x - 0.16, lo.y - 0.16), vec2(hi.x + 0.16, lo.y), soft)
				+ box(p, vec2(lo.x - 0.16, hi.y), vec2(hi.x + 0.16, hi.y + 0.24), soft);
			wall = mix(wall, trim, min(dress, 1.0));
		} else if (style == 1) {
			float pier = 1.0 - box(p, vec2(0.36, -1.0), vec2(cell.x - 0.36, cell.y + 1.0), soft);
			wall *= mix(0.74, 1.08, pier);
			wall *= 1.0 - 0.35 * box(p, vec2(0.36, -1.0), vec2(0.48, cell.y + 1.0), soft);
		} else if (style == 3) {
			wall *= 1.0 - 0.3 * box(p, vec2(-1.0, 0.0), vec2(cell.x + 1.0, 0.06), soft);
		} else {
			wall = paint * 0.5;
		}
		// Heavier courses at the foot, a cornice at the top, rain streaks between
		float top = extent.y - at.y;
		if (extent.y > 9.0 && style != 2) {
			float band = 1.0 - smoothstep(0.9 - soft.y, 0.9 + soft.y, top);
			wall = mix(wall, trim * 1.05, band);
			open *= 1.0 - band;
			wall *= 1.0 - 0.45 * box(vec2(top, 0.5), vec2(0.9, 0.0), vec2(1.15, 1.0), vec2(soft.y));
			float course = 1.0 - smoothstep(0.0, 1.0, abs(mod(id.y, 5.0) - 4.0));
			wall = mix(wall, trim, course * box(p, vec2(-1.0, cell.y - 0.22), vec2(cell.x + 1.0, cell.y + 0.1), soft) * 0.8);
		}
		float streak = texture(stone, vec2(at.x / 3.0, at.y / 40.0) + seed).r;
		wall *= 0.8 + 0.35 * streak;
		wall *= 0.72 + 0.28 * smoothstep(0.0, 5.0, at.y);

		// The window: frame, then a room seen through the glass
		vec2 w = p - lo;
		vec2 span = hi - lo;
		float bar = 0.055;
		float pane = box(p, lo + bar, hi - bar, soft);
		if (style == 0) {
			pane *= 1.0 - box(vec2(p.x, p.y), vec2(-1.0, lo.y + span.y * 0.5 - 0.035), vec2(99.0, lo.y + span.y * 0.5 + 0.035), soft);
		} else if (style == 1 || style == 3) {
			float third = abs(fract(w.x / span.x * 3.0 + 0.5) - 0.5) * span.x / 3.0;
			pane *= smoothstep(0.03 - soft.x, 0.03 + soft.x, third);
		}
		vec2 key = id + floor(seed * 97.0) + 11.0;
		float luck = hash(key);
		vec3 dir = ray;
		dir.z = min(dir.z, -0.02 * length(dir));
		vec3 room = vec3(cell, 4.5);
		vec3 hit = vec3((dir.x > 0.0 ? room.x - p.x : -p.x) / (abs(dir.x) < 0.0001 ? 0.0001 : dir.x),
			(dir.y > 0.0 ? room.y - p.y : -p.y) / (abs(dir.y) < 0.0001 ? 0.0001 : dir.y), room.z / -dir.z);
		float t = min(hit.x, min(hit.y, hit.z));
		vec3 end = vec3(p, 0.0) + dir * t;
		vec3 decor = mix(vec3(0.62, 0.56, 0.47), vec3(0.45, 0.52, 0.58), hash(key + 5.0));
		vec3 inside = decor * 0.8;
		if (hit.y <= t) inside = dir.y > 0.0 ? vec3(0.85) : vec3(0.26, 0.18, 0.12);
		else if (hit.z <= t) {
			inside = decor;
			vec2 item = vec2(hash(key + 9.0) * 0.6, 0.0) * room.xy;
			inside = mix(inside, vec3(0.13, 0.1, 0.09), box(end.xy, item, item + vec2(1.1, 1.0 + luck), vec2(0.03)));
		}
		inside *= 1.0 - 0.13 * clamp(-end.z, 0.0, 4.5);
		float drop = hash(key + 2.0);
		float blind = drop > 0.45 ? smoothstep(-soft.y, soft.y, p.y - (hi.y - span.y * (drop - 0.45) * 1.5)) : 0.0;
		inside = mix(inside, vec3(0.72, 0.7, 0.64) * (0.8 + 0.2 * step(0.5, fract(p.y * 9.0)) * (1.0 - far)), blind);
		float lit = step(style == 2 ? 0.62 : 0.55, luck);
		vec3 lamp = mix(vec3(1.0, 0.74, 0.42), vec3(0.8, 0.9, 1.0), step(0.75, hash(key + 3.0)));
		if (neon > 0.5) {
			lamp = luck > 0.85 ? vec3(0.23, 1.0, 1.0) : (luck > 0.7 ? vec3(1.0, 0.31, 0.85) : vec3(0.6, 0.42, 1.0));
		}
		float fres = 0.12 + 0.88 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		vec3 sky = mix(vec3(0.3, 0.36, 0.42), vec3(0.5, 0.64, 0.8), clamp(at.y / 60.0 + 0.25, 0.0, 1.0));
		vec3 glass_tint = style == 2 ? mix(vec3(0.55), tint.rgb * 1.7, 0.75) : vec3(0.62, 0.68, 0.7);
		vec3 glass = inside * glass_tint * 0.42;
		glass = mix(glass, sky, (style == 2 ? 0.25 : 0.1) + fres * 0.6);
		glass = mix(glass, glass * 0.12, night);
		// A set-back window is shaded by the wall above and beside it
		float shade = mix(0.45, 1.0, smoothstep(0.0, 0.4, hi.y - p.y)) * mix(0.7, 1.0, smoothstep(0.0, 0.15, w.x));
		glass *= style == 2 ? 1.0 : shade;
		vec3 frame = style == 0 ? vec3(0.7, 0.68, 0.62) * shade : vec3(0.12, 0.125, 0.135);
		// Far off, everything settles to its average instead of shimmering
		float cover = clamp((hi.x - lo.x) * (hi.y - lo.y) / (cell.x * cell.y), 0.0, 1.0);
		open = mix(open, cover, far);
		pane = mix(pane, 0.8, far);
		float clear = open * pane;
		ALBEDO = mix(wall, mix(frame, glass, pane), open);
		ROUGHNESS = mix(roughness_value, 0.1, clear);
		METALLIC = mix(metallic_value, 0.25, clear);
		SPECULAR = mix(0.35, 0.6, clear);
		EMISSION = lamp * (0.25 + 0.75 * inside) * lit * night * clear * 1.5;
	}
}
