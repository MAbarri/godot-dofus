shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded, shadows_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;

group_uniforms wind;
uniform float wind_strength = 0.035;
uniform float wind_scale = 0.42;
uniform float wind_speed = 0.32;
uniform float wind_height_start : hint_range(0.0, 1.0) = 0.22;
group_uniforms;

group_uniforms sway;
uniform float sway_strength : hint_range(0.0, 0.4) = 0.02;
uniform float sway_speed = 0.85;
uniform float sway_height_start : hint_range(0.0, 1.0) = 0.28;
group_uniforms;

instance uniform float plant_height = 1.0;

varying vec3 world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = clamp(VERTEX.y / max(plant_height, 0.05), 0.0, 1.0);
	float wind_mask = smoothstep(wind_height_start, 1.0, h);
	float sway_mask = smoothstep(sway_height_start, 1.0, h);
	float gust = value_noise(world.xz * wind_scale + vec2(TIME * wind_speed, TIME * wind_speed * 0.73));
	gust = gust * 2.0 - 1.0;
	float sway = sin(TIME * sway_speed + world.x * 0.65 + world.z * 0.41);
	VERTEX.x += gust * wind_strength * wind_mask + sway * sway_strength * sway_mask;
	VERTEX.z += gust * wind_strength * 0.72 * wind_mask + sway * sway_strength * 0.55 * sway_mask;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = albedo_color.rgb * tex.rgb * COLOR.rgb;
	ALPHA = albedo_color.a * tex.a * COLOR.a;
	if (ALPHA < 0.12) {
		discard;
	}
}
