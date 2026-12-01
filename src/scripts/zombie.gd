extends Node2D
## One zombie body. Limb-accurate damage, dismemberment, climb, crawl, burn.
## Rules and numbers are 1:1 from the canvas build (Zombie.js, ZombieAI.js,
## DamageSystem.js). Rendering follows the canvas anatomy renderer: rectangular
## limbs with a highlight stripe, elliptical skull with pupils, jagged wounds,
## stump caps, health bar and state label.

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
var wounds := {}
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
var corpse_rot := 0.0
var stand_off := 0.0
var bar_bg: Sprite2D
var bar_fill: Sprite2D
var state_label: Label
var wounds_ui: Array = []


func setup(p_main: Node, p_player: Node, p_variant: String, p_x: float) -> void:
	main = p_main
	player = p_player
	variant = p_variant
	var d: Dictionary = VARIANTS[variant]
	hp_mult = d.hpMult
	base_speed = d.baseSpeed
	crawl_speed = d.crawlSpeed
	scale_f = d.scale
	depth_offset = randf_range(-7.0, 7.0)
	stand_off = randf_range(0.0, 22.0)
	position = Vector2(p_x, main.GROUND_Y - 70.0)
	vy = 3.0
	leg_phase = randf() * TAU
	facing = -1


func _ready() -> void:
	z_index = 5
	w = 22.0 * scale_f
	h = 52.0 * scale_f
	for t in LIMBS:
		var d: Dictionary = LIMB_DEF[t]
		limbs[t] = {
			hp = d.hp * hp_mult, max_hp = d.hp * hp_mult, active = true,
			hanging = false, hang_timer = 0.0, kick = 0.0,
			w = d.w * scale_f, h = d.h * scale_f,
		}
		wounds[t] = []
	_build_render()
	if variant == "crawler":
		for t in ["legL", "legR"]:
			limbs[t].active = false
			limbs[t].hp = 0.0
		bleed = 55.0
		prone = true
		state = "CRAWLING"


func limb_pos(t: String) -> Vector2:
	return position + Vector2(LIMB_DEF[t].ox, LIMB_DEF[t].oy) * scale_f


func limb_rect(t: String) -> Rect2:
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
	_add_wound(t, p, float(LIMB_DEF[t].w) * 0.22)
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


func _add_wound(t: String, world_pos: Vector2, r: float) -> void:
	var arr: Array = wounds[t]
	var center := limb_pos(t)
	if wounds_ui.size() < 6:
		var wnode := Sprite2D.new()
		wnode.texture = main.wound_tex
		wnode.visible = false
		add_child(wnode)
		wounds_ui.append(wnode)
	arr.append({
		x = clampf(world_pos.x - center.x, -limbs[t].w * 0.4, limbs[t].w * 0.4),
		y = clampf(world_pos.y - center.y, -limbs[t].h * 0.4, limbs[t].h * 0.4),
		r = clampf(r, 1.4, 4.2),
		seed = randf() * 10.0,
	})
	if arr.size() > 5:
		arr.pop_front()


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
	if (t == "legL" or t == "legR") and not dead:
		stumble = 360.0
	if t == "torso":
		main.kill_zombie(self)
		return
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
	var cam_x: float = main.camera.position.x if main.camera != null else position.x
	visible = absf(position.x - cam_x) < 540.0
	if visible:
		_refresh_render()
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
	elif dist < MELEE_RANGE + stand_off:
		vx = 0.0
		var melee_gap: float = (w + player.w) * 0.5 + 5.0
		var overlap: float = melee_gap - absf(dx)
		if overlap > 0.0 and stumble <= 0.0:
			var away: float = -dir_x if dx == 0.0 else -signf(dx)
			position.x += away * minf(overlap, 2.0 * f)
	else:
		vx = 0.0 if stumble > 0.0 else dir_x * speed
		vx += sin(main.sim_time / 420.0 + leg_phase) * 0.22
		if headless > 0.0:
			vx += sin(main.sim_time / 95.0) * 0.8

	if state == "HOPPING" and on_ground and hop_cd <= 0.0:
		vy = -4.4
		hop_cd = 330.0

	if not immobile:
		leg_phase += (0.3 if prone else 0.14) * f

	position.x += vx * f
	_resolve_obstacles(f, dir_x)
	position.y += vy * f
	vy = minf(vy + GRAVITY * f, 16.0)
	var feet: float = position.y + h * 0.5
	var ground: float = main.GROUND_Y
	if feet < ground:
		on_ground = false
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
		if absf(position.x - (o.position.x + o.size.x * 0.5)) < o.size.x * 0.5 + w * 0.5:
			var rise: float = feet - top
			if rise <= STEP_UP:
				position.y = top - h * 0.5
				vy = 0.0
				on_ground = true
			else:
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


