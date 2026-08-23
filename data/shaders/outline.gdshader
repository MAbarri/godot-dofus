// Inverted-hull outline shader.
// Applied as next_pass on all 3D decoration mesh surfaces.
// Renders only backfaces, expanded outward along vertex normals in world space.
// Produces a clean black outline visible from all camera angles.
// Mobile-compatible (no screen-space passes — pure geometry).
shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

uniform float outline_width : hint_range(0.0, 0.2) = 0.01;
uniform vec4 outline_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float outline_enabled : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	VERTEX += NORMAL * outline_width * step(0.5, outline_enabled);
}

void fragment() {
	if (outline_enabled < 0.5) {
		discard;
	}
	ALBEDO = outline_color.rgb;
	ALPHA = outline_color.a;
}
