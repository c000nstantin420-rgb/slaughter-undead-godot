extends Node2D
## Slaughter Undead — Godot rebuild of the canvas game.
## Owns the run state, waves, weapons and all the gore.

const GROUND_Y := 447.0
const LEVEL_W := 9315.0
const ZOMBIE_CAP := 70
const RELOAD_MS := 1000.0
const HEAD_DAMAGE_MULT := 1.25
const FLAME_RANGE := 176.0
const FLAME_SPREAD := 0.42
const FLAME_BURN_MS := 9000.0
const MELEE_RANGE := 56.0
const DECAL_CAP := 320
const GIB_CAP := 110
const PARTICLE_CAP := 240

const WEAPONS := [
	{id = "pistol", name = "PISTOL", behavior = "hitscan", dmg = 34.5, cooldown = 240.0,
		pellets = 1, spread = 0.012, speed = 13.0, pierce = 1, mag = 9, kick = 3.2, caliber = 3.8},
	{id = "shotgun", name = "SHOTGUN", behavior = "shotgun", dmg = 31.0, cooldown = 780.0,
		pellets = 5, spread = 0.12, speed = 12.0, pierce = 3, mag = 2, kick = 10.0, caliber = 7.8},
	{id = "rifle", name = "SMG", behavior = "auto", dmg = 17.0, cooldown = 105.0,
		pellets = 1, spread = 0.04, speed = 17.0, pierce = 2, mag = 32, kick = 2.6, caliber = 2.8},
	{id = "rocket", name = "ROCKET", behavior = "rocket", dmg = 0.0, cooldown = 1500.0,
		pellets = 0, spread = 0.0, speed = 4.5, pierce = 0, mag = 1, kick = 5.0, caliber = 0.0},
	{id = "chainsaw", name = "CHAINSAW", behavior = "chainsaw", dmg = 23.0, cooldown = 120.0,
		pellets = 0, spread = 0.0, speed = 0.0, pierce = 0, mag = 0, kick = 4.0, caliber = 10.0},
	{id = "flamethrower", name = "FLAMETHROWER", behavior = "flame", dmg = 0.0, cooldown = 80.0,
		pellets = 0, spread = 0.42, speed = 0.0, pierce = 0, mag = 120, kick = 1.2, caliber = 0.0},
]

var state := "menu"
var sim_time := 0.0
var wave := 0
var wave_total := 0
var wave_active := false
var wave_clear_timer := 0.0
var spawn_queue := 0
var spawn_delay := 0.0
var spawn_cluster_x := 0.0
var spawn_cluster_left := 0
var kills := 0
var weapon_index := 0
var mags := {}
var reload_timer := 0.0
var reload_weapon := ""
var last_shoot := -99999.0
var burst_shots := 0
var burst_pause_until := 0.0
var muzzle := 0.0
var shake := 0.0
var cam_kick := Vector2.ZERO
var cam_kick_v := Vector2.ZERO
var grenades := 3
var rocket_unlocked := false
var chainsaw_active := false
var chainsaw_timer := 0.0
var flame_timer := 0.0
var hitstop := 0.0

# touch sticks (mobile): left half moves, right half aims and fires
const TOUCH_RADIUS := 62.0
var touch_move_id := -1
var touch_aim_id := -1
var touch_move_origin := Vector2.ZERO
var touch_aim_origin := Vector2.ZERO
var touch_move_vec := Vector2.ZERO
var touch_aim_vec := Vector2.ZERO
var joy_move_vec := Vector2.ZERO
var joy_aim_vec := Vector2.ZERO
var joy_firing := false
var joy_jump := false
var btn_prev := 0
var ground_fires: Array = []
var btn_next := 0

var world: Node2D
var player: Node2D
var hud: CanvasLayer
var menu: CanvasLayer
var camera: Camera2D
var zombies_root: Node2D
var fx_root: Node2D
var blood_root: Node2D

var white_tex: Texture2D
var head_tex: Texture2D
var wound_tex: Texture2D
var shadow_tex: Texture2D
var anatomy_tex := {}
var stump_tex: Texture2D
var flame_aura_tex: Texture2D
var flame_soft_tex: Texture2D
var smoke_soft_tex: Texture2D
var hole_shader: Shader
var wound_skin_tex: Texture2D
var wound_bone_tex: Texture2D
var wound_organ_tex: Texture2D
var blood_textures: Array[Texture2D] = []
var zombies: Array = []
var corpses: Array = []
var projectiles: Array = []
var gibs: Array = []
var particles: Array = []
var decals: Array = []
var hitmarks: Array = []
var decal_ring := 0
var money: Array = []


func _ready() -> void:
	randomize()
	white_tex = _make_white()
	head_tex = _make_head()
	wound_tex = _make_wound()
	shadow_tex = _make_shadow()
	hole_shader = load("res://shaders/limb_holes.gdshader")
	stump_tex = _make_stump()
	flame_aura_tex = _make_flame_aura()
	flame_soft_tex = _make_blob_tex(Color(1.0, 0.75, 0.35), 32)
	smoke_soft_tex = _make_blob_tex(Color(0.35, 0.33, 0.33), 32)
	_load_anatomy()
	wound_skin_tex = _make_wound_layer(Color(0.36, 0.05, 0.04), Color(0.20, 0.03, 0.03))
	wound_bone_tex = _make_wound_layer(Color(0.72, 0.62, 0.50), Color(0.86, 0.80, 0.68))
	wound_organ_tex = _make_wound_layer(Color(0.30, 0.04, 0.05), Color(0.62, 0.14, 0.16))
	for i in 6:
		blood_textures.append(_make_splat(48 + i * 6))
	world = Node2D.new()
	world.set_script(load("res://scripts/world.gd"))
	add_child(world)

	blood_root = Node2D.new()
	blood_root.z_index = -4
	add_child(blood_root)
	zombies_root = Node2D.new()
	add_child(zombies_root)
	fx_root = Node2D.new()
	add_child(fx_root)

	player = Node2D.new()
	player.set_script(load("res://scripts/player.gd"))
	player.setup(self)
	add_child(player)

	camera = Camera2D.new()
	camera.position_smoothing_enabled = false
	add_child(camera)
	camera.make_current()

	hud = CanvasLayer.new()
	hud.set_script(load("res://scripts/hud.gd"))
	add_child(hud)

	menu = CanvasLayer.new()
	menu.set_script(load("res://scripts/menu.gd"))
	add_child(menu)
	await get_tree().process_frame
	hud.prev_btn.pressed.connect(func() -> void:
		btn_prev += 1
		cycle_weapon(-1))
	hud.next_btn.pressed.connect(func() -> void:
		btn_next += 1
		cycle_weapon(1))
	menu.start_pressed.connect(start_game)
	menu.resume_pressed.connect(func() -> void: set_paused(false))
	menu.restart_pressed.connect(start_game)
	menu.show_menu()

	for w in WEAPONS:
		mags[w.id] = w.mag
	rocket_unlocked = true
	_bridge()
	_update_camera(1.0)


func _make_white() -> Texture2D:
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return ImageTexture.create_from_image(img)


func _load_anatomy() -> void:
	for variant in ["normal", "tank", "sprint", "crawler"]:
		var per_variant := {}
		for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
			var layers := {}
			for layer in ["skin", "bone", "organ"]:
				var path := "res://assets/zombie/%s_%s_%s.png" % [variant, t, layer]
				layers[layer] = load(path) if ResourceLoader.exists(path) else null
			per_variant[t] = layers
		anatomy_tex[variant] = per_variant


