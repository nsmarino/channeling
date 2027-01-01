// Floors, walls and ceilings for indoor level geometry: the built counterpart of
// terrain.gdshader. Needs no UVs, so it works on CSG and baked meshes alike: every
// texture is projected from world position and keeps its size however a shape is
// resized.
//
// A face's angle decides what it is: floor, wall or ceiling, each with its own
// texture. Grunge lies over them in patches of 3D noise: Floor Grunge on floors
// only, Wall Grunge on walls and ceilings. Every texture has its own tint.
//
// Floors and ceilings are projected straight down and walls from the side, never a
// mix of the two, so tiles and blocks keep clean lines on ramps and slopes.
//
// Bake CSG marks a mesh's inside corners (addons/csg_bake/csg_corners.gd); Corner
// uses that to light them as if rounded and to gather grunge in them. Live CSG has
// no marks, so it shows plain hard corners until it's baked.
shader_type spatial;

/** On = the texture is fixed to the object. For anything that moves; otherwise
	leave off, so neighbouring pieces line up. */
uniform bool object_space = false;
/** Multiplies every texture's size. Above 1 = larger, fewer repeats. */
uniform float texture_size : hint_range(0.1, 4.0, 0.01) = 1.0;
/** Multiplies the size of every patch and shade. */
uniform float patch_size : hint_range(0.1, 4.0, 0.01) = 1.0;
/** How quickly a wall's texture turns from one side projection to the other on
	curved or diagonal walls. */
uniform float projection_sharpness : hint_range(1.0, 32.0, 0.1) = 12.0;

group_uniforms Grade;
/** 0 = grey, 1 = the tinted textures' own colours. */
uniform float saturation : hint_range(0.0, 2.0, 0.01) = 1.0;
uniform float brightness : hint_range(0.0, 3.0, 0.01) = 1.0;
/** Broad, uneven darkening over everything, to hide the repeats. 0 = none. */
uniform float shade : hint_range(0.0, 1.0) = 0.3;
uniform float shade_metres = 6.0;

group_uniforms Surfaces;
/** Steepest slope (degrees from flat) that still counts as floor. */
uniform float floor_angle : hint_range(0.0, 90.0, 0.5) = 50.0;
/** The same for ceilings, measured from a flat ceiling. */
uniform float ceiling_angle : hint_range(0.0, 90.0, 0.5) = 50.0;
/** Degrees over which one turns into the other on a curve, such as a vault. */
uniform float surface_fade : hint_range(0.1, 30.0, 0.1) = 6.0;

group_uniforms Corner;
/** Metres either side of an inside corner that are lit as if it were rounded. The
	shape stays sharp. 0 = off. */
uniform float corner_soften : hint_range(0.0, 1.5, 0.01) = 0.6;
/** How much extra grunge gathers in inside corners. 0 = none, 1 = they fill up. */
uniform float corner_grunge : hint_range(0.0, 1.0, 0.01) = 0.45;
/** How far from the corner it reaches (metres). */
uniform float corner_grunge_metres : hint_range(0.01, 1.5, 0.01) = 1.0;
/** How far Floor Grunge drifts up a wall from its foot (metres). 0 = it stays on
	the floor. */
uniform float corner_climb : hint_range(0.0, 1.0, 0.01) = 0.0;

group_uniforms Noise;
/** Seamless smooth 3D noise behind every patch and shade. */
uniform sampler3D noise_tex : repeat_enable, filter_linear_mipmap;
/** Noise blobs across one repeat of noise_tex. Only turns the sizes below into
	metres: 64 texels at a frequency of 0.125 is 8. */
uniform float noise_cells = 8.0;

group_uniforms Floor;
uniform sampler2D floor_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
/** Metres one repeat of the texture covers. */
uniform float floor_metres = 4.0;
/** Multiplied, so white changes nothing. Alpha is its strength. */
uniform vec4 floor_tint : source_color = vec4(1.0);

