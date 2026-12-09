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
const BARBED_WIRE_SLOW := 0.08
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
var layers := {}
var parts_hit := {}
var pupils: Array = []
var shadow_node: Sprite2D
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
var burn_fuel := 0.0
var char := 0.0
var aura: Sprite2D
var burn_tick := 0.0
var stumble := 0.0
var climb_cd := 0.0
var wire_slow := 0.0
var hop_cd := 0.0
var is_climbing := false
var climb_top := 0.0
var climb_obj: Rect2
var climb_side := 1
var climb_land_x := 0.0
var chainsaw_stagger := 0.0
var hit_since_spawn := 0
var look_seed := 0
var outfit: Dictionary = {}
var dressed: Dictionary = {}

const OUTFITS := [
	{shirt = "#6b5540", trim = "#4d3d2d", pants = "#2f3a4a", shoe = "#1b1d22", hair = "#2a2118"},
	{shirt = "#7c3f38", trim = "#5c2c27", pants = "#3a3428", shoe = "#15161a", hair = "#3a2a1c"},
	{shirt = "#49586a", trim = "#333f4d", pants = "#2a2a30", shoe = "#101014", hair = "#1e1a16"},
	{shirt = "#5a6b3f", trim = "#414e2c", pants = "#33363c", shoe = "#1a1a1e", hair = "#2e241a"},
	{shirt = "#8a6a3a", trim = "#65502a", pants = "#2b3340", shoe = "#17181c", hair = "#241c14"},
	{shirt = "#4d4a5a", trim = "#373545", pants = "#2c3a30", shoe = "#14151a", hair = "#332619"},
]
var corpse_mode := false
var depth_scale := 1.0
var depth_offset := 0.0
var corpse_rot := 0.0
var stand_off := 0.0
var frozen := false
var stumps := {}
var bar_bg: Sprite2D
var bar_fill: Sprite2D
var state_label: Label
var wound_ui: Array = []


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
	look_seed = randi()
	outfit = OUTFITS[absi(look_seed) % OUTFITS.size()].duplicate()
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
	_init_anatomy()
	_attach_wounds()
	if variant == "crawler":
		for t in ["legL", "legR"]:
			limbs[t].active = false
			limbs[t].hp = 0.0
		bleed = 55.0
		prone = true
		state = "CRAWLING"


func ground_off() -> float:
	# the art's lowest pixel is the sole of the leg, which sits 6 px above the
	# sprite centre; without this the whole body floats over its own shadow
	if prone:
		return 0.0
	return h * 0.5 - float(LIMB_DEF["legL"].oy + LIMB_DEF["legL"].h * 0.5) * scale_f


func limb_pos(t: String) -> Vector2:
	var d: Dictionary = LIMB_DEF[t]
	return position + Vector2(float(d.ox) * scale_f, float(d.oy) * scale_f + ground_off())


func limb_rect(t: String) -> Rect2:
	var sz := Vector2(limbs[t].w, limbs[t].h)
	return Rect2(limb_pos(t) - sz * 0.5, sz)


func active_limbs() -> int:
	var n := 0
	for t in LIMBS:
		if limbs[t].active:
			n += 1
	return n


const BONE_HP := {head = 120.0, torso = 420.0, armL = 40.0, armR = 40.0, legL = 48.0, legR = 48.0}
const LOCAL_BONE := {head = 0.42, torso = 0.42, armL = 0.55, armR = 0.55, legL = 0.55, legR = 0.55}
const ORGAN_HP := {brain = 26.0, leftLung = 24.0, rightLung = 24.0, heart = 34.0, liver = 28.0, stomach = 26.0, intestines = 38.0}
const ORGAN_DEFS := {
	head = [{id = "brain", x = 0.0, y = -0.5, rx = 4.3, ry = 3.2}],
	torso = [
		{id = "leftLung", x = -5.0, y = -6.0, rx = 2.7, ry = 4.1},
		{id = "rightLung", x = 5.0, y = -6.0, rx = 2.7, ry = 4.1},
		{id = "heart", x = -1.4, y = -1.5, rx = 2.6, ry = 3.1},
		{id = "liver", x = 5.1, y = 1.7, rx = 3.2, ry = 2.5},
		{id = "stomach", x = -4.3, y = 3.4, rx = 2.7, ry = 2.8},
		{id = "intestines", x = 0.0, y = 8.0, rx = 6.2, ry = 2.7},
	],
}
const ORGAN_COL := {
	brain = "#c65d80", leftLung = "#8e3651", rightLung = "#8e3651", heart = "#e54a51",
	liver = "#8f3039", stomach = "#d88a58", intestines = "#dfaa6e",
}

var regions := {}
var organs := {}
var wound_list: Array = []
var organ_fail := {brain = 0.0, heart = 0.0, lungs = 0.0, abdomen = 0.0}
var internal_bleed := 0.0
var bleed_region := "torso"
var skinless := {}


