shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never, depth_test_disabled, blend_mul, ambient_light_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 sun_dir_world = vec3(0.28, 0.82, 0.40);
uniform float day_amount : hint_range(0.0, 1.0) = 1.0;
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.38;
uniform float cloud_time = 0.0;
uniform float uv_scale : hint_range(0.01, 0.2) = 0.042;
uniform vec2 speed = vec2(0.011, 0.0034);
uniform float cloud_plane_y : hint_range(2.0, 40.0) = 10.0;
uniform float softness : hint_range(0.02, 0.4) = 0.14;

vec3 reconstruct_view(vec2 uv, mat4 inv_proj) {
	float depth = texture(depth_tex, uv).x;
	vec4 ndc = vec4(uv * 2.0 - 1.0, depth, 1.0);
	vec4 view = inv_proj * ndc;
	return view.xyz / view.w;
}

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

float fbm(vec2 p) {
	float v = value_noise(p) * 0.52;
	v += value_noise(p * 2.03 + vec2(17.1, 9.4)) * 0.28;
	v += value_noise(p * 3.91 + vec2(5.8, 21.6)) * 0.14;
	v += value_noise(p * 7.4 + vec2(29.2, 3.1)) * 0.06;
	return v;
}

float cloud_density(vec2 xz) {
	vec2 uv = xz * uv_scale + cloud_time * speed;
	float n = fbm(uv);
	float n2 = fbm(uv * 0.52 + vec2(23.0, 11.0));
	return smoothstep(0.42 - softness, 0.68 + softness * 0.35, n * 0.58 + n2 * 0.42);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float amount = day_amount * shadow_strength;
	float shade = 1.0;
	if (amount > 0.001) {
		mat4 inv_proj = INV_PROJECTION_MATRIX;
		vec3 p = reconstruct_view(SCREEN_UV, inv_proj);
		float z = -p.z;
		float dist_fade = smoothstep(0.4, 1.6, z) * (1.0 - smoothstep(55.0, 120.0, z));
		if (dist_fade > 0.001) {
			vec3 world_p = (INV_VIEW_MATRIX * vec4(p, 1.0)).xyz;
			vec3 px = reconstruct_view(SCREEN_UV + vec2(0.002, 0.0), inv_proj);
			vec3 py = reconstruct_view(SCREEN_UV + vec2(0.0, 0.002), inv_proj);
			vec3 n_view = normalize(cross(px - p, py - p));
			vec3 n_world = normalize(mat3(INV_VIEW_MATRIX) * n_view);
			float ground = smoothstep(0.08, 0.52, n_world.y);
			vec3 sun = sun_dir_world;
			if (dot(sun, sun) > 0.0001) {
				sun = normalize(sun);
			} else {
				sun = vec3(0.28, 0.82, 0.40);
			}
			float elev = smoothstep(0.06, 0.22, sun.y);
			float denom = max(sun.y, 0.08);
			float t = clamp((cloud_plane_y - world_p.y) / denom, 0.0, 80.0);
			vec3 hit = world_p + sun * t;
			float density = cloud_density(hit.xz);
			shade = mix(1.0, mix(0.1, 0.92, 1.0 - density), amount * elev * ground * dist_fade);
		}
	}
	ALBEDO = vec3(shade);
	ALPHA = 1.0;
}
