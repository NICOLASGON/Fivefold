shader_type spatial;
// Procedural surfaces for the level, no texture files: every pattern is computed
// from the position (world space, or object space for crates that move), so it
// lines up across boxes and never stretches. A height pattern gives seams,
// rivets and bumps their relief (normal perturbation).
//
// pattern: 0 concrete wall panels, 1 floor slabs, 2 diamond-plate metal (with
// hazard stripes on the sides), 3 painted metal panels with rivets, 4 wooden crate,
// 5 ballast (crushed stone), 6 sandstone blocks, 7 sand, 8 planks.

render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 albedo : source_color = vec3(0.5);
uniform vec3 albedo2 : source_color = vec3(0.5);
uniform int pattern = 0;
uniform bool local_coords = false;
uniform float relief = 1.0;
// 0: no relief, for small computers (see graphics.gd).
global uniform float surface_relief;
// Top of the hazard stripe band (world y) on the sides of the platform, < 0: none.
uniform float hazard_top = -1.0;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 v_pos;
varying vec3 v_nrm;

void vertex() {
	if (local_coords) {
		v_pos = VERTEX;
		v_nrm = NORMAL;
	} else {
		v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		v_nrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	}
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 uv) {
	return texture(noise_tex, uv).r;
}

float fbm(vec2 uv) {
	return noise(uv) * 0.5 + noise(uv * 2.03 + 0.37) * 0.3 + noise(uv * 4.11 + 0.71) * 0.2;
}

// Distance (in metres) to the nearest line of a grid of cells of size s.
float seam(vec2 uv, vec2 s) {
	vec2 g = fract(uv / s);
	vec2 d = min(g, 1.0 - g) * s;
	return min(d.x, d.y);
}

// Raised diamond-plate bumps: elongated, alternating direction on a 45° lattice.
float diamond(vec2 uv) {
	vec2 r = vec2(uv.x + uv.y, uv.x - uv.y) * 0.7071 / 0.11;
	vec2 cell = floor(r);
	vec2 q = fract(r) - 0.5;
	if (mod(cell.x + cell.y, 2.0) > 0.5) {
		q = q.yx;
	}
	return 1.0 - smoothstep(0.18, 0.3, length(q * vec2(1.0, 3.2)));
}

// Crushed stone: x = distance to the middle of the nearest stone, y = its shade.
vec2 stones(vec2 uv) {
	vec2 g = uv / 0.11;
	vec2 cell = floor(g);
	vec2 best = vec2(2.0, 0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float d = length(c + vec2(hash12(c), hash12(c + 57.3)) - g);
			if (d < best.x) {
				best = vec2(d, hash12(c + 19.1));
			}
		}
	}
	return best;
}

// Courses of sandstone blocks, every other one shifted: position in blocks.
const vec2 BLOCK = vec2(1.0, 0.5);
vec2 masonry(vec2 uv) {
	return vec2(uv.x + 0.5 * mod(floor(uv.y / BLOCK.y), 2.0), uv.y);
}

