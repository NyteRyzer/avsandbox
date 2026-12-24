// Asphalt with painted markings, worked out from the ribbon's UVs (metres from
// the centre line, metres along).
shader_type spatial;
render_mode skip_vertex_transform;

uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int mode = 0;          // 0 city street, 1 highway, 2 bridge along x, 3 bridge along z, 4 bare
uniform vec2 centre = vec2(0.0);
varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// A painted line, faded instead of shimmering once it is thinner than a pixel.
float line(float x, float half_width) {
	float w = max(fwidth(x), 0.0001);
	return (1.0 - smoothstep(half_width - w * 0.5, half_width + w * 0.5, abs(x))) * min(1.0, half_width * 2.0 / w);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz * 1.0003;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	float yellow = 0.0;
	float white = 0.0;
	if (mode == 0) {
		// UV: metres from the centre line, metres along. UV2: the street's
		// length, and which ends (1, 2) meet a junction.
		float across = UV.x;
		bool far_end = UV.y > UV2.x * 0.5;
		float ends = floor(UV2.y + 0.5);
		bool junction = far_end ? ends > 1.5 : mod(ends, 2.0) > 0.5;
		float to_end = junction ? (far_end ? UV2.x - UV.y : UV.y) - 8.0 : 99.0;
		if (to_end > 6.0) {
			yellow = max(line(across - 0.16, 0.06), line(across + 0.16, 0.06));
			white = line(abs(across) - 5.3, 0.06) * step(fract(UV.y / 6.0), 0.5);
		}
		if (to_end > 1.2 && to_end < 4.2) {
			white = step(abs(fract(across / 1.25) - 0.5), 0.26) * step(abs(across), 7.4);
		}
		// Stop line on the incoming side only.
		if ((across > 0.0) == far_end && abs(across) > 0.4 && abs(across) < 5.2) {
			white = max(white, line(to_end - 5.2, 0.22));
		}
	} else if (mode < 4) {
		float across = mode == 1 ? UV.x : (mode == 2 ? p.y - centre.y : p.x - centre.x);
		float along = mode == 1 ? UV.y : (mode == 2 ? p.x : p.y);
		float edge = mode == 1 ? 6.2 : 7.4;
		yellow = max(line(across - 0.16, 0.06), line(across + 0.16, 0.06) * step(fract(along / 12.0), 0.5));
		white = line(abs(across) - edge, 0.08);
	}
	float wear = 0.55 + 0.45 * noise(p * 1.7);
	vec3 c = texture(asphalt, p / 9.0).rgb;
	c = mix(c, vec3(dot(c, vec3(0.333))), 0.4);
	c *= 0.55 + 0.38 * noise(p * 0.13) + 0.12 * noise(p * 0.6);
	// Repair patches.
	vec2 cell = floor(p / vec2(11.0, 7.0));
	c *= hash(cell) > 0.93 ? 0.72 : 1.0;
	c = mix(c, vec3(0.62, 0.45, 0.08), clamp(yellow, 0.0, 1.0) * wear);
	c = mix(c, vec3(0.58), clamp(white, 0.0, 1.0) * wear);
	ALBEDO = c * tint.rgb;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
