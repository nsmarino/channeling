// Layered ground and rock for level geometry. Needs no UVs, so it works on CSG
// nodes and baked meshes alike: every texture is projected from world position
// along three axes (triplanar), and keeps its size however a shape is resized.
//
// Four layers, bottom to top: Rock covers everything, then Talus, Sand and Mud
// show in patches of 3D noise. Being 3D, a patch carries on around a corner
// instead of breaking at the edge. Slope then thins a layer out on steep faces,
// so walls and ceilings go back to rock.
//
// Bake CSG also marks a mesh's inside corners (addons/csg_bake/csg_corners.gd);
// Corner uses that to round them off and let the ground drift up walls. Live CSG
// has no marks, so it shows hard corners until it's baked.
//
// Ported from the Ucupaint material on `tetromino` in the Blender repo
// (tools/tetro-reference.blend).
shader_type spatial;

/** On = the texture is fixed to the object. For anything that moves; otherwise
	leave off, so neighbouring pieces line up. */
uniform bool object_space = false;
/** Multiplies every texture's size. Above 1 = larger, fewer repeats. */
uniform float texture_size : hint_range(0.1, 4.0, 0.01) = 1.0;
/** Multiplies the size of every patch and shade. */
uniform float patch_size : hint_range(0.1, 4.0, 0.01) = 1.0;
/** How quickly one projection gives way to the next on curved or angled faces. */
uniform float projection_sharpness : hint_range(1.0, 16.0, 0.1) = 6.0;

group_uniforms Grade;
/** 0 = grey, 1 = the layers' own colours. */
uniform float saturation : hint_range(0.0, 2.0, 0.01) = 0.7;
uniform float brightness : hint_range(0.0, 2.0, 0.01) = 0.75;

group_uniforms Slope;
/** Degrees from flat where the ground layers start to thin out. 0 = floor,
	90 = wall, 180 = ceiling. */
uniform float slope_start : hint_range(0.0, 90.0, 0.5) = 30.0;
/** Degrees from flat where they are gone. */
uniform float slope_end : hint_range(0.0, 90.0, 0.5) = 50.0;
/** Lets noise push that line up and down (degrees), so it isn't a clean cut. */
uniform float slope_breakup : hint_range(0.0, 45.0, 0.5) = 12.0;

group_uniforms Corner;
/** Metres either side of an inside corner that are lit as if it were rounded. The
	shape stays sharp. 0 = off. */
uniform float corner_soften : hint_range(0.0, 1.5, 0.01) = 1.0;
/** How far the ground layers drift up a wall from its foot (metres). Negative =
	rock spills onto the floor instead. */
uniform float corner_climb : hint_range(-1.0, 1.0, 0.01) = 0.3;
/** How far noise pushes that line up and down (metres). */
uniform float corner_breakup : hint_range(0.0, 1.0, 0.01) = 0.5;
/** Size of those bumps along the wall. */
uniform float corner_breakup_metres = 1.5;
/** Metres the ground takes to fade into rock. Small = a crisp edge. */
uniform float corner_fade : hint_range(0.01, 1.0, 0.01) = 0.25;

group_uniforms Noise;
/** Seamless smooth 3D noise behind every patch and shade. */
uniform sampler3D noise_tex : repeat_enable, filter_linear_mipmap;
/** Noise blobs across one repeat of noise_tex. Only turns the sizes below into
	metres: 64 texels at a frequency of 0.125 is 8. */
uniform float noise_cells = 8.0;

group_uniforms Rock;
uniform sampler2D rock_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
/** Metres one repeat of the texture covers. */
uniform float rock_metres = 12.0;
/** Overlay-blended, so it shifts the hue without flattening the texture. */
uniform vec4 rock_tint : source_color = vec4(0.8392, 0.5961, 0.5961, 1.0);
/** Dark, uneven patches. 0 = none. */
uniform float rock_shade : hint_range(0.0, 1.0) = 0.78;
uniform float rock_shade_metres = 9.5;

group_uniforms Talus;
uniform sampler2D talus_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float talus_metres = 9.5;
/** Multiplied. Alpha is its strength. */
uniform vec4 talus_tint : source_color = vec4(0.8766, 0.4916, 0.4573, 0.875);
uniform float talus_shade : hint_range(0.0, 1.0) = 1.0;
uniform float talus_shade_metres = 7.2;
uniform float talus_opacity : hint_range(0.0, 1.0) = 1.0;
/** Size of the patches. */
uniform float talus_patch_metres = 5.9;
/** Remaps the noise: below low the layer is absent, above high it is full. Bring
	them together for a harder edge; lower both for more cover. */
