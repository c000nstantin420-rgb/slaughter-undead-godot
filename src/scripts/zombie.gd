extends Node2D
## One zombie body. Limb-accurate damage, dismemberment, climb, crawl, burn.
## Rules and numbers are 1:1 from the canvas build (Zombie.js, ZombieAI.js,
## DamageSystem.js).

const LIMBS := ["head", "torso", "armL", "armR", "legL", "legR"]
const LIMB_DEF := {
	head = {w = 16.0, h = 16.0, ox = 0.0, oy = -30.0, hp = 30.0, mult = 2.0},
	torso = {w = 20.0, h = 24.0, ox = 0.0, oy = -12.0, hp = 50.0, mult = 1.0},
	armL = {w = 8.0, h = 18.0, ox = -15.0, oy = -16.0, hp = 20.0, mult = 0.5},
	armR = {w = 8.0, h = 18.0, ox = 15.0, oy = -16.0, hp = 20.0, mult = 0.5},
	legL = {w = 9.0, h = 20.0, ox = -6.0, oy = 10.0, hp = 25.0, mult = 0.5},
	legR = {w = 9.0, h = 20.0, ox = 6.0, oy = 10.0, hp = 25.0, mult = 0.5},
}
const ZCOL := {
	normal = {head = "#6ab06a", torso = "#4a7a4a", armL = "#78c078", armR = "#78c078", legL = "#3a5a3a", legR = "#3a5a3a"},
	sprint = {head = "#9aa86a", torso = "#6a7a44", armL = "#aaba78", armR = "#aaba78", legL = "#4a5a34", legR = "#4a5a34"},
	tank = {head = "#7a8a9a", torso = "#48586a", armL = "#8a9aaa", armR = "#8a9aaa", legL = "#38485a", legR = "#38485a"},
	crawler = {head = "#8c9a5e", torso = "#5c4a3a", armL = "#9aa878", armR = "#9aa878", legL = "#3a2e24", legR = "#3a2e24"},
}
const VARIANTS := {
	normal = {hpMult = 1.0, baseSpeed = 1.55, crawlSpeed = 0.9, scale = 1.0},
	tank = {hpMult = 1.6, baseSpeed = 1.0, crawlSpeed = 0.9, scale = 1.18},
	sprint = {hpMult = 0.8, baseSpeed = 2.5, crawlSpeed = 0.9, scale = 0.92},
	crawler = {hpMult = 0.75, baseSpeed = 1.55, crawlSpeed = 1.9, scale = 0.95},
}
const MELEE_RANGE := 56.0
const STEP_UP := 28.0
const ATTACK_ANIM_MS := 520.0
const LIMBLESS_BLEEDOUT_MS := 3200.0
const CLIMB_SPEED := 2.6
const GRAVITY := 0.55

var main: Node
var player: Node
var variant := "normal"
var hp_mult := 1.0
var scale_f := 1.0
var base_speed := 1.55
var crawl_speed := 0.9
var speed := 1.5
var w := 22.0
var h := 52.0
var vx := 0.0
var vy := 0.0
var on_ground := false
var facing := -1
var state := "WALKING"
var prone := false
var immobile := false
var limbs := {}
var parts := {}
var leg_phase := 0.0
var attack_cd := 0.0
var attack_anim := 0.0
var attack_dir := 1
var hit_flash := 0.0
var dead := false
var headless := 0.0
var headless_started := false
var bleed := 0.0
var bleed_clock := 0.0
var limbless_started := false
var limbless_timer := 0.0
var burning := 0.0
var burn_tick := 0.0
var stumble := 0.0
var climb_cd := 0.0
var hop_cd := 0.0
var is_climbing := false
var climb_top := 0.0
var climb_obj: Rect2
var climb_side := 1
var chainsaw_stagger := 0.0
var hit_since_spawn := 0
var corpse_mode := false
var depth_scale := 1.0
var depth_offset := 0.0

var white_tex: Texture2D


func setup(p_main: Node, p_player: Node, p_variant: String, p_x: float) -> void:
	main = p_main
	player = p_player
	variant = p_variant
	var d: Dictionary = VARIANTS[variant]
	hp_mult = d.hpMult
	base_speed = d.baseSpeed
	crawl_speed = d.crawlSpeed
	scale_f = d.scale
	depth_offset = randf_range(-4.0, 4.0)
	position = Vector2(p_x, main.GROUND_Y - 70.0)
	vy = 3.0
	leg_phase = randf() * TAU
	facing = -1


