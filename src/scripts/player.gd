extends Node2D
## The survivor: movement, aim, health. Weapons live in main.gd.
## Drawn like the canvas build: circular head, blue slab torso, slab limbs,
## pistol that follows the aim, muzzle flash, foot shadow.

const GRAVITY := 0.55
const SPEED := 4.2

var main: Node
var w := 26.0
var h := 52.0
var hp := 100.0
var max_hp := 100.0
var vx := 0.0
var vy := 0.0
var on_ground := false
var can_jump := true
var aim_angle := 0.0
var invuln_until := 0.0
var hurt_flash := 0.0
var aim_locked := false
var walk_phase := 0.0
var joy_x := 0.0
var joy_aim := Vector2.ZERO
var joy_fire := false


func setup(p_main: Node) -> void:
	main = p_main
	position = Vector2(480.0, main.GROUND_Y - h * 0.5)


func _ready() -> void:
	z_index = 10


func _physics_process(delta: float) -> void:
	if main.state != "playing":
		return
	var f: float = delta * 60.0
	var move := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move += 1.0
	if absf(joy_x) > 0.14:
		move += joy_x
	vx += move * 0.6 * f
	vx *= 0.87
	vx = clampf(vx, -SPEED, SPEED)
	if absf(vx) < 0.04:
		vx = 0.0

	if aim_locked:
		pass
	elif joy_aim.length() > 0.22:
		aim_angle = joy_aim.angle()
	else:
		var mouse_world: Vector2 = get_global_mouse_position()
		aim_angle = (mouse_world - (position + Vector2(0, -8))).angle()

	var jump_held: bool = Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_SPACE) or main.joy_jump
	if jump_held and can_jump and on_ground:
		vy = -10.5
		can_jump = false
	if not jump_held:
		can_jump = true

	position.x += vx * f
	position.x = clampf(position.x, 30.0, main.LEVEL_W - 30.0)
	_resolve_obstacles()

	position.y += vy * f
	vy = minf(vy + GRAVITY * f, 16.0)
	var feet: float = position.y + h * 0.5
	var ground: float = main.GROUND_Y
	for o in main.world.obstacles:
		var top: float = o.position.y
		var inside_x: bool = position.x > o.position.x - w * 0.5 and position.x < o.position.x + o.size.x + w * 0.5
		if inside_x and feet >= top - 2.0 and feet <= top + 34.0 and vy >= 0.0:
			ground = minf(ground, top)
	if feet >= ground:
		position.y = ground - h * 0.5
		vy = 0.0
		on_ground = true
	else:
		on_ground = false

	hurt_flash = maxf(0.0, hurt_flash - delta * 1000.0)
	walk_phase += absf(vx) * 0.12 * f
	queue_redraw()


func _resolve_obstacles() -> void:
	for o in main.world.obstacles:
		var feet: float = position.y + h * 0.5
		if feet <= o.position.y + 1.0:
			continue
		var overlap_x: bool = absf(position.x - (o.position.x + o.size.x * 0.5)) < o.size.x * 0.5 + w * 0.5
		if not overlap_x:
			continue
		if position.x < o.position.x + o.size.x * 0.5:
			position.x = o.position.x - w * 0.5
		else:
			position.x = o.position.x + o.size.x + w * 0.5
		vx = 0.0


func take_damage(dmg: float, dir: float) -> void:
	if main.sim_time < invuln_until or main.state != "playing":
		return
	hp = maxf(0.0, hp - dmg)
	main.audio.play("player_hurt", position)
	invuln_until = main.sim_time + 900.0
	vx += dir * 2.4
	hurt_flash = 220.0
	main.shake = maxf(main.shake, 5.0)
	main.blood_spray(position + Vector2(0, -10), dir, 0.8)
	main.add_decal(position.x, main.GROUND_Y, 7.0 + randf() * 5.0)
	if hp <= 0.0:
		main.end_game()