uniform float talus_low : hint_range(0.0, 1.0) = 0.0;
uniform float talus_high : hint_range(0.0, 1.0) = 1.0;
/** 0 = ignores Slope, 1 = gone from steep faces. */
uniform float talus_slope : hint_range(0.0, 1.0) = 0.5;

group_uniforms Sand;
uniform sampler2D sand_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float sand_metres = 9.5;
uniform vec4 sand_tint : source_color = vec4(0.6882, 0.6281, 0.5822, 0.906);
uniform float sand_shade : hint_range(0.0, 1.0) = 0.56;
uniform float sand_shade_metres = 8.5;
uniform float sand_opacity : hint_range(0.0, 1.0) = 1.0;
uniform float sand_patch_metres = 11.8;
uniform float sand_low : hint_range(0.0, 1.0) = 0.4;
uniform float sand_high : hint_range(0.0, 1.0) = 0.62;
uniform float sand_slope : hint_range(0.0, 1.0) = 1.0;

group_uniforms Mud;
uniform sampler2D mud_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float mud_metres = 19.0;
uniform vec4 mud_tint : source_color = vec4(0.2928, 0.674, 0.6414, 1.0);
uniform float mud_opacity : hint_range(0.0, 1.0) = 0.55;
uniform float mud_patch_metres = 4.8;
uniform float mud_low : hint_range(0.0, 1.0) = 0.46;
uniform float mud_high : hint_range(0.0, 1.0) = 0.98;
uniform float mud_slope : hint_range(0.0, 1.0) = 1.0;

group_uniforms Surface;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float specular : hint_range(0.0, 1.0) = 0.2;

group_uniforms;

varying vec3 tex_pos;
varying vec3 tex_normal;
varying vec3 world_normal;
// What Bake CSG stored: where a rounded corner would face, and how far it is.
varying vec3 corner_normal;
varying float corner_distance;

// How far from a corner a bake knows its distance; REACH in csg_corners.gd.
const float CORNER_REACH = 1.5;

void vertex() {
	corner_normal = COLOR.rgb * 2.0 - 1.0;
	corner_distance = COLOR.a * CORNER_REACH;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	if (object_space) {
		// Undo the scale, so a stretched object doesn't stretch its texture.
		tex_pos = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),
				length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		tex_normal = NORMAL;
	} else {
		tex_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		tex_normal = world_normal;
	}
}

// Blend of the three projections. A face square to an axis only pays for one of
// them: the others weigh nothing and are skipped. Skipping is why this passes the
// derivatives in, as a plain texture() inside a branch picks the wrong mipmap.
vec3 triplanar(sampler2D tex, vec3 p, vec3 dx, vec3 dy, vec3 w) {
	vec3 c = vec3(0.0);
	if (w.x > 0.01) {
		c += w.x * textureGrad(tex, vec2(p.z, -p.y), vec2(dx.z, -dx.y), vec2(dy.z, -dy.y)).rgb;
	}
	if (w.y > 0.01) {
		c += w.y * textureGrad(tex, p.xz, dx.xz, dy.xz).rgb;
	}
	if (w.z > 0.01) {
		c += w.z * textureGrad(tex, vec2(p.x, -p.y), vec2(dx.x, -dx.y), vec2(dy.x, -dy.y)).rgb;
	}
	return c;
}

// Noise with blobs about `metres` across. `offset` keeps layers from lining up.
float blobs(vec3 p, float metres, float offset) {
	return texture(noise_tex, p / (max(metres, 0.01) * noise_cells) + offset).r;
}

float cover(float n, float low, float high, float opacity, float flatness, float slope) {
	float m = clamp((n - low) / max(high - low, 0.001), 0.0, 1.0);
	return m * opacity * mix(1.0, flatness, slope);
}

// Ucupaint's Voronoi shade: multiplied by the noise, more strongly where it's high.
vec3 shaded(vec3 c, float n, float amount) {
	return c * mix(1.0, n, n * amount);
}

vec3 overlay(vec3 base, vec3 blend) {
	return mix(2.0 * base * blend, 1.0 - 2.0 * (1.0 - base) * (1.0 - blend), step(0.5, base));
}

