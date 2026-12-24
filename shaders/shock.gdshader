// A shock ring on a flat plane: a sharp front with a ragged wake.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform vec4 color : source_color = vec4(1.0);
uniform float age = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x), mix(hash(i + vec2(0,1)), hash(i + vec2(1,1)), f.x), f.y); }
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float turn = atan(q.y, q.x);
	float n = noise(vec2(cos(turn), sin(turn)) * 9.0 + r * 3.0);
	float front = smoothstep(0.86, 0.95, r) * (1.0 - smoothstep(0.95, 1.0, r));
	float wake = smoothstep(0.35, 0.93, r) * (1.0 - step(0.95, r)) * n * 0.5;
	ALBEDO = mix(color.rgb, vec3(1.0), front * 0.5) * 1.4;
	ALPHA = color.a * (front + wake) * (1.0 - age);
}