func _init_anatomy() -> void:
	for t in LIMBS:
		regions[t] = {bone_hp = BONE_HP[t] * hp_mult, bone_max = BONE_HP[t] * hp_mult}
	for t in ORGAN_DEFS:
		for def in ORGAN_DEFS[t]:
			organs[def.id] = {hp = ORGAN_HP[def.id] * hp_mult, max_hp = ORGAN_HP[def.id] * hp_mult}


func _attach_wounds() -> void:
	return


func _wound_at(t: String, world_hit: Vector2, caliber: float) -> Dictionary:
	var center := limb_pos(t)
	var d: Dictionary = LIMB_DEF[t]
	var max_r: float = maxf(1.2, minf(float(d.w), float(d.h)) * 0.46)
	var r: float = clampf(caliber * 0.82, 1.35, max_r)
	var lx: float = clampf(world_hit.x - center.x, -float(d.w) * 0.5 - r * 0.45, float(d.w) * 0.5 + r * 0.45)
	var ly: float = clampf(world_hit.y - center.y, -float(d.h) * 0.5 - r * 0.45, float(d.h) * 0.5 + r * 0.45)
	# merge into an existing hole when the shot lands in the same mess
	for w in wound_list:
		if w.region != t:
			continue
		var dist: float = sqrt(pow(float(w.x) - lx, 2.0) + pow(float(w.y) - ly, 2.0))
		if dist <= (float(w.r) + r) * 0.56:
			w.r = minf(max_r, maxf(float(w.r), r) + r * 0.22)
			w.impacts = int(w.impacts) + 1
			return w
	var region: Dictionary = regions[t]
	var bone_max: float = float(region.bone_max) * float(LOCAL_BONE[t]) * clampf(r / 2.4, 0.72, 1.5)
	var w2 := {
		region = t, x = lx, y = ly, r = r,
		skin_hp = maxf(1.2, caliber * 0.72 * hp_mult), skin_max = maxf(1.2, caliber * 0.72 * hp_mult),
		bone_hp = bone_max, bone_max = bone_max,
		organ_id = "", impacts = 1, seed = randf(),
	}
	wound_list.append(w2)
	_bind_wound_node(w2)
	return w2


func _bind_wound_node(w: Dictionary) -> void:
	# the hole, its bruised rim and the blood run are all painted by the layer
	# shader, so nothing can render outside the limb silhouette
	w["node"] = null


func _organs_along(t: String, hit_world: Vector2, dir: Vector2, blast: bool) -> Array:
	var defs: Array = ORGAN_DEFS.get(t, [])
	if defs.is_empty():
		return []
	if blast:
		return defs.map(func(d): return d.id)
	var center := limb_pos(t)
	var d: Dictionary = LIMB_DEF[t]
	var hits := []
	for organ in defs:
		var ox: float = center.x + float(organ.x)
		var oy: float = center.y + float(organ.y)
		var nx: float = (hit_world.x - ox) / float(organ.rx)
		var ny: float = (hit_world.y - oy) / float(organ.ry)
		if nx * nx + ny * ny <= 2.6:
			hits.append({"id" = organ.id, "dist" = absf((ox - hit_world.x) * dir.x + (oy - hit_world.y) * dir.y)})
	hits.sort_custom(func(a, b): return float(a.dist) < float(b.dist))
	return hits.map(func(h): return h.id)


func _damage_organ(id: String, dmg: float) -> float:
	if not organs.has(id):
		return 0.0
	var o: Dictionary = organs[id]
	if float(o.hp) <= 0.0 or dmg <= 0.0:
		return 0.0
	var dealt: float = minf(float(o.hp), dmg)
	o.hp = maxf(0.0, float(o.hp) - dealt)
	internal_bleed = maxf(internal_bleed, 900.0 if id == "brain" else (2400.0 if id == "heart" else 3200.0))
	bleed_region = "head" if id == "brain" else "torso"
	bleed_clock = 0.0
	stumble = maxf(stumble, 280.0 if id == "brain" else 130.0)
	if id == "brain" and float(o.hp) <= 0.0 and organ_fail.brain <= 0.0:
		organ_fail.brain = 650.0
	if id == "heart" and float(o.hp) <= 0.0 and organ_fail.heart <= 0.0:
		organ_fail.heart = 2200.0
	if id == "leftLung" or id == "rightLung":
		if float(organs.leftLung.hp) <= 0.0 and float(organs.rightLung.hp) <= 0.0 and organ_fail.lungs <= 0.0:
			organ_fail.lungs = 5200.0
	if float(organs.intestines.hp) <= 0.0 and float(organs.liver.hp) <= 0.0 and organ_fail.abdomen <= 0.0:
		organ_fail.abdomen = 6500.0
	return dealt


