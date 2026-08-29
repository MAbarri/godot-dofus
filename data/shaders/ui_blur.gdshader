shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float blur_pixels : hint_range(0.0, 16.0) = 6.5;

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * blur_pixels;
	vec4 col = texture(TEXTURE, UV) * 0.20;
	col += texture(TEXTURE, UV + vec2(-1.0, 0.0) * px) * 0.12;
	col += texture(TEXTURE, UV + vec2(1.0, 0.0) * px) * 0.12;
	col += texture(TEXTURE, UV + vec2(0.0, -1.0) * px) * 0.12;
	col += texture(TEXTURE, UV + vec2(0.0, 1.0) * px) * 0.12;
	col += texture(TEXTURE, UV + vec2(-1.0, -1.0) * px) * 0.08;
	col += texture(TEXTURE, UV + vec2(1.0, -1.0) * px) * 0.08;
	col += texture(TEXTURE, UV + vec2(-1.0, 1.0) * px) * 0.08;
	col += texture(TEXTURE, UV + vec2(1.0, 1.0) * px) * 0.08;
	px *= 2.2;
	col += texture(TEXTURE, UV + vec2(-1.0, 0.0) * px) * 0.025;
	col += texture(TEXTURE, UV + vec2(1.0, 0.0) * px) * 0.025;
	col += texture(TEXTURE, UV + vec2(0.0, -1.0) * px) * 0.025;
	col += texture(TEXTURE, UV + vec2(0.0, 1.0) * px) * 0.025;
	COLOR = col;
}