# --------------------------------------------------------------------- render

func _limb_color(t: String) -> Color:
	var c := Color(ZCOL[variant][t])
	if hit_flash > 0.0:
		c = Color("#f0c0b8")
	else:
		var lb: Dictionary = limbs[t]
		var frac: float = clampf(lb.hp / lb.max_hp, 0.0, 1.0) if lb.max_hp > 0.0 else 1.0
		if frac < 0.65:
			c = c.lerp(Color("#7d1a12"), (0.65 - frac) / 0.65 * 0.75)
	if burning > 0.0:
		c = c.lerp(Color(0.12, 0.07, 0.05), 0.35)
	if corpse_mode:
		c = c.lerp(Color(0.22, 0.15, 0.13), 0.55)
	return c


func _build_render() -> void:
	# Sprites with a handful of shared textures: the renderer batches them into
	# almost no draw calls (custom _draw was 2-3x slower on the Pi).
	var cols: Dictionary = ZCOL[variant]
	# foot shadow first so it renders under the body
	var sh := Sprite2D.new()
	sh.texture = main.shadow_tex
	sh.scale = Vector2(maxf(10.0, w * 0.62) / 16.0, 0.9)
	sh.position = Vector2(0, h * 0.5)
	sh.modulate = Color(1, 1, 1, 0.9)
	add_child(sh)
	for t in LIMBS:
		var sp := Sprite2D.new()
		if t == "head":
			sp.texture = main.head_tex
			sp.scale = Vector2.ONE * (limbs[t].w / 64.0) * 1.15
		else:
			sp.texture = main.white_tex
			sp.scale = Vector2(limbs[t].w, limbs[t].h)
		sp.modulate = Color(cols[t])
		sp.position = Vector2(LIMB_DEF[t].ox, LIMB_DEF[t].oy) * scale_f
		add_child(sp)
		parts[t] = sp
	if parts.has("head"):
		move_child(parts["head"], get_child_count() - 1)
	# health bar
	bar_bg = Sprite2D.new()
	bar_bg.texture = main.white_tex
	bar_bg.scale = Vector2(20, 3)
	bar_bg.modulate = Color(0, 0, 0, 0.55)
	bar_bg.position = Vector2(0, -46)
	add_child(bar_bg)
	bar_fill = Sprite2D.new()
	bar_fill.texture = main.white_tex
	bar_fill.scale = Vector2(20, 3)
	bar_fill.modulate = Color("#30d158")
	bar_fill.position = Vector2(0, -46)
	add_child(bar_fill)
	if variant == "crawler":
		for t in ["legL", "legR"]:
			parts[t].visible = false