func apply_damage(t: String, dmg: float, dir: float, caliber: float = 3.2, hit_pos: Vector2 = Vector2.INF, blast: bool = false, bone_pen: float = 1.0) -> void:
	if dead or corpse_mode:
		return
	var lb: Dictionary = limbs[t]
	if not lb.active:
		return
	if hit_pos == Vector2.INF:
		hit_pos = limb_pos(t)
	if t == "head":
		dmg *= 1.25
	main.audio.play("zombie_hurt", position, -6.0, 0.9 + randf() * 0.25)
	var cal: float = clampf(caliber if caliber > 0.0 else 3.2, 1.2, 14.0)
	var wound := _wound_at(t, hit_pos, cal)
	var dir_v := Vector2(dir, 0.0)
	var organ_hits := _organs_along(t, hit_pos, dir_v, blast)
	if not organ_hits.is_empty():
		wound.organ_id = organ_hits[0]
	var region: Dictionary = regions[t]
	var bone_broken_before: bool = float(wound.bone_hp) <= 0.0

	# skin first, only what is left over reaches bone
	var skin_absorbed: float = minf(dmg, float(wound.skin_hp))
	wound.skin_hp = maxf(0.0, float(wound.skin_hp) - skin_absorbed)
	var energy: float = dmg - skin_absorbed
	if skin_absorbed > 0.0 and float(wound.skin_hp) <= 0.0:
		main.spawn_skin_frag(hit_pos, dir, _limb_color(t), 1.0)
		main.blood_spray(hit_pos, dir, 0.9)
	var bone_damage := 0.0
	if not bone_broken_before and float(region.bone_hp) > 0.0:
		var bone_factor: float = clampf((0.72 + cal * 0.025) * bone_pen, 0.72, 1.8)
		var bone_power: float = energy * bone_factor
		bone_damage = minf(float(wound.bone_hp), bone_power)
		wound.bone_hp = maxf(0.0, float(wound.bone_hp) - bone_damage)
		region.bone_hp = maxf(0.0, float(region.bone_hp) - minf(float(region.bone_hp), bone_power))
		energy = maxf(0.0, energy - bone_damage)
	elif bone_broken_before and float(region.bone_hp) > 0.0:
		var propagation: float = energy * (0.72 if blast else 0.55)
		region.bone_hp = maxf(0.0, float(region.bone_hp) - minf(float(region.bone_hp), propagation))
	var local_bone_broken: bool = float(wound.bone_hp) <= 0.0
	var bone_broken: bool = local_bone_broken or float(region.bone_hp) <= 0.0
	if not bone_broken_before and local_bone_broken:
		main.spawn_bone_chips(hit_pos, dir)
		main.shake = maxf(main.shake, 2.4)
	if t == "head" and float(region.bone_hp) <= 0.0 and not skinless.has("head"):
		# skull gone: the face cannot hang on the skin anymore
		skinless["head"] = true
		for w in wound_list:
			if w.region == "head":
				w.skin_hp = 0.0
		main.spawn_skin_frag(hit_pos, dir, _limb_color("head"), 1.6)
	var organ_damage := 0.0
	if bone_broken and not organ_hits.is_empty() and energy > 0.0:
		if blast:
			var each: float = (energy * 0.7) / float(organ_hits.size())
			for id in organ_hits:
				organ_damage += _damage_organ(id, each)
		else:
			organ_damage = _damage_organ(organ_hits[0], energy * 0.88)
		for id in organ_hits:
			main.spawn_organ_gib(hit_pos, dir, Color(ORGAN_COL.get(id, "#b03a30")), id)
	# skeleton is the structure: broken bone severs appendages and the head
	var appendage: bool = t in ["armL", "armR", "legL", "legR"]
	if float(region.bone_hp) <= 0.0 or (appendage and local_bone_broken):
		sever(t, dir)
		return
	# what is left chews through the limb tissue
	var factor: float = 0.14 if t == "head" else (0.28 if t == "torso" else 0.52)
	var limb_damage: float = dmg * factor
	if float(region.bone_hp) > 0.0:
		limb_damage = minf(limb_damage, maxf(0.0, float(lb.hp) - 0.5) / float(LIMB_DEF[t].mult))
	lb.hp = float(lb.hp) - limb_damage * float(LIMB_DEF[t].mult)
	lb.kick = clampf(float(lb.kick) + dir * 0.45, -0.7, 0.7)
	hit_flash = 6.0
	hit_since_spawn += 1
	main.add_hitmark(hit_pos, false)
	if float(lb.hp) <= 0.0:
		var weak: bool = limb_damage * float(LIMB_DEF[t].mult) < float(lb.max_hp) * 0.25
		if weak and not lb.hanging and t != "head" and t != "torso":
			lb.hp = 0.5
			lb.hanging = true
			lb.hang_timer = 0.26 + randf() * 0.24
		else:
			sever(t, dir)


