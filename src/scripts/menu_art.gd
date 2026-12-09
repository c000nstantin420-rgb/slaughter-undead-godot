extends Control
## Menu illustration: night backdrop, blood, and the big zombie portrait from
## the canvas build. Everything is drawn, so there is no art asset to ship.

const SKIN := Color("#6f8f52")
const SKIN_DARK := Color("#55703f")
const SKIN_LINE := Color("#2b2119")
const BLOOD := Color("#8e1119")

var rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	rng.seed = 4711


func _draw() -> void:
	_backdrop()
	_portrait()


func _backdrop() -> void:
	# vertical gradient, 26 bands: cheap and reads as a painted backdrop
	var bands := 26
	for i in bands:
		var u := float(i) / float(bands)
		var c := Color(0.075, 0.05, 0.065).lerp(Color(0.025, 0.02, 0.028), u)
		draw_rect(Rect2(0, 493.0 * u, 780, 493.0 / float(bands) + 1.0), c)
	# skyline blocks behind the portrait
	for i in 7:
		var w := 40.0 + float(i % 3) * 22.0
		var h := 120.0 + float((i * 37) % 90)
		var x := 300.0 + float(i) * 70.0
		draw_rect(Rect2(x, 150.0 - h * 0.35, w, h), Color(0.05, 0.045, 0.06, 0.9))
		draw_rect(Rect2(x, 150.0 - h * 0.35, 3, h), Color(0.08, 0.07, 0.09, 0.8))
	# blood splatter
	for i in 26:
		var p := Vector2(rng.randf_range(0, 780), rng.randf_range(0, 493))
		var r := rng.randf_range(2.0, 13.0)
		var a := 0.05 + rng.randf() * 0.16
		draw_circle(p, r, Color(BLOOD.r, BLOOD.g, BLOOD.b, a))
	for i in 9:
		var x := rng.randf_range(40, 760)
		var y := rng.randf_range(20, 460)
		draw_line(Vector2(x, y), Vector2(x + rng.randf_range(-60, 60), y + 40), Color(0.6, 0.55, 0.6, 0.05), 1.0)
	# drips under the title block
	for i in 5:
		var x := 86.0 + float(i) * 46.0 + rng.randf_range(-8, 8)
		var y := 240.0
		var len := rng.randf_range(10.0, 24.0)
		draw_rect(Rect2(x, y, 3.0, len), Color(BLOOD.r, BLOOD.g, BLOOD.b, 0.55))
		draw_circle(Vector2(x + 1.5, y + len), 2.6, Color(BLOOD.r, BLOOD.g, BLOOD.b, 0.55))
	draw_circle(Vector2(150, 470), 0.0, Color(0, 0, 0, 0))


