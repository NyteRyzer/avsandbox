// An expanding burst: bright and solid at first, then torn away by noise.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform vec4 color : source_color = vec4(1.0);
uniform float age = 0.0;
varying vec3 at;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { at = VERTEX; VERTEX *= 0.86 + 0.3 * noise(VERTEX * 7.0 + age * 3.0); }
void fragment() {
	float face = abs(dot(normalize(NORMAL), VIEW));
	float n = noise(at * 9.0 + vec3(0.0, -age * 4.0, 0.0)) * 0.65 + noise(at * 21.0) * 0.35;
	float left = smoothstep(age * 1.05 - 0.12, age * 1.05 + 0.2, n);
	ALBEDO = mix(color.rgb, vec3(1.0), (1.0 - age) * (1.0 - age) * smoothstep(0.3, 1.0, face) * 0.85) * 1.5;
	ALPHA = color.a * left * mix(1.0 - face * 0.55, 1.0, 1.0 - age) * (1.0 - age * age);
}