func _spawn_stump(t: String) -> void:
	if stumps.has(t):
		return
	var sp := Sprite2D.new()
	sp.texture = main.stump_tex
	# the cap belongs on the torso surface: putting it at the limb anchor leaves a
	# bullseye floating in the air beside the body
	sp.scale = Vector2.ONE * (float(LIMB_DEF[t].w) * 0.55 / 16.0) * randf_range(0.9, 1.12)
	sp.rotation = randf_range(-0.5, 0.5)
	# anchors are in zombie-local space, the same space the limb roots use
	var t_oy: float = float(LIMB_DEF["torso"].oy)
	var t_h: float = float(LIMB_DEF["torso"].h)
	var t_w: float = float(LIMB_DEF["torso"].w)
	var anchor := Vector2.ZERO
	if t == "armL":
		anchor = Vector2(-t_w * 0.5 + 2.0, float(LIMB_DEF[t].oy))
	elif t == "armR":
		anchor = Vector2(t_w * 0.5 - 2.0, float(LIMB_DEF[t].oy))
	elif t == "legL" or t == "legR":
		anchor = Vector2(float(LIMB_DEF[t].ox) * 0.8, t_oy + t_h * 0.5 - 3.0)
	elif t == "head":
		anchor = Vector2(0.0, t_oy - t_h * 0.5 + 3.0)
	sp.position = anchor
	sp.z_index = 1
	add_child(sp)
	stumps[t] = sp


func sever(t: String, dir: float) -> void:
	if not limbs[t].active and not limbs[t].hanging:
		return
	limbs[t].hp = 0.0
	limbs[t].active = false
	limbs[t].hanging = false
	var p := limb_pos(t)
	_spawn_stump(t)
	var col: Color = Color(ZCOL[variant][t])
	main.blood_burst(p, dir)
	main.spawn_gib(t, p, dir, col, limbs[t].w, limbs[t].h, variant, dressed.get(t, null))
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
	_stump_bleed(delta)
	if burning > 0.0:
		_ensure_aura()
		if aura != null:
			aura.visible = true
			aura.modulate = Color(0.95, 0.42 + randf() * 0.25, 0.1, 0.14 + randf() * 0.08)
			aura.scale = Vector2(w / 34.0 + randf() * 0.1, h / 34.0 + randf() * 0.14)
			aura.position = Vector2(randf_range(-1.5, 1.5), -h * 0.16)
		char = clampf(char + delta * 0.6, 0.0, 1.0)
		burning -= delta * 1000.0
		burn_tick -= delta * 1000.0
		if burn_tick <= 0.0:
			burn_tick = 90.0
			main.spawn_flame_puff(position + Vector2(randf_range(-10, 10), randf_range(-40, -2)))
			var t: String = LIMBS[randi() % LIMBS.size()]
			if limbs[t].active:
				apply_damage(t, 4.8 * 0.3, 0.0, 1.1)
		if burning <= 0.0 and aura != null:
			aura.visible = false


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

	internal_bleed = maxf(0.0, internal_bleed - ms)
	for key in ["brain", "heart", "lungs", "abdomen"]:
		if float(organ_fail[key]) <= 0.0:
			continue
		organ_fail[key] = maxf(0.0, float(organ_fail[key]) - ms)
		stumble = maxf(stumble, minf(100.0, ms))
		if float(organ_fail[key]) <= 0.0:
			if key == "brain" or not limbs["head"].active:
				main.kill_zombie(self)
				return true
			stumble = maxf(stumble, 120.0)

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
	speed *= _organ_speed_factor()
	if wire_slow > 0.0:
		# barbed wire: snagged at a crawl, exactly like the canvas build (x0.08)
		speed *= BARBED_WIRE_SLOW
	wire_slow = maxf(0.0, wire_slow - delta)
	if is_climbing:
		_update_climb(f)
		if is_climbing:
			return false
	return false


func _update_visuals_only() -> void:
	var cam_x: float = main.camera.position.x if main.camera != null else position.x
	visible = absf(position.x - cam_x) < 540.0
	if visible:
		_refresh_render()


func _ensure_aura() -> void:
	if aura != null:
		return
	aura = Sprite2D.new()
	aura.texture = main.flame_aura_tex
	aura.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	aura.material = main._glow_material()
	aura.scale = Vector2(w / 30.0, h / 44.0)
	aura.position = Vector2(0, -4)
	aura.z_index = -3
	aura.visible = false
	add_child(aura)


func ignite(strength: float = 1.0) -> void:
	burning = maxf(burning, 9000.0 * strength)
	burn_fuel = maxf(burn_fuel, clampf(strength, 0.2, 1.0))


func is_burning() -> bool:
	return burning > 0.0


func _organ_speed_factor() -> float:
	var factor := 1.0
	var heart_r: float = float(organs.heart.hp) / maxf(1.0, float(organs.heart.max_hp))
	if heart_r < 0.65:
		factor *= 0.78
	if heart_r < 0.3:
		factor *= 0.72
	var lungs_r: float = (float(organs.leftLung.hp) + float(organs.rightLung.hp)) / maxf(1.0, float(organs.leftLung.max_hp) + float(organs.rightLung.max_hp))
	if lungs_r < 0.7:
		factor *= 0.76
	if lungs_r < 0.35:
		factor *= 0.7
	var gut_r: float = float(organs.intestines.hp) / maxf(1.0, float(organs.intestines.max_hp))
	var liver_r: float = float(organs.liver.hp) / maxf(1.0, float(organs.liver.max_hp))
	if gut_r < 0.45 or liver_r < 0.45:
		factor *= 0.84
	if float(organ_fail.brain) > 0.0:
		factor *= 0.35
	return maxf(0.18, factor)


