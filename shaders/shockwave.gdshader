shader_type spatial;
// The blast wave of an explosion: a bubble of squeezed air that bends what is
// seen through its rim.
render_mode unshaded, depth_draw_never, shadows_disabled;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength = 1.0;

void fragment() {
	float edge = 1.0 - abs(dot(NORMAL, VIEW));
	float rim = smoothstep(0.55, 0.88, edge) * (1.0 - smoothstep(0.93, 1.0, edge));
	vec2 push = normalize(NORMAL.xy + vec2(0.0001)) * vec2(1.0, -1.0) * rim * strength * 0.035;
	ALBEDO = textureLod(screen_texture, SCREEN_UV - push, 0.0).rgb * (1.0 + rim * strength * 0.25);
	ALPHA = clamp(rim * strength * 2.0, 0.0, 1.0);
}