func _ready() -> void:
	z_index = 5
	white_tex = main.white_tex
	w = 22.0 * scale_f
	h = 52.0 * scale_f
	for t in LIMBS:
		var d: Dictionary = LIMB_DEF[t]
		limbs[t] = {
			hp = d.hp * hp_mult, max_hp = d.hp * hp_mult, active = true,
			hanging = false, hang_timer = 0.0, kick = 0.0,
			w = d.w * scale_f, h = d.h * scale_f,
		}
	_build_parts()
	if variant == "crawler":
		# born without legs – it has been dragging itself for a while
		for t in ["legL", "legR"]:
			limbs[t].active = false
			limbs[t].hp = 0.0
			parts[t].visible = false
		bleed = 55.0
		prone = true
		state = "CRAWLING"
		depth_scale = 1.0


func _build_parts() -> void:
	var cols: Dictionary = ZCOL[variant]
	for t in LIMBS:
		var outline := Sprite2D.new()
		outline.texture = white_tex
		outline.modulate = Color(0.05, 0.05, 0.06)
		outline.scale = Vector2(limbs[t].w + 2.0, limbs[t].h + 2.0)
		outline.position = Vector2(LIMB_DEF[t].ox, LIMB_DEF[t].oy) * scale_f
		outline.name = t + "_outline"
		add_child(outline)
		parts[t + "_outline"] = outline
		var s := Sprite2D.new()
		s.texture = white_tex
		s.modulate = Color(cols[t])
		s.name = t
		# a 1x1 white texture scaled to the limb box
		var sz: Vector2 = Vector2(limbs[t].w, limbs[t].h)
		s.scale = sz
		s.position = Vector2(LIMB_DEF[t].ox, LIMB_DEF[t].oy) * scale_f
		add_child(s)
		parts[t] = s


func limb_pos(t: String) -> Vector2:
	return position + Vector2(LIMB_DEF[t].ox, LIMB_DEF[t].oy) * scale_f


func limb_rect(t: String) -> Rect2:
	var d: Dictionary = LIMB_DEF[t]
	var sz := Vector2(limbs[t].w, limbs[t].h)
	return Rect2(limb_pos(t) - sz * 0.5, sz)


func active_limbs() -> int:
	var n := 0
	for t in LIMBS:
		if limbs[t].active:
			n += 1
	return n


func apply_damage(t: String, dmg: float, dir: float) -> void:
	if dead or corpse_mode:
		return
	var lb: Dictionary = limbs[t]
	if not lb.active:
		return
	var eff: float = dmg * LIMB_DEF[t].mult
	lb.hp -= eff
	hit_flash = 6.0
	hit_since_spawn += 1
	lb.kick = clampf(lb.kick + dir * 0.45, -0.7, 0.7)
	var p := limb_pos(t)
	main.blood_spray(p, dir, 1.0)
	main.add_hitmark(p, false)
	if lb.hp <= 0.0:
		var weak: bool = eff < lb.max_hp * 0.25
		if weak and not lb.hanging and t != "head" and t != "torso":
			lb.hp = 0.5
			lb.hanging = true
			lb.hang_timer = 0.26 + randf() * 0.24
		else:
			sever(t, dir)


func sever(t: String, dir: float) -> void:
	if not limbs[t].active and not limbs[t].hanging:
		return
	limbs[t].hp = 0.0
	limbs[t].active = false
	limbs[t].hanging = false
	var p := limb_pos(t)
	var col: Color = Color(ZCOL[variant][t])
	main.blood_burst(p, dir)
	main.spawn_gib(t, p, dir, col, limbs[t].w, limbs[t].h)
	bleed = 150.0
	bleed_clock = 0.0
	if parts.has(t):
		parts[t].visible = false
	if parts.has(t + "_outline"):
		parts[t + "_outline"].visible = false
	if (t == "legL" or t == "legR") and not dead:
		stumble = 360.0
	if t == "torso":
		main.kill_zombie(self)
		return
	# a body that loses everything but the torso bleeds out
	if active_limbs() <= 1 and not dead:
		limbs["torso"].hp = maxf(1.0, limbs["torso"].hp)