func _make_head() -> Texture2D:
	# white so the variant colour modulates it; sockets baked in
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 64:
		for x in 64:
			var dx: float = float(x) - 31.5
			var dy: float = float(y) - 31.5
			var d: float = sqrt(dx * dx + dy * dy)
			if d <= 30.0:
				var shade: float = 1.0 - clampf((dx * 0.6 + dy * 0.8) / 70.0, 0.0, 0.18)
				img.set_pixel(x, y, Color(shade, shade, shade, 1.0))
	# eye sockets + pupils
	for eye_x in [-10.5, 10.5]:
		for y in 64:
			for x in 64:
				var ex: float = float(x) - (31.5 + eye_x)
				var ey: float = float(y) - (32.5 + 1.2)
				var ed: float = sqrt(ex * ex / 49.0 + ey * ey / 25.0)
				if ed <= 1.0:
					img.set_pixel(x, y, Color(0.30, 0.26, 0.24, 1.0))
				var px: float = float(x) - (31.5 + eye_x)
				var py: float = float(y) - (32.5 + 1.2)
				if sqrt(px * px / 5.0 + py * py / 7.0) <= 1.0:
					img.set_pixel(x, y, Color(0.06, 0.06, 0.08, 1.0))
	return ImageTexture.create_from_image(img)


func _make_wound_layer(rim: Color, core: Color) -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 32:
		for x in 32:
			var dx: float = float(x) - 15.5
			var dy: float = float(y) - 15.5
			var a: float = atan2(dy, dx)
			var r: float = sqrt(dx * dx + dy * dy)
			var edge: float = 12.5 * (0.80 + 0.20 * sin(a * 3.0) + 0.06 * sin(a * 7.0))
			if r <= edge:
				var inner: float = 7.5 * (0.7 + 0.3 * sin(a * 4.0))
				img.set_pixel(x, y, core if r <= inner else rim)
	return ImageTexture.create_from_image(img)


func _make_blob_tex(tint: Color, size: int) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c: float = float(size) * 0.5
	for y in size:
		for x in size:
			var d: float = sqrt(pow(float(x) - c + 0.5, 2.0) + pow(float(y) - c + 0.5, 2.0)) / c
			if d < 1.0:
				var a: float = pow(1.0 - d, 2.1)
				img.set_pixel(x, y, Color(tint.r, tint.g, tint.b, a))
	return ImageTexture.create_from_image(img)


func _make_flame_aura() -> Texture2D:
	# soft vertical flame blob used as an additive halo on burning bodies
	var img := Image.create(48, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 64:
		for x in 48:
			var dx: float = (float(x) - 23.5) / 16.0
			var dy: float = (float(y) - 40.0) / 30.0
			var d: float = sqrt(dx * dx + dy * dy)
			if d < 1.0:
				var a: float = pow(1.0 - d, 1.7)
				img.set_pixel(x, y, Color(1.0, 0.45 + 0.35 * (1.0 - float(y) / 64.0), 0.12, a * 0.85))
	return ImageTexture.create_from_image(img)


func _make_stump() -> Texture2D:
	# severed cross-section: skin ring, dark flesh, white bone core
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 32:
		for x in 32:
			var d: float = sqrt(pow(float(x) - 15.5, 2.0) + pow(float(y) - 15.5, 2.0)) / 15.0
			if d <= 1.0:
				var col := Color(0.42, 0.10, 0.10)
				if d > 0.82:
					col = Color(0.72, 0.30, 0.28)
				elif d <= 0.34:
					col = Color(0.94, 0.90, 0.80)
				elif d <= 0.45:
					col = Color(0.70, 0.10, 0.12)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _make_shadow() -> Texture2D:
	var img := Image.create(32, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 16:
		for x in 32:
			var dx: float = (float(x) - 15.5) / 15.5
			var dy: float = (float(y) - 7.5) / 7.5
			var d: float = sqrt(dx * dx + dy * dy)
			if d <= 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0.34 * (1.0 - d * 0.55)))
	return ImageTexture.create_from_image(img)


func _make_wound() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 32:
		for x in 32:
			var dx: float = float(x) - 15.5
			var dy: float = float(y) - 15.5
			var a: float = atan2(dy, dx)
			var r: float = sqrt(dx * dx + dy * dy)
			var edge: float = 12.0 * (0.82 + 0.18 * sin(a * 3.0))
			if r <= edge:
				var inner: float = 5.5 * (0.7 + 0.3 * sin(a * 4.0))
				if r <= inner:
					img.set_pixel(x, y, Color(0.55, 0.16, 0.13, 1.0))
				else:
					img.set_pixel(x, y, Color(0.34, 0.05, 0.04, 1.0))
	return ImageTexture.create_from_image(img)


func _make_splat(size: int) -> Texture2D:
	# irregular blob so ground blood is not a rectangle, still one shared texture
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(size)
	for y in size:
		for x in size:
			var hit := false
			for i in 5:
				var cx: float = float(size) * (0.3 + 0.1 * float(i))
				var cy: float = float(size) * (0.5 + 0.03 * float(i % 3))
				var rr: float = float(size) * (0.16 + 0.03 * float(i % 4))
				var dx: float = float(x) - cx
				var dy: float = (float(y) - cy) * 2.4
				if sqrt(dx * dx + dy * dy) <= rr:
					hit = true
					break
			if hit:
				img.set_pixel(x, y, Color(1, 1, 1, 1))
	return ImageTexture.create_from_image(img)


func start_game() -> void:
	for z in zombies:
		if is_instance_valid(z):
			z.queue_free()
	for g in gibs:
		if is_instance_valid(g):
			g.queue_free()
	for p in particles:
		if is_instance_valid(p):
			p.queue_free()
	for d in decals:
		if is_instance_valid(d):
			d.queue_free()
	for c in corpses:
		if is_instance_valid(c):
			c.queue_free()
	for m in money:
		if is_instance_valid(m.node):
			m.node.queue_free()
	money.clear()
	zombies.clear()
	gibs.clear()
	particles.clear()
	decals.clear()
	corpses.clear()
	projectiles.clear()
	hitmarks.clear()
	decal_ring = 0

	for w in WEAPONS:
		mags[w.id] = w.mag
	reload_timer = 0.0
	reload_weapon = ""
	weapon_index = 0
	kills = 0
	wave = 0
	wave_active = false
	wave_clear_timer = 0.0
	spawn_queue = 0
	grenades = 3
	chainsaw_active = false
	chainsaw_timer = 0.0
	flame_timer = 0.0
	sim_time = 0.0
	last_shoot = -99999.0
	shake = 0.0
	cam_kick = Vector2.ZERO
	cam_kick_v = Vector2.ZERO
	player.hp = player.max_hp
	player.position = Vector2(480, GROUND_Y - player.h * 0.5)
	player.vx = 0.0
	player.vy = 0.0
	player.invuln_until = 0.0
	state = "playing"
	menu.show_game()
	hud.update_hud(player)
	next_wave()
	_bridge()


func end_game() -> void:
	if state == "dead":
		return
	state = "dead"
	chainsaw_active = false
	menu.show_over(wave, kills)


func set_paused(v: bool) -> void:
	if v and state != "playing":
		return
	if state == "playing" and v:
		state = "paused"
		menu.show_pause(true)
	elif state == "paused" and not v:
		state = "playing"
		menu.show_pause(false)


# ---------------------------------------------------------------- waves