// Height of the surface relief, 0..1 (0 = groove), for one face.
float height(vec2 uv, float wy, int face, float aa) {
	float w = max(aa, 0.004);
	if (pattern == 0) {
		if (face == 1) {
			return 0.5 + fbm(uv * 0.9) * 0.2;
		}
		vec2 panel = vec2(1.5, 1.0);
		float h = smoothstep(0.0, 0.02 + w, seam(uv, panel));
		vec2 local = fract(uv / panel) * panel;
		for (int i = 0; i < 2; i++) {
			vec2 hole = vec2(0.375 + 0.75 * float(i), 0.5);
			h -= 0.7 * (1.0 - smoothstep(0.018, 0.03 + w, length(local - hole)));
		}
		return h * 0.85 + fbm(uv * 2.5) * 0.15;
	} else if (pattern == 1) {
		float big = smoothstep(0.0, 0.015 + w, seam(uv, vec2(3.0)));
		float cut = 0.5 + 0.5 * smoothstep(0.0, 0.006 + w, seam(uv + 0.75, vec2(1.5)));
		return min(big, cut) * 0.9 + noise(uv * 3.0) * 0.1;
	} else if (pattern == 2) {
		if (face == 1) {
			return diamond(uv) * 0.8 + noise(uv * 2.0) * 0.1;
		}
		return smoothstep(0.0, 0.012 + w, seam(uv, vec2(1.0, 4.0))) * 0.9;
	} else if (pattern == 3) {
		vec2 panel = vec2(1.0, 0.6);
		float h = smoothstep(0.0, 0.01 + w, seam(uv, panel)) * 0.6;
		vec2 local = fract(uv / panel) * panel;
		// Rivets along the panel edges.
		vec2 inner = min(local, panel - local);  // distance to the side / top-bottom edges
		float along_side = length(vec2(inner.x - 0.04, mod(local.y, 0.15) - 0.075));
		float along_top = length(vec2(mod(local.x, 0.15) - 0.075, inner.y - 0.04));
		float rivet = 1.0 - smoothstep(0.008, 0.014 + w, min(along_side, along_top));
		return h + rivet * 0.4 + 0.3;
	} else if (pattern == 5) {
		return 1.0 - smoothstep(0.1, 0.85, stones(uv).x);
	} else if (pattern == 6) {
		return smoothstep(0.0, 0.02 + w, seam(masonry(uv), BLOCK)) * 0.6 + fbm(uv * 1.5) * 0.4;
	} else if (pattern == 7) {
		// Ripples blown by the wind.
		return 0.55 + 0.2 * sin((uv.y + uv.x * 0.3 + fbm(uv * 0.2) * 3.0) * 22.0) + noise(uv * 4.0) * 0.25;
	} else if (pattern == 8) {
		return smoothstep(0.0, 0.01 + w, seam(uv, vec2(0.22, 50.0))) * 0.85 + noise(vec2(uv.x * 20.0, uv.y)) * 0.15;
	} else {
		// Crate: raised frame, planks with gaps, a diagonal brace.
		float edge = 0.5 - max(abs(uv.x), abs(uv.y));
		float frame = smoothstep(0.085, 0.085 - 0.01 - w, edge);
		float plank_gap = smoothstep(0.0, 0.006 + w, abs(fract(uv.y / 0.164 + 0.5) - 0.5) * 0.164);
		float brace = smoothstep(0.06 + w, 0.05, abs(uv.x - uv.y) * 0.7071);
		return max(frame, max(brace * 0.9, plank_gap * 0.6)) + noise(vec2(uv.x * 2.0, uv.y * 30.0)) * 0.05;
	}
}

