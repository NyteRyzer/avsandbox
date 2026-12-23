shader_type spatial;
// Dresses a base body from its rest pose (T-pose, metres, facing +Z), which
// RigBody stores in CUSTOM0. Hems stay sharp whatever the animation does.
uniform sampler2D skin_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 skin_tint : source_color = vec3(1.0);
uniform vec3 top : source_color = vec3(0.3);
uniform vec3 accent : source_color = vec3(0.8);
uniform vec3 pants : source_color = vec3(0.1);
uniform vec3 boots : source_color = vec3(0.05);
uniform vec3 gloves : source_color = vec3(0.05);
uniform vec3 belt : source_color = vec3(0.1);
uniform float sleeve = 1.0;    // 0 shoulder .. 1 wrist
uniform float glove = 0.0;     // forearm cover, 0 none .. 1 to the shoulder
uniform float boot_h = 0.12;
uniform float loose = 0.0;     // metres of cloth thickness
uniform int pattern = 0;       // 0 plain 1 side panels 2 chevron 3 sash 4 yoke 5 open jacket
uniform int emblem = 0;        // 0 none 1 diamond 2 ring 3 wave 4 bars
uniform float mask = 0.0;
uniform float glow = 0.0;
uniform float neck_y = 1.5;
uniform float waist_y = 1.0;
uniform float shoulder_x = 0.21;
uniform float wrist_x = 0.70;
varying vec3 rest;

float arm(vec3 p) { return (abs(p.x) - shoulder_x) / (wrist_x - shoulder_x); }

void vertex() {
	rest = CUSTOM0.xyz;
	float a = arm(rest);
	bool clothed = rest.y < neck_y - 0.03 && a < sleeve && rest.y > boot_h;
	// Shoes: a thick shell that closes over the toes.
	if (rest.y < boot_h) VERTEX += NORMAL * (rest.y < 0.09 ? 0.016 : 0.006);
	if (clothed) VERTEX += NORMAL * loose * (rest.y < waist_y ? 1.15 : 1.0);
}

void fragment() {
	vec3 p = rest;
	float a = arm(p);
	bool front = p.z > -0.05;
	vec3 c = texture(skin_tex, UV).rgb * skin_tint;
	float rough = 0.62, bump = 1.0, lit = 0.0;
	float collar = neck_y - (front ? 0.05 * (1.0 - smoothstep(0.0, 0.10, abs(p.x))) : 0.0);
	bool torso = p.y > waist_y && p.y < collar;
	if (a > 0.0 && p.y > waist_y) torso = a < sleeve;
	if (a > 0.0 && a > 1.0 - glove && glove > 0.0) {
		c = gloves; rough = 0.5; bump = 0.7;
		if (a < 1.0 - glove + 0.05) c = accent;
	} else if (torso) {
		c = top; rough = 0.72; bump = 0.55;
		float h = (p.y - waist_y) / (neck_y - waist_y);
		if (pattern == 1 && abs(p.x) > 0.095 + 0.05 * h && a < 0.0) c = accent;
		if (pattern == 2 && a < 0.35 && p.y > neck_y - 0.17 + abs(p.x) * 0.35 - 0.05) c = accent;
		if (pattern == 3 && abs(p.x * 0.9 + (p.y - waist_y - 0.25)) < 0.04 && a < 0.0) c = accent;
		if (pattern == 4 && p.y > neck_y - 0.13) c = accent;
		if (pattern == 5 && front && a < 0.0 && abs(p.x) < 0.03 + 0.05 * h) c = accent;
		vec2 e = vec2(p.x, p.y - (neck_y - 0.17)) / 0.06;
		bool on = false;
		if (emblem == 1) on = abs(e.x) + abs(e.y) < 1.0 && abs(e.x) + abs(e.y) > 0.35;
		if (emblem == 2) on = abs(length(e) - 0.8) < 0.2 || length(e) < 0.25;
		if (emblem == 3) on = abs(e.x) < 1.2 && abs(mod(e.y + 0.3 * sin(e.x * 4.0), 0.6) - 0.3) < 0.13 && abs(e.y) < 0.9;
		if (emblem == 4) on = abs(e.x) < 1.0 && abs(e.y) < 0.4 + 0.5 * abs(e.x) && fract(e.x * 1.5 + 0.25) < 0.5;
		if (on && front) { c = belt; lit = glow; rough = 0.35; }
	} else if (p.y <= waist_y && a <= 0.6) {
		c = pants; rough = 0.8; bump = 0.5;
		if (p.y > waist_y - 0.045) { c = belt; rough = 0.45; }
		if (p.y < boot_h) { c = p.y < 0.012 ? boots * 0.35 : boots; rough = 0.45; bump = 0.0; }
		else if (pattern == 1 && abs(p.x) > 0.17) c = accent;
	} else if (mask > 0.0 && front) {
		float m = abs(p.y - (neck_y + 0.198));
		if (m < 0.026 - abs(p.x) * 0.05) { c = accent * 0.6; rough = 0.4; bump = 0.4; }
	}
	if (loose > 0.0 && p.y < collar) bump *= (a > sleeve ? 1.0 : 0.3);  // cloth hides the muscles
	ALBEDO = c;
	ROUGHNESS = rough;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	EMISSION = c * lit;
}