func next_wave() -> void:
	wave += 1
	wave_total = 6 + wave * 3
	spawn_queue = wave_total
	spawn_delay = 0.0
	wave_active = true
	grenades = mini(6, grenades + 1)
	if wave == 5:
		rocket_unlocked = true
		hud.show_banner("WAVE 5\nROCKET LAUNCHER IN INVENTORY", 2800.0)
	else:
		hud.show_banner("WAVE %d" % wave, 1600.0)


func spawn_zombie() -> void:
	if zombies.size() >= ZOMBIE_CAP:
		return
	if spawn_cluster_left <= 0:
		var cx: float = clampf(player.position.x - (400.0 + randf() * 170.0), 48.0, LEVEL_W - 48.0)
		for i in 10:
			var hit := false
			for o in world.obstacles:
				if absf(cx - (o.position.x + o.size.x * 0.5)) < o.size.x * 0.5 + 26.0:
					cx = minf(cx, o.position.x - 28.0)
					cx = clampf(cx, 48.0, LEVEL_W - 48.0)
					hit = true
					break
			if not hit:
				break
		spawn_cluster_x = cx
		spawn_cluster_left = 4 + (randi() % 3)
	var x: float = spawn_cluster_x + (randf() - 0.5) * 26.0
	spawn_cluster_left -= 1
	x = clampf(x, 48.0, LEVEL_W - 48.0)
	var variant := "normal"
	var r := randf()
	if r < 0.16:
		variant = "tank"
	elif r < 0.3:
		variant = "crawler"
	elif r < 0.5:
		variant = "sprint"
	var z := Node2D.new()
	z.set_script(load("res://scripts/zombie.gd"))
	z.setup(self, player, variant, x)
	zombies_root.add_child(z)
	zombies.append(z)


func kill_zombie(z: Node) -> void:
	if z.dead:
		return
	kills += 1
	z.become_corpse()
	spawn_money(z.position)
	if not corpses.has(z):
		corpses.append(z)
	blood_burst(z.position + Vector2(0, -8), 0.4)


# ---------------------------------------------------------------- damage fx

func add_decal(x: float, y: float, r: float) -> void:
	# shared-texture sprites batch into a single draw call, polygons do not
	var sp := Sprite2D.new()
	sp.texture = blood_textures[randi() % blood_textures.size()]
	sp.position = Vector2(x, y)
	sp.scale = Vector2(clampf(r / 14.0, 0.25, 2.2), clampf(r / 26.0, 0.12, 0.9))
	sp.modulate = Color(0.42 + randf() * 0.3, 0.02, 0.04, 0.92)
	sp.z_index = -4
	blood_root.add_child(sp)
	decals.append(sp)
	if decals.size() > DECAL_CAP:
		var old: Node = decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func blood_spray(pos: Vector2, dir: float, amount: float) -> void:
	var n: int = maxi(1, int(round(7.0 * amount)))
	for i in n:
		var p := _particle(pos, Color(0.75, 0.03, 0.06), randf_range(1.2, 2.6), randf_range(1.6, 3.2))
		p["vx"] = dir * randf_range(0.6, 4.2) + randf_range(-1.5, 1.5)
		p["vy"] = randf_range(-4.2, -0.6)
	if randf() < 0.55:
		add_decal(pos.x + randf_range(-10, 10), GROUND_Y, 6.0 + randf() * 6.0)


func blood_burst(pos: Vector2, dir: float) -> void:
	for i in 26:
		var p := _particle(pos, Color(0.8, 0.04, 0.07), randf_range(1.5, 3.2), randf_range(2.0, 4.0))
		p["vx"] = dir * randf_range(1.5, 6.5) + randf_range(-2.5, 2.5)
		p["vy"] = randf_range(-6.5, -1.0)
	for i in 4:
		add_decal(pos.x + randf_range(-22, 22), GROUND_Y, 8.0 + randf() * 10.0)
	shake = maxf(shake, 2.6)


func spawn_gib(t: String, pos: Vector2, dir: float, col: Color, gw: float, gh: float, variant: String = "normal") -> void:
	# debris keeps the anatomy art and its outline, like the canvas limbs that
	# lie around after a sever
	var root := Node2D.new()
	root.position = pos
	root.z_index = 5
	var tex: Texture2D = null
	if anatomy_tex.has(variant) and anatomy_tex[variant].has(t):
		tex = anatomy_tex[variant][t].get("skin", null)
	if tex != null:
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.scale = Vector2(gw / float(tex.get_width()), gh / float(tex.get_height()))
		root.add_child(sp)
	else:
		var sp2 := Sprite2D.new()
		sp2.texture = white_tex
		sp2.scale = Vector2(gw, gh)
		sp2.modulate = col
		root.add_child(sp2)
	fx_root.add_child(root)
	gibs.append({node = root, vx = dir * randf_range(1.2, 3.6), vy = randf_range(-5.0, -2.0),
		spin = dir * randf_range(0.08, 0.24), life = 16.0, gw = gw, gh = gh, grounded = false})
	if gibs.size() > GIB_CAP:
		var g: Dictionary = gibs.pop_front()
		if is_instance_valid(g.node):
			g.node.queue_free()


func spawn_skin_frag(pos: Vector2, dir: float, col: Color, amount: float) -> void:
	for i in maxi(2, int(4.0 * amount)):
		var p := _particle(pos, col, randf_range(1.8, 3.4), randf_range(0.5, 1.1))
		p["vx"] = dir * randf_range(1.0, 4.5) + randf_range(-1.0, 1.0)
		p["vy"] = randf_range(-4.0, -0.8)
	if randf() < 0.5:
		add_decal(pos.x + randf_range(-8, 8), GROUND_Y, 4.0 + randf() * 4.0)


func spawn_bone_chips(pos: Vector2, dir: float) -> void:
	for i in 7:
		var p := _particle(pos, Color(0.88, 0.83, 0.72), randf_range(1.4, 2.6), randf_range(0.6, 1.2))
		p["vx"] = dir * randf_range(1.5, 5.0) + randf_range(-1.2, 1.2)
		p["vy"] = randf_range(-5.0, -1.5)
	shake = maxf(shake, 2.2)


func spawn_organ_gib(pos: Vector2, dir: float, col: Color, id: String) -> void:
	var size := 3.0
	match id:
		"brain": size = 4.4
		"heart": size = 3.4
		"intestines": size = 4.8
		_: size = 3.0
	var s := Sprite2D.new()
	s.texture = white_tex
	s.modulate = col
	s.scale = Vector2(size, size * randf_range(0.7, 1.1))
	s.position = pos
	s.z_index = 6
	fx_root.add_child(s)
	gibs.append({node = s, vx = dir * randf_range(1.5, 4.5), vy = randf_range(-5.0, -1.8),
		spin = randf_range(-0.3, 0.3), life = 8.0, gw = size, gh = size, grounded = false})
	if gibs.size() > GIB_CAP:
		var g: Dictionary = gibs.pop_front()
		if is_instance_valid(g.node):
			g.node.queue_free()
	blood_burst(pos, dir)


func spawn_money(pos: Vector2) -> void:
	for i in (1 + randi() % 3):
		var bill := Polygon2D.new()
		bill.polygon = PackedVector2Array([
			Vector2(-4.5, -2.6), Vector2(4.5, -2.6), Vector2(4.5, 2.6), Vector2(-4.5, 2.6),
		])
		bill.color = Color("#4c945c") if i % 2 == 0 else Color("#70c27e")
		bill.position = pos + Vector2(randf_range(-9, 9), randf_range(-8, 2))
		bill.z_index = 3
		fx_root.add_child(bill)
		money.append({node = bill, vx = randf_range(-1.2, 1.2), vy = randf_range(-2.8, -0.6), grounded = false})


