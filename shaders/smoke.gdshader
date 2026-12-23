shader_type spatial;
// The cloud of a smoke grenade, marched through in small steps: billows eaten
// into a flattened ball, lit by the sun. Drawn on the back faces of a box, so
// that it still shows from inside.
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform sampler3D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
/// Half-size of the cloud now, in metres.
uniform vec3 size = vec3(7.0, 3.8, 7.0);
/// 1 when thick, 0 once gone.
uniform float thickness = 1.0;
uniform float age = 0.0;
/// Towards the sun.
uniform vec3 sun = vec3(-0.45, 0.62, 0.64);
uniform vec3 lit : source_color = vec3(0.82, 0.80, 0.77);
uniform vec3 shade : source_color = vec3(0.36, 0.38, 0.42);

const float BOUNDS = 1.25;  // the mesh, compared with the cloud
// Length of a step, in metres: longer on small computers (see graphics.gd). The
// cloud hides as much either way.
global uniform float smoke_step;
const int STEPS = 52;
const float EXTINCTION = 3.6;  // per metre

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// How far into the smoke, in its large billows only, `at` metres from the
// centre: below 0 outside.
float billows_at(vec3 at) {
	float inside = 1.0 - length(at / size);
	if (inside < -0.3) {
		return -1.0;
	}
	float billows = textureLod(noise, at * 0.13 + vec3(0.012, -0.022, 0.008) * age, 0.0).r - 0.5;
	float worn = (1.0 - thickness) * (1.0 - thickness) * 0.8;
	return inside + billows * 0.42 - worn;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(world - eye);
	vec3 from = eye - NODE_POSITION_WORLD;

	// Where the ray enters and leaves the cloud's bounds.
	vec3 scaled_from = from / (size * BOUNDS);
	vec3 scaled_ray = ray / (size * BOUNDS);
	float a = dot(scaled_ray, scaled_ray);
	float b = dot(scaled_from, scaled_ray);
	float c = dot(scaled_from, scaled_from) - 1.0;
	float root = b * b - a * c;
	if (root <= 0.0) {
		discard;
	}
	root = sqrt(root);
	float near = max((-b - root) / a, 0.0);
	float far = (-b + root) / a;

	// No further than what stands in the way.
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;  // OpenGL, on old graphics cards
#endif
	vec4 solid = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	far = min(far, length(solid.xyz / solid.w));
	if (far <= near) {
		discard;
	}

	// Each pixel starts a little further than its neighbour: no visible slices.
	float shift = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float along = near + smoke_step * shift;
	float clear = 1.0;
	vec3 light = vec3(0.0);
	for (int i = 0; i < STEPS && along < far; i++) {
		vec3 at = from + ray * along;
		float here = billows_at(at);
		// The small wisps only matter near the edge.
		if (here > -0.08 && here < 0.28) {
			here += (textureLod(noise, at * 0.41 + vec3(-0.02, -0.05, 0.025) * age, 0.0).r - 0.5) * 0.16;
		}
		here = smoothstep(0.0, 0.2, here);
		if (here > 0.01) {
			float above = smoothstep(-0.16, 0.2, billows_at(at + sun * 0.7)) * 1.6;
			float sunlit = exp(-above * 2.2);
			float height = clamp(at.y / size.y * 0.5 + 0.5, 0.0, 1.0);
			vec3 tone = mix(shade * mix(0.65, 1.2, height), lit, sunlit);
			float passes = exp(-here * EXTINCTION * thickness * min(smoke_step, far - along));
			light += clear * (1.0 - passes) * tone;
			clear *= passes;
			if (clear < 0.02) {
				clear = 0.0;
				break;
			}
		}
		along += smoke_step;
	}
	float hides = 1.0 - clear;
	ALBEDO = light / max(hides, 0.001);
	ALPHA = hides;
}