func _physics_process(delta: float) -> void:
	if dead or corpse_mode or main == null:
		return
	var f: float = delta * 60.0
	var really_dead: bool = _update_state(f, delta)
	if really_dead:
		return
	_update_motion(f)
	_update_visuals(f)
	# stump bleeding
	if bleed > 0.0:
		bleed_clock -= delta * 1000.0
		if bleed_clock <= 0.0:
			bleed_clock = 120.0
			main.blood_spray(position + Vector2(0, -6), facing, 0.35)
			bleed -= 6.0
	if burning > 0.0:
		burning -= delta * 1000.0
		burn_tick -= delta * 1000.0
		if burn_tick <= 0.0:
			burn_tick = 110.0
			main.spawn_flame_puff(position + Vector2(randf_range(-9, 9), randf_range(-38, 2)))
			var t: String = LIMBS[randi() % LIMBS.size()]
			if limbs[t].active:
				apply_damage(t, 4.8 * 0.3, 0.0)


func _update_state(f: float, delta: float) -> bool:
	var ms: float = delta * 1000.0
	attack_cd = maxf(0.0, attack_cd - ms)
	attack_anim = maxf(0.0, attack_anim - ms)
	climb_cd = maxf(0.0, climb_cd - ms)
	hop_cd = maxf(0.0, hop_cd - ms)
	hit_flash = maxf(0.0, hit_flash - ms)
	stumble = maxf(0.0, stumble - ms)
	chainsaw_stagger = maxf(0.0, chainsaw_stagger - ms)
	for t in LIMBS:
		var lb: Dictionary = limbs[t]
		if lb.kick != 0.0:
			lb.kick *= 0.86
		if lb.hanging:
			lb.hang_timer -= ms
			if lb.hang_timer <= 0.0:
				sever(t, 1.0 if vx >= 0.0 else -1.0)

	if not limbs["torso"].active:
		main.kill_zombie(self)
		return true
	if not limbs["head"].active:
		if not headless_started:
			headless_started = true
			headless = 780.0
			bleed = 260.0
			bleed_clock = 0.0
			main.shake = maxf(main.shake, 3.0)
		headless -= ms
		if headless <= 0.0:
			main.kill_zombie(self)
			return true

	var legs := (1 if limbs["legL"].active else 0) + (1 if limbs["legR"].active else 0)
	var arms := (1 if limbs["armL"].active else 0) + (1 if limbs["armR"].active else 0)
	immobile = legs == 0 and arms == 0
	prone = legs == 0
	if immobile:
		if not limbless_started:
			limbless_started = true
			limbless_timer = LIMBLESS_BLEEDOUT_MS
			bleed = maxf(bleed, 420.0)
			bleed_clock = 0.0
			main.blood_burst(position + Vector2(0, 8), facing)
		limbless_timer -= ms
		if limbless_timer < LIMBLESS_BLEEDOUT_MS - 700.0:
			bleed = maxf(bleed, 30.0)
		if limbless_timer <= 0.0:
			main.kill_zombie(self)
			return true
	if immobile:
		state = "CRAWLING"
		speed = 0.0
	elif legs == 2:
		state = "WALKING"
		speed = base_speed
	elif legs == 1:
		state = "HOPPING"
		speed = base_speed * 0.5
	else:
		state = "CRAWLING"
		speed = crawl_speed * (1.0 if arms > 0 else 0.6)
	if headless > 0.0:
		state = "HEADLESS"
		speed = (crawl_speed * 0.85) if prone else (base_speed * 0.9)
	if is_climbing:
		_update_climb(f)
		if is_climbing:
			return false
	return false