var additive_mat: CanvasItemMaterial


func _glow_material() -> CanvasItemMaterial:
	if additive_mat == null:
		additive_mat = CanvasItemMaterial.new()
		additive_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return additive_mat


func spawn_flame_puff(pos: Vector2) -> void:
	# fire is drawn additively: yellow core, orange body, red tip, plus smoke
	for i in 2:
		var col := Color(1.0, 0.85, 0.45, 0.8) if i == 0 else Color(1.0, 0.5, 0.12, 0.75)
		var p := _particle(pos + Vector2(randf_range(-5, 5), randf_range(-6, 2)),
			col, randf_range(3.2, 5.0) - float(i) * 0.5, randf_range(0.3, 0.5))
		p["node"].texture = flame_soft_tex
		p["node"].material = _glow_material()
		p["node"].scale = Vector2(2.0, 3.2) * (1.0 - float(i) * 0.2)
		p["vx"] = randf_range(-1.2, 1.2)
		p["vy"] = randf_range(-6.0, -2.6)
	if randf() < 0.3:
		var smoke := _particle(pos + Vector2(randf_range(-6, 6), -14), Color(0.3, 0.28, 0.28, 0.45),
			randf_range(3.0, 6.0), randf_range(0.7, 1.2))
		smoke["node"].texture = smoke_soft_tex
		smoke["vy"] = randf_range(-2.0, -0.8)
		smoke["vx"] = randf_range(-0.5, 0.5)


func _particle(pos: Vector2, col: Color, size: float, life: float) -> Dictionary:
	var s := Sprite2D.new()
	s.texture = white_tex
	s.modulate = col
	s.scale = Vector2(size, size)
	s.position = pos
	s.z_index = 7
	fx_root.add_child(s)
	var p := {node = s, vx = 0.0, vy = 0.0, life = life, max_life = life, size = size, col = col}
	particles.append(p)
	if particles.size() > PARTICLE_CAP:
		var old: Dictionary = particles.pop_front()
		if is_instance_valid(old.node):
			old.node.queue_free()
	return p


func add_hitmark(pos: Vector2, sever: bool) -> void:
	if particles.size() > PARTICLE_CAP - 4:
		return
	var s := Sprite2D.new()
	s.texture = white_tex
	s.modulate = Color(1, 0.9, 0.85, 0.9) if not sever else Color(0.8, 0.05, 0.05)
	s.scale = Vector2(5, 5) if sever else Vector2(3, 3)
	s.position = pos
	s.z_index = 8
	fx_root.add_child(s)
	hitmarks.append({node = s, life = 0.16 if not sever else 0.3})


# ---------------------------------------------------------------- weapons

func current_weapon() -> Dictionary:
	return WEAPONS[weapon_index]


var last_switch_ms := -1000


func cycle_weapon(step: int) -> void:
	if state != "playing":
		return
	# one tap can arrive as both a touch and an emulated mouse press; debounce
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - last_switch_ms < 300:
		return
	last_switch_ms = now_ms
	var i: int = weapon_index
	for n in WEAPONS.size():
		i = (i + step + WEAPONS.size()) % WEAPONS.size()
		if WEAPONS[i].id == "rocket" and not rocket_unlocked:
			continue
		select_weapon(i)
		return


func select_weapon(i: int) -> void:
	if i < 0 or i >= WEAPONS.size():
		return
	if WEAPONS[i].id == "rocket" and not rocket_unlocked:
		return
	weapon_index = i
	chainsaw_active = false
	chainsaw_timer = 0.0
	flame_timer = 0.0
	hud.update_hud(player)


func start_reload(w: Dictionary) -> void:
	if reload_timer > 0.0:
		return
	if int(w.mag) <= 0:
		return
	reload_timer = RELOAD_MS
	reload_weapon = w.id


func update_reload(delta: float) -> void:
	if reload_timer <= 0.0:
		return
	reload_timer -= delta * 1000.0
	if reload_timer > 0.0:
		return
	for w in WEAPONS:
		if w.id == reload_weapon:
			mags[w.id] = w.mag
	reload_weapon = ""


func shoot() -> void:
	var w := current_weapon()
	if w.behavior == "rocket" or w.behavior == "chainsaw" or w.behavior == "flame":
		return
	if reload_timer > 0.0 and reload_weapon == w.id:
		return
	if int(mags[w.id]) <= 0:
		start_reload(w)
		return
	if sim_time - last_shoot < w.cooldown:
		return
	last_shoot = sim_time
	mags[w.id] = int(mags[w.id]) - 1
	if int(mags[w.id]) <= 0:
		start_reload(w)
	for i in int(w.pellets):
		var a: float = player.aim_angle + (randf() - 0.5) * float(w.spread) * 2.0
		var origin: Vector2 = player.position + Vector2(0, -8) + Vector2(cos(a), sin(a)) * 22.0
		projectiles.append({
			pos = origin, vx = cos(a) * float(w.speed), vy = sin(a) * float(w.speed),
			life = 60.0, dmg = float(w.dmg), pierce = int(w.pierce), hit = {},
			caliber = float(w.caliber), id = w.id,
		})
	muzzle = 5.0
	shake = maxf(shake, 4.0 if int(w.pellets) > 1 else 1.4)
	var k: float = float(w.kick)
	cam_kick_v.x -= cos(player.aim_angle) * k * 0.55
	cam_kick_v.y -= sin(player.aim_angle) * k * 0.3 + k * 0.12


func update_specials(delta: float, trigger: bool) -> void:
	var w := current_weapon()
	var ms: float = delta * 1000.0
	if w.behavior == "flame":
		chainsaw_active = false
		if not trigger or int(mags.flamethrower) <= 0:
			if trigger and int(mags.flamethrower) <= 0:
				start_reload(w)
			return
		flame_timer -= ms
		if flame_timer > 0.0:
			return
		flame_timer = float(w.cooldown)
		mags.flamethrower = int(mags.flamethrower) - 1
		if int(mags.flamethrower) <= 0:
			start_reload(w)
		_flame_spray()
	elif w.behavior == "chainsaw":
		if not trigger:
			chainsaw_active = false
			chainsaw_timer = 0.0
			return
		chainsaw_active = true
		chainsaw_timer -= ms
		if chainsaw_timer > 0.0:
			return
		chainsaw_timer = float(w.cooldown)
		_chainsaw_strike(w)
	elif w.behavior == "rocket":
		chainsaw_active = false
		if not trigger or not rocket_unlocked:
			return
		if int(mags.rocket) <= 0:
			start_reload(w)
			return
		if sim_time - last_shoot < 1500.0:
			return
		last_shoot = sim_time
		mags.rocket = 0
		start_reload(w)
		var a: float = player.aim_angle
		projectiles.append({
			pos = player.position + Vector2(0, -8) + Vector2(cos(a), sin(a)) * 24.0,
			vx = cos(a) * 4.5, vy = sin(a) * 4.5, life = 200.0, dmg = 0.0,
			pierce = 0, hit = {}, rocket = true, caliber = 0.0, id = "rocket",
		})
		shake = maxf(shake, 3.0)
		cam_kick_v.x -= cos(a) * 3.0
		cam_kick_v.y -= sin(a) * 2.0
	else:
		chainsaw_active = false


