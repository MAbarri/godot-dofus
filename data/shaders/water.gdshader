shader_type spatial;
render_mode unshaded, shadows_disabled, specular_disabled, cull_back, depth_draw_opaque;

uniform vec4 shallow_color : source_color = vec4(0.2285, 0.763, 0.8473, 1.0);
uniform vec4 deep_color : source_color = vec4(0.1383, 0.553, 0.7101, 1.0);
uniform float wave_speed = 0.72;
uniform float wave_scale = 0.10;
uniform float night_amount = 0.0;
uniform vec4 haze_color : source_color = vec4(0.0843, 0.286, 0.4102, 0.0);
instance uniform float haze_amount = 0.0;
uniform float fresnel_power : hint_range(1.0, 6.0) = 2.6;
uniform float highlight_strength : hint_range(0.0, 1.0) = 0.18;
uniform float ripple_height : hint_range(0.0, 0.08) = 0.018;

varying vec2 world_xz;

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

float ripple(vec2 p, float t) {
	float a = value_noise(p + vec2(t * 0.07, t * 0.045));
	float b = value_noise(p * 1.73 + vec2(-t * 0.055, t * 0.08) + vec2(12.4, 3.7));
	return a * 0.62 + b * 0.38;
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = world.xz;
	float t = TIME * wave_speed;
	float n = ripple(world_xz * wave_scale * 4.2, t);
	VERTEX.y += (n - 0.5) * ripple_height;
}

void fragment() {
	float t = TIME * wave_speed;
	float n1 = ripple(world_xz * wave_scale * 4.2, t);
	float n2 = ripple(world_xz * wave_scale * 7.6 + vec2(9.1, 19.4), t * 0.72 + 4.0);
	float mix_n = clamp(n1 * 0.58 + n2 * 0.42, 0.0, 1.0);
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, mix_n);
	vec3 nrm = normalize(NORMAL + vec3((n1 - 0.5) * 0.18, 0.0, (n2 - 0.5) * 0.18));
	float ndv = abs(dot(nrm, normalize(VIEW)));
	float fres = pow(1.0 - clamp(ndv, 0.0, 1.0), fresnel_power);
	vec3 spec = shallow_color.rgb * (pow(mix_n, 5.0) * highlight_strength + fres * 0.22);
	col += spec;
	col = mix(col, col * vec3(0.22, 0.30, 0.46), night_amount);
	col = mix(col, haze_color.rgb, clamp(haze_amount * haze_color.a, 0.0, 1.0));
	ALBEDO = col;
}
