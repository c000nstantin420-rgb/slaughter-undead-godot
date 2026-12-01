shader_type canvas_item;
// Punch wounded holes through an anatomy layer so the layer below shows, and
// draw the crisp dark outline the canvas bodies have around every part.
// Each hole is (uv.x, uv.y, rx, ry) with a jagged rim like the canvas wounds.

uniform int hole_count : hint_range(0, 6) = 0;
uniform vec4 holes[6];
uniform float outline_alpha : hint_range(0.0, 1.0) = 0.85;
uniform vec4 outline_color : source_color = vec4(0.04, 0.03, 0.05, 1.0);
uniform float outline_width : hint_range(0.0, 6.0) = 0.0;

void fragment() {
	// MODULATE carries the node's modulate (charring, hit flash, blood tint);
	// COLOR already includes the texture, so sample once and tint once
	vec4 vcol = MODULATE;
	vec4 tex = texture(TEXTURE, UV);
	tex *= vcol;
	if (hole_count > 0) {
		for (int i = 0; i < 6; i++) {
			if (i >= hole_count) {
				break;
			}
			vec2 rel = (UV - holes[i].xy) / max(holes[i].zw, vec2(0.0001));
			float ang = atan(rel.y, rel.x);
			float jitter = 1.0 - 0.13 * sin(ang * 5.0 + float(i) * 2.3);
			if (length(rel) < jitter) {
				discard;
			}
		}
	}
	vec2 px = TEXTURE_PIXEL_SIZE * outline_width;
	if (outline_width > 0.0) {
		float a = texture(TEXTURE, UV).a * vcol.a;
		float edge = 0.0;
		edge = max(edge, 1.0 - texture(TEXTURE, UV + vec2(px.x, 0.0)).a);
		edge = max(edge, 1.0 - texture(TEXTURE, UV - vec2(px.x, 0.0)).a);
		edge = max(edge, 1.0 - texture(TEXTURE, UV + vec2(0.0, px.y)).a);
		edge = max(edge, 1.0 - texture(TEXTURE, UV - vec2(0.0, px.y)).a);
		if (a > 0.35 && edge > 0.5) {
			tex = mix(tex, vec4(outline_color.rgb, 1.0), outline_alpha);
		}
	}
	COLOR = tex;
}
