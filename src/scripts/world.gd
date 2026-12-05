extends Node2D
## Level look, ported from the canvas renderer: isometric slab floor with
## diamond tiles, 2.5D obstacle blocks, distant ruins, spawn-zone signage.

const GROUND_Y := 447.0
const LEVEL_W := 9315.0
const TILE_W := 72.0
const TILE_H := 24.0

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
	_build_colliders()


func _build_colliders() -> void:
	# the level is solid to the projectile raycaster: layer 1 = world geometry
	var body := StaticBody2D.new()
	body.name = "WorldColliders"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var ground := CollisionShape2D.new()
	var gshape := RectangleShape2D.new()
	gshape.size = Vector2(40000.0, 40.0)
	ground.shape = gshape
	ground.position = Vector2(0.0, GROUND_Y + 20.0)
	body.add_child(ground)
	for o in obstacles:
		var cs := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = o.size
		cs.shape = shape
		cs.position = o.position + o.size * 0.5
		body.add_child(cs)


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


var last_draw_x := -9999.0


func set_camera_x(v: float) -> void:
	cam_x = v
	if absf(v - last_draw_x) > 3.0:
		last_draw_x = v
		queue_redraw()


func _draw() -> void:
	var left: float = cam_x - 420.0
	var right: float = cam_x + 460.0
	draw_rect(Rect2(left - 300, -1400, (right - left) + 600, GROUND_Y + 1400), Color("#0c0c14"))
	# distant ruins
	for b in skyline:
		var sx: float = b.x - cam_x * 0.28
		if sx < left - 260 or sx > right + 260:
			continue
		_draw_block(sx, GROUND_Y - b.dy - b.h, b.w, b.h, Color("#181828"), Color("#11111d"),
			Color("#202033"), 12.0, 8.0, GROUND_Y)
		var lit: int = int(absf(b.x)) % 3
		if lit == 0 and b.h > 100.0:
			for i in 3:
				for j in 2:
					var wx: float = sx + 12.0 + i * (b.w - 30.0) / 2.4
					var wy: float = GROUND_Y - b.dy - b.h + 18.0 + j * 26.0
					draw_rect(Rect2(wx, wy, 5, 3), Color(0.55, 0.45, 0.2, 0.35))
	# mid ruins
	for b in skyline:
		var sx: float = b.x - cam_x * 0.12
		if sx < left - 260 or sx > right + 260:
			continue
		_draw_block(sx + 30.0, GROUND_Y - b.dy * 0.55 - b.h * 0.6, b.w * 0.82, b.h * 0.6,
			Color("#101020"), Color("#0b0b16"), Color("#161628"), 10.0, 6.0, GROUND_Y)
	_draw_floor(left, right)
	# industrial wall plates instead of a debug caption
	for anchor in [760.0, 1950.0, 3150.0, 4350.0, 5550.0, 6750.0, 7950.0, 9100.0]:
		if anchor < left - 200 or anchor > right + 200:
			continue
		_draw_sign(anchor, GROUND_Y - 74.0)
	for o in obstacles:
		if o.position.x + o.size.x < left - 90 or o.position.x > right + 90:
			continue
		_draw_obstacle(o)


func _draw_sign(x: float, y: float) -> void:
	# riveted hazard plate: dark steel, a red stripe and three chevrons
	draw_rect(Rect2(x, y, 84, 20), Color(0.11, 0.11, 0.17))
	draw_rect(Rect2(x, y, 84, 2), Color(0.22, 0.22, 0.3))
	draw_rect(Rect2(x, y + 18, 84, 2), Color(0.06, 0.06, 0.1))
	draw_rect(Rect2(x + 3, y + 4, 4, 12), Color(0.45, 0.09, 0.1, 0.9))
	for i in 2:
		draw_rect(Rect2(x + 54 + i * 12, y + 6, 6, 2), Color(0.32, 0.09, 0.1, 0.85))
		draw_rect(Rect2(x + 57 + i * 12, y + 9, 6, 2), Color(0.32, 0.09, 0.1, 0.85))
		draw_rect(Rect2(x + 54 + i * 12, y + 12, 6, 2), Color(0.32, 0.09, 0.1, 0.85))
	for i in 4:
		draw_rect(Rect2(x + 12 + i * 10, y + 7, 5, 6), Color(0.2, 0.2, 0.26))
	draw_rect(Rect2(x + 2, y + 2, 1, 1), Color(0.35, 0.35, 0.42))
	draw_rect(Rect2(x + 81, y + 2, 1, 1), Color(0.35, 0.35, 0.42))


