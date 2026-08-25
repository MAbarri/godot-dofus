shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled, blend_mix;

uniform vec4 line_color : source_color = vec4(0.07, 0.06, 0.05, 0.72);
uniform float line_width : hint_range(0.004, 0.08) = 0.02;

void fragment() {
	vec2 edge = min(UV, vec2(1.0) - UV);
	float m = min(edge.x, edge.y);
	float a = 1.0 - smoothstep(0.0, line_width, m);
	if (a < 0.02) {
		discard;
	}
	ALBEDO = line_color.rgb;
	ALPHA = line_color.a * a;
}