func _update_motion(f: float) -> void:
	var dx: float = player.position.x - position.x
	var dy: float = player.position.y - position.y
	var dist: float = sqrt(dx * dx + dy * dy)
	if dx > 12.0:
		facing = 1
	elif dx < -12.0:
		facing = -1
	var dir_x := facing

	if frozen:
		vx = 0.0
		vy = 0.0
		_update_visuals_only()
		return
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
	# one climber per wall segment: two bodies snapping to the same edge climbed
	# through each other and read as a glitch
	for other in main.zombies:
		if other == self or not is_instance_valid(other) or other.dead:
			continue
		if other.is_climbing and other.climb_obj == o and absf(other.position.y - position.y) < 30.0:
			climb_cd = 240.0
			return
	is_climbing = true
	climb_top = o.position.y
	climb_obj = o
	climb_side = 1 if position.x >= o.position.x + o.size.x * 0.5 else -1
	# put the body against the wall it is grabbing: rising in mid-air a body-width
	# away from the ledge read as floating, not as climbing
	var half_w: float = w * 0.5
	if climb_side > 0:
		position.x = o.position.x + o.size.x + half_w * 0.55
	else:
		position.x = o.position.x - half_w * 0.55
	# where it ends up on the ledge, just inside the edge
	var inner_lo: float = o.position.x + half_w * 0.7
	var inner_hi: float = o.position.x + o.size.x - half_w * 0.7
	climb_land_x = clampf(position.x - climb_side * (half_w * 1.5), inner_lo, inner_hi)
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
	# drift onto the ledge instead of ending up beside it
	var land_dx: float = climb_land_x - position.x
	if absf(land_dx) > 1.2 * f:
		position.x += clampf(land_dx, -1.2 * f, 1.2 * f)
	if position.y <= target_y:
		position.y = target_y
		position.x = climb_land_x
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