group_uniforms FloorGrunge;
uniform sampler2D floor_grunge_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float floor_grunge_metres = 4.0;
uniform vec4 floor_grunge_tint : source_color = vec4(1.0);
uniform float floor_grunge_opacity : hint_range(0.0, 1.0) = 0.9;
/** Size of the patches. */
uniform float floor_grunge_patch_metres = 3.0;
/** Remaps the noise: below low there is no grunge, above high it is full. Bring
	them together for a harder edge; lower both for more cover. */
uniform float floor_grunge_low : hint_range(0.0, 1.0) = 0.5;
uniform float floor_grunge_high : hint_range(0.0, 1.0) = 0.8;

group_uniforms Wall;
uniform sampler2D wall_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float wall_metres = 3.0;
uniform vec4 wall_tint : source_color = vec4(1.0);

group_uniforms WallGrunge;
/** On walls and ceilings. */
uniform sampler2D wall_grunge_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float wall_grunge_metres = 4.0;
uniform vec4 wall_grunge_tint : source_color = vec4(1.0);
uniform float wall_grunge_opacity : hint_range(0.0, 1.0) = 0.9;
uniform float wall_grunge_patch_metres = 3.5;
uniform float wall_grunge_low : hint_range(0.0, 1.0) = 0.5;
uniform float wall_grunge_high : hint_range(0.0, 1.0) = 0.8;

group_uniforms Ceiling;
uniform sampler2D ceiling_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float ceiling_metres = 4.0;
uniform vec4 ceiling_tint : source_color = vec4(1.0);

group_uniforms Surface;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float specular : hint_range(0.0, 1.0) = 0.3;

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

// Straight down, for floors and ceilings. These two take the derivatives because a
// plain texture() inside a branch picks the wrong mipmap.
vec3 from_above(sampler2D tex, float metres, vec3 p, vec3 dx, vec3 dy) {
	return textureGrad(tex, p.xz / metres, dx.xz / metres, dy.xz / metres).rgb;
}

// From the sides, for walls. `along_x` is how much the wall faces along X, not Z. A
// wall square to either axis only pays for one of the two.
vec3 from_side(sampler2D tex, float metres, vec3 p, vec3 dx, vec3 dy, float along_x) {
	vec3 c = vec3(0.0);
	if (along_x > 0.01) {
		c += along_x * textureGrad(tex, vec2(p.z, -p.y) / metres,
				vec2(dx.z, -dx.y) / metres, vec2(dy.z, -dy.y) / metres).rgb;
	}
	if (along_x < 0.99) {
		c += (1.0 - along_x) * textureGrad(tex, vec2(p.x, -p.y) / metres,
				vec2(dx.x, -dx.y) / metres, vec2(dy.x, -dy.y) / metres).rgb;
	}
	return c;
}

// Noise with blobs about `metres` across. `offset` keeps layers from lining up.
float blobs(vec3 p, float metres, float offset) {
	return texture(noise_tex, p / (max(metres, 0.01) * noise_cells) + offset).r;
}

// Patches with a finer second noise roughening their edges.
float patches(vec3 p, float metres, float offset) {
	return blobs(p, metres, offset) * 0.75 + blobs(p, metres * 0.3, offset + 0.43) * 0.25;
}

vec3 tinted(vec3 c, vec4 tint) {
	return c * mix(vec3(1.0), tint.rgb, tint.a);
}

