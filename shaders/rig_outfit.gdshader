shader_type spatial;
// Skin of a base body. Skin that clothes cover is not drawn, so it can never
// poke through them. RigBody keeps the rest pose (T-pose, metres) in CUSTOM0.
uniform sampler2D skin_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 skin_tint : source_color = vec3(1.0);
uniform float hide_sleeve = -1.0;   // torso, and arms down to here
uniform float hide_leg = 9.0;       // legs down to this height
uniform float hide_foot = 0.0;      // feet up to this height
uniform float hide_hand = 9.0;      // hands from here
uniform float neck_y = 1.5;
uniform float waist_y = 1.0;
uniform float shoulder_x = 0.21;
uniform float wrist_x = 0.70;
varying vec3 rest;

void vertex() { rest = CUSTOM0.xyz; }

void fragment() {
	float a = (abs(rest.x) - shoulder_x) / (wrist_x - shoulder_x);
	bool limb = a > 0.3;
	if (hide_sleeve > 0.0 && rest.y > waist_y - 0.06 && a < hide_sleeve - 0.05 && rest.y < neck_y - 0.075) discard;
	if (hide_sleeve > 0.2 && a > 0.1 && a < hide_sleeve - 0.05 && rest.y > waist_y) discard;
	if (!limb && rest.y < waist_y && rest.y > hide_leg + 0.03) discard;
	if (!limb && rest.y < hide_foot - 0.02) discard;
	if (a > hide_hand + 0.04) discard;
	vec3 tone = texture(skin_tex, UV).rgb;
	// The base body's painted briefs would show over a low waistband.
	if (!limb && tone.b > tone.r) tone = vec3(0.70, 0.42, 0.26);
	ALBEDO = tone * skin_tint;
	ROUGHNESS = 0.62;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
}
