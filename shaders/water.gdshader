// The sea: two sets of ripples drifting across each other, darker looking
// down, sky-coloured at a glancing angle. Pushed away from the camera a little
// so beaches and bridges never flicker against it from high up.
shader_type spatial;
render_mode skip_vertex_transform;

uniform vec4 deep : source_color = vec4(0.02, 0.10, 0.15, 1.0);
uniform vec4 sky : source_color = vec4(0.24, 0.36, 0.45, 1.0);
uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night = 0.0;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz * 1.004;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	float dist = length(VERTEX);
	vec2 a = texture(ripples, p / 23.0 + TIME * vec2(0.013, 0.009)).xy - 0.5;
	vec2 b = texture(ripples, p / 61.0 - TIME * vec2(0.006, 0.010)).xy - 0.5;
	vec2 slope = (a + b * 1.4) * mix(0.75, 0.12, smoothstep(40.0, 900.0, dist));
	vec3 n = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(deep.rgb, sky.rgb * (1.0 - night * 0.85), fres * 0.75);
	ALPHA = mix(0.80, 0.97, smoothstep(5.0, 60.0, dist));
	ROUGHNESS = 0.16;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
