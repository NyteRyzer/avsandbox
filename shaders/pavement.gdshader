// Sidewalks: poured slabs 2 m across with dark joints, a lighter kerb round
// the block, stains and gum.
shader_type spatial;

uniform bool street = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_pos;
varying vec3 world_normal;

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
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 c = texture(concrete, p / 5.0).rgb * 0.62;
	c = mix(c, vec3(dot(c, vec3(0.333))) * vec3(1.02, 1.0, 0.96), 0.5);
	// Pavements carry the way in from their kerb and their own directions;
	// paths and floors made of boxes just use the ground.
	float in_from_edge = street ? UV.x : 1.0;
	vec2 g = street ? UV2 : p;
	vec2 slab = floor(g / 2.0);
	c *= 0.9 + 0.16 * hash(slab);
	vec2 j = abs(fract(g / 2.0) - 0.5) * 2.0;
	float w = max(fwidth(g.x), fwidth(g.y));
	float joint = smoothstep(0.985 - w, 0.985, max(j.x, j.y)) * (1.0 - smoothstep(0.15, 0.6, w));
	c *= 1.0 - 0.45 * joint;
	c *= 0.82 + 0.3 * noise(p * 0.35);
	if (in_from_edge < 0.32 || world_normal.y < 0.5) {
		c *= 1.18;
	}
	ALBEDO = c * tint.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
