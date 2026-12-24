// Indoor surfaces, drawn in the room's own directions: plaster, floorboards,
// tiles, carpet, concrete, brick, wood panelling and polished stone.
shader_type spatial;

uniform vec4 color : source_color = vec4(1.0);
uniform int kind = 0;   // 0 plaster, 1 boards, 2 tiles, 3 carpet, 4 concrete, 5 brick, 6 panelling, 7 marble
uniform float yaw = 0.0;
uniform vec3 origin = vec3(0.0);
varying vec3 at;
varying vec3 facing;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 turn(vec3 v) {
	return vec3(v.x * cos(yaw) - v.z * sin(yaw), v.y, v.x * sin(yaw) + v.z * cos(yaw));
}

// 1 inside a cell, 0 on the gap between cells. `w` is how much of the surface
// one pixel covers: as that nears the cell's size the pattern fades to flat.
float cells(vec2 p, vec2 size, float gap, vec2 w) {
	vec2 e = min(fract(p / size), 1.0 - fract(p / size)) * size;
	vec2 k = clamp((e - gap) / w + 0.5, vec2(0.0), vec2(1.0));
	k = mix(vec2(1.0), k, clamp(2.0 * gap / w, vec2(0.0), vec2(1.0)));
	k = mix(k, vec2(1.0), smoothstep(size * 0.12, size * 0.4, w));
	return k.x * k.y;
}

void vertex() {
	at = turn((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - origin);
	facing = turn(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
}

void fragment() {
	vec3 f = abs(facing);
	bool flat_side = f.y > 0.5;
	vec2 p = flat_side ? at.xz : (f.x > f.z ? at.zy : at.xy);
	vec2 w = max(fwidth(p), vec2(0.0001));
	float near = 1.0 - smoothstep(0.02, 0.09, max(w.x, w.y));
	vec3 c = color.rgb;
	float rough = 0.85;
	c *= 0.93 + 0.12 * noise(p * 0.6);
	if (kind == 1) {
		float row = floor(p.x / 0.22);
		vec2 q = vec2(p.x, p.y + hash(vec2(row, 1.0)) * 2.4);
		float id = hash(vec2(row, floor(q.y / 2.4)));
		float grain = mix(0.5, noise(vec2(q.x * 60.0, q.y * 2.2 + id * 40.0)), near);
		c *= mix(0.92, 0.78 + 0.28 * id, near) * (0.86 + 0.24 * grain) * mix(0.45, 1.0, cells(q, vec2(0.22, 2.4), 0.004, w));
		rough = 0.5 + 0.2 * grain;
	} else if (kind == 2) {
		float k = cells(p, vec2(0.6), 0.005, w);
		c *= (0.93 + 0.1 * hash(floor(p / 0.6))) * mix(0.68, 1.0, k);
		rough = mix(0.8, 0.3, k);
	} else if (kind == 3) {
		c *= 0.8 + 0.32 * noise(p * 55.0) * (1.0 - smoothstep(0.004, 0.03, fwidth(p.x))) + 0.08 * noise(p * 3.0);
		rough = 1.0;
	} else if (kind == 4) {
		c *= 0.76 + 0.3 * noise(p * 1.3) + 0.12 * noise(p * 9.0);
		c *= mix(0.6, 1.0, cells(p, vec2(3.0), 0.008, w));
		rough = 0.75;
	} else if (kind == 5) {
		float row = floor(p.y / 0.13);
		vec2 q = vec2(p.x + mod(row, 2.0) * 0.17, p.y);
		float k = cells(q, vec2(0.34, 0.13), 0.007, w);
		c = mix(vec3(dot(c, vec3(0.5))) * 1.05, c * mix(0.97, 0.76 + 0.42 * hash(vec2(floor(q.x / 0.34), row)), near), k);
		rough = 0.95;
	} else if (kind == 6 && !flat_side) {
		vec2 size = vec2(1.1, 1.5);
		vec2 e = min(fract(p / size), 1.0 - fract(p / size)) * size;
		float d = min(e.x, e.y);
		c *= 0.86 + 0.2 * noise(vec2(p.x * 34.0, p.y * 2.0));
		c *= 1.0 - 0.35 * smoothstep(0.03, 0.0, abs(d - 0.12)) + 0.18 * smoothstep(0.02, 0.0, abs(d - 0.16));
		rough = 0.45;
	} else if (kind == 7) {
		// Each slab is cut differently; the veins are faint and wander one way.
		vec2 slab = floor(p / 1.5);
		vec2 q = p + hash(slab) * 17.0;
		q = vec2(q.x * 0.8 + q.y * 0.6, q.y * 0.8 - q.x * 0.6);
		float bend = noise(q * 1.7) * 1.1 + noise(q * 5.0) * 0.35 + noise(q * 13.0) * 0.1;
		float v = abs(fract(q.x * 0.45 + bend * 0.6) - 0.5);
		c *= 0.95 + 0.06 * noise(q * 2.4);
		c *= 1.0 - 0.16 * noise(q * 0.9 + 4.0) * (1.0 - smoothstep(0.0, 0.07, v));
		c *= mix(0.72, 1.0, cells(p, vec2(1.5), 0.003, w));
		rough = 0.16;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
}