void fragment() {
	vec3 face_normal = normalize(world_normal);
	vec3 corner_world = face_normal;
	bool near_corner = corner_distance < CORNER_REACH * 0.995;
	if (near_corner) {
		corner_world = normalize(MODEL_NORMAL_MATRIX * corner_normal);
		float bend = 1.0 - smoothstep(0.0, 1.0, corner_distance / max(corner_soften, 0.001));
		if (bend > 0.0) {
			// Lighting only: the textures keep following the real face.
			vec3 bent = normalize(mix(face_normal, corner_world, bend));
			NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
		}
	}

	// How much of this is floor, ceiling and wall. They add up to 1.
	float angle = degrees(acos(clamp(face_normal.y, -1.0, 1.0)));
	float half_fade = surface_fade * 0.5;
	float floor_w = 1.0 - smoothstep(floor_angle - half_fade, floor_angle + half_fade, angle);
	float ceiling_w = (1.0 - smoothstep(ceiling_angle - half_fade, ceiling_angle + half_fade,
			180.0 - angle)) * (1.0 - floor_w);
	float wall_w = 1.0 - floor_w - ceiling_w;

	vec2 side = pow(abs(normalize(tex_normal).xz) + 0.0001, vec2(projection_sharpness));
	float along_x = side.x / (side.x + side.y);

	vec3 p = tex_pos / max(texture_size, 0.01);
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 q = tex_pos / max(patch_size, 0.01);

	// Sampled outside the branches below: mipmapped lookups need it.
	float shade_n = blobs(q, shade_metres, 0.0);
	float floor_n = patches(q, floor_grunge_patch_metres, 0.37);
	float wall_n = patches(q, wall_grunge_patch_metres, 0.61);

	// Grunge gathers in corners by raising the noise there, so it still ends raggedly.
	float gather = corner_grunge * (1.0 - smoothstep(0.0, 1.0,
			corner_distance / max(corner_grunge_metres, 0.01)));
	float floor_a = smoothstep(floor_grunge_low,
			max(floor_grunge_high, floor_grunge_low + 0.001), floor_n + gather);
	float wall_a = smoothstep(wall_grunge_low,
			max(wall_grunge_high, wall_grunge_low + 0.001), wall_n + gather);
	floor_a *= floor_grunge_opacity;
	wall_a *= wall_grunge_opacity * (1.0 - floor_w);

	// The part of a wall's foot that Floor Grunge has drifted up.
	float climb = 0.0;
	if (near_corner && corner_climb > 0.0) {
		float line = corner_climb * (1.0 + (floor_n - 0.5) * 3.0);
		climb = (1.0 - smoothstep(line * 0.5, line + 0.01, corner_distance))
				* smoothstep(0.1, 0.4, corner_world.y) * wall_w;
	}
	floor_a *= max(floor_w, climb);

	vec3 col = vec3(0.0);
	if (floor_w > 0.0) {
		col += floor_w * tinted(from_above(floor_tex, floor_metres, p, dx, dy), floor_tint);
	}
	if (ceiling_w > 0.0) {
		col += ceiling_w * tinted(from_above(ceiling_tex, ceiling_metres, p, dx, dy), ceiling_tint);
	}
	if (wall_w > 0.0) {
		col += wall_w * tinted(from_side(wall_tex, wall_metres, p, dx, dy, along_x), wall_tint);
	}
	if (wall_a > 0.004) {
		vec3 c = vec3(0.0);
		float w = wall_w / (wall_w + ceiling_w);
		if (w > 0.0) {
			c += w * from_side(wall_grunge_tex, wall_grunge_metres, p, dx, dy, along_x);
		}
		if (w < 1.0) {
			c += (1.0 - w) * from_above(wall_grunge_tex, wall_grunge_metres, p, dx, dy);
		}
		col = mix(col, tinted(c, wall_grunge_tint), wall_a);
	}
	if (floor_a > 0.004) {
		vec3 c = vec3(0.0);
		if (floor_w > 0.0) {
			c += floor_w * from_above(floor_grunge_tex, floor_grunge_metres, p, dx, dy);
		}
		if (floor_w < 1.0) {
			c += (1.0 - floor_w) * from_side(floor_grunge_tex, floor_grunge_metres, p, dx, dy, along_x);
		}
		col = mix(col, tinted(c, floor_grunge_tint), floor_a);
	}
	col *= mix(1.0, smoothstep(0.1, 0.8, shade_n), shade);

	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = max(mix(vec3(luma), col, saturation), 0.0) * brightness;
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