func _chainsaw_strike(w: Dictionary) -> void:
	var a: float = player.aim_angle
	var start: Vector2 = player.position + Vector2(0, -8) + Vector2(cos(a), sin(a)) * 12.0
	var end: Vector2 = player.position + Vector2(0, -8) + Vector2(cos(a), sin(a)) * 56.0
	var hits := 0
	for z in zombies:
		if z.dead or hits >= 4:
			continue
		var parts_hit := 0
		for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
			if hits >= 4:
				break
			if parts_hit >= 3:
				break
			if not z.limbs[t].active:
				continue
			if _segment_rect(start, end, z.limb_rect(t)):
				var dmg := float(w.dmg)
				if t == "head":
					dmg *= HEAD_DAMAGE_MULT
				z.apply_damage(t, dmg, signf(cos(a)), 10.0, z.limb_pos(t))
				hits += 1
				parts_hit += 1
	if hits > 0:
		shake = maxf(shake, 1.1 + minf(1.2, hits * 0.25))


func _flame_spray() -> void:
	for i in 3:
		var a: float = player.aim_angle + randf_range(-FLAME_SPREAD, FLAME_SPREAD) * 0.6
		var p := _particle(player.position + Vector2(0, -8) + Vector2(cos(a), sin(a)) * 18.0,
			Color(1.0, 0.5 + randf() * 0.3, 0.1), randf_range(3.0, 6.0), 0.5)
		p["vx"] = cos(a) * randf_range(6.0, 12.0)
		p["vy"] = sin(a) * randf_range(6.0, 12.0) - 1.0
	for z in zombies:
		if z.dead:
			continue
		var d: Vector2 = z.position - player.position
		if d.length() > FLAME_RANGE:
			continue
		var ang: float = angle_difference(player.aim_angle, d.angle())
		if absf(ang) > FLAME_SPREAD:
			continue
		z.ignite(1.0)
		if randf() < 0.25:
			add_ground_fire(z.position, 20.0, 3.5)
		for t in ["torso", "head", "armL", "armR"]:
			if z.limbs[t].active and randf() < 0.5:
				z.apply_damage(t, 3.0, signf(d.x), 1.4, z.limb_pos(t))


func throw_grenade() -> void:
	if grenades <= 0 or state != "playing":
		return
	grenades -= 1
	var a: float = player.aim_angle - 0.35
	projectiles.append({
		pos = player.position + Vector2(0, -12), vx = cos(a) * 7.0, vy = sin(a) * 7.0 - 2.0,
		life = 220.0, dmg = 0.0, pierce = 0, hit = {}, grenade = true, caliber = 0.0, id = "grenade",
	})


func explode(pos: Vector2, radius: float, scale: float) -> void:
	# ported from WeaponSystem.explode: every limb of every body takes
	# (260 * falloff^0.55 + 20) * scale, with a wide blast caliber
	shake = maxf(shake, 10.0)
	for z in zombies:
		if z.dead:
			continue
		var d: Vector2 = z.position - pos
		var dist: float = d.length()
		if dist > radius:
			continue
		var falloff: float = maxf(0.0, 1.0 - dist / radius)
		var force: float = 0.6 + falloff * 1.6
		if dist > 0.0:
			z.vx += (d.x / dist) * force * 3.0
			z.vy += (d.y / dist) * force * 1.2 - 1.2
		var dmg: float = (260.0 * pow(falloff, 0.55) + 20.0) * scale
		var nx: float = (d.x / dist) if dist > 0.0 else 1.0
		for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
			if not z.limbs[t].active:
				continue
			z.apply_damage(t, dmg, nx, 8.0 + falloff * 4.0, z.limb_pos(t), true)
		z.hit_flash = 8.0
	for i in 26:
		var p := _particle(pos, Color(1.0, 0.6 + randf() * 0.3, 0.15), randf_range(3.0, 7.0), randf_range(0.35, 0.7))
		p["vx"] = randf_range(-6, 6)
		p["vy"] = randf_range(-7, 2)
	for i in 8:
		add_decal(pos.x + randf_range(-30, 30), GROUND_Y, 9.0 + randf_range(0.0, 12.0))
	add_ground_fire(pos, 34.0, 6.0)


# ---------------------------------------------------------------- projectiles

func update_projectiles(delta: float) -> void:
	var alive: Array = []
	for p in projectiles:
		var steps: int = maxi(1, int(ceil(Vector2(p.vx, p.vy).length() * delta * 60.0 / 4.0)))
		var dead := false
		for s in steps:
			p.pos += Vector2(p.vx, p.vy) * (delta * 60.0 / steps)
			if p.get("rocket", false):
				p.vy += 0.02
			if p.get("grenade", false):
				p.vy += 0.35
				if p.pos.y >= GROUND_Y - 4.0:
					explode(p.pos, 110.0, 1.11)
					dead = true
					break
			if _hit_wall(p.pos):
				if p.get("rocket", false):
					explode(p.pos, 110.0, 1.25)
				elif p.get("grenade", false):
					explode(p.pos, 110.0, 1.11)
				dead = true
				break
			if _hit_bodies(p):
				if p.get("rocket", false):
					explode(p.pos, 110.0, 1.25)
					dead = true
					break
				if int(p.pierce) <= 0:
					dead = true
					break
				p.pierce = int(p.pierce) - 1
		p.life -= delta * 60.0
		if p.life <= 0.0:
			dead = true
		if not dead:
			alive.append(p)
	projectiles = alive


func _hit_wall(pos: Vector2) -> bool:
	if pos.y >= GROUND_Y:
		return true
	for o in world.obstacles:
		if o.has_point(pos):
			return true
	return false


func _segment_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var d: Vector2 = b - a
	var t_min := 0.0
	var t_max := 1.0
	for axis in 2:
		var origin: float = a[axis]
		var dir: float = d[axis]
		var lo: float = r.position[axis]
		var hi: float = r.position[axis] + r.size[axis]
		if absf(dir) < 0.00001:
			if origin < lo or origin > hi:
				return false
		else:
			var t1: float = (lo - origin) / dir
			var t2: float = (hi - origin) / dir
			if t1 > t2:
				var tmp: float = t1
				t1 = t2
				t2 = tmp
			t_min = maxf(t_min, t1)
			t_max = minf(t_max, t2)
			if t_min > t_max:
				return false
	return true


func _hit_bodies(p: Dictionary) -> bool:
	var best_z: Node = null
	var best_t := ""
	var best_d := 1e9
	for z in zombies:
		if z.dead:
			continue
		for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
			if not z.limbs[t].active:
				continue
			if p.hit.has(z.get_instance_id() * 10 + t.hash()):
				continue
			if z.limb_rect(t).has_point(p.pos):
				var d: float = z.position.distance_to(p.pos)
				if d < best_d:
					best_d = d
					best_z = z
					best_t = t
	if best_z == null:
		return false
	p.hit[best_z.get_instance_id() * 10 + best_t.hash()] = true
	var dmg: float = float(p.dmg)
	if best_t == "head":
		dmg *= HEAD_DAMAGE_MULT
	best_z.apply_damage(best_t, dmg, signf(p.vx), float(p.caliber), p.pos)
	player_hitstop(1)
	return true


func player_hitstop(_frames: int) -> void:
	hitstop = maxf(hitstop, 22.0)


# ---------------------------------------------------------------- loop

var bridge_timer := 0.0