func _refresh_render() -> void:
	if not parts.has("torso"):
		return
	var swing: float = sin(leg_phase)
	var bob: float = sin(leg_phase * 2.0) * 1.2
	var body_y := 12.0 if prone else 0.0
	scale.x = float(facing)
	for t in LIMBS:
		if not parts.has(t):
			continue
		var sp: Sprite2D = parts[t]
		sp.visible = limbs[t].active
		if not sp.visible:
			continue
		var d: Dictionary = LIMB_DEF[t]
		var pos := Vector2(float(d.ox) * scale_f, float(d.oy) * scale_f + bob * (0.5 if t != "head" else 1.0) + body_y + depth_offset)
		var rot := 0.0
		if prone and (t == "torso" or t == "armL" or t == "armR"):
			rot = PI * 0.5
			if t != "torso":
				pos = Vector2((6.0 + swing * 5.0), -4.0 + body_y)
		elif t == "legL" or t == "legR":
			if prone:
				pos = Vector2(-8.0, 2.0 + body_y)
			else:
				rot = (swing if t == "legL" else -swing) * 0.32
		elif t == "armL" or t == "armR":
			var sw: float = -swing if t == "armL" else swing
			if attack_anim > 0.0 and t == ("armR" if attack_dir > 0 else "armL"):
				sw = 0.9 * (attack_anim / ATTACK_ANIM_MS)
			rot = -0.38 + sw * 0.18
		if is_climbing and (t == "legL" or t == "legR"):
			rot += climb_side * 0.26 * sin(leg_phase * 0.85)
		rot += float(limbs[t].kick) * 0.5
		sp.position = pos
		sp.rotation = rot
		sp.modulate = _limb_color(t)
	# wound overlays follow their limb
	for t in LIMBS:
		var arr: Array = wounds[t]
		var i := 0
		for wd in arr:
			if i >= wounds_ui.size():
				break
			var wnode: Sprite2D = wounds_ui[i]
			if not limbs[t].active:
				wnode.visible = false
				i += 1
				continue
			wnode.visible = true
			var host: Sprite2D = parts[t]
			wnode.global_position = host.global_position + Vector2(float(wd.x), float(wd.y)).rotated(host.rotation)
			wnode.rotation = host.rotation
			wnode.scale = Vector2.ONE * (float(wd.r) / 16.0)
			i += 1
	# bar
	if bar_bg != null:
		var total := 0.0
		var max_total := 0.0
		for t in LIMBS:
			if limbs[t].active:
				total += maxf(0.0, float(limbs[t].hp))
			max_total += float(limbs[t].max_hp)
		var ratio: float = clampf(total / maxf(1.0, max_total), 0.0, 1.0)
		var show_bar: bool = headless <= 0.0 and not is_climbing and not corpse_mode and ratio < 0.995
		bar_bg.visible = show_bar
		bar_fill.visible = show_bar
		var by: float = (-20.0 if prone else -46.0) + depth_offset
		bar_bg.position = Vector2(0, by)
		bar_fill.position = Vector2(-10.0 + 10.0 * ratio, by)
		bar_fill.scale = Vector2(20.0 * ratio, 3)
		var col := Color("#30d158")
		if ratio <= 0.5:
			col = Color("#ff9f0a")
		if ratio <= 0.25:
			col = Color("#ff453a")
		bar_fill.modulate = col



func become_corpse() -> void:
	dead = true
	corpse_mode = true
	set_physics_process(false)
	z_index = 2
	corpse_rot = PI * 0.5 * float(facing) + randf_range(-0.3, 0.3)
	position.y += 6.0
	for t in LIMBS:
		if parts.has(t):
			parts[t].visible = limbs[t].active
			parts[t].modulate = parts[t].modulate.lerp(Color(0.24, 0.17, 0.15), 0.55)
			parts[t].rotation = corpse_rot * 0.12 + randf_range(-0.2, 0.2)
			parts[t].position.y += randf_range(2.0, 8.0)
	if bar_bg != null:
		bar_bg.visible = false
		bar_fill.visible = false
	if state_label != null:
		state_label.visible = false
	scale.x = float(facing)


func _draw_corpse() -> void:
	# a dead body is a dark heap: torso, head and one limb, no wounds, no bar
	var base := Color(ZCOL[variant]["torso"]).lerp(Color(0.22, 0.15, 0.13), 0.62)
	var skin := Color(ZCOL[variant]["head"]).lerp(Color(0.24, 0.17, 0.15), 0.6)
	draw_set_transform(Vector2(-2, 6), corpse_rot * 0.15, Vector2(1, 1))
	draw_rect(Rect2(-12, -6, 24, 13), base)
	draw_rect(Rect2(-9, -9, 9, 6), base.darkened(0.15))
	draw_circle(Vector2(10, -2), 6.0, skin)
	draw_rect(Rect2(-16, 2, 10, 5), base.darkened(0.25))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