void fragment() {
	vec3 face_normal = normalize(world_normal);
	vec3 corner_world = face_normal;
	bool near_corner = corner_distance < CORNER_REACH * 0.995;
	if (near_corner) {
		corner_world = normalize(MODEL_NORMAL_MATRIX * corner_normal);
		float bend = 1.0 - smoothstep(0.0, 1.0, corner_distance / max(corner_soften, 0.001));
		if (bend > 0.0) {
			// Lighting only: a bent projection would smear the texture down the wall.
			vec3 bent = normalize(mix(face_normal, corner_world, bend));
			NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
		}
	}

	vec3 w = pow(abs(normalize(tex_normal)), vec3(projection_sharpness));
	w /= w.x + w.y + w.z;
	w *= step(0.01, w);
	w /= w.x + w.y + w.z;

	vec3 p = tex_pos / max(texture_size, 0.01);
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 q = tex_pos / max(patch_size, 0.01);

	// Sampled outside the branches below: mipmapped lookups need it.
	float rock_n = blobs(q, rock_shade_metres, 0.0);
	float talus_n = blobs(q, talus_patch_metres, 0.37);
	float talus_shade_n = blobs(q, talus_shade_metres, 0.61);
	float sand_n = blobs(q, sand_patch_metres, 0.19);
	float sand_shade_n = blobs(q, sand_shade_metres, 0.83);
	float mud_n = blobs(q, mud_patch_metres, 0.53);
	float corner_n = blobs(q, corner_breakup_metres, 0.71) * 0.7
			+ blobs(q, corner_breakup_metres * 0.35, 0.29) * 0.3;

	// 1 on flat ground, 0 on anything steeper than slope_end.
	float angle = degrees(acos(clamp(face_normal.y, -1.0, 1.0)));
	angle += (talus_n - 0.5) * 2.0 * slope_breakup;
	float flatness = 1.0 - smoothstep(slope_start, max(slope_end, slope_start + 0.1), angle);
	if (near_corner) {
		// Measured up the wall from its foot, and below zero out across the floor, so
		// one wavy line can wander over the corner.
		float height = corner_distance * mix(1.0, -1.0, flatness);
		float line = corner_climb + (corner_n - 0.5) * 3.0 * corner_breakup;
		float drift = 1.0 - smoothstep(line - corner_fade, line + corner_fade, height);
		// Only where the corner opens upward: not ceilings, nor wall meeting wall.
		float near = smoothstep(0.1, 0.4, corner_world.y)
				* (1.0 - smoothstep(0.75, 1.0, corner_distance / CORNER_REACH));
		flatness = mix(flatness, drift, near);
	}

	float talus_a = cover(talus_n, talus_low, talus_high, talus_opacity, flatness, talus_slope);
	float sand_a = cover(sand_n, sand_low, sand_high, sand_opacity, flatness, sand_slope);
	float mud_a = cover(mud_n, mud_low, mud_high, mud_opacity, flatness, mud_slope);

	vec3 col = triplanar(rock_tex, p / rock_metres, dx / rock_metres, dy / rock_metres, w);
	col = shaded(mix(col, overlay(col, rock_tint.rgb), rock_tint.a), rock_n, rock_shade);

	if (talus_a > 0.004) {
		vec3 c = triplanar(talus_tex, p / talus_metres, dx / talus_metres, dy / talus_metres, w);
		c *= mix(vec3(1.0), talus_tint.rgb, talus_tint.a);
		col = mix(col, shaded(c, talus_shade_n, talus_shade), talus_a);
	}
	if (sand_a > 0.004) {
		vec3 c = triplanar(sand_tex, p / sand_metres, dx / sand_metres, dy / sand_metres, w);
		c *= mix(vec3(1.0), sand_tint.rgb, sand_tint.a);
		col = mix(col, shaded(c, sand_shade_n, sand_shade), sand_a);
	}
	if (mud_a > 0.004) {
		vec3 c = triplanar(mud_tex, p / mud_metres, dx / mud_metres, dy / mud_metres, w);
		c *= mix(vec3(1.0), mud_tint.rgb, mud_tint.a);
		col = mix(col, c, mud_a);
	}

	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = max(mix(vec3(luma), col, saturation), 0.0) * brightness;
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
