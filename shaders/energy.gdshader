// Beams, bolts and tracers: a hot core inside a soft, flowing sheath.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, depth_draw_never;
uniform vec4 color : source_color = vec4(1.0);
uniform float core = 1.0;     // 1 the bright centre, 0 the glow round it
varying float along;
float hash(float n) { return fract(sin(n) * 43758.5453); }
float noise(float x) { float i = floor(x); float f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }
void vertex() { along = (MODEL_MATRIX * vec4(VERTEX, 1.0)).x + (MODEL_MATRIX * vec4(VERTEX, 1.0)).z; }
void fragment() {
	float face = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float flow = noise(along * 2.5 - TIME * 26.0) * 0.6 + noise(along * 9.0 - TIME * 48.0) * 0.4;
	vec3 hot = mix(color.rgb, vec3(1.0), 0.75);
	ALBEDO = mix(color.rgb * 1.5, mix(color.rgb, hot, smoothstep(0.35, 0.9, face)) * 1.8, core);
	ALPHA = color.a * mix(pow(face, 2.2) * (0.25 + 0.6 * flow), smoothstep(0.05, 0.5, face), core);
}