func _draw_floor(left: float, right: float) -> void:
	var y := GROUND_Y
	var w: float = right - left
	draw_rect(Rect2(left, y + 12, w, 493 - y - 12), Color("#16162a"))
	draw_rect(Rect2(left, y - 12, w, 24), Color("#252540"))
	var start_x: float = floor(left / TILE_W) * TILE_W
	var x := start_x
	while x < right + TILE_W:
		var alt: bool = int(floor(x / TILE_W)) % 2 == 0
		var cx: float = x + TILE_W * 0.5
		var quad := PackedVector2Array([
			Vector2(x, y), Vector2(cx, y - TILE_H * 0.5),
			Vector2(x + TILE_W, y), Vector2(cx, y + TILE_H * 0.5),
		])
		draw_colored_polygon(quad, Color("#353553") if alt else Color("#2b2b46"))
		var outline := PackedVector2Array([quad[0], quad[1], quad[2], quad[3], quad[0]])
		draw_polyline(outline, Color(0.686, 0.686, 0.92, 0.24), 1.0)
		var facet := PackedVector2Array([
			Vector2(cx, y - TILE_H * 0.5 + 2), Vector2(x + TILE_W - 2, y),
			Vector2(cx, y + 1), Vector2(x + 2, y),
		])
		draw_colored_polygon(facet, Color(1, 1, 1, 0.06) if alt else Color(0, 0, 0, 0.14))
		x += TILE_W
	x = start_x
	while x < right + TILE_W:
		draw_line(Vector2(x, y + 12), Vector2(x, 493), Color(0.47, 0.47, 0.745, 0.22), 1.0)
		draw_line(Vector2(x, y + 12), Vector2(x + TILE_W * 0.5, 493), Color(0.47, 0.47, 0.745, 0.22), 1.0)
		x += TILE_W
	draw_line(Vector2(left, y + 11.5), Vector2(right, y + 11.5), Color(0.8, 0.8, 1.0, 0.32), 1.0)


func _draw_block(x: float, y: float, w: float, h: float, front: Color, side: Color, top: Color,
		dx: float, dy: float, ground: float) -> void:
	draw_rect(Rect2(x, y, w, h), front)
	var bottom: float = minf(ground - 2.0, y + h)
	if bottom < ground - 2.0:
		draw_rect(Rect2(x, bottom, w, ground - 2.0 - bottom), front.darkened(0.25))
	draw_colored_polygon(PackedVector2Array([
		Vector2(x + w, y), Vector2(x + w + dx, y - dy),
		Vector2(x + w + dx, bottom - dy), Vector2(x + w, bottom),
	]), side)
	draw_colored_polygon(PackedVector2Array([
		Vector2(x, y), Vector2(x + w, y), Vector2(x + w + dx, y - dy), Vector2(x + dx, y - dy),
	]), top)
	draw_rect(Rect2(x + 5, y + 4, w - 10, 3), Color(0.588, 0.588, 0.86, 0.10))


func _draw_obstacle(o: Rect2) -> void:
	var x: float = o.position.x
	var y: float = o.position.y
	var w: float = o.size.x
	var h: float = o.size.y
	var dx: float = clampf(w * 0.16, 8.0, 22.0)
	var dy: float = clampf(h * 0.08, 5.0, 12.0)
	draw_set_transform(Vector2(x + w * 0.5 + 3, y + h + 2), 0.0, Vector2(1.0, 0.28))
	draw_circle(Vector2.ZERO, w * 0.58, Color(0, 0, 0, 0.28))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var steps := 8
	for i in steps:
		var t: float = float(i) / float(steps)
		var col: Color = Color("#38385a").lerp(Color("#24243d"), t)
		draw_rect(Rect2(x, y + h * t, w, h / float(steps) + 1.0), col)
	draw_colored_polygon(PackedVector2Array([
		Vector2(x + w, y), Vector2(x + w + dx, y - dy),
		Vector2(x + w + dx, y + h - dy), Vector2(x + w, y + h),
	]), Color("#151526"))
	var top := PackedVector2Array([
		Vector2(x, y), Vector2(x + w, y), Vector2(x + w + dx, y - dy), Vector2(x + dx, y - dy),
	])
	draw_colored_polygon(top, Color("#4b4b73"))
	var outline := PackedVector2Array([top[0], top[1], top[2], top[3], top[0]])
	draw_polyline(outline, Color(0.765, 0.765, 1.0, 0.35), 1.0)
	draw_rect(Rect2(x + 0.5, y + 0.5, w - 1, h - 1), Color(1, 1, 1, 0.12), false, 1.0)
	var i2 := 1
	while i2 * 22.0 < h:
		draw_rect(Rect2(x + 6, y + i2 * 22.0, w - 12, 2), Color(1, 1, 1, 0.05))
		i2 += 1
	# per-crate dressing so the street is not a row of clones
	var pick: int = int(absf(x)) % 4
	if pick == 0 and h > 30.0:
		for i in int(w / 12.0):
			draw_rect(Rect2(x + 4 + i * 12, y + h - 12, 6, 6), Color(0.55, 0.42, 0.12, 0.55))
	elif pick == 1:
		draw_rect(Rect2(x + 6, y + 8, w * 0.3, 3), Color(0.35, 0.16, 0.1, 0.5))
		draw_rect(Rect2(x + 10, y + 12, w * 0.18, 2), Color(0.3, 0.13, 0.08, 0.45))
	elif pick == 2 and w > 40.0:
		var sx0: float = x + w * 0.55
		for i in 3:
			draw_rect(Rect2(sx0 + i * 7, y + 10, 4, 4), Color(0.45, 0.12, 0.1, 0.55))
	else:
		draw_rect(Rect2(x + 8, y + 6, w - 16, 1.5), Color(0.6, 0.62, 0.72, 0.25))