func _portrait() -> void:
	var c := Vector2(600.0, 258.0)
	var rx := 142.0
	var ry := 168.0

	# neck sits behind the skull and is narrower than it, never a box behind a circle
	var neck := PackedVector2Array([
		c + Vector2(-rx * 0.26, ry * 0.52),
		c + Vector2(rx * 0.26, ry * 0.52),
		c + Vector2(rx * 0.36, ry * 0.95),
		c + Vector2(-rx * 0.36, ry * 0.95),
	])
	draw_colored_polygon(neck, Color("#3f5030"))
	draw_circle(c + Vector2(-rx * 0.94, 6), 27.0, SKIN_DARK)
	draw_circle(c + Vector2(rx * 0.94, 6), 27.0, SKIN_DARK)

	# skull: a squashed circle with a straight jaw line
	draw_set_transform(c, 0.0, Vector2(1.0, ry / rx))
	draw_circle(Vector2.ZERO, rx, SKIN)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_rect(Rect2(c.x - rx * 0.86, c.y + ry * 0.42, rx * 1.72, ry * 0.62), SKIN)

	# decay blotches
	for i in 9:
		var p := c + Vector2(rng.randf_range(-rx * 0.72, rx * 0.72), rng.randf_range(-ry * 0.6, ry * 0.5))
		draw_circle(p, rng.randf_range(6.0, 19.0), Color(SKIN_DARK.r, SKIN_DARK.g, SKIN_DARK.b, 0.55))

	# jaw shading follows the skull, no straight bar across the face
	draw_set_transform(c, 0.0, Vector2(1.0, ry / rx))
	draw_arc(Vector2.ZERO, rx - 4.0, 0.55, PI - 0.55, 32, Color(0.10, 0.14, 0.08, 0.35), 9.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_circle(c + Vector2(rx * 0.52, ry * 0.12), 34.0, Color(0, 0, 0, 0.10))

	# brow: one heavy bar with a kink
	var brow := PackedVector2Array([
		Vector2(c.x - rx * 0.76, c.y - ry * 0.30),
		Vector2(c.x - rx * 0.18, c.y - ry * 0.38),
		Vector2(c.x + rx * 0.30, c.y - ry * 0.34),
		Vector2(c.x + rx * 0.78, c.y - ry * 0.24),
		Vector2(c.x + rx * 0.76, c.y - ry * 0.16),
		Vector2(c.x + rx * 0.28, c.y - ry * 0.24),
		Vector2(c.x - rx * 0.20, c.y - ry * 0.28),
		Vector2(c.x - rx * 0.74, c.y - ry * 0.20),
	])
	draw_colored_polygon(brow, Color("#2d3f22"))
	draw_circle(brow[0], 7.0, Color("#2d3f22"))
	draw_circle(brow[3], 7.0, Color("#2d3f22"))

	# left eye (viewer left): wide, bloodshot
	var eye_l := c + Vector2(-rx * 0.42, -ry * 0.10)
	draw_circle(eye_l, 38.0, Color("#d9c88f"))
	draw_circle(eye_l, 33.0, Color("#e7d9a8"))
	for i in 5:
		var a := float(i) * 1.3
		draw_line(eye_l + Vector2(cos(a), sin(a)) * 14.0, eye_l + Vector2(cos(a), sin(a)) * 24.0, Color(0.62, 0.1, 0.08, 0.55), 1.2)
	draw_circle(eye_l, 17.0, Color("#4d6b2c"))
	draw_circle(eye_l, 9.0, Color("#101010"))
	draw_circle(eye_l + Vector2(-4, -4), 3.0, Color(1, 1, 1, 0.75))

	# right eye (viewer right): milky, slashed
	var eye_r := c + Vector2(rx * 0.44, -ry * 0.09)
	draw_circle(eye_r, 32.0, Color("#c8c4b0"))
	draw_circle(eye_r, 27.0, Color("#ded9c6"))
	draw_line(eye_r + Vector2(-26, -18), eye_r + Vector2(22, 20), Color(0.35, 0.06, 0.06, 0.9), 3.0)

	# nose
	var nose := PackedVector2Array([
		c + Vector2(-16, ry * 0.10),
		c + Vector2(18, ry * 0.12),
		c + Vector2(10, ry * 0.26),
		c + Vector2(-12, ry * 0.25),
	])
	draw_colored_polygon(nose, Color(0.30, 0.36, 0.22))
	draw_circle(c + Vector2(-7, ry * 0.225), 4.2, Color(0.10, 0.12, 0.08))
	draw_circle(c + Vector2(7, ry * 0.225), 4.2, Color(0.10, 0.12, 0.08))

	# open mouth
	var mouth_y: float = c.y + ry * 0.42
	draw_rect(Rect2(c.x - 74, mouth_y, 148, 54), Color("#2a0b0d"))
	draw_rect(Rect2(c.x - 74, mouth_y, 148, 8), Color(0.10, 0.03, 0.04))
	# upper teeth
	for i in 7:
		var tw := 18.0
		var x := c.x - 66.0 + float(i) * 19.0
		draw_rect(Rect2(x, mouth_y + 2, tw, 15), Color("#c9bd8a"))
		draw_rect(Rect2(x, mouth_y + 13, tw, 4), Color(0.55, 0.5, 0.36, 0.8))
	# lower teeth
	for i in 6:
		var tw := 17.0
		var x := c.x - 58.0 + float(i) * 19.5
		draw_rect(Rect2(x, mouth_y + 40, tw, 12), Color("#b8ac7c"))
	# drool
	draw_rect(Rect2(c.x - 10, mouth_y + 30, 5, 34), Color(BLOOD.r, BLOOD.g, BLOOD.b, 0.85))
	draw_rect(Rect2(c.x + 18, mouth_y + 30, 4, 24), Color(BLOOD.r, BLOOD.g, BLOOD.b, 0.85))
	draw_circle(Vector2(c.x - 7.5, mouth_y + 66), 3.5, Color(BLOOD.r, BLOOD.g, BLOOD.b, 0.85))
	draw_circle(Vector2(c.x + 20, mouth_y + 56), 3.0, Color(BLOOD.r, BLOOD.g, BLOOD.b, 0.85))

	# stitched forehead gash
	var a0 := c + Vector2(-rx * 0.55, -ry * 0.62)
	var a1 := c + Vector2(-rx * 0.18, -ry * 0.40)
	draw_line(a0, a1, Color(0.42, 0.05, 0.06), 5.0)
	for i in 4:
		var u := 0.15 + float(i) * 0.22
		var p := a0.lerp(a1, u)
		var d := (a1 - a0).normalized()
		draw_line(p - Vector2(-d.y, d.x) * 7.0, p + Vector2(-d.y, d.x) * 7.0, Color(0.12, 0.08, 0.07), 2.0)

	# cheek scar
	var b0 := c + Vector2(rx * 0.20, ry * 0.12)
	var b1 := c + Vector2(rx * 0.55, ry * 0.30)
	draw_line(b0, b1, Color(0.34, 0.05, 0.05), 3.0)

	# reticle over the temple
	var ret := c + Vector2(-rx * 0.38, -ry * 0.66)
	draw_arc(ret, 44.0, 0.0, TAU, 40, Color(0.9, 0.15, 0.14, 0.85), 2.0)
	draw_arc(ret, 33.0, 0.0, TAU, 32, Color(0.9, 0.15, 0.14, 0.55), 1.0)
	for i in 4:
		var a := PI * 0.5 * float(i)
		draw_line(ret + Vector2(cos(a), sin(a)) * 34.0, ret + Vector2(cos(a), sin(a)) * 54.0, Color(0.9, 0.15, 0.14, 0.85), 2.0)
	draw_circle(ret, 2.2, Color(1.0, 0.3, 0.25, 0.9))

	# outline the whole head so it pops off the dark backdrop
	draw_set_transform(c, 0.0, Vector2(1.0, ry / rx))
	draw_arc(Vector2.ZERO, rx - 1.5, 0.0, TAU, 96, Color(0.10, 0.07, 0.06, 0.9), 3.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