func _dressed_skin(tex: Texture2D, t: String) -> Texture2D:
	# The source art is bare anatomy. Stamp a per-body outfit on the skin image
	# so clothes are punched by the same wound holes as the flesh underneath.
	if tex == null:
		return tex
	if dressed.has(t):
		return dressed[t]
	var img: Image = tex.get_image()
	if img == null:
		return tex
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var W: int = img.get_width()
	var H: int = img.get_height()
	var rng := RandomNumberGenerator.new()
	rng.seed = look_seed + hash(t)
	var shirt := Color(str(outfit.get("shirt", "#6b5540")))
	var trim := Color(str(outfit.get("trim", "#4d3d2d")))
	var pants := Color(str(outfit.get("pants", "#2f3a4a")))
	var shoe := Color(str(outfit.get("shoe", "#1b1d22")))
	var hair := Color(str(outfit.get("hair", "#2a2118")))
	var skin_c := img.get_pixel(clampi(int(W * 0.12), 0, W - 1), clampi(H - 3, 0, H - 1))
	if skin_c.a < 0.2:
		skin_c = img.get_pixel(clampi(int(W * 0.5), 0, W - 1), clampi(int(H * 0.5), 0, H - 1))
	var blood := Color(0.36, 0.02, 0.03)
	var paint := func(x: int, y: int, c: Color, a: float) -> void:
		if x < 0 or y < 0 or x >= W or y >= H:
			return
		var base: Color = img.get_pixel(x, y)
		if base.a < 0.35:
			return
		img.set_pixel(x, y, base.lerp(c, a))
	var stain := func(cx: int, cy: int, rr: int) -> void:
		for dx in range(-rr, rr + 1):
			for dy in range(-rr, rr + 1):
				if dx * dx + dy * dy <= rr * rr:
					paint.call(cx + dx, cy + dy, blood, 0.55)
	match t:
		"torso":
			var hem: int = int(H * 0.84)
			for x in W:
				var ragged: int = hem - rng.randi_range(0, int(H * 0.09))
				for y in ragged:
					paint.call(x, y, trim if y < int(H * 0.06) else shirt, 0.94)
			# torn holes that show the skin under the fabric
			for i in 2:
				var tx: int = rng.randi_range(int(W * 0.15), int(W * 0.7))
				var ty: int = rng.randi_range(int(H * 0.22), int(H * 0.7))
				for dx in rng.randi_range(3, 6):
					for dy in rng.randi_range(2, 4):
						paint.call(tx + dx, ty + dy, skin_c, 0.92)
			# collar ring and the shadow the head throws on the chest
			for x in range(int(W * 0.3), int(W * 0.7)):
				for y in range(0, maxi(2, int(H * 0.05))):
					paint.call(x, y, trim.darkened(0.25), 0.8)
			for x in range(int(W * 0.36), int(W * 0.64)):
				for y in range(int(H * 0.05), int(H * 0.11)):
					paint.call(x, y, Color(0.08, 0.09, 0.1), 0.45)
			# gut wound: one big soaked patch on a third of the bodies
			if rng.randf() < 0.5:
				stain.call(rng.randi_range(int(W * 0.3), int(W * 0.7)), rng.randi_range(int(H * 0.45), int(H * 0.75)), rng.randi_range(4, 7))
			for i in 3:
				stain.call(rng.randi_range(int(W * 0.15), int(W * 0.85)), rng.randi_range(int(H * 0.2), int(H * 0.8)), rng.randi_range(1, 3))
		"legL", "legR":
			var pant_hem: int = int(H * 0.66)
			for x in W:
				var ragged2: int = pant_hem - rng.randi_range(0, int(H * 0.07))
				for y in ragged2:
					paint.call(x, y, pants, 0.94)
			# ripped knee shows the flesh
			if rng.randf() < 0.5:
				var kx: int = rng.randi_range(int(W * 0.25), int(W * 0.6))
				var ky: int = int(H * 0.42)
				for dx in rng.randi_range(2, 4):
					for dy in rng.randi_range(2, 3):
						paint.call(kx + dx, ky + dy, skin_c, 0.9)
			if rng.randf() < 0.3:
				# torn trouser leg: a strip of bare shin above the boot
				for x in range(int(W * 0.2), int(W * 0.7)):
					for y in range(int(H * 0.7), int(H * 0.82)):
						paint.call(x, y, skin_c.lightened(0.06), 0.85)
			for x in W:
				for y in range(int(H * 0.8), H):
					paint.call(x, y, shoe, 0.95)
			for y in range(int(H * 0.78), int(H * 0.81)):
				for x in W:
					paint.call(x, y, shoe.darkened(0.25), 0.7)
			stain.call(rng.randi_range(int(W * 0.2), int(W * 0.8)), int(H * 0.55), rng.randi_range(1, 3))
		"armL", "armR":
			var sleeve: int = int(H * 0.34)
			for x in W:
				var ragged3: int = sleeve - rng.randi_range(0, int(H * 0.1))
				for y in ragged3:
					paint.call(x, y, shirt, 0.93)
			if rng.randf() < 0.6:
				stain.call(rng.randi_range(int(W * 0.2), int(W * 0.8)), rng.randi_range(int(H * 0.45), int(H * 0.85)), rng.randi_range(1, 3))
		"head":
			var hair_line: int = int(H * 0.3)
			for x in W:
				var hl: int = hair_line - rng.randi_range(0, int(H * 0.12))
				for y in hl:
					paint.call(x, y, hair, 0.95)
			# sideburn / hanging hair strand
			var sx: int = rng.randi_range(0, 2) * (W - 2)
			for y in range(int(H * 0.22), int(H * 0.5)):
				paint.call(sx, y, hair, 0.8)
			# blood running out of the mouth
			if rng.randf() < 0.7:
				var mx: int = int(W * 0.5) + rng.randi_range(-2, 2)
				for y in range(int(H * 0.58), int(H * 0.58) + rng.randi_range(3, 7)):
					paint.call(mx, y, blood, 0.7)
					paint.call(mx + 1, y, blood, 0.4)
			stain.call(rng.randi_range(int(W * 0.15), int(W * 0.8)), rng.randi_range(int(H * 0.2), int(H * 0.45)), 2)
	dressed[t] = ImageTexture.create_from_image(img)
	return dressed[t]


