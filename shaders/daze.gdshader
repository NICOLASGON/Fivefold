shader_type canvas_item;
// The view of someone stunned by a grenade: it sways, doubles, blurs, loses
// its colours and darkens at the edges. `amount`: 0 (nothing) to 1.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float amount = 0.0;
uniform float time = 0.0;
uniform float aspect = 1.78;

void fragment() {
	// Tilts round the middle of the screen, closer in so that no edge shows.
	float tilt = 0.075 * amount * sin(time * 1.9);
	vec2 from_middle = (SCREEN_UV - 0.5) * vec2(aspect, 1.0) * (1.0 - 0.13 * amount);
	from_middle = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * from_middle;
	vec2 uv = from_middle / vec2(aspect, 1.0) + 0.5;
	// The two eyes no longer agree.
	vec2 apart = vec2(0.016 * cos(time * 1.3), 0.006 * sin(time * 1.7)) * amount;
	float blur = 2.2 * amount * amount * amount;  // clears up first
	vec3 seen = 0.5 * (textureLod(screen_texture, uv + apart, blur).rgb + textureLod(screen_texture, uv - apart, blur).rgb);
	seen = mix(seen, vec3(dot(seen, vec3(0.3, 0.59, 0.11))), 0.65 * amount);
	float edge = smoothstep(0.35, 1.0, length(SCREEN_UV - 0.5) * 1.5);
	COLOR = vec4(seen * (1.0 - 0.75 * edge * amount), 1.0);
}
