// Mown grass (parks, lawns, verges) and rows of crops.
shader_type spatial;

uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 blade : source_color = vec4(0.245, 0.29, 0.18, 1.0);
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
}

void fragment() {
	vec2 p = world_pos.xz + world_pos.y * 0.7;
	float near = 1.0 - smoothstep(15.0, 90.0, length(VERTEX));
	float n = noise(p * 0.12) * 0.5 + noise(p * 0.9) * 0.3 + mix(0.5, noise(p * vec2(9.0, 7.0)), near) * 0.4;
	ALBEDO = blade.rgb * (0.55 + 0.85 * n) * mix(vec3(1.0), vec3(1.2, 1.02, 0.8), noise(p * 0.05) * 0.5) * tint.rgb;
	ROUGHNESS = 0.97;
	SPECULAR = 0.1;
}
