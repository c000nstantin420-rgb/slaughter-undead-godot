extends Node2D
## The survivor: movement, aim, health. Weapons live in main.gd.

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
var walk_phase := 0.0
var joy_x := 0.0
var joy_aim := Vector2.ZERO
var joy_fire := false
var parts := {}
var gun: Sprite2D
var muzzle_flash: Sprite2D


func setup(p_main: Node) -> void:
	main = p_main
	position = Vector2(main.GROUND_Y * 0.0 + 480.0, main.GROUND_Y - h * 0.5)


func _ready() -> void:
	z_index = 10
	var white: Texture2D = main.white_tex
	parts["legL"] = _part(white, Color("#243040"), Vector2(-6, 20), Vector2(9, 22))
	parts["legR"] = _part(white, Color("#2d3b4d"), Vector2(6, 20), Vector2(9, 22))
	parts["torso"] = _part(white, Color("#0a84ff"), Vector2(0, -12), Vector2(22, 26))
	parts["armL"] = _part(white, Color("#e8c9a0"), Vector2(-10, -14), Vector2(7, 16))
	parts["armR"] = _part(white, Color("#e8c9a0"), Vector2(10, -14), Vector2(7, 16))
	parts["head"] = _part(white, Color("#e8c9a0"), Vector2(0, -32), Vector2(15, 15))
	gun = _part(white, Color("#2a2f36"), Vector2(0, 0), Vector2(26, 6))
	gun.z_index = 2
	muzzle_flash = _part(white, Color("#ffd36b"), Vector2(0, 0), Vector2(10, 10))
	muzzle_flash.visible = false
	muzzle_flash.z_index = 3


func _part(tex: Texture2D, col: Color, pos: Vector2, size: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.modulate = col
	s.position = pos
	s.scale = size
	add_child(s)
	return s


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

	# aim: the right stick wins, otherwise the mouse
	if joy_aim.length() > 0.22:
		aim_angle = joy_aim.angle()
	else:
		var mouse_world: Vector2 = get_global_mouse_position()
		aim_angle = (mouse_world - (position + Vector2(0, -8))).angle()

	if (Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_SPACE)) and can_jump and on_ground:
		vy = -10.5
		can_jump = false
	if not Input.is_key_pressed(KEY_W) and not Input.is_key_pressed(KEY_SPACE):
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
	_update_visuals(f)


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
	invuln_until = main.sim_time + 900.0
	vx += dir * 2.4
	hurt_flash = 220.0
	main.shake = maxf(main.shake, 5.0)
	main.blood_spray(position + Vector2(0, -10), dir, 0.8)
	main.add_decal(position.x, main.GROUND_Y, 7.0 + randf() * 5.0)
	if hp <= 0.0:
		main.end_game()


func _update_visuals(f: float) -> void:
	var swing: float = sin(walk_phase * 3.0) * 0.35 * clampf(absf(vx) / SPEED, 0.0, 1.0)
	if on_ground:
		parts["legL"].rotation = swing
		parts["legR"].rotation = -swing
	else:
		parts["legL"].rotation = 0.5
		parts["legR"].rotation = -0.3
	# torso and head lean into the aim
	var lean: float = clampf(vx / SPEED, -1.0, 1.0) * 0.06
	parts["torso"].rotation = lean
	parts["head"].rotation = lean * 0.5
	var facing: float = 1.0 if cos(aim_angle) >= 0.0 else -1.0
	# arms hold the gun toward the aim
	for a in ["armL", "armR"]:
		parts[a].position = Vector2(cos(aim_angle) * 10.0, -14.0 + sin(aim_angle) * 8.0)
		parts[a].rotation = aim_angle
	gun.rotation = aim_angle
	gun.position = Vector2(cos(aim_angle) * 20.0, -8.0 + sin(aim_angle) * 20.0)
	gun.flip_v = facing < 0.0
	muzzle_flash.position = gun.position + Vector2(cos(aim_angle), sin(aim_angle)) * 16.0
	muzzle_flash.rotation = aim_angle
	muzzle_flash.visible = main.muzzle > 0.0
	var flash_col := Color(1, 0.85, 0.4)
	if hurt_flash > 0.0:
		flash_col = Color(1, 0.4, 0.4)
	parts["torso"].modulate = Color("#0a84ff").lerp(Color(1, 0.2, 0.2), 0.5) if hurt_flash > 0.0 else Color("#0a84ff")
	if hurt_flash > 0.0:
		parts["head"].modulate = Color(1, 0.45, 0.45)
	else:
		parts["head"].modulate = Color("#e8c9a0")
	muzzle_flash.modulate = flash_col