void fragment() {
	vec3 n = normalize(v_nrm);
	vec3 an = abs(n);
	int face;
	vec2 uv;
	vec3 t_axis;
	vec3 b_axis;
	if (an.y >= an.x && an.y >= an.z) {
		face = 1; uv = v_pos.xz; t_axis = vec3(1.0, 0.0, 0.0); b_axis = vec3(0.0, 0.0, 1.0);
	} else if (an.x >= an.z) {
		face = 0; uv = v_pos.zy; t_axis = vec3(0.0, 0.0, 1.0); b_axis = vec3(0.0, 1.0, 0.0);
	} else {
		face = 2; uv = v_pos.xy; t_axis = vec3(1.0, 0.0, 0.0); b_axis = vec3(0.0, 1.0, 0.0);
	}
	float wy = local_coords ? v_pos.y + 0.5 : v_pos.y;
	float aa = max(fwidth(uv.x), fwidth(uv.y));

	// Relief: finite differences of the height pattern, faded out in the distance
	// where it would only shimmer.
	float distance_fade = 1.0 - smoothstep(18.0, 45.0, length(VERTEX));
	float depth = 0.004 * relief * surface_relief * distance_fade;
	float e = 0.004;
	float h0 = height(uv, wy, face, aa);
	vec3 bumped = n;
	if (depth > 0.0) {
		float hx = height(uv + vec2(e, 0.0), wy, face, aa);
		float hy = height(uv + vec2(0.0, e), wy, face, aa);
		vec2 grad = vec2(hx - h0, hy - h0) / e * depth;
		bumped = normalize(n - grad.x * t_axis - grad.y * b_axis);
	}
	if (local_coords) {
		bumped = normalize(mat3(MODEL_MATRIX) * bumped);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);

	vec3 col = albedo;
	float rough = 0.85;
	float metal = 0.0;
	float cavity = mix(0.55, 1.0, smoothstep(0.0, 0.5, h0));

	if (pattern == 0) {
		// Concrete: panel-to-panel tint, large blotches, rain streaks, grime at the foot.
		vec2 panel_id = floor(uv / vec2(1.5, 1.0));
		col *= 0.9 + 0.16 * hash12(panel_id + 3.7);
		col *= 0.8 + 0.35 * fbm(uv * 0.25);
		float streak = noise(vec2(uv.x * 2.5, uv.y * 0.15));
		col *= 1.0 - 0.18 * smoothstep(0.55, 0.85, streak) * smoothstep(0.0, 3.0, wy);
		col *= mix(0.9, 1.05, noise(uv * 6.0));
		float grime = 1.0 - smoothstep(0.0, 1.0, wy + fbm(uv * 0.8) * 0.4);
		col = mix(col, col * vec3(0.55, 0.5, 0.45), grime * 0.7);
		if (face != 1 && wy < 0.22) {
			col = albedo2 * (0.85 + 0.2 * noise(uv * 4.0));  // painted skirting band
			rough = 0.6;
		}
		col *= cavity;
	} else if (pattern == 1) {
		vec2 slab = floor(uv / 3.0);
		col *= 0.92 + 0.12 * hash12(slab + 11.0);
		col *= 0.85 + 0.25 * fbm(uv * 0.12);
		col *= 0.88 + 0.24 * noise(uv * 9.0);  // speckle
		// Damp patches: darker and shinier, they catch reflections.
		float wet = smoothstep(0.58, 0.7, fbm(uv * 0.06 + 0.3));
		col *= 1.0 - wet * 0.35;
		rough = mix(0.78, 0.18, wet);
		col *= cavity;
	} else if (pattern == 2) {
		// Painted steel; the paint is worn through on the tread bumps and in a few
		// scuffed areas (much less on the vertical sides).
		float scuff = fbm(uv * 0.5) + (face == 1 ? h0 * 0.3 : 0.0);
		float wear = smoothstep(0.66, 0.9, scuff) * (face == 1 ? 1.0 : 0.35);
		col = albedo * (0.85 + 0.25 * fbm(uv * 1.7));
		col = mix(col, vec3(0.4, 0.4, 0.42), wear);
		metal = mix(0.0, 0.75, wear);
		rough = mix(0.62, 0.38, wear);
		if (face != 1 && hazard_top > 0.0 && wy > hazard_top - 0.35 && wy < hazard_top - 0.05) {
			float stripe = step(0.5, fract((uv.x + wy) / 0.42));
			col = mix(vec3(0.05), albedo2, stripe) * (0.85 + 0.25 * noise(uv * 3.0));
			metal = 0.0;
			rough = 0.6;
		}
		col *= cavity;
	} else if (pattern == 3) {
		vec2 panel_id = floor(uv / vec2(1.0, 0.6));
		col *= 0.93 + 0.1 * hash12(panel_id);
		float scratch = smoothstep(0.78, 0.86, noise(vec2(uv.x * 0.6, uv.y * 14.0) + panel_id * 0.37));
		float chipped = smoothstep(0.66, 0.8, fbm(uv * 1.3)) * (1.0 - smoothstep(0.0, 0.08, seam(uv, vec2(1.0, 0.6))));
		float bare = max(scratch, chipped);
		col = mix(col, albedo2, bare);
		metal = mix(0.0, 0.85, bare);
		rough = mix(0.55, 0.32, bare);
		col *= cavity;
	} else if (pattern == 5) {
		col *= mix(0.6, 1.35, stones(uv).y);
		col *= 0.75 + 0.4 * fbm(uv * 0.3);  // oil and rust
		rough = 0.95;
		col *= cavity;
	} else if (pattern == 6) {
		col *= 0.88 + 0.2 * hash12(floor(masonry(uv) / BLOCK) + 5.3);
		col *= 0.75 + 0.45 * fbm(uv * 0.25);
		if (face != 1) {
			col *= mix(0.75, 1.0, smoothstep(0.0, 1.2, wy + fbm(uv * 0.8) * 0.5));  // dirt at the foot
		}
		rough = 0.95;
		col *= mix(0.75, 1.0, cavity);
	} else if (pattern == 7) {
		col *= 0.72 + 0.5 * fbm(uv * 0.1);
		col *= 0.9 + 0.2 * noise(uv * 9.0);
		rough = 1.0;
		col *= mix(0.85, 1.0, cavity);
	} else if (pattern == 8) {
		col *= 0.8 + 0.35 * hash12(vec2(floor(uv.x / 0.22), 4.1));
		col *= 0.65 + 0.6 * noise(vec2(uv.x * 9.0, uv.y * 0.6));
		rough = 0.85;
		col *= cavity;
	} else {
		// Painted planks over wood grain; the paint wears off on the frame edges.
		float grain = noise(vec2(uv.x * 1.2, uv.y * 22.0) + floor(uv.y / 0.164) * 0.31);
		float edge = 0.5 - max(abs(uv.x), abs(uv.y));
		float frame = 1.0 - smoothstep(0.075, 0.085, edge);
		col = albedo * (0.7 + 0.4 * grain);
		col = mix(col, col * 0.7, frame);
		float worn = smoothstep(0.6, 0.8, fbm(uv * 3.0)) * (frame + 0.3);
		col = mix(col, vec3(0.42, 0.3, 0.18) * (0.7 + 0.5 * grain), clamp(worn, 0.0, 1.0));
		rough = 0.8;
		col *= cavity;
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
}