func hair_cap() -> PackedVector2Array:
	# Every vertex is a consecutive sample of one arc, and the closing edge is the
	# chord between the two ends: a plain circular segment. Do NOT append corners
	# computed as sqrt(R^2 - y^2) — they land exactly on the circle, the polygon
	# becomes self-touching, the triangulator rejects it and *nothing* is drawn
	# ("Invalid polygon data, triangulation failed", once per frame). The 0.2 rad
	# overhang keeps the hairline above the eye (y = -1.57 at R 7.9).
	var cap := PackedVector2Array()
	var start_a := PI + 0.2
	var end_a := TAU - 0.2
	for i in 15:
		var a: float = start_a + (end_a - start_a) * float(i) / 14.0
		cap.append(Vector2(cos(a) * 7.9, sin(a) * 7.9))
	return cap


func flash_polygon(amount: float) -> PackedVector2Array:
	var m: float = clampf(amount, 0.0, 1.0)
	var flash := PackedVector2Array()
	for i in 8:
		var a2: float = TAU * float(i) / 8.0
		var rr: float = (3.0 + 5.0 * m) if i % 2 == 0 else (1.4 + 1.8 * m)
		flash.append(Vector2(21.0 + cos(a2) * rr * 1.7, sin(a2) * rr))
	return flash