func _update_motion(f: float) -> void:
	var dx: float = player.position.x - position.x
	var dy: float = player.position.y - position.y
	var dist: float = sqrt(dx * dx + dy * dy)
	if dx > 12.0:
		facing = 1
	elif dx < -12.0:
		facing = -1
	var dir_x := facing

	if dist < MELEE_RANGE and attack_cd <= 0.0 and not immobile:
		_attack()

	if immobile or chainsaw_stagger > 0.0:
		vx = 0.0
	elif dist < MELEE_RANGE:
		vx = 0.0
		var melee_gap: float = (w + player.w) * 0.5 + 5.0
		var overlap: float = melee_gap - absf(dx)
		if overlap > 0.0 and stumble <= 0.0:
			var away: float = -dir_x if dx == 0.0 else -signf(dx)
			position.x += away * minf(overlap, 2.0 * f)
	else:
		vx = 0.0 if stumble > 0.0 else dir_x * speed
		# slight wander so a pack fans out instead of stacking on one pixel line
		vx += sin(main.sim_time / 420.0 + leg_phase) * 0.22
		if headless > 0.0:
			vx += sin(main.sim_time / 95.0) * 0.8

	if state == "HOPPING" and on_ground and hop_cd <= 0.0:
		vy = -4.4
		hop_cd = 330.0

	if not immobile:
		leg_phase += (0.3 if prone else 0.14) * f

	# gravity + horizontal move with obstacle handling
	position.x += vx * f
	_resolve_obstacles(f, dir_x)
	position.y += vy * f
	vy = minf(vy + GRAVITY * f, 16.0)
	var feet: float = position.y + h * 0.5
	var ground: float = main.GROUND_Y
	if feet < ground:
		on_ground = false
		# standing on an obstacle lid?
		for o in main.world.obstacles:
			var top: float = o.position.y
			if position.x > o.position.x - w * 0.5 and position.x < o.position.x + o.size.x + w * 0.5:
				if feet >= top - 2.0 and feet <= top + 30.0:
					ground = top
					break
	if feet >= ground:
		position.y = ground - h * 0.5
		vy = 0.0
		on_ground = true
	else:
		on_ground = false


func _resolve_obstacles(f: float, dir_x: int) -> void:
	for o in main.world.obstacles:
		var is_near_x: bool = absf(position.x - (o.position.x + o.size.x * 0.5)) < o.size.x * 0.5 + w * 0.5
		if not is_near_x:
			continue
		var top: float = o.position.y
		var feet: float = position.y + h * 0.5
		if feet <= top + 1.0:
			continue
		# foot level with the lid? push back out of the block
		if absf(position.x - (o.position.x + o.size.x * 0.5)) < o.size.x * 0.5 + w * 0.5:
			var rise: float = feet - top
			if rise <= STEP_UP:
				position.y = top - h * 0.5
				vy = 0.0
				on_ground = true
			else:
				# climb the wall when it stands between us and the player
				if not is_climbing and climb_cd <= 0.0 and _wall_is_goal(o):
					_start_climb(o)
				var left: bool = position.x < o.position.x + o.size.x * 0.5
				position.x = o.position.x - w * 0.5 if left else o.position.x + o.size.x + w * 0.5


func _wall_is_goal(o: Rect2) -> bool:
	var top: float = o.position.y
	if player.position.y + player.h * 0.5 <= top + 6.0:
		return true
	return (player.position.x - (o.position.x + o.size.x * 0.5)) * (position.x - (o.position.x + o.size.x * 0.5)) < 0.0


func _start_climb(o: Rect2) -> void:
	is_climbing = true
	climb_top = o.position.y
	climb_obj = o
	climb_side = 1 if position.x >= o.position.x + o.size.x * 0.5 else -1
	state = "CLIMBING"
	vx = 0.0
	vy = 0.0


func _update_climb(f: float) -> void:
	var target_y: float = climb_top - h * 0.5
	var legs := (1 if limbs["legL"].active else 0) + (1 if limbs["legR"].active else 0)
	var arms := (1 if limbs["armL"].active else 0) + (1 if limbs["armR"].active else 0)
	if legs == 0 and arms == 0:
		is_climbing = false
		prone = true
		state = "CRAWLING"
		return
	position.y -= CLIMB_SPEED * f
	leg_phase += 0.14 * f
	if position.y <= target_y:
		position.y = target_y
		vy = 0.0
		vx = 0.0
		is_climbing = false
		climb_cd = 260.0
		on_ground = true


