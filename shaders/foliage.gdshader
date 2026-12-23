// Trees, bushes, reeds and rocks: vertex colours, a little wind (vertex alpha
// says how far a point moves) and a different shade for every plant.
shader_type spatial;
render_mode cull_disabled;

uniform vec4 tint : source_color = vec4(1.0);
varying float shade;
varying vec3 out_normal;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float seed = fract(sin(dot(at.xz, vec2(12.9898, 78.233))) * 43758.5453);
	shade = mix(0.8, 1.2, seed);
	out_normal = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float t = TIME * 1.3 + seed * 6.28 + VERTEX.y * 0.4;
	VERTEX.xz += vec2(sin(t), cos(t * 0.83)) * COLOR.a * 0.35;
}

void fragment() {
	vec3 c = pow(mix(vec3(dot(COLOR.rgb, vec3(0.33))), COLOR.rgb, 0.8), vec3(2.0)) * tint.rgb;
	ALBEDO = c * 1.9 * vec3(shade, mix(1.0, shade, 0.7), shade * 0.9);
	// Sun shining through the leaves lifts the shaded side.
	BACKLIGHT = c * 1.6 * step(0.01, COLOR.a);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	// Leaves are lit the way they were modelled, whichever side you see.
	NORMAL = normalize(out_normal);
}
