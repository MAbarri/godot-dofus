shader_type spatial;
render_mode unshaded, shadows_disabled, specular_disabled, fog_disabled, cull_disabled;

uniform float night_amount = 0.0;
uniform vec3 day_tint : source_color = vec3(1.0);

void fragment() {
	vec3 col = COLOR.rgb * day_tint;
	col = mix(col, col * vec3(0.22, 0.30, 0.46), night_amount);
	ALBEDO = col;
}
