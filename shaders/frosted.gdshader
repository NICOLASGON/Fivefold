shader_type canvas_item;
// Dark glass, behind the pause menu, the shop and the deck of the menus: what
// is behind, out of focus.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.835, 0.862, 0.888, 1.0);
uniform float cover : hint_range(0.0, 1.0) = 0.86;
uniform float blur = 5.0;

void fragment() {
	// A few taps in the small versions of the screen hide their blocks.
	vec2 step_size = SCREEN_PIXEL_SIZE * exp2(blur) * 0.6;
	vec3 seen = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			seen += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * step_size, blur).rgb;
		}
	}
	COLOR = vec4(mix(seen / 9.0, tint.rgb, cover), 1.0);
}