func _build_render() -> void:
	# Three stacked sprites per limb, generated from the canvas renderer's own
	# anatomy art: organ at the bottom, bone above it, skin on top. Wound holes
	# are punched by a shader so the layer below shows through exactly like the
	# original drawAnatomyWounds().
	var sh := Sprite2D.new()
	sh.texture = main.shadow_tex
	sh.scale = Vector2(maxf(12.0, w * 0.8) / 16.0, 1.0)
	sh.modulate = Color(1, 1, 1, 0.45)
	sh.position = Vector2(0, h * 0.5)
	add_child(sh)
	shadow_node = sh
	var atlas: Dictionary = main.anatomy_tex.get(variant, {})
	for t in LIMBS:
		var root := Node2D.new()
		add_child(root)
		# a physics area per limb: the projectile raycaster hits real rotated
		# rectangles instead of a hand-rolled AABB test
		var hitbox := Area2D.new()
		hitbox.name = "hit_" + t
		hitbox.collision_layer = 2
		hitbox.collision_mask = 0
		hitbox.monitoring = false
		hitbox.monitorable = true
		var hcs := CollisionShape2D.new()
		var hshape := RectangleShape2D.new()
		hshape.size = Vector2(float(limbs[t].w), float(limbs[t].h))
		hcs.shape = hshape
		hitbox.add_child(hcs)
		hitbox.set_meta("zombie", self)
		hitbox.set_meta("limb", t)
		root.add_child(hitbox)
		parts_hit[t] = hitbox
		var pack := {}
		for layer in ["organ", "bone", "skin"]:
			var tex: Texture2D = null
			if atlas.has(t):
				tex = atlas[t].get(layer, null)
			if layer == "skin" and tex != null:
				tex = _dressed_skin(tex, t)
			if tex == null:
				continue
			var sp := Sprite2D.new()
			sp.texture = tex
			sp.scale = Vector2(float(limbs[t].w) / float(tex.get_width()), float(limbs[t].h) / float(tex.get_height()))
			if layer != "organ":
				var mat := ShaderMaterial.new()
				mat.shader = main.hole_shader
				sp.material = mat
				sp.set_meta("holes", mat)
			root.add_child(sp)
			pack[layer] = sp
		parts[t] = root
		layers[t] = pack
	# pupils sit on top of the skin, inside the bone sockets
	for side in [-1.0, 1.0]:
		var pupil := Sprite2D.new()
		pupil.texture = main.white_tex
		pupil.modulate = Color("#0d0d12")
		pupil.scale = Vector2(1.44, 1.84)
		pupil.position = Vector2(3.1 * side, 0.35)
		parts["head"].add_child(pupil)
		pupils.append(pupil)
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


func _tint_modulate(t: String, target: Color) -> Color:
	var base := Color(ZCOL[variant][t]) if ZCOL[variant].has(t) else Color.WHITE
	return Color(
		clampf(target.r / maxf(base.r, 0.02), 0.0, 1.8),
		clampf(target.g / maxf(base.g, 0.02), 0.0, 1.8),
		clampf(target.b / maxf(base.b, 0.02), 0.0, 1.8),
		1.0)


func _holes_for(t: String, stage: int) -> Dictionary:
	# stage 0 = skin is open, 1 = bone is gone. Returns shader-ready arrays.
	var local := Vector2(float(limbs[t].w), float(limbs[t].h))
	var vecs: Array = []
	var seeds: Array = []
	for w in wound_list:
		if w.region != t:
			continue
		var done: bool = (float(w.bone_hp) <= 0.0) if stage == 1 else (float(w.skin_hp) <= 0.0)
		if not done:
			continue
		if vecs.size() >= 6:
			break
		var uv := Vector2(0.5 + float(w.x) / local.x, 0.5 + float(w.y) / local.y)
		vecs.append(Vector4(uv.x, uv.y, float(w.r) / local.x, float(w.r) / local.y))
		seeds.append(float(w.get("seed", 0.37)))
	# torso composite: a severed limb leaves a stump notch where it used to attach
	if t == "torso":
		for other in ["armL", "armR", "legL", "legR", "head"]:
			if limbs[other].active:
				continue
			if vecs.size() >= 6:
				break
			var ld: Dictionary = LIMB_DEF[other]
			var rx: float = float(ld.ox) - float(LIMB_DEF["torso"].ox)
			var ry: float = float(ld.oy) - float(LIMB_DEF["torso"].oy)
			var nuv := Vector2(clampf(0.5 + rx / local.x, 0.05, 0.95), clampf(0.5 + ry / local.y, 0.05, 0.95))
			var nr: float = maxf(float(ld.w), float(ld.h)) * 0.4
			var nrad := Vector2(maxf(0.18, nr / local.x), maxf(0.18, nr / local.y))
			vecs.append(Vector4(nuv.x, nuv.y, nrad.x, nrad.y))
			seeds.append(float(other.hash() % 100) / 100.0)
	return {vecs = vecs, seeds = seeds}


func _apply_holes(t: String, layer: String, holes: Dictionary, shadow: Dictionary) -> void:
	var pack: Dictionary = layers.get(t, {})
	if not pack.has(layer):
		return
	var sp: Sprite2D = pack[layer]
	var mat: ShaderMaterial = sp.get_meta("holes", null) if sp.has_meta("holes") else null
	if mat == null:
		return
	mat.set_shader_parameter("hole_count", holes.vecs.size())
	mat.set_shader_parameter("holes", holes.vecs)
	mat.set_shader_parameter("hole_seed", holes.seeds)
	# the layer above casts its opening onto this one, so bone and organ sit in a
	# dark cavity instead of floating on a flat surface
	mat.set_shader_parameter("shadow_count", shadow.vecs.size())
	mat.set_shader_parameter("shadow_holes", shadow.vecs)
	mat.set_shader_parameter("shadow_seed", shadow.seeds)


func _push_holes(t: String, layer: String, _hurt_after: bool) -> void:
	var none := {vecs = [], seeds = []}
	var skin_open := _holes_for(t, 0)
	var bone_open := _holes_for(t, 1)
	if layer == "skin":
		_apply_holes(t, "skin", skin_open, none)
	elif layer == "bone":
		_apply_holes(t, "bone", bone_open, skin_open)
	elif layer == "organ":
		_apply_holes(t, "organ", none, bone_open)


