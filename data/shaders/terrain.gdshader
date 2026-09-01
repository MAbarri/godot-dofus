shader_type spatial;
render_mode blend_mul, unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

uniform float noise_scale : hint_range(0.04, 0.8) = 0.12;
uniform float variation_strength : hint_range(0.0, 0.8) = 0.4;
uniform vec4 grass_light : source_color = vec4(1.28, 1.22, 0.92, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.58, 0.82, 0.52, 1.0);
uniform vec4 path_color : source_color = vec4(1.18, 0.86, 0.58, 1.0);
uniform float path_blend_softness : hint_range(0.05, 0.8) = 0.5;
uniform float edge_dirt_strength : hint_range(0.0, 0.8) = 0.32;

instance uniform float path_amount = 0.0;
instance uniform vec4 path_edges = vec4(0.0);
instance uniform vec2 tile_extent = vec2(0.505, 0.505);

varying vec3 world_pos;
varying vec3 local_pos;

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
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = world_pos.xz;
	float n1 = value_noise(xz * noise_scale);
	float n2 = value_noise(xz * noise_scale * 0.41 + vec2(13.1, 6.7));
	float patch = clamp(n1 * 0.62 + n2 * 0.38, 0.0, 1.0);
	vec3 grass_mul = mix(grass_dark.rgb, grass_light.rgb, patch);
	grass_mul = mix(vec3(1.0), grass_mul, variation_strength);

	vec2 ext = max(tile_extent, vec2(0.001));
	vec2 nrm = local_pos.xz / ext;
	float edge = max(abs(nrm.x), abs(nrm.y));
	float edge_mask = smoothstep(0.5, 0.98, edge) * edge_dirt_strength;

	float band = 1.0 - path_blend_softness;
	float neighbor = max(
		max(path_edges.x * smoothstep(band, 1.0, nrm.x), path_edges.y * smoothstep(band, 1.0, -nrm.x)),
		max(path_edges.z * smoothstep(band, 1.0, nrm.y), path_edges.w * smoothstep(band, 1.0, -nrm.y))
	);
	float dirt_mottle = smoothstep(0.5, 0.76, n2) * 0.4 * (1.0 - path_amount);
	float path_mix = clamp(path_amount + neighbor + dirt_mottle + edge_mask, 0.0, 1.0);
	path_mix = smoothstep(0.0, 1.0, path_mix);
	vec3 mul = mix(grass_mul, mix(vec3(1.0), path_color.rgb, variation_strength), path_mix);

	ALBEDO = mul;
	ALPHA = 1.0;
}