func _process(delta: float) -> void:
	if delta > 0.05:
		delta = 0.05
	bridge_timer += delta
	if bridge_timer > 0.4:
		bridge_timer = 0.0
		_push_state()
	_update_fx(delta)
	if state != "playing":
		_update_camera(delta)
		_update_hud()
		return
	if hitstop > 0.0:
		hitstop -= delta * 1000.0
	sim_time += delta * 1000.0
	muzzle = maxf(0.0, muzzle - delta * 60.0)
	shake = maxf(0.0, shake - delta * 60.0 * 0.35)
	cam_kick += cam_kick_v
	cam_kick *= 0.86
	cam_kick_v *= 0.82

	update_reload(delta)
	_update_fire(delta)

	joy_move_vec = touch_move_vec if touch_move_id != -1 else Vector2.ZERO
	joy_aim_vec = touch_aim_vec if touch_aim_id != -1 else Vector2.ZERO
	joy_firing = touch_aim_id != -1 and touch_aim_vec.length() > 0.28
	joy_jump = touch_move_id != -1 and touch_move_vec.y < -0.55
	player.joy_x = touch_move_vec.x if touch_move_id != -1 else 0.0
	player.joy_aim = touch_aim_vec if touch_aim_id != -1 else Vector2.ZERO
	player.joy_fire = touch_aim_id != -1 and touch_aim_vec.length() > 0.28
	var trigger: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_J) or player.joy_fire
	update_specials(delta, trigger)
	if trigger:
		shoot()

	_update_waves(delta)
	for z in zombies:
		if is_instance_valid(z) and not z.dead:
			pass
	_separate_zombies()
	_separate_from_player()
	update_projectiles(delta)
	_update_camera(delta)
	_update_hud()


func _update_waves(delta: float) -> void:
	if spawn_queue > 0:
		spawn_delay -= delta * 1000.0
		if spawn_delay <= 0.0:
			spawn_zombie()
			spawn_queue -= 1
			spawn_delay = 110.0
	var alive := 0
	for z in zombies:
		if is_instance_valid(z) and not z.dead:
			alive += 1
	if spawn_queue == 0 and alive == 0 and wave_active:
		wave_active = false
		wave_clear_timer = 2200.0
		if player.hp < player.max_hp * 0.5:
			player.hp = minf(player.max_hp * 0.75, player.hp + 6.0)
		hud.show_banner("WAVE CLEAR", 1400.0)
	elif not wave_active and wave_clear_timer > 0.0:
		wave_clear_timer -= delta * 1000.0
		if wave_clear_timer <= 0.0:
			next_wave()


func _separate_from_player() -> void:
	var px: float = player.position.x
	var pw: float = player.w
	for z in zombies:
		if not is_instance_valid(z) or z.dead:
			continue
		var dx: float = z.position.x - px
		var min_d: float = (z.w + pw) * 0.5 + 2.0
		if absf(dx) < min_d and absf(z.position.y - player.position.y) < 40.0:
			var push: float = (min_d - absf(dx)) * 0.6
			z.position.x += (1.0 if dx >= 0.0 else -1.0) * push


func _separate_zombies() -> void:
	var live: Array = []
	for z in zombies:
		if is_instance_valid(z) and not z.dead:
			live.append(z)
	zombies = live
	for i in live.size():
		var a: Node = live[i]
		for j in range(i + 1, live.size()):
			var b: Node = live[j]
			var dx: float = b.position.x - a.position.x
			var min_d: float = (a.w + b.w) * 0.78
			if absf(dx) < min_d and absf(b.position.y - a.position.y) < 34.0:
				var push: float = (min_d - absf(dx)) * 0.5
				var dir: float = 1.0 if dx >= 0.0 else -1.0
				a.position.x -= dir * push * 0.6
				b.position.x += dir * push * 0.6


func _update_fx(delta: float) -> void:
	# gibs
	for g in gibs:
		if not is_instance_valid(g.node):
			continue
		if not g.grounded:
			g.node.position.x += g.vx * delta * 60.0
			g.vy += 0.55 * delta * 60.0
			g.node.position.y += g.vy * delta * 60.0
			g.node.rotation += g.spin * delta * 60.0
			if g.node.position.y >= GROUND_Y - 3.0:
				g.node.position.y = GROUND_Y - 3.0 + randf_range(-2, 3)
				g.grounded = true
				add_decal(g.node.position.x, GROUND_Y, 5.0 + randf() * 5.0)
	# dropped cash settles on the floor
	for m in money:
		if not is_instance_valid(m.node):
			continue
		if not m.grounded:
			m.node.position.x += m.vx * delta * 60.0
			m.vy += 0.42 * delta * 60.0
			m.node.position.y += m.vy * delta * 60.0
			if m.node.position.y >= GROUND_Y - 2.0:
				m.node.position.y = GROUND_Y - 2.0 + randf_range(-1.5, 1.5)
				m.grounded = true
	# particles
	var keep: Array = []
	for p in particles:
		if not is_instance_valid(p.node):
			continue
		p.life -= delta
		if p.life <= 0.0:
			p.node.queue_free()
			continue
		p.node.position.x += p.vx * delta * 60.0
		p.node.position.y = minf(p.node.position.y + p.vy * delta * 60.0, GROUND_Y - 1.0)
		if p.vy < 0.0:
			p.vy += 0.35 * delta * 60.0
		var k: float = clampf(p.life / p.max_life, 0.0, 1.0)
		p.node.scale = Vector2(p.size, p.size) * (0.4 + k * 0.8)
		p.node.modulate.a = k
		keep.append(p)
	particles = keep
	# hitmarks
	var hm: Array = []
	for h in hitmarks:
		if not is_instance_valid(h.node):
			continue
		h.life -= delta
		if h.life <= 0.0:
			h.node.queue_free()
			continue
		h.node.scale *= 1.06
		h.node.modulate.a = clampf(h.life * 5.0, 0.0, 1.0)
		hm.append(h)
	hitmarks = hm


func _update_camera(delta: float) -> void:
	var target_x: float = player.position.x + cos(player.aim_angle) * 60.0
	var target_y: float = player.position.y - 40.0
	camera.position = camera.position.lerp(Vector2(target_x, clampf(target_y, GROUND_Y - 300.0, GROUND_Y - 60.0)), minf(1.0, delta * 6.0))
	camera.position.x = clampf(camera.position.x, 390.0, LEVEL_W - 390.0)
	if shake > 0.1:
		camera.position += Vector2(randf_range(-shake, shake), randf_range(-shake, shake)) * 0.8
	camera.position += cam_kick
	camera.position.x = clampf(camera.position.x, 390.0, LEVEL_W - 390.0)
	world.set_camera_x(camera.position.x)