func _stump_bleed(delta: float) -> void:
	# 1:1 with BloodSystem.bleedStump: one stain per tick, upper-body stumps spurt
	var cut: Array = []
	for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
		if not limbs[t].active:
			cut.append(t)
	var internal: bool = internal_bleed > 0.0
	if cut.is_empty() and bleed <= 0.0 and not internal:
		return
	var urgent: bool = bleed > 0.0 or internal
	bleed_clock -= delta * 1000.0
	if bleed > 0.0:
		bleed -= delta * 1000.0
	if bleed_clock > 0.0:
		return
	bleed_clock = 26.0 if urgent else maxf(90.0, 260.0 - float(cut.size()) * 45.0)
	if not cut.is_empty():
		var t: String = cut[randi() % cut.size()]
		var off := Vector2(LIMB_DEF[t].ox * 0.55, 0.0)
		main.add_decal(position.x + off.x, main.GROUND_Y, 3.0 + randf() * 2.2)
		var jet_limbs: Array = []
		for q in cut:
			if q != "legL" and q != "legR":
				jet_limbs.append(q)
		if urgent and not jet_limbs.is_empty():
			var jt: String = jet_limbs[randi() % jet_limbs.size()]
			var jo := Vector2(LIMB_DEF[jt].ox, LIMB_DEF[jt].oy)
			main.blood_jet(position + Vector2(jo.x, jo.y + 8.0), float(facing), -0.55, 1.1)
	elif internal:
		var t2: String = "head" if bleed_region == "head" else "torso"
		if limbs[t2].active:
			main.add_decal(position.x + randf_range(-4.0, 4.0), main.GROUND_Y, 2.2 + randf() * 2.8)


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
		var root: Node2D = parts[t]
		root.visible = limbs[t].active
		if not root.visible:
			continue
		var d: Dictionary = LIMB_DEF[t]
		var pos := Vector2(float(d.ox) * scale_f, float(d.oy) * scale_f + bob * (0.5 if t != "head" else 1.0) + body_y + depth_offset + ground_off())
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
		if is_climbing and (t == "armL" or t == "armR"):
			# both arms up on the ledge, alternating as the body pulls itself over
			rot = -1.15 + (0.18 if t == "armL" else -0.18) + sin(leg_phase * 1.2) * 0.12
		rot += float(limbs[t].kick) * 0.5
		root.position = pos
		root.rotation = rot
		var pack: Dictionary = layers.get(t, {})
		var bare: bool = skinless.has(t)
		if pack.has("skin"):
			var skin: Sprite2D = pack["skin"]
			skin.visible = not bare
			var col := _limb_color(t)
			if hit_flash > 0.0:
				col = Color("#f0c0b8")
			elif bare:
				col = Color("#a33b3b")
			if char > 0.02:
				var char_col := Color("#211512") if char < 0.55 else Color("#0d0a09")
				col = col.lerp(char_col, clampf(char * 1.5, 0.0, 0.97))
			skin.modulate = _tint_modulate(t, col)
		if pack.has("bone"):
			pack["bone"].visible = not (t == "head" and float(regions[t].bone_hp) <= 0.0)
		_push_holes(t, "skin", false)
		_push_holes(t, "bone", true)
		_push_holes(t, "organ", true)
	var show_pupils: bool = limbs["head"].active and not skinless.has("head") and float(regions["head"].bone_hp) > 0.0
	for pupil in pupils:
		pupil.visible = show_pupils
	# health bar: 30x4 at y -46, hidden once the head is gone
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
		bar_bg.scale = Vector2(30, 4)
		bar_fill.position = Vector2(-15.0 + 15.0 * ratio, by)
		bar_fill.scale = Vector2(30.0 * ratio, 4)
		var col2 := Color("#30d158")
		if ratio <= 0.5:
			col2 = Color("#ff9f0a")
		if ratio <= 0.25:
			col2 = Color("#ff453a")
		bar_fill.modulate = col2



func become_corpse() -> void:
	dead = true
	corpse_mode = true
	set_physics_process(false)
	z_index = 2
	corpse_rot = PI * 0.5 * float(facing) + randf_range(-0.3, 0.3)
	position.y += 6.0
	for t in LIMBS:
		if not parts.has(t):
			continue
		var root: Node2D = parts[t]
		root.visible = limbs[t].active
		root.rotation = corpse_rot * 0.12 + randf_range(-0.2, 0.2)
		root.position.y += randf_range(2.0, 8.0)
		if layers.has(t):
			for layer in layers[t]:
				var sp: Sprite2D = layers[t][layer]
				sp.modulate = sp.modulate.lerp(Color(0.30, 0.22, 0.20), 0.5)
	if bar_bg != null:
		bar_bg.visible = false
		bar_fill.visible = false
	for st in stumps.values():
		st.visible = false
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
