shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_opaque;

uniform sampler2D sprite_tex : source_color, filter_nearest;
uniform vec4 frost_color : source_color = vec4(0.46, 0.54, 0.72, 0.40);

void fragment() {
	vec4 t = texture(sprite_tex, UV);
	if (t.a < 0.5) {
		discard;
	}
	ALBEDO = mix(t.rgb, frost_color.rgb, frost_color.a);
	ALPHA = 1.0;
}