func _attack() -> void:
	attack_cd = 950.0
	attack_anim = ATTACK_ANIM_MS
	attack_dir = 1 if player.position.x >= position.x else -1
	var arms: int = (1 if limbs["armL"].active else 0) + (1 if limbs["armR"].active else 0)
	if main.sim_time < player.invuln_until:
		return
	var dmg: float = (7.0 + randf() * 4.0) if arms > 0 else 4.0
	player.take_damage(dmg, attack_dir)


func _update_visuals(f: float) -> void:
	z_index = 4 + int(position.y / 8.0)
	var swing: float = sin(leg_phase)
	var bob: float = sin(leg_phase * 2.0) * 1.2
	if parts.has("torso"):
		parts["torso"].position = Vector2(0, LIMB_DEF["torso"].oy * scale_f + bob)
		parts["torso"].rotation = 0.0
	if parts.has("head"):
		parts["head"].position = Vector2(0, LIMB_DEF["head"].oy * scale_f + bob + (sin(leg_phase * 1.4) * 0.8))
	if prone:
		# dragging itself: torso low and tilted, arms reaching forward
		if parts.has("torso"):
			parts["torso"].position = Vector2(0, -6.0 + bob * 0.4)
			parts["torso"].rotation = PI * 0.5 * 0.55 * facing
		if parts.has("head"):
			parts["head"].position = Vector2(4.0 * facing, -10.0 + bob * 0.4)
		for a in ["armL", "armR"]:
			if parts.has(a) and limbs[a].active:
				parts[a].position = Vector2((8.0 + swing * 6.0) * facing, -6.0)
				parts[a].rotation = PI * 0.5 * facing
		for l in ["legL", "legR"]:
			if parts.has(l):
				parts[l].position = Vector2(-8.0 * facing, 0.0)
				parts[l].rotation = PI * 0.5 * facing
	else:
		for l in ["legL", "legR"]:
			if not parts.has(l) or not limbs[l].active:
				continue
			var s: float = swing if l == "legL" else -swing
			parts[l].position = Vector2(LIMB_DEF[l].ox * scale_f, LIMB_DEF[l].oy * scale_f + bob * 0.4)
			parts[l].rotation = s * 0.32
			_sync_outline(l)
		for a in ["armL", "armR"]:
			if not parts.has(a) or not limbs[a].active:
				continue
			var s: float = -swing if a == "armL" else swing
			if attack_anim > 0.0:
				s = 0.9 * (attack_anim / ATTACK_ANIM_MS)
			parts[a].position = Vector2(LIMB_DEF[a].ox * scale_f, LIMB_DEF[a].oy * scale_f + bob * 0.5)
			parts[a].rotation = (-PI * 0.38 if facing < 0 else PI * 0.38) * facing + s * 0.18
			_sync_outline(a)
	if parts.has("torso"):
		_sync_outline("torso")
	if parts.has("head"):
		_sync_outline("head")
	# facing flips the whole body
	scale.x = facing if facing != 0 else 1.0
	scale.y = 1.0
	# flash + kick decor
	var flash_on: bool = hit_flash > 0.0
	for t in LIMBS:
		if parts.has(t):
			var lb: Dictionary = limbs[t]
			var base_col: Color = Color(ZCOL[variant][t])
			if not lb.active:
				continue
			var c: Color = Color(1, 1, 1) if flash_on else base_col
			if burning > 0.0:
				c = c.lerp(Color(1.0, 0.45, 0.08), 0.72)
			parts[t].modulate = c
			parts[t].position.x += lb.kick * 2.0


func _sync_outline(t: String) -> void:
	var o: Sprite2D = parts.get(t + "_outline")
	var p: Sprite2D = parts.get(t)
	if o == null or p == null:
		return
	o.position = p.position
	o.rotation = p.rotation
	o.visible = p.visible


func become_corpse() -> void:
	dead = true
	corpse_mode = true
	set_physics_process(false)
	z_index = 2
	# fold the body down into a pile and darken it
	for t in LIMBS:
		if not parts.has(t):
			continue
		var p: Sprite2D = parts[t]
		if not p.visible:
			continue
		p.rotation = PI * 0.5 * facing + randf_range(-0.35, 0.35)
		p.position += Vector2(randf_range(-4, 4), randf_range(6, 16))
		p.modulate = p.modulate.lerp(Color(0.22, 0.19, 0.18), 0.58)
	scale.y = 0.92
