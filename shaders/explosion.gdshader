shader_type spatial;
// The fireball of a grenade or of the bomb: billows marched through in small
// steps like the smoke grenade's cloud, burning from the inside, which cool
// down into dark smoke. Drawn on the back faces of a box.
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform sampler3D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
/// Half-size of the ball now, in metres.
uniform vec3 size = vec3(3.0);
/// 1 when it goes off, 0 when nothing burns any more.
uniform float heat = 1.0;
/// 1 when thick, 0 once gone.
uniform float thickness = 1.0;
/// Seconds, slowed down for the big ones.
uniform float age = 0.0;
/// Another shape for each explosion.
uniform vec3 seed = vec3(0.0);
/// Towards the sun.
uniform vec3 sun = vec3(-0.45, 0.62, 0.64);
uniform vec3 lit : source_color = vec3(0.33, 0.30, 0.275);
uniform vec3 shade : source_color = vec3(0.055, 0.052, 0.055);

const float BOUNDS = 1.3;  // the mesh, compared with the ball
const int STEPS = 40;
const float EXTINCTION = 13.0;  // over one half-size

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Lumps that swell with the ball and roll upwards. `at`: 1 at the edge.
float lumps_at(vec3 at) {
	float big = textureLod(noise, at * 0.30 + seed - vec3(0.0, age * 0.05, 0.0), 0.0).r - 0.5;
	return big;
}

// Colour of what burns: dark red, orange, then nearly white.
vec3 fire(float hot) {
	vec3 color = mix(vec3(0.0), vec3(0.9, 0.06, 0.004), smoothstep(0.05, 0.35, hot));
	color = mix(color, vec3(3.0, 0.62, 0.035), smoothstep(0.30, 0.66, hot));
	return mix(color, vec3(6.5, 2.9, 0.55), smoothstep(0.72, 1.05, hot));
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(world - eye);
	// Everything below is measured in half-sizes of the ball.
	vec3 from = (eye - NODE_POSITION_WORLD) / size;
	vec3 way = ray / size;

	float a = dot(way, way);
	float b = dot(from, way);
	float c = dot(from, from) - BOUNDS * BOUNDS;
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

	float pace = 2.0 * BOUNDS / float(STEPS) / sqrt(a);  // metres
	float thick = 2.0 * BOUNDS / float(STEPS);
	float shift = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float along = near + pace * shift;
	float worn = (1.0 - thickness) * (1.0 - thickness) * 1.1;
	float clear = 1.0;
	vec3 light = vec3(0.0);
	for (int i = 0; i < STEPS && along < far; i++) {
		vec3 at = from + way * along;
		float inside = 1.0 - length(at);
		if (inside > -0.35) {
			float big = lumps_at(at);
			float here = inside + big * 0.75 - worn;
			if (here > -0.12) {
				float small = textureLod(noise, at * 0.95 + seed.zxy - vec3(0.0, age * 0.13, 0.0), 0.0).r - 0.5;
				here += small * 0.34;
				float dense = smoothstep(0.0, 0.16, here);
				if (dense > 0.01) {
					// The hollows between the lumps stay hot the longest.
					float hot = heat * 1.25 - 0.40 + (0.30 - here) * 0.35 - (big + small * 1.3) * (1.5 - heat * 0.7);
					hot = clamp(hot, 0.0, 1.0) * smoothstep(0.0, 0.12, heat);
					float above = inside + (length(at) - length(at + sun * 0.22)) + lumps_at(at + sun * 0.22) * 0.75 - worn;
					float sunlit = exp(-smoothstep(-0.1, 0.3, above) * 2.6);
					vec3 tone = mix(shade * mix(0.6, 1.3, clamp(at.y * 0.5 + 0.5, 0.0, 1.0)), lit, sunlit) * (1.0 + (big + small) * 1.6);
					float passes = exp(-dense * EXTINCTION * thickness * thick);
					light += clear * (1.0 - passes) * (tone * (1.0 - hot) + fire(hot));
					clear *= passes;
					if (clear < 0.02) {
						clear = 0.0;
						break;
					}
				}
			}
		}
		along += pace;
	}
	float hides = 1.0 - clear;
	ALBEDO = light / max(hides, 0.001);
	ALPHA = hides;
}