func _update_hud() -> void:
	var w := current_weapon()
	hud.update_hud(player)
	hud.wave_text.text = str(wave)
	var alive := 0
	for z in zombies:
		if is_instance_valid(z) and not z.dead:
			alive += 1
	hud.alive_text.text = str(alive)
	hud.kills_text.text = str(kills)
	hud.weapon_text.text = w.name
	if int(w.mag) > 0:
		hud.ammo_text.text = "%d/%d" % [int(mags[w.id]), int(w.mag)]
	else:
		hud.ammo_text.text = "--"
	if w.id == "flamethrower":
		hud.ammo_text.text = "%d" % int(mags[w.id])
	hud.grenade_text.text = "x%d" % grenades
	var reloading: bool = reload_timer > 0.0 and reload_weapon == w.id
	hud.reload_bg.visible = reloading
	hud.reload_fill.visible = reloading
	if reloading:
		var pct: float = 1.0 - reload_timer / RELOAD_MS
		hud.reload_fill.size.x = 122.0 * clampf(pct, 0.0, 1.0)
	hud.fps_text.text = "%d fps" % Engine.get_frames_per_second()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var half: float = get_viewport_rect().size.x * 0.5
		if event.pressed:
			if event.position.x < half and touch_move_id == -1:
				touch_move_id = event.index
				touch_move_origin = event.position
				touch_move_vec = Vector2.ZERO
				hud.show_stick(false, event.position, Vector2.ZERO)
			elif event.position.x >= half and touch_aim_id == -1:
				touch_aim_id = event.index
				touch_aim_origin = event.position
				touch_aim_vec = Vector2.ZERO
				hud.show_stick(true, event.position, Vector2.ZERO)
		else:
			if event.index == touch_move_id:
				touch_move_id = -1
				touch_move_vec = Vector2.ZERO
				hud.hide_stick(false)
			if event.index == touch_aim_id:
				touch_aim_id = -1
				touch_aim_vec = Vector2.ZERO
				hud.hide_stick(true)
		return
	if event is InputEventScreenDrag:
		if event.index == touch_move_id:
			touch_move_vec = (event.position - touch_move_origin) / TOUCH_RADIUS
			touch_move_vec = touch_move_vec.limit_length(1.0)
			hud.show_stick(false, touch_move_origin, touch_move_vec)
		elif event.index == touch_aim_id:
			touch_aim_vec = (event.position - touch_aim_origin) / TOUCH_RADIUS
			touch_aim_vec = touch_aim_vec.limit_length(1.0)
			hud.show_stick(true, touch_aim_origin, touch_aim_vec)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if state == "playing":
					set_paused(true)
				elif state == "paused":
					set_paused(false)
			KEY_R:
				if state == "playing":
					start_reload(current_weapon())
			KEY_G:
				pass
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
				select_weapon(event.keycode - KEY_1)
			KEY_Q:
				select_weapon((weapon_index + WEAPONS.size() - 1) % WEAPONS.size())
			KEY_E:
				select_weapon((weapon_index + 1) % WEAPONS.size())
			KEY_ENTER:
				if state == "menu" or state == "dead":
					start_game()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			select_weapon((weapon_index + WEAPONS.size() - 1) % WEAPONS.size())
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select_weapon((weapon_index + 1) % WEAPONS.size())
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			throw_grenade()


# ---------------------------------------------------------------- web bridge

var bridge_ready := false
var js_cb: JavaScriptObject

func _bridge() -> void:
	if not OS.has_feature("web"):
		return
	if not bridge_ready:
		var win = JavaScriptBridge.get_interface("window")
		if win == null:
			return
		js_cb = JavaScriptBridge.create_callback(_on_js_cmd)
		win.__slaughterCmd = js_cb
		bridge_ready = true
	_push_state()


func _push_state() -> void:
	if not OS.has_feature("web"):
		return
	var alive := 0
	for z in zombies:
		if is_instance_valid(z) and not z.dead:
			alive += 1
	var data := {
		"state": state, "wave": wave, "waveTotal": wave_total, "kills": kills,
		"hp": round(player.hp * 10.0) / 10.0, "zombies": alive,
		"fps": Engine.get_frames_per_second(), "weapon": current_weapon().name,
		"ammo": int(mags.get(current_weapon().id, 0)), "grenades": grenades,
		"engine": "godot", "version": "0.2.0",
		"gibs": gibs.size(), "decals": decals.size(), "corpses": corpses.size(),
		"projectiles": projectiles.size(), "particles": particles.size(),
		"target": _nearest_target_viewport(),
		"wounds": _count_wounds(),
		"fire": {"burning": _count_burning(), "ground": ground_fires.size(), "embers": 0,
			"char": _max_char(), "mod": _skin_modulate_sample()},
		"blood": {"decals": decals.size(), "wall": 0, "jets": 0},
		"debris": {"loose": gibs.size(), "stages": {"0": gibs.size(), "1": 0, "2": 0}},
		"buttons": {"prev": btn_prev, "next": btn_next},
		"ui": {"viewport": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y],
			"prev": [hud.prev_btn.get_global_rect().position.x, hud.prev_btn.get_global_rect().position.y,
				hud.prev_btn.get_global_rect().size.x, hud.prev_btn.get_global_rect().size.y],
			"next": [hud.next_btn.get_global_rect().position.x, hud.next_btn.get_global_rect().position.y,
				hud.next_btn.get_global_rect().size.x, hud.next_btn.get_global_rect().size.y]},
		"touch": {"move": [joy_move_vec.x, joy_move_vec.y], "aim": [joy_aim_vec.x, joy_aim_vec.y],
			"firing": joy_firing, "jump": joy_jump},
		"nearest": _nearest_limb_info(),
	}
	JavaScriptBridge.eval("window.__game=%s;" % JSON.stringify(data), true)


func _clear_world() -> void:
	for z in zombies:
		if is_instance_valid(z):
			z.queue_free()
	zombies.clear()
	for c in corpses:
		if is_instance_valid(c):
			c.queue_free()
	corpses.clear()
	for g in gibs:
		if is_instance_valid(g.node):
			g.node.queue_free()
	gibs.clear()
	for d in decals:
		if is_instance_valid(d):
			d.queue_free()
	decals.clear()
	for f in ground_fires:
		if is_instance_valid(f.node):
			f.node.queue_free()
	ground_fires.clear()


func _run_scenario(name: String) -> void:
	seed(1337)
	_clear_world()
	player.position = Vector2(480.0, GROUND_Y - player.h * 0.5)
	player.hp = player.max_hp
	spawn_queue = 0
	wave = 1
	kills = 0
	match name:
		"one_zombie", "gore_layers", "fire_flame", "blast_rocket", "horde_10", "touch_demo":
			var count: int = {"horde_10": 10, "touch_demo": 3}.get(name, 1)
			for i in count:
				var z := Node2D.new()
				z.set_script(load("res://scripts/zombie.gd"))
				var variant: String = "normal"
				if name == "horde_10" and i % 5 == 0:
					variant = "tank"
				z.setup(self, player, variant, player.position.x + 120.0 + float(i) * 46.0)
				zombies_root.add_child(z)
				zombies.append(z)
				z.frozen = true
				z.position = Vector2(player.position.x + 120.0 + float(i) * 46.0, GROUND_Y - z.h * 0.5)
				z.facing = -1
			if name == "fire_flame":
				select_weapon(5)
			elif name == "blast_rocket":
				select_weapon(3)
			else:
				select_weapon(0)
	hud.show_banner("scenario " + name, 900.0)


func _max_char() -> float:
	var m := 0.0
	for z in zombies:
		if is_instance_valid(z) and not z.dead:
			m = maxf(m, z.char)
	return snappedf(m, 0.01)


func _skin_modulate_sample() -> Array:
	for z in zombies:
		if is_instance_valid(z) and not z.dead and z.layers.has("torso"):
			var sp: Sprite2D = z.layers["torso"].get("skin", null)
			if sp != null:
				return [snappedf(sp.modulate.r, 0.01), snappedf(sp.modulate.g, 0.01), snappedf(sp.modulate.b, 0.01)]
	return []


func _count_burning() -> int:
	var n := 0
	for z in zombies:
		if is_instance_valid(z) and not z.dead and z.is_burning():
			n += 1
	return n


