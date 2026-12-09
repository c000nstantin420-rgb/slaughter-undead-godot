extends Node2D
## A coil of barbed wire on the ground. Drawn once; the slow field itself lives
## in main.gd (_update_wire), this node only shows what is already there.

var w := 79.0


func _draw() -> void:
	var half: float = w * 0.5
	# soft slow-field hint on the ground so the area is readable
	draw_rect(Rect2(-half - 4.0, -26.0, w + 8.0, 28.0), Color(0.92, 0.86, 0.72, 0.045))
	draw_line(Vector2(-half - 3.0, 1.0), Vector2(half + 3.0, 1.0), Color(0, 0, 0, 0.35), 4.0)
	# four loose loops, each a squashed sine so it reads as coiled wire
	for i in 4:
		var y: float = -5.0 - float(i) * 3.4
		var pts := PackedVector2Array()
		var n := 22
		for k in n + 1:
			var u: float = float(k) / float(n)
			pts.append(Vector2(lerpf(-half, half, u), y - sin(u * TAU) * (5.0 - float(i) * 0.8)))
		draw_polyline(pts, Color("#b9bec8"), 1.9, true)
	# barbs: alternating steel and rust, long enough to read at 1x
	for b in 14:
		var bx: float = lerpf(-half + 3.0, half - 3.0, float(b) / 13.0)
		var by: float = -6.0 - fmod(float(b) * 2.6, 12.0)
		var a: float = float(b) * 1.9
		var col := Color("#e2e6ef") if b % 3 != 0 else Color("#c08a5e")
		draw_line(Vector2(bx, by), Vector2(bx + cos(a) * 4.6, by + sin(a) * 4.6), col, 1.6)
		draw_line(Vector2(bx, by), Vector2(bx + cos(a + 2.5) * 4.0, by + sin(a + 2.5) * 4.0), col, 1.4)
	# posts
	for side in [-1.0, 1.0]:
		var x: float = half * side
		draw_line(Vector2(x, 1.0), Vector2(x, -19.0), Color("#6f6a62"), 2.6)
		draw_line(Vector2(x - 0.8, 0.0), Vector2(x - 0.8, -18.0), Color("#8b857a"), 1.0)
		draw_circle(Vector2(x, -19.5), 2.0, Color("#a49b8d"))
