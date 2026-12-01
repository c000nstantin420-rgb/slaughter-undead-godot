extends Node2D
## Level geometry: ground, obstacle blocks, parallax ruins.
## Numbers are 1:1 from the canvas game (src/config/world.js).

const GROUND_Y := 447.0
const LEVEL_W := 9315.0

const SPECS := [
	{x = 700, w = 120, h = 60}, {x = 980, w = 70, h = 40}, {x = 1150, w = 90, h = 85},
	{x = 1595, w = 110, h = 80}, {x = 1700, w = 100, h = 165}, {x = 1805, w = 110, h = 80},
	{x = 2050, w = 110, h = 60}, {x = 2280, w = 100, h = 85}, {x = 2520, w = 80, h = 45},
	{x = 2750, w = 120, h = 85}, {x = 2980, w = 90, h = 55},
	{x = 3385, w = 120, h = 85}, {x = 3500, w = 110, h = 170}, {x = 3615, w = 120, h = 85},
	{x = 4000, w = 120, h = 70}, {x = 4230, w = 100, h = 85}, {x = 4460, w = 80, h = 40},
	{x = 4700, w = 190, h = 44}, {x = 5020, w = 110, h = 62}, {x = 5300, w = 140, h = 56},
	{x = 5770, w = 130, h = 80}, {x = 5892, w = 115, h = 150}, {x = 6000, w = 100, h = 200},
	{x = 6107, w = 115, h = 150}, {x = 6230, w = 130, h = 80},
	{x = 6800, w = 120, h = 85}, {x = 7050, w = 100, h = 60}, {x = 7300, w = 140, h = 56},
	{x = 7600, w = 90, h = 46}, {x = 7900, w = 110, h = 85}, {x = 8200, w = 130, h = 55},
	{x = 8500, w = 100, h = 75}, {x = 8800, w = 120, h = 46},
]

var obstacles: Array[Rect2] = []
var skyline: Array = []
var cam_x := 0.0


func _ready() -> void:
	for s in SPECS:
		obstacles.append(Rect2(s.x - s.w * 0.5, GROUND_Y - s.h, s.w, s.h))
	_build_skyline()
	z_index = -20


func _build_skyline() -> void:
	# same LCG as the canvas build, so the ruins silhouette matches
	var seed_val := 1337
	var rnd := func() -> float:
		seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
		return float(seed_val) / 2147483647.0
	var x := -200.0
	while x < LEVEL_W + 400.0:
		var w: float = 70.0 + rnd.call() * 120.0
		skyline.append({
			x = x,
			dy = 120.0 + rnd.call() * 420.0,
			w = w,
			h = 60.0 + rnd.call() * 200.0,
		})
		x += w + 30.0 + rnd.call() * 90.0


func set_camera_x(v: float) -> void:
	cam_x = v
	queue_redraw()


func _draw() -> void:
	# sky
	draw_rect(Rect2(0, -2000, LEVEL_W, GROUND_Y + 2000), Color("#141018"))
	# parallax ruins
	for b in skyline:
		var sx: float = b.x - cam_x * 0.72
		if sx < cam_x - 400 or sx > cam_x + 1400:
			continue
		var top: float = GROUND_Y - b.dy
		draw_rect(Rect2(sx, top - b.h, b.w, b.h + b.dy), Color(0.10, 0.09, 0.14))
		draw_rect(Rect2(sx, top - b.h, b.w, 3), Color(0.16, 0.14, 0.20))
	# mid ruins
	for b in skyline:
		var sx: float = b.x - cam_x * 0.35
		if sx < cam_x - 400 or sx > cam_x + 1400:
			continue
		var top: float = GROUND_Y - b.dy * 0.45
		draw_rect(Rect2(sx + 40, top - b.h * 0.55, b.w * 0.8, b.h * 0.55 + b.dy), Color(0.07, 0.06, 0.09))
	# ground
	draw_rect(Rect2(-500, GROUND_Y, LEVEL_W + 1000, 900), Color("#1c1517"))
	draw_rect(Rect2(-500, GROUND_Y, LEVEL_W + 1000, 5), Color("#2a2024"))
	# ground grime bands
	var gx := int(cam_x / 130.0) * 130.0 - 260.0
	while gx < cam_x + 1100.0:
		var h := 26.0 + fmod(absf(gx * 7.13), 40.0)
		draw_rect(Rect2(gx, GROUND_Y + 6, 62, h), Color(0.09, 0.07, 0.08, 0.85))
		gx += 130.0
	# obstacles
	for o in obstacles:
		if o.position.x + o.size.x < cam_x - 200 or o.position.x > cam_x + 1100:
			continue
		draw_rect(o, Color("#2b2b31"))
		draw_rect(Rect2(o.position.x, o.position.y, o.size.x, 6), Color("#3d3d46"))
		draw_rect(Rect2(o.position.x, o.position.y, 4, o.size.y), Color("#37373f"))
		draw_rect(Rect2(o.position.x + o.size.x - 4, o.position.y, 4, o.size.y), Color("#232329"))
		# brick seams
		var rows := int(o.size.y / 18.0)
		for r in rows:
			var yy: float = o.position.y + r * 18.0 + 12.0
			draw_line(Vector2(o.position.x + 4, yy), Vector2(o.position.x + o.size.x - 4, yy), Color(0.13, 0.13, 0.15), 1.0)