func add_ground_fire(pos: Vector2, radius: float = 18.0, life: float = 5.0) -> void:
	for f in ground_fires:
		if absf(float(f.pos.x) - pos.x) < 26.0 and absf(float(f.pos.y) - pos.y) < 14.0:
			f.life = maxf(float(f.life), life)
			return
	var sprite := Sprite2D.new()
	sprite.texture = white_tex
	sprite.modulate = Color(1.0, 0.55, 0.15, 0.85)
	sprite.scale = Vector2(radius * 0.7, 12.0)
	sprite.position = Vector2(pos.x, GROUND_Y - 4.0)
	sprite.z_index = 2
	fx_root.add_child(sprite)
	ground_fires.append({pos = Vector2(pos.x, GROUND_Y), r = radius, life = life, node = sprite})


func _update_fire(delta: float) -> void:
	var ms: float = delta * 1000.0
	# ground fires burn out and ignite bodies standing in them
	for f in ground_fires.duplicate():
		f.life = float(f.life) - delta
		var node: Sprite2D = f.node
		if is_instance_valid(node):
			node.modulate = Color(1.0, 0.45 + randf() * 0.3, 0.12, 0.55 + randf() * 0.3)
			node.scale = Vector2(float(f.r) * 0.6 + randf() * 6.0, 10.0 + randf() * 6.0)
		if float(f.life) <= 0.0:
			if is_instance_valid(node):
				node.queue_free()
			ground_fires.erase(f)
			continue
		for z in zombies:
			if not is_instance_valid(z) or z.dead or z.is_burning():
				continue
			if absf(z.position.x - float(f.pos.x)) < float(f.r) * 0.8:
				z.ignite(0.7)
	# burning bodies spread to their neighbours and shed embers
	for z in zombies:
		if not is_instance_valid(z) or z.dead or not z.is_burning():
			continue
		z.burn_tick -= ms
		if z.burn_tick <= 0.0:
			z.burn_tick = 90.0
			var p: Vector2 = z.position + Vector2(randf_range(-8, 8), randf_range(-26, -6))
			var flame: Dictionary = _particle(p, Color(1.0, 0.55 + randf() * 0.35, 0.1), randf_range(2.0, 4.0), randf_range(0.25, 0.5))
			flame["vy"] = randf_range(-3.2, -1.2)
			if randf() < 0.35:
				var ember: Dictionary = _particle(p, Color(1.0, 0.75, 0.3), 1.2, randf_range(0.5, 1.0))
				ember["vy"] = randf_range(-4.0, -1.6)
			if randf() < 0.02:
				add_decal(z.position.x + randf_range(-10, 10), GROUND_Y, 6.0)
		for other in zombies:
			if other == z or not is_instance_valid(other) or other.dead or other.is_burning():
				continue
			if absf(other.position.x - z.position.x) < 30.0 and randf() < delta * 0.9:
				other.ignite(0.5)


func _nearest_limb_info() -> Dictionary:
	var best: Node = null
	var best_d := 1e9
	for z in zombies:
		if not is_instance_valid(z) or z.dead:
			continue
		var d: float = absf(z.position.x - player.position.x)
		if d < best_d:
			best_d = d
			best = z
	if best == null:
		return {}
	var lw := {}
	for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
		lw[t] = snappedf(best.limbs[t].w, 0.01)
	return {"variant": best.variant, "limb_w": lw, "wounds": best.wound_list.size(),
		"bone": {"torso": snappedf(best.regions["torso"].bone_hp, 0.1)}}


func _count_wounds() -> int:
	var n := 0
	for z in zombies:
		if is_instance_valid(z) and not z.dead:
			n += z.wound_list.size()
	return n


func _nearest_target_viewport() -> Array:
	var xf: Transform2D = get_viewport().get_canvas_transform()
	var best: Node = null
	var best_d := 1e9
	for z in zombies:
		if not is_instance_valid(z) or z.dead:
			continue
		if z.frozen:
			var head0: Vector2 = z.limb_pos("torso") if z.limbs["torso"].active else z.position
			var vp0: Vector2 = xf * head0
			return [round(vp0.x * 10.0) / 10.0, round(vp0.y * 10.0) / 10.0, 0.0]
		var d: float = absf(z.position.x - player.position.x)
		if d < 55.0:
			continue
		if d < best_d:
			best_d = d
			best = z
	if best == null:
		for z in zombies:
			if not is_instance_valid(z) or z.dead:
				continue
			var d2: float = absf(z.position.x - player.position.x)
			if d2 < best_d:
				best_d = d2
				best = z
	if best == null:
		return []
	var head: Vector2 = best.limb_pos("torso") if best.limbs["torso"].active else best.position
	var vp: Vector2 = xf * head
	return [round(vp.x * 10.0) / 10.0, round(vp.y * 10.0) / 10.0, best_d]


func _on_js_cmd(args: Array) -> void:
	if args.is_empty():
		return
	var cmd := str(args[0])
	var arg: float = float(args[1]) if args.size() > 1 else 0.0
	var sarg: String = str(args[1]) if args.size() > 1 else ""
	match cmd:
		"start":
			start_game()
		"spawn":
			for i in int(maxf(1.0, arg)):
				spawn_zombie()
		"ui":
			if hud.next_btn != null:
				print("NEXTBTN rect=", hud.next_btn.get_global_rect(), " vis=", hud.next_btn.visible,
					" mf=", hud.next_btn.mouse_filter, " parentmf=", hud.next_btn.get_parent().mouse_filter)
		"burn":
			for z in zombies:
				if is_instance_valid(z) and not z.dead:
					z.ignite(1.0)
		"cycle":
			cycle_weapon(int(arg) if arg != 0.0 else 1)
		"god":
			player.invuln_until = 1e12
		"weapon":
			select_weapon(int(arg))
		"dummy":
			var dz := Node2D.new()
			dz.set_script(load("res://scripts/zombie.gd"))
			dz.setup(self, player, "normal", player.position.x + 170.0)
			zombies_root.add_child(dz)
			zombies.append(dz)
			dz.frozen = true
			dz.position = Vector2(player.position.x + 170.0, GROUND_Y - dz.h * 0.5)
		"scenario":
			_run_scenario(sarg if sarg != "" else "one_zombie")
		"demo_gore":
			var gz := Node2D.new()
			gz.set_script(load("res://scripts/zombie.gd"))
			gz.setup(self, player, "normal", player.position.x + 150.0)
			zombies_root.add_child(gz)
			zombies.append(gz)
			gz.frozen = true
			gz.position = Vector2(player.position.x + 150.0, GROUND_Y - gz.h * 0.5)
			# three stages side by side: skin torn, bone exposed, organ opened
			var torso: Vector2 = gz.limb_pos("torso")
			var w: Dictionary = gz._wound_at("torso", torso, 6.0)
			w.skin_hp = 0.0
			w.bone_hp = w.bone_max * 0.4
			var arm: Vector2 = gz.limb_pos("armL")
			var w2: Dictionary = gz._wound_at("armL", arm, 5.0)
			w2.skin_hp = 0.0
			w2.bone_hp = 0.0
			var head: Vector2 = gz.limb_pos("head")
			var w3: Dictionary = gz._wound_at("head", head, 4.0)
			w3.skin_hp = 0.0
			w3.bone_hp = w3.bone_max * 0.5
		"clear":
			for z in zombies:
				if is_instance_valid(z) and not z.dead:
					kill_zombie(z)
		"wave":
			if state == "playing":
				next_wave()
	_push_state()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		pass
