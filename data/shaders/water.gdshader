shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled;

uniform vec4 shallow_color : source_color = vec4(0.2285, 0.763, 0.8473, 0.8196);
uniform vec4 deep_color : source_color = vec4(0.1383, 0.553, 0.7101, 0.8784);
uniform float wave_speed = 0.72;
uniform float wave_scale = 0.10;
uniform float night_amount = 0.0;

varying vec2 world_xz;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = world.xz;
}

void fragment() {
	vec2 uv = world_xz * wave_scale;
	float t = TIME * wave_speed;
	float n = 0.5 + 0.5 * sin(uv.x * 6.28318 + t);
	n += 0.5 + 0.5 * sin(uv.y * 6.28318 + t * 1.31 + 0.4);
	n *= 0.5;
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, n);
	col = mix(col, col * vec3(0.18, 0.24, 0.38), night_amount);
	float spec = pow(n, 5.0) * 0.22 * mix(1.0, 0.12, night_amount);
	ALBEDO = col + vec3(spec);
}
