shader_type spatial;
render_mode blend_mix, unshaded, cull_back, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.5, 0.1);
uniform float tall = 0.25;
uniform float seed = 0.0;
varying float up;
varying vec3 at;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	at = VERTEX;
	up = clamp(NORMAL.y, 0.0, 1.0);
	float lick = noise(vec3(NORMAL.xz * 3.2, TIME * 3.0 + seed));
	VERTEX.y += up * tall * (0.35 + lick);
	VERTEX.xz *= 1.0 - 0.45 * up;
	VERTEX.x += up * 0.05 * (noise(vec3(TIME * 2.2 + seed, NORMAL.zy * 2.0)) - 0.5);
	VERTEX.z += up * 0.05;
}
void fragment() {
	float n = noise(vec3(at.xz * 26.0, at.y * 14.0 - TIME * 4.5 + seed)) * 0.7 + noise(vec3(at.xz * 60.0, at.y * 30.0 - TIME * 8.0)) * 0.3;
	float body = smoothstep(up * 0.55, up * 0.55 + 0.3, n);
	float rim = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.7);
	float base = smoothstep(-0.03, 0.05, at.y - at.z * 0.55);      // keeps the face clear
	ALBEDO = mix(tint * vec3(1.0, 0.75, 0.7), mix(tint, vec3(1.0, 0.85, 0.4) * max(tint.r, 0.6) + tint * 0.3, 0.7), n * (1.0 - 0.6 * up)) * 1.0;
	ALPHA = body * rim * base * 0.85;
}
