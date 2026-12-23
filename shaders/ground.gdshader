// The countryside: painted colours broken up by noise at three sizes, with
// ploughed fields where the paint says farmland (vertex alpha). The surface is
// pushed slightly away from the camera so streets on top never flicker.
shader_type spatial;
render_mode skip_vertex_transform;

uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz * 1.001;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	float dist = length(VERTEX);
	vec3 c = COLOR.rgb;
	if (COLOR.a > 0.4) {
		// Fields: each has its own crop, rows, and a hedge round it.
		vec2 size = vec2(150.0, 110.0);
		vec2 cell = floor(p / size);
		vec2 in_field = fract(p / size) * size;
		float crop = hash(cell);
		vec3 field = crop < 0.3 ? vec3(0.52, 0.47, 0.30) : (crop < 0.6 ? vec3(0.34, 0.39, 0.23) : (crop < 0.8 ? vec3(0.40, 0.34, 0.27) : vec3(0.41, 0.44, 0.29)));
		float across = hash(cell + 3.1) < 0.5 ? p.x : p.y;
		float rows = 0.5 + 0.5 * sin(across * 2.6);
		field *= mix(1.0, 0.78 + 0.3 * rows, 1.0 - smoothstep(60.0, 260.0, dist));
		vec2 edge = min(in_field, size - in_field);
		field = mix(vec3(0.24, 0.31, 0.15), field, smoothstep(1.5, 3.5, min(edge.x, edge.y)));
		c = mix(c, field, smoothstep(0.4, 0.75, COLOR.a));
	}
	float n = noise(p * 0.021) * 0.5 + noise(p * 0.11) * 0.3 + noise(p * 0.9) * 0.2 * (1.0 - smoothstep(80.0, 300.0, dist));
	c *= 0.74 + 0.5 * n;
	vec3 fine = texture(grain, p * 0.16).rgb;
	c *= mix(vec3(1.0), 0.62 + fine * 2.0, 1.0 - smoothstep(20.0, 160.0, dist));
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.78) * 1.14;
	ALBEDO = pow(max(c, vec3(0.0)), vec3(2.2)) * tint.rgb;
	ROUGHNESS = 0.97;
	SPECULAR = 0.1;
}
