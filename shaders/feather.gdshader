shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// A single feather: shaft, barbs, splits in the vane, darker barred tips.
uniform vec3 tone : source_color = vec3(0.45, 0.3, 0.16);
uniform vec3 tip : source_color = vec3(0.12, 0.08, 0.05);
uniform float metal = 0.0;
varying float row;
varying float seed;
void vertex() { row = COLOR.r; seed = COLOR.g; }
void fragment() {
	float u = UV.x, v = UV.y;
	float barb = fract(v * 46.0 + abs(u) * 5.0 + seed * 7.0);
	float split = sin(v * 23.0 + abs(u) * 3.0 + seed * 40.0) * sin(v * 9.0 + seed * 17.0);
	if (metal < 0.5 && split > 0.93 && abs(u) > 0.35 && v > 0.25) discard;
	float shaft = smoothstep(0.07, 0.025, abs(u) + v * 0.03);
	vec3 c = mix(tone, tone * (0.72 + 0.5 * seed), 0.6);
	float bars = smoothstep(0.2, 0.7, sin(v * 26.0 + abs(u) * 1.5)) * smoothstep(0.25, 0.6, v) * (1.0 - row);
	c = mix(c, tip, max(bars * 0.45, smoothstep(0.62, 0.95, v) * 0.85));
	c = mix(c, c * 1.35 + 0.03, smoothstep(0.93, 1.0, v) * row);
	c *= 0.84 + 0.2 * barb;
	c = mix(c, mix(vec3(0.75, 0.66, 0.5), tone * 1.4, metal), shaft * 0.75);
	c *= 0.55 + 0.45 * smoothstep(0.0, 0.35, v);          // shade where the next row covers it
	ALBEDO = c;
	ROUGHNESS = mix(0.62, 0.28, metal);
	METALLIC = metal * 0.85;
	SPECULAR = 0.35;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	BACKLIGHT = c * 0.25 * (1.0 - metal);
}