func _draw() -> void:
	var swing: float = sin(walk_phase * 3.0) * 0.32 * clampf(absf(vx) / SPEED, 0.0, 1.0)
	if not on_ground:
		swing = 0.45
	var fx: float = 1.0 if cos(aim_angle) >= 0.0 else -1.0
	var skin := Color("#e8c9a0")
	var shirt := Color("#0a84ff")
	if hurt_flash > 0.0:
		skin = skin.lerp(Color(1, 0.35, 0.35), 0.55)
		shirt = shirt.lerp(Color(1, 0.2, 0.2), 0.5)

	# foot shadow
	draw_set_transform(Vector2(0, h * 0.5 + 1), 0.0, Vector2(1, 0.28))
	draw_circle(Vector2.ZERO, 13.0, Color(0, 0, 0, 0.34))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# legs
	for side in [-1.0, 1.0]:
		var rot: float = (swing if side < 0 else -swing) * fx
		draw_set_transform(Vector2(6.0 * side, 20.0), rot, Vector2(1, 1))
		draw_rect(Rect2(-4.5, -11.0, 9.0, 22.0), Color("#243040") if side < 0 else Color("#2d3b4d"))
		draw_rect(Rect2(-4.5, 6.5, 9.0, 4.5), Color("#12161d"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# hips bridge the torso and the legs
	draw_rect(Rect2(-8.5, 0.5, 17.0, 13.0), Color("#1b2530"))
	# torso + head
	var lean: float = clampf(vx / SPEED, -1.0, 1.0) * 0.05
	draw_set_transform(Vector2(0, -12.0), lean, Vector2(1, 1))
	draw_rect(Rect2(-11, -13, 22, 26), shirt)
	draw_rect(Rect2(-11, -13, 22, 3.2), shirt.lightened(0.12))
	draw_rect(Rect2(4, -13, 7, 26), shirt.darkened(0.18))
	draw_rect(Rect2(-6, -11, 4, 19), Color(1, 1, 1, 0.08))
	draw_rect(Rect2(-11, 8.5, 22, 2.6), Color("#1a222c"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_set_transform(Vector2(0, -32.0), lean * 0.5, Vector2(1, 1))
	# round skull to match the zombie heads, with a shaded edge
	draw_circle(Vector2.ZERO, 8.0, skin)
	draw_circle(Vector2(-2.2, -2.4), 3.0, skin.lightened(0.10))
	draw_arc(Vector2.ZERO, 7.6, -0.6, 2.6, 10, skin.darkened(0.14), 1.2)
	# dark hair needs a readable tone: #2b2119 vanished into the night backdrop
	var hair := Color("#43342a")
	draw_colored_polygon(hair_cap(), hair)
	# a straight hairline reads as a skullcap: a fringe at the front, a nape at
	# the back and two tufts break the dome
	draw_rect(Rect2(5.1, -2.6, 2.9, 2.4), hair)
	draw_rect(Rect2(-8.4, -1.8, 3.2, 5.4), hair)
	draw_circle(Vector2(-7.0, 3.2), 1.4, hair)
	draw_circle(Vector2(-1.7, -7.1), 1.5, hair)
	draw_circle(Vector2(1.2, -7.3), 1.4, hair)
	draw_arc(Vector2.ZERO, 6.4, PI + 0.55, TAU - 0.55, 12, Color(1, 1, 1, 0.12), 1.1)
	# eye toward the aim, plus a mouth line
	var eye_x: float = 3.0 * fx
	draw_circle(Vector2(eye_x, 1.4), 1.8, Color(0.96, 0.96, 0.99))
	draw_circle(Vector2(eye_x + 0.7 * fx, 1.4), 0.9, Color("#101018"))
	draw_rect(Rect2(eye_x - 1.4, 4.6, 2.8, 0.9), Color(0.42, 0.24, 0.2))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# gun arm toward the aim
	var kick: float = (main.recoil if main != null else 0.0) * 3.0
	var hand := Vector2(cos(aim_angle) * (14.0 - kick), -14.0 + sin(aim_angle) * (10.0 - kick * 0.5))
	draw_set_transform(hand, aim_angle, Vector2(1, 1))
	draw_rect(Rect2(-3, -3, 7, 6), skin)
	draw_rect(Rect2(-3, -3, 7, 1.6), skin.lightened(0.12))
	draw_circle(Vector2(1.4, 0.6), 2.0, skin.darkened(0.06))
	# the held weapon changes with the loadout instead of always being a pistol
	var wid: String = "pistol"
	if main != null and main.has_method("current_weapon"):
		wid = str(main.current_weapon().id)
	match wid:
		"shotgun":
			draw_rect(Rect2(2, -3.0, 26, 6), Color("#2a2f36"))
			draw_rect(Rect2(2, -3.0, 26, 1.6), Color(1, 1, 1, 0.14))
			draw_rect(Rect2(2, 0.4, 10, 2.4), Color("#4a3626"))
		"rifle":
			draw_rect(Rect2(2, -2.2, 22, 4.4), Color("#252a31"))
			draw_rect(Rect2(10, 1.6, 4, 5), Color("#3a4048"))
		"rocket":
			draw_rect(Rect2(0, -4.0, 26, 8), Color("#3a3f46"))
			draw_rect(Rect2(26, -2.4, 4, 4.8), Color("#c8a24a"))
		"chainsaw":
			draw_rect(Rect2(2, -3.4, 12, 6.8), Color("#c06a22"))
			draw_rect(Rect2(14, -2.6, 16, 5.2), Color("#767d86"))
			for i in 5:
				draw_rect(Rect2(15 + i * 3, -4.2, 1.4, 1.6), Color("#2a2f36"))
		"flamethrower":
			draw_rect(Rect2(2, -3.0, 18, 6), Color("#2a2f36"))
			draw_rect(Rect2(20, -2.0, 8, 4), Color("#8a8f98"))
			draw_rect(Rect2(-2, -5.0, 7, 10), Color("#7d2f26"))
		_:
			draw_rect(Rect2(2, -2.5, 18, 5), Color("#2a2f36"))
			draw_rect(Rect2(2, -2.5, 18, 1.5), Color(1, 1, 1, 0.12))
	if main.muzzle > 0.15:
		var m: float = clampf(main.muzzle / 7.0, 0.0, 1.0)
		draw_colored_polygon(flash_polygon(m), Color(1.0, 0.8, 0.35, 0.92))
		draw_circle(Vector2(21, 0), 1.2 + 2.0 * m, Color(1, 1, 0.92))
		# hot streak out of the barrel
		draw_rect(Rect2(21.0, -0.9 * m, 9.0 * m, 1.8 * m), Color(1.0, 0.9, 0.6, 0.85 * m))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# other arm
	draw_set_transform(Vector2(cos(aim_angle) * 8.0, -13.0 + sin(aim_angle) * 6.0), aim_angle, Vector2(1, 1))
	draw_rect(Rect2(-3.5, -3, 7, 6), skin)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
