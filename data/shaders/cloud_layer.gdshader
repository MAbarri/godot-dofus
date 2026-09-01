shader_type spatial;
render_mode blend_mix, unshaded, shadows_disabled, ambient_light_disabled, depth_draw_never, cull_disabled, fog_disabled;

uniform float cloud_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_time = 0.0;
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.42;
uniform vec4 cloud_lit : source_color = vec4(0.96, 0.97, 0.99, 1.0);
uniform vec4 cloud_shade : source_color = vec4(0.78, 0.84, 0.92, 1.0);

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

float fbm(vec2 p) {
	float v = value_noise(p) * 0.58;
	v += value_noise(p * 2.03 + vec2(17.1, 9.4)) * 0.28;
	v += value_noise(p * 3.91 + vec2(5.8, 21.6)) * 0.14;
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (cloud_amount < 0.001) {
		discard;
	}
	vec2 uv1 = world_pos.xz * 0.026 + vec2(cloud_time * 0.011, cloud_time * 0.0032);
	vec2 uv2 = world_pos.xz * 0.017 + vec2(cloud_time * 0.006, -cloud_time * 0.0045) + vec2(18.0, 7.0);
	float n1 = fbm(uv1);
	float n2 = fbm(uv2);
	float shape = smoothstep(0.48, 0.66, n1 * 0.62 + n2 * 0.38);
	vec2 ext = vec2(80.0);
	vec2 nrm = world_pos.xz / ext;
	float edge = 1.0 - smoothstep(0.72, 1.0, max(abs(nrm.x), abs(nrm.y)));
	float alpha = shape * cloud_opacity * cloud_amount * edge;
	if (alpha < 0.02) {
		discard;
	}
	vec3 col = mix(cloud_shade.rgb, cloud_lit.rgb, smoothstep(0.5, 0.72, n1));
	ALBEDO = col;
	ALPHA = alpha;
}
