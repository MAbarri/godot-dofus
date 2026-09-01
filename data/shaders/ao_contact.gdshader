shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never, depth_test_disabled, blend_mul, ambient_light_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec2 inv_res = vec2(0.0008, 0.0008);
uniform float ao_intensity : hint_range(0.0, 1.5) = 0.22;
uniform float ao_radius : hint_range(0.05, 1.5) = 0.32;
uniform float contact_intensity : hint_range(0.0, 1.5) = 0.16;
uniform float contact_length : hint_range(0.05, 1.5) = 0.4;
uniform vec3 sun_dir_world = vec3(0.35, 0.85, 0.3);

vec3 reconstruct_view(vec2 uv, mat4 inv_proj) {
	float depth = texture(depth_tex, uv).x;
	vec4 ndc = vec4(uv * 2.0 - 1.0, depth, 1.0);
	vec4 view = inv_proj * ndc;
	return view.xyz / view.w;
}

float ign(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	mat4 inv_proj = INV_PROJECTION_MATRIX;
	mat4 proj = PROJECTION_MATRIX;
	vec3 p = reconstruct_view(SCREEN_UV, inv_proj);
	float z = -p.z;
	float dist_fade = smoothstep(0.25, 1.2, z) * (1.0 - smoothstep(18.0, 40.0, z));
	vec3 mul = vec3(1.0);
	if (dist_fade > 0.001) {
		vec3 px = reconstruct_view(SCREEN_UV + vec2(inv_res.x * 2.0, 0.0), inv_proj);
		vec3 py = reconstruct_view(SCREEN_UV + vec2(0.0, inv_res.y * 2.0), inv_proj);
		vec3 n = normalize(cross(px - p, py - p));

		float noise = ign(floor(SCREEN_UV / inv_res));
		float ca = cos(noise * TAU);
		float sa = sin(noise * TAU);

		float occ = 0.0;
		float wsum = 0.0;
		for (int i = 0; i < 6; i++) {
			float t = (float(i) + 0.35) / 6.0;
			t *= t;
			float ang = float(i) * 1.04719755;
			vec2 dir = vec2(cos(ang) * ca - sin(ang) * sa, cos(ang) * sa + sin(ang) * ca);
			vec3 hint = p + n * (ao_radius * 0.12) + vec3(dir * (ao_radius * t), 0.0);
			vec4 clip = proj * vec4(hint, 1.0);
			vec2 suv = clip.xy / clip.w * 0.5 + 0.5;
			if (suv.x >= 0.0 && suv.x <= 1.0 && suv.y >= 0.0 && suv.y <= 1.0) {
				vec3 q = reconstruct_view(suv, inv_proj);
				vec3 v = q - p;
				float dist = length(v);
				float ndv = dot(n, v / max(dist, 0.0001));
				float range = 1.0 - smoothstep(ao_radius * 0.45, ao_radius * 1.55, dist);
				occ += max(ndv - 0.1, 0.0) * range;
				wsum += range;
			}
		}
		float ao = 1.0 - ao_intensity * occ / max(wsum, 1.0);

		vec3 sun_view = normalize((VIEW_MATRIX * vec4(normalize(sun_dir_world), 0.0)).xyz);
		float cs = 1.0;
		if (contact_intensity > 0.02) {
			float march = contact_length * 0.12;
			for (int i = 0; i < 6; i++) {
				march += contact_length / 6.0;
				vec3 rp = p + sun_view * march;
				vec4 clip = proj * vec4(rp, 1.0);
				vec2 ruv = clip.xy / clip.w * 0.5 + 0.5;
				if (ruv.x < 0.0 || ruv.x > 1.0 || ruv.y < 0.0 || ruv.y > 1.0) {
					break;
				}
				vec3 sp = reconstruct_view(ruv, inv_proj);
				float ray_z = -rp.z;
				float hit_z = -sp.z;
				float pen = ray_z - hit_z;
				if (pen > 0.025 && pen < 0.65) {
					float fade = 1.0 - float(i) / 6.0;
					cs = 1.0 - contact_intensity * fade * (1.0 - smoothstep(0.025, 0.65, pen));
					break;
				}
			}
		}
		mul = vec3(mix(1.0, clamp(min(ao, cs), 0.82, 1.0), dist_fade));
	}
	ALBEDO = mul;
	ALPHA = 1.0;
}
