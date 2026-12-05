shader_type canvas_item;
// Layered anatomy: punch torn holes through a limb layer so the layer below
// (bone, then organ) shows through, and paint the bruised, blood-soaked rim
// that makes the hole read as depth instead of a flat cutout.
//
// In a canvas_item fragment shader COLOR already contains texture * vertex
// color * modulate, so we shade COLOR itself — never MODULATE (not a builtin)
// and never re-multiply the texture (that squares it).
//
// holes[i] = (uv.x, uv.y, rx, ry); hole_seed[i] varies the tear per wound.

uniform int hole_count : hint_range(0, 6) = 0;
uniform vec4 holes[6];
uniform float hole_seed[6];
uniform float rim_strength : hint_range(0.0, 1.0) = 1.0;
// openings in the layer ABOVE this one: they cast a cavity shadow here, so the
// bone and organ read as sitting inside a hole instead of painted on top
uniform int shadow_count : hint_range(0, 6) = 0;
uniform vec4 shadow_holes[6];
uniform float shadow_seed[6];
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.62;
uniform float outline_alpha : hint_range(0.0, 1.0) = 0.85;
uniform vec4 outline_color : source_color = vec4(0.04, 0.03, 0.05, 1.0);
uniform float outline_width : hint_range(0.0, 6.0) = 0.0;

void fragment() {
	vec4 col = COLOR;
	if (hole_count > 0) {
		float cover = 1.0;
		float shade = 0.0;
		for (int i = 0; i < 6; i++) {
			if (i >= hole_count) {
				break;
			}
			vec2 rel = (UV - holes[i].xy) / max(holes[i].zw, vec2(0.0001));
			float ang = atan(rel.y, rel.x);
			float s = hole_seed[i] * 6.2831;
			// two frequencies: a torn silhouette with a fine ragged edge
			float tear = 1.0
				+ 0.17 * sin(ang * 5.0 + s)
				+ 0.08 * sin(ang * 11.0 - s * 1.7);
			float r = length(rel) / max(tear, 0.55);
			// antialiased instead of discard: the layer below stays clean
			cover *= smoothstep(0.94, 1.12, r);
			// the tissue closes over the wound: darken a band around the tear,
			// heavier on the lower lip where the blood runs, so the hole does not
			// read as a symmetric bullseye
			float down = clamp(0.5 + 0.5 * sin(ang), 0.0, 1.0);
			float band = (1.0 - smoothstep(1.05, 1.75, r)) * (0.45 + 0.55 * down);
			shade = max(shade, band);
		}
		// blood runs down the body from the lower lip; drawn inside the sprite so
		// it can never hang off the limb into thin air
		float run = 0.0;
		for (int i = 0; i < 6; i++) {
			if (i >= hole_count) {
				break;
			}
			vec2 rel = UV - holes[i].xy;
			float lip = holes[i].w * 0.55;
			if (rel.y <= lip) {
				continue;
			}
			float t = (rel.y - lip) / max(0.02, holes[i].w * 2.6);
			if (t >= 1.0) {
				continue;
			}
			float s2 = hole_seed[i] * 6.2831;
			float wobble = holes[i].z * 0.22 * sin(rel.y * 38.0 + s2 * 5.0);
			float width = max(holes[i].z * 0.16 * (1.0 - t * 0.55), 0.004);
			float band = 1.0 - smoothstep(width * 0.55, width, abs(rel.x - wobble));
			run = max(run, band * (1.0 - t * 0.35));
		}
		vec3 fresh = vec3(0.27, 0.015, 0.03);
		vec3 clot = vec3(0.12, 0.012, 0.02);
		// right at the edge it is wet and bright, further out it clots dark
		vec3 rim = mix(fresh, clot, clamp(shade * 1.15, 0.0, 1.0));
		col.rgb = mix(col.rgb * 0.62, rim, shade * rim_strength);
		col.rgb = mix(col.rgb, vec3(0.46, 0.02, 0.045), run * 0.85);
		col.a *= cover;
		if (col.a < 0.02) {
			discard;
		}
	}
	if (shadow_count > 0) {
		float cavity = 0.0;
		for (int i = 0; i < 6; i++) {
			if (i >= shadow_count) {
				break;
			}
			vec2 rel = (UV - shadow_holes[i].xy) / max(shadow_holes[i].zw, vec2(0.0001));
			float ang = atan(rel.y, rel.x);
			float s = shadow_seed[i] * 6.2831;
			float tear = 1.0
				+ 0.17 * sin(ang * 5.0 + s)
				+ 0.08 * sin(ang * 11.0 - s * 1.7);
			float r = length(rel) / max(tear, 0.55);
			// darkest just under the lip, fading into the tissue
			cavity = max(cavity, 1.0 - smoothstep(0.55, 1.45, r));
		}
		vec3 deep = vec3(0.07, 0.01, 0.015);
		col.rgb = mix(col.rgb, col.rgb * deep * 3.2, cavity * shadow_strength);
	}
	if (outline_width > 0.0) {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_width;
		float a = texture(TEXTURE, UV).a;
		float edge = 0.0;
		edge = max(edge, 1.0 - texture(TEXTURE, UV + vec2(px.x, 0.0)).a);
		edge = max(edge, 1.0 - texture(TEXTURE, UV - vec2(px.x, 0.0)).a);
		edge = max(edge, 1.0 - texture(TEXTURE, UV + vec2(0.0, px.y)).a);
		edge = max(edge, 1.0 - texture(TEXTURE, UV - vec2(0.0, px.y)).a);
		if (a > 0.35 && edge > 0.5) {
			col = mix(col, vec4(outline_color.rgb, 1.0), outline_alpha);
		}
	}
	COLOR = col;
}
