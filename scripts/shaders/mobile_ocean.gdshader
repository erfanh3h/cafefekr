shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Ultra-lightweight mobile animated sea shader (no screen_texture / depth reads).
// World-space XZ coordinates make adjacent Battleship grid tiles flow as one unbroken ocean!

uniform vec4 deep_color : source_color = vec4(0.03, 0.19, 0.34, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.09, 0.40, 0.56, 1.0);
uniform vec4 foam_color : source_color = vec4(0.76, 0.90, 0.96, 1.0);
uniform float wave_speed : hint_range(0.1, 3.0) = 1.05;
uniform float wave_scale : hint_range(2.0, 40.0) = 13.5;
uniform float wave_strength : hint_range(0.0, 0.6) = 0.22;
uniform float foam_threshold : hint_range(0.2, 1.0) = 0.72;
uniform float roughness_val : hint_range(0.05, 1.0) = 0.18;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.16;

varying vec3 v_world_pos;

float wave_height(vec2 p, float t) {
	float w1 = sin(p.x * 1.15 + p.y * 0.75 + t * 1.35);
	float w2 = sin(p.x * -0.85 + p.y * 1.45 - t * 1.05);
	float w3 = sin((p.x + p.y) * 2.15 + t * 1.85) * 0.45;
	float w4 = sin((p.x * 1.9 - p.y * 1.6) - t * 1.55) * 0.32;
	return (w1 + w2 + w3 + w4) / 2.77;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz * wave_scale;
	float t = TIME * wave_speed;

	float eps = 0.08;
	float h0 = wave_height(wp, t);
	float hx = wave_height(wp + vec2(eps, 0.0), t);
	float hz = wave_height(wp + vec2(0.0, eps), t);

	// Subtle procedural wave slope normal for crisp sunlight sparkles
	vec3 wave_n = normalize(vec3((h0 - hx) * wave_strength * 4.5, 1.0, (h0 - hz) * wave_strength * 4.5));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(wave_n, 0.0)).xyz, 0.65));

	float crest = clamp(h0 * 0.5 + 0.5, 0.0, 1.0);
	vec3 water_col = mix(deep_color.rgb, shallow_color.rgb, crest);

	// Soft Fresnel sky bounce along grazing camera angles
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.0);
	water_col = mix(water_col, shallow_color.rgb * 1.28 + vec3(0.04, 0.08, 0.12), fresnel * 0.45);

	// Crisp subtle sea-foam highlights on wave crests
	float foam = smoothstep(foam_threshold, foam_threshold + 0.18, crest);
	water_col = mix(water_col, foam_color.rgb, foam * 0.28);

	ALBEDO = water_col;
	ROUGHNESS = mix(roughness_val, 0.42, foam * 0.5);
	METALLIC = metallic_val;
	SPECULAR = 0.58;
}
