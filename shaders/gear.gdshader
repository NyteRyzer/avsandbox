shader_type spatial;
// Weapons and gadgets. The vertex colour's alpha says what a part is made of
// (Gear.MADE); the look of each material is drawn in the weapon's own space.
varying vec3 at;
varying vec3 facing;
varying flat float made;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { at = VERTEX; facing = NORMAL; made = COLOR.a * 15.0; }
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	int id = int(made + 0.5);
	float n = noise(at * 60.0), fine = noise(at * 420.0);
	float rough = 0.4, metal = 0.0;
	vec3 bump = vec3(0.0);
	if (id == 1 || id == 15) {              // brushed steel, slightly worn
		float line = noise(vec3(at.x * 900.0, at.y * 40.0, at.z * 40.0));
		rough = 0.24 + 0.2 * n + 0.08 * line; metal = 0.9; c *= 0.82 + 0.25 * line;
		c *= 1.0 - 0.35 * smoothstep(0.62, 0.8, noise(at * 35.0)) * fine;
	} else if (id == 2) { rough = 0.12 + 0.08 * n; metal = 1.0; }
	else if (id == 3) {                      // blued gunmetal, bright where it rubs
		rough = 0.36 + 0.16 * n; metal = 0.85; c *= vec3(0.92, 0.97, 1.08) * (0.85 + 0.2 * fine);
	} else if (id == 4) {
		float g = noise(vec3(at.xy * 130.0, at.z * 9.0)); c *= 0.6 + 0.75 * g; rough = 0.5;
	} else if (id == 5) {                    // leather, wound in a strip
		float w = abs(fract((at.x + at.y + at.z) * 42.0) - 0.5);
		c *= (0.75 + 0.45 * n) * mix(0.45, 1.0, smoothstep(0.02, 0.1, w)); rough = 0.62; bump = vec3(noise(at * 300.0) - 0.5) * 0.3;
	} else if (id == 6) {
		rough = 0.24 + 0.2 * n; metal = 0.95; c *= mix(vec3(0.5, 0.42, 0.34), vec3(1.15), smoothstep(0.25, 0.6, n));
	} else if (id == 7) { rough = 0.58 + 0.2 * fine; c *= 0.85 + 0.3 * fine; }
	else if (id == 8) {                      // carbon weave under lacquer
		vec2 k = floor(vec2(at.x + at.z, at.y - at.z) * 420.0); c *= 0.7 + 0.7 * mod(k.x + k.y, 2.0); rough = 0.2; metal = 0.15;
	} else if (id == 9) { rough = 0.9; }
	else if (id == 10) { rough = 0.6; c *= 0.8 + 0.3 * n; }
	else if (id == 11) {                     // crossed cord wrap
		float s = at.x + at.y + at.z, a = at.x - at.y + at.z;
		float w = abs(sin(s * 190.0)) * 0.5 + abs(sin(a * 190.0)) * 0.5; c *= 0.35 + 0.95 * w; rough = 0.85; bump = vec3(w - 0.5) * 0.4;
	}
	ALBEDO = c * (1.0 + 0.5 * metal) + 0.012;
	ROUGHNESS = rough;
	// Half-metal: the city has few bright reflections, and full metal would go black.
	METALLIC = metal * 0.45;
	SPECULAR = 0.5;
	NORMAL = normalize(NORMAL + bump * 0.4);
}
