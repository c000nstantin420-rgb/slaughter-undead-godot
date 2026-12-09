extends Node2D
## Slaughter Undead — Godot rebuild of the canvas game.
## Owns the run state, waves, weapons and all the gore.

const GROUND_Y := 447.0
const LEVEL_W := 9315.0
const ZOMBIE_CAP := 70
## Horde backends: the Rust extension is desktop-only (no web build), the
## GDScript horde (scripts/horde_gd.gd) has the same API and runs in the browser.
## false = GDScript MultiMesh horde, true = Rust gdextension when it loads.
const RUST_HORDE := false
## Pseudo-2D: the level and the characters are drawn in 3D by scripts/voxel_view.gd,
## the gameplay stays 2D and the HUD stays a CanvasLayer.
const VOXEL_MODE := true
const HORDE_CAP := 700
const RELOAD_MS := 1000.0
const WIRE_WIDTH := 79.0
const WIRE_RECHARGE_WAVES := 3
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
		pellets = 1, spread = 0.012, speed = 13.0, pierce = 1, mag = 9, kick = 3.2, caliber = 3.8,
		life = 60.0, bone_pen = 1.15, falloff = [1.0], pass_loss = 0.42},
	{id = "shotgun", name = "SHOTGUN", behavior = "shotgun", dmg = 31.0, cooldown = 780.0,
		pellets = 5, spread = 0.12, speed = 12.0, pierce = 3, mag = 2, kick = 10.0, caliber = 7.8,
		life = 60.0, bone_pen = 2.0, falloff = [1.0, 0.75, 0.5], pass_loss = 0.55},
	{id = "rifle", name = "SMG", behavior = "auto", dmg = 17.0, cooldown = 105.0,
		pellets = 1, spread = 0.04, speed = 17.0, pierce = 2, mag = 32, kick = 2.6, caliber = 2.8,
		life = 60.0, bone_pen = 1.1, falloff = [1.0, 0.5], pass_loss = 0.5},
	{id = "rocket", name = "ROCKET", behavior = "rocket", dmg = 0.0, cooldown = 1500.0,
		pellets = 0, spread = 0.0, speed = 4.5, pierce = 0, mag = 1, kick = 5.0, caliber = 0.0,
		life = 200.0, bone_pen = 1.0, falloff = [1.0], gravity = 0.02},
	{id = "chainsaw", name = "CHAINSAW", behavior = "chainsaw", dmg = 23.0, cooldown = 120.0,
		pellets = 0, spread = 0.0, speed = 0.0, pierce = 0, mag = 0, kick = 4.0, caliber = 10.0,
		life = 0.0, bone_pen = 2.0, reach = 56.0, blade_width = 9.0, falloff = [1.0]},
	{id = "flamethrower", name = "FLAMETHROWER", behavior = "flame", dmg = 0.0, cooldown = 80.0,
		pellets = 0, spread = 0.42, speed = 0.0, pierce = 0, mag = 120, kick = 1.2, caliber = 0.0,
		life = 0.0, bone_pen = 1.0, falloff = [1.0]},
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
var recoil := 0.0
var debug_freeze := false
var shake := 0.0
var cam_kick := Vector2.ZERO
var cam_kick_v := Vector2.ZERO
var grenades := 3
var rocket_unlocked := false
var chainsaw_active := false
var chainsaw_timer := 0.0
var flame_timer := 0.0
var hitstop := 0.0
var audio: Node
var wire_charges := 1
var wire_ready_wave := 0
var wire_fields: Array = []
var wire_shots: Array = []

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
var blood_streak_tex: Array[Texture2D] = []
var blood_wall_tex: Array[Texture2D] = []
var wall_decals: Array = []
var blood_jets := 0
var blood_stains := 0
var blood_soft_tex: Texture2D
var blood_trail_tex: Texture2D
var blood_drop_tex: Texture2D
var hitmark_tex: Texture2D
var wound_drip_tex: Texture2D
var weapon_icons: Dictionary = {}
const WALL_DECAL_CAP := 160
const BLOOD_TILE := 64
var blood_tiles: Dictionary = {}
var blood_z: int = -4
var zombies: Array = []
var horde: Node2D = null
var horde_attack_cd := 0.0
var voxel_view: Node3D = null
var corpses: Array = []
var projectiles: Array = []
var gibs: Array = []
var particles: Array = []
var decals: Array = []
var hitmarks: Array = []
var decal_ring := 0
var money: Array = []
var casings: Array = []


func _ready() -> void:
	randomize()
	audio = Node.new()
	audio.set_script(load("res://scripts/audio.gd"))
	audio.name = "Audio"
	add_child(audio)
	audio.call_deferred("warm")
	white_tex = _make_white()
	head_tex = _make_head()
	wound_tex = _make_wound()
	shadow_tex = _make_shadow()
	hole_shader = load("res://shaders/limb_holes.gdshader")
	stump_tex = _make_stump()
	flame_aura_tex = _make_flame_aura()
	flame_soft_tex = _make_blob_tex(Color(1.0, 0.75, 0.35), 32)
	smoke_soft_tex = _make_blob_tex(Color(0.35, 0.33, 0.33), 32)
	blood_soft_tex = _make_blob_tex(Color(0.62, 0.04, 0.06), 18)
	blood_trail_tex = _make_blood_trail()
	blood_drop_tex = _make_drop_tex()
	hitmark_tex = _make_hitmark_tex()
	wound_drip_tex = _make_wound_drip()
	for wid in ["pistol", "shotgun", "rifle", "rocket", "chainsaw", "flamethrower"]:
		weapon_icons[wid] = _make_weapon_icon(wid)
	_load_anatomy()
	wound_skin_tex = _make_wound_layer(Color(0.36, 0.05, 0.04), Color(0.20, 0.03, 0.03))
	wound_bone_tex = _make_wound_layer(Color(0.72, 0.62, 0.50), Color(0.86, 0.80, 0.68))
	wound_organ_tex = _make_wound_layer(Color(0.30, 0.04, 0.05), Color(0.62, 0.14, 0.16))
	for i in 6:
		blood_textures.append(_make_pool(1000 + i * 77, 96 + (i % 3) * 24, 44 + (i % 2) * 12))
	for i in 3:
		blood_streak_tex.append(_make_blood_streak(2000 + i * 31, 160, 48))
	for i in 3:
		blood_wall_tex.append(_make_wall_drip(3000 + i * 53, 32, 96))
	world = Node2D.new()
	world.set_script(load("res://scripts/world.gd"))
	add_child(world)

	blood_root = Node2D.new()
	blood_root.z_index = -4
	add_child(blood_root)
	zombies_root = Node2D.new()
	add_child(zombies_root)
	var backend := ""
	if RUST_HORDE and ClassDB.class_exists("HordeRenderer"):
		horde = ClassDB.instantiate("HordeRenderer")
		backend = "rust"
	else:
		horde = preload("res://scripts/horde_gd.gd").new()
		backend = "gdscript"
	horde.name = "Horde"
	add_child(horde)
	horde.configure(HORDE_CAP)
	horde.set_ground(GROUND_Y)
	horde.set_cull_rect(Rect2(-80.0, -240.0, float(LEVEL_W) + 160.0, 900.0))
	var boxes := PackedFloat32Array()
	for o in world.obstacles:
		boxes.append(o.position.x)
		boxes.append(o.position.y)
		boxes.append(o.size.x)
		boxes.append(o.size.y)
	horde.set_obstacles(boxes)
	print("HORDE_READY backend=", backend, " cap=", HORDE_CAP, " obstacles=", world.obstacles.size())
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
	hud.sound_btn.pressed.connect(toggle_mute)

	menu = CanvasLayer.new()
	menu.set_script(load("res://scripts/menu.gd"))
	add_child(menu)
	if VOXEL_MODE:
		voxel_view = preload("res://scripts/voxel_view.gd").new()
		voxel_view.name = "VoxelView"
		add_child(voxel_view)
		voxel_view.setup(self)
		# the 2D gameplay keeps running, only the presentation moved to 3D
		world.visible = false
		blood_root.visible = false
		# fx_root stays visible on purpose: tracers, muzzle smoke, impact sparks,
		# gibs and blood particles are drawn at z=0, exactly where the 3D bodies are

		zombies_root.visible = false
		player.visible = false
		if horde != null and horde.has_method("set_rendering"):
			horde.set_rendering(false)
		print("VOXEL_MODE_READY")
	await get_tree().process_frame
	hud.prev_btn.pressed.connect(func() -> void:
		btn_prev += 1
		cycle_weapon(-1))
	hud.next_btn.pressed.connect(func() -> void:
		btn_next += 1
		cycle_weapon(1))
	menu.start_pressed.connect(start_game)
	menu.resume_pressed.connect(func() -> void: set_paused(false))
	menu.sound_toggled.connect(func() -> void:
		toggle_mute()
		menu.set_sound(not audio.muted))
	menu.restart_pressed.connect(start_game)
	menu.show_menu()

	for w in WEAPONS:
		mags[w.id] = w.mag
	if not rocket_unlocked:
		audio.play("pickup")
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


func _make_hitmark_tex() -> Texture2D:
	# a hollow cross with a bright core: reads as feedback, not as debris
	var n := 13
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var mid := (n - 1) / 2
	for i in n:
		var t: float = absf(float(i) - mid) / mid
		var a: float = clampf(1.0 - t * 1.3, 0.0, 1.0)
		img.set_pixel(i, mid, Color(1, 1, 1, a))
		img.set_pixel(mid, i, Color(1, 1, 1, a))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			img.set_pixel(mid + dx, mid + dy, Color(1, 1, 1, 1))
	return ImageTexture.create_from_image(img)


func _make_drop_tex() -> Texture2D:
	# hard-edged droplet: a soft blob at 2 px reads as fog, this reads as liquid
	var n := 9
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			var dx: float = (float(x) - (n - 1) * 0.5) / 3.0
			var dy: float = (float(y) - (n - 1) * 0.5) / 3.2
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = clampf((1.0 - d) * 4.0, 0.0, 1.0)
			if a > 0.02:
				img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _make_blood_trail() -> Texture2D:
	# soft capsule: narrow at the tail, rounded head, so a fast droplet reads
	# as a streak instead of a ball
	var w := 14
	var h := 5
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for x in w:
		var cx: float = (float(x) - w * 0.72) / (w * 0.32)
		for y in h:
			var cy: float = (float(y) - h * 0.5) / (h * 0.5)
			var d: float = sqrt(cx * cx + cy * cy)
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (1.0 - float(x) / float(w) * 0.55)
			img.set_pixel(x, y, Color(1, 1, 1, a))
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
	# torn stump: ragged flesh, a bone stub poking out, no concentric rings -
	# a symmetric ring reads as a bullseye, not as a wound
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var flesh := Color(0.36, 0.06, 0.07)
	var raw := Color(0.55, 0.13, 0.12)
	var bone := Color(0.88, 0.83, 0.7)
	for y in 32:
		for x in 32:
			var dx: float = float(x) - 15.5
			var dy: float = float(y) - 15.5
			var a: float = atan2(dy, dx)
			var r: float = sqrt(dx * dx + dy * dy)
			var edge: float = 13.2 * (0.86 + 0.12 * sin(a * 3.0 + 1.1) + 0.08 * sin(a * 7.0 - 0.4))
			if r > edge:
				continue
			var col := flesh
			# raw, brighter tissue on the upper lip of the tear
			if dy < -1.5 and r > edge * 0.62:
				col = raw
			# bone shard: an off-centre wedge, not a dot in the middle
			var bx: float = dx - 2.2
			var by: float = dy + 1.0
			if bx > -3.2 and bx < 5.2 and absf(by + bx * 0.28) < 2.1:
				col = bone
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


func _make_pool(seed_v: int, w: int, h: int) -> Texture2D:
	# a pool is a cluster of overlapping ellipses: dark under-rim, blood body,
	# darker inner patches and one wet highlight — the canvas look, baked once
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cells: Array[Vector3] = []
	var n: int = rng.randi_range(4, 6)
	for i in n:
		cells.append(Vector3(
			rng.randf_range(0.28, 0.72) * w,
			rng.randf_range(0.38, 0.62) * h,
			rng.randf_range(0.16, 0.3) * w))
	var flats: Array[Vector3] = []
	for i in 2:
		flats.append(Vector3(rng.randf_range(0.3, 0.7) * w, rng.randf_range(0.4, 0.6) * h, rng.randf_range(0.1, 0.2) * w))
	var hi := Vector3(rng.randf_range(0.32, 0.5) * w, rng.randf_range(0.34, 0.46) * h, rng.randf_range(0.06, 0.11) * w)
	var dark := Color(0.16, 0.02, 0.03)
	var body := Color(0.45, 0.03, 0.05)
	var wet := Color(0.62, 0.12, 0.14)
	for y in h:
		for x in w:
			var f := -1.0
			for c in cells:
				var dx: float = (float(x) - c.x) / c.z
				var dy: float = (float(y) - c.y) / (c.z * 0.52)
				f = maxf(f, 1.0 - sqrt(dx * dx + dy * dy))
			for c in flats:
				var dx2: float = (float(x) - c.x) / c.z
				var dy2: float = (float(y) - c.y) / (c.z * 0.45)
				f = maxf(f, 1.0 - sqrt(dx2 * dx2 + dy2 * dy2))
			if f <= 0.0:
				continue
			var a: float = clampf(f / 0.09, 0.0, 1.0)
			var col := body
			if f < 0.16:
				col = dark
			else:
				for c in flats:
					var dx3: float = (float(x) - (c.x + c.z * 0.15)) / (c.z * 0.55)
					var dy3: float = (float(y) - (c.y + c.z * 0.2)) / (c.z * 0.3)
					if dx3 * dx3 + dy3 * dy3 < 1.0:
						col = dark.lerp(body, 0.35)
				var hx: float = (float(x) - hi.x) / hi.z
				var hy: float = (float(y) - hi.y) / (hi.z * 0.45)
				if hx * hx + hy * hy < 1.0:
					col = wet
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a * 0.94))
	return ImageTexture.create_from_image(img)


func _make_blood_streak(seed_v: int, w: int, h: int) -> Texture2D:
	# directional fan of specks flying to the right; flip_h mirrors it
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var body := Color(0.42, 0.03, 0.05)
	for i in 9:
		var cx: float = w * rng.randf_range(0.3, 0.92)
		var cy: float = h * rng.randf_range(0.42, 0.58)
		var rx: float = w * rng.randf_range(0.012, 0.05)
		var ry: float = h * rng.randf_range(0.06, 0.22)
		for y in h:
			for x in w:
				var dx: float = (float(x) - cx) / rx
				var dy: float = (float(y) - cy) / ry
				if dx * dx + dy * dy <= 1.0:
					var a: float = clampf((1.0 - sqrt(dx * dx + dy * dy)) / 0.35, 0.0, 1.0)
					img.set_pixel(x, y, Color(body.r, body.g, body.b, a * 0.9))
	return ImageTexture.create_from_image(img)


func _make_weapon_icon(wid: String) -> Texture2D:
	# small silhouettes for the HUD pill: metal body, darker grip, accent highlight
	var w := 30
	var h := 14
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var metal := Color(0.62, 0.66, 0.72)
	var dark := Color(0.24, 0.27, 0.32)
	var wood := Color(0.45, 0.32, 0.22)
	var accent := Color(0.85, 0.72, 0.35)
	var put := func(x: int, y: int, c: Color) -> void:
		if x >= 0 and y >= 0 and x < w and y < h:
			img.set_pixel(x, y, c)
	match wid:
		"pistol":
			for x in range(9, 24):
				for y in range(4, 8):
					put.call(x, y, metal)
			for x in range(7, 12):
				for y in range(7, 13):
					put.call(x, y, dark)
			put.call(22, 5, accent)
		"shotgun":
			for x in range(4, 27):
				for y in range(4, 7):
					put.call(x, y, metal)
			for x in range(4, 27):
				put.call(x, 7, dark)
			for x in range(2, 9):
				for y in range(7, 13):
					put.call(x, y, wood)
			put.call(26, 5, accent)
		"rifle":
			for x in range(8, 24):
				for y in range(3, 7):
					put.call(x, y, dark)
			for x in range(22, 27):
				for y in range(4, 6):
					put.call(x, y, metal)
			for x in range(11, 15):
				for y in range(7, 13):
					put.call(x, y, metal)
			for x in range(4, 10):
				for y in range(4, 7):
					put.call(x, y, metal)
		"rocket":
			for x in range(3, 24):
				for y in range(5, 9):
					put.call(x, y, dark)
			for x in range(24, 27):
				put.call(x, 6, accent)
				put.call(x, 7, accent)
			for x in range(3, 7):
				put.call(x, 4, metal)
				put.call(x, 9, metal)
		"chainsaw":
			for x in range(2, 12):
				for y in range(4, 10):
					put.call(x, y, Color(0.8, 0.45, 0.15))
			for x in range(12, 28):
				for y in range(5, 9):
					put.call(x, y, metal)
			for x in range(12, 28, 3):
				put.call(x, 4, dark)
				put.call(x, 9, dark)
			put.call(4, 11, dark)
		"flamethrower":
			for x in range(6, 20):
				for y in range(4, 9):
					put.call(x, y, dark)
			for x in range(20, 26):
				for y in range(5, 8):
					put.call(x, y, metal)
			for x in range(2, 7):
				for y in range(2, 11):
					put.call(x, y, Color(0.55, 0.2, 0.15))
			put.call(25, 6, accent)
	return ImageTexture.create_from_image(img)


func _make_wound_drip() -> Texture2D:
	# thin run of blood with a fat drop at the bottom, 10 x 28
	var img := Image.create(10, 28, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var body := Color(0.46, 0.03, 0.05)
	for y in 22:
		var w: float = 1.0 + 0.6 * sin(float(y) * 0.5)
		for x in 10:
			if absf(float(x) - 4.5) <= w:
				img.set_pixel(x, y, Color(body.r, body.g, body.b, 0.95))
	for y in range(20, 28):
		for x in 10:
			var d: float = sqrt(pow(float(x) - 4.5, 2.0) + pow(float(y) - 23.5, 2.0))
			if d <= 3.0:
				img.set_pixel(x, y, Color(body.r * 0.9, body.g, body.b, 0.95))
	return ImageTexture.create_from_image(img)


func _make_wall_drip(seed_v: int, w: int, h: int) -> Texture2D:
	# a thrown splat on a wall face: round head, tapered runs, fat drops at the tips
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var body := Color(0.44, 0.03, 0.05)
	var dark := Color(0.14, 0.015, 0.03)
	var wet := Color(0.66, 0.14, 0.15)
	# splat head near the top
	var hx: float = w * rng.randf_range(0.42, 0.58)
	var hy: float = h * rng.randf_range(0.1, 0.2)
	var hr: float = w * rng.randf_range(0.3, 0.42)
	for y in h:
		for x in w:
			var dx: float = (float(x) - hx) / hr
			var dy: float = (float(y) - hy) / (hr * 0.85)
			var d: float = sqrt(dx * dx + dy * dy)
			if d <= 1.0:
				var col := body
				if d > 0.78:
					col = dark
				elif d < 0.34:
					col = wet
				img.set_pixel(x, y, Color(col.r, col.g, col.b, clampf((1.0 - d) / 0.18, 0.0, 1.0) * 0.95))
	# runs down from the head
	for i in rng.randi_range(2, 3):
		var cx: float = hx + rng.randf_range(-0.28, 0.28) * w
		var top: float = hy + hr * 0.3
		var bot: float = h * rng.randf_range(0.72, 0.98)
		var width: float = w * rng.randf_range(0.07, 0.13)
		var wob_amp: float = w * rng.randf_range(0.02, 0.05)
		var wob_freq: float = rng.randf_range(0.08, 0.2)
		var wob_phase: float = rng.randf_range(0.0, 6.28)
		for y in h:
			var t: float = (float(y) - top) / maxf(1.0, bot - top)
			if t < 0.0 or t > 1.0:
				continue
			# runs wander a little, they are not vertical bars
			var row_cx: float = cx + sin(float(y) * wob_freq + wob_phase) * wob_amp
			var reach: float = width * (1.0 - t * 0.55)
			if y > int(bot) - 4:
				reach = width * 1.5
			for x in w:
				var dx2: float = (float(x) - row_cx) / reach
				if absf(dx2) <= 1.0:
					var col2 := body if absf(dx2) < 0.6 else dark
					var a2: float = clampf((1.0 - absf(dx2)) / 0.35, 0.0, 1.0) * 0.95
					img.set_pixel(x, y, Color(col2.r, col2.g, col2.b, a2))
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
	if horde != null:
		horde.clear()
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
	audio.play("death")
	if state == "dead":
		return
	state = "dead"
	chainsaw_active = false
	menu.show_over(wave, kills)


func toggle_mute() -> void:
	audio.set_muted(not audio.muted)
	if hud != null and hud.sound_btn != null:
		hud.sound_btn.text = "SND" if not audio.muted else "OFF"
		hud.sound_btn.add_theme_color_override("font_color",
			Color(0.80, 0.82, 0.86) if not audio.muted else Color(0.45, 0.45, 0.5))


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
	# The GDScript path carried one node per zombie and topped out at 70; the Rust
	# horde holds hundreds, so waves scale with it instead of against it.
	# the horde backend was stress-tested at 4x; for play the ramp is: 9 bodies in
	# wave 1, 12 in wave 2, then 2x and 3x so the pistol has a chance to start
	var per_wave: int = 1
	if horde != null:
		per_wave = 1 if wave <= 2 else (2 if wave <= 6 else 3)
	wave_total = (6 + wave * 3) * per_wave
	spawn_queue = wave_total
	spawn_delay = 0.0
	wave_active = true
	grenades = mini(6, grenades + 1)
	audio.play("wave")
	if wire_charges <= 0 and wire_ready_wave > 0 and wave >= wire_ready_wave:
		wire_charges = 1
		wire_ready_wave = 0
	if wave == 5:
		rocket_unlocked = true
		hud.show_banner("WAVE 5\nROCKET LAUNCHER IN INVENTORY", 2800.0)
	else:
		hud.show_banner("WAVE %d" % wave, 1600.0)


func spawn_zombie() -> void:
	if horde != null:
		if horde.count() >= HORDE_CAP:
			return
		var rx: float = clampf(player.position.x - (400.0 + randf() * 170.0), 48.0, LEVEL_W - 48.0)
		var vi := 0
		var roll := randf()
		if roll < 0.16:
			vi = 2
		elif roll < 0.30:
			vi = 3
		elif roll < 0.50:
			vi = 1
		horde.spawn_at(Vector2(rx, GROUND_Y - 20.0), vi)
		return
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
	hitstop = maxf(hitstop, 55.0)
	shake = maxf(shake, 3.0)
	z.become_corpse()
	spawn_money(z.position)
	if not corpses.has(z):
		corpses.append(z)
	blood_burst(z.position + Vector2(0, -8), 0.4)


# ---------------------------------------------------------------- damage fx

func _blood_tile(tx: int, ty: int) -> Dictionary:
	var key: String = str(tx) + "," + str(ty)
	if blood_tiles.has(key):
		return blood_tiles[key]
	var img := Image.create(BLOOD_TILE, BLOOD_TILE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var tex := ImageTexture.create_from_image(img)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.centered = false
	sp.position = Vector2(tx * BLOOD_TILE, ty * BLOOD_TILE)
	sp.z_index = blood_z
	blood_root.add_child(sp)
	var t := {img = img, tex = tex, node = sp}
	blood_tiles[key] = t
	return t


func add_decal(x: float, y: float, r: float, dir: float = 0.0) -> bool:
	# Blood only lies on a real surface; stains asked for high in the air are refused.
	if y < GROUND_Y - 120.0 and not _on_obstacle_top(x, y):
		return false
	for o in world.obstacles:
		if y < o.position.y + 2.0 or y > o.position.y + o.size.y:
			continue
		var left: float = o.position.x
		var right: float = o.position.x + o.size.x
		if absf(x - left) < 9.0:
			add_wall_decal(o, -1, y, maxf(2.5, r * 0.65))
			return true
		if absf(x - right) < 9.0:
			add_wall_decal(o, 1, y, maxf(2.5, r * 0.65))
			return true
		if x > left and x < right and y > o.position.y + 5.0 and y < o.position.y + o.size.y - 3.0:
			return false
	# pool = a handful of overlapping ellipses; the tile image is the union, so
	# stains merge into one body instead of stacking rims on top of each other
	var blobs: Array = []
	var n: int = randi_range(4, 7)
	var flat: float = 0.42 if r >= 8.0 else 0.3
	for i in n:
		var rx: float = r * randf_range(0.46, 1.08)
		blobs.append(Vector4(randf_range(-0.75, 0.75) * r, randf_range(-0.28, 0.28) * r, rx, maxf(1.2, rx * flat * randf_range(0.65, 1.35))))
	if r >= 6.0 and randf() < 0.8:
		var sgn: float = dir if absf(dir) > 0.1 else (1.0 if randf() < 0.5 else -1.0)
		for i in randi_range(3, 6):
			var dist: float = r * randf_range(1.05, 1.95)
			var ang: float = (0.0 if sgn > 0.0 else PI) + randf_range(-0.45, 0.45)
			blobs.append(Vector4(cos(ang) * dist, sin(ang) * dist * 0.45, maxf(0.7, r * 0.08), maxf(0.5, r * 0.05)))
	var dark := Color(0.17, 0.015, 0.03)
	var body := Color(0.46, 0.03, 0.055)
	var wet := Color(0.63, 0.12, 0.13)
	# pass 1: fill the union body (no rims yet, so overlaps blend cleanly)
	for b in blobs:
		var bx: float = x + b.x
		var by: float = y + b.y
		var tx0: int = int(floor((bx - b.z - 2.0) / BLOOD_TILE))
		var tx1: int = int(floor((bx + b.z + 2.0) / BLOOD_TILE))
		var ty0: int = int(floor((by - b.w - 2.0) / BLOOD_TILE))
		var ty1: int = int(floor((by + b.w + 2.0) / BLOOD_TILE))
		for ty in range(ty0, ty1 + 1):
			for tx in range(tx0, tx1 + 1):
				var tile := _blood_tile(tx, ty)
				var img: Image = tile.img
				var ox: float = float(tx * BLOOD_TILE)
				var oy: float = float(ty * BLOOD_TILE)
				var touched := false
				for py in range(maxi(0, int(by - b.w - oy - 1)), mini(BLOOD_TILE, int(by + b.w - oy + 2))):
					for px in range(maxi(0, int(bx - b.z - ox - 1)), mini(BLOOD_TILE, int(bx + b.z - ox + 2))):
						var dx: float = (ox + float(px) - bx) / b.z
						var dy: float = (oy + float(py) - by) / b.w
						var d: float = sqrt(dx * dx + dy * dy)
						if d > 1.0:
							continue
						var existing: Color = img.get_pixel(px, py)
						# a soft 2 px edge keeps the silhouette round, the union has
						# exactly one rim because pass 2 only inks the outside
						var a: float = clampf((1.0 - d) / 0.14, 0.0, 1.0)
						var shade: float = 1.0 + 0.1 * sin(float(px) * 0.7 + float(py) * 1.3)
						var col := Color(body.r * shade, body.g, body.b * shade)
						if existing.a > 0.2:
							col = existing.lerp(col, 0.55)
							a = maxf(existing.a, a)
						img.set_pixel(px, py, Color(col.r, col.g, col.b, a))
						touched = true
				if touched:
					tile.tex.update(img)
	# pass 2: ink the dark rim only where the union actually ends
	for b in blobs:
		var bx2: float = x + b.x
		var by2: float = y + b.y
		var tx0b: int = int(floor((bx2 - b.z - 2.0) / BLOOD_TILE))
		var tx1b: int = int(floor((bx2 + b.z + 2.0) / BLOOD_TILE))
		var ty0b: int = int(floor((by2 - b.w - 2.0) / BLOOD_TILE))
		var ty1b: int = int(floor((by2 + b.w + 2.0) / BLOOD_TILE))
		for ty in range(ty0b, ty1b + 1):
			for tx in range(tx0b, tx1b + 1):
				var tile := _blood_tile(tx, ty)
				var img: Image = tile.img
				var ox: float = float(tx * BLOOD_TILE)
				var oy: float = float(ty * BLOOD_TILE)
				var touched := false
				for py in range(maxi(0, int(by2 - b.w - oy - 1)), mini(BLOOD_TILE, int(by2 + b.w - oy + 2))):
					for px in range(maxi(0, int(bx2 - b.z - ox - 1)), mini(BLOOD_TILE, int(bx2 + b.z - ox + 2))):
						var dx: float = (ox + float(px) - bx2) / b.z
						var dy: float = (oy + float(py) - by2) / b.w
						var d: float = sqrt(dx * dx + dy * dy)
						if d <= 0.68 or d > 1.02:
							continue
						var qx: int = px + int(round(dx * 3.0))
						var qy: int = py + int(round(dy * 3.0))
						if qx < 0 or qy < 0 or qx >= BLOOD_TILE or qy >= BLOOD_TILE:
							continue
						if img.get_pixel(qx, qy).a > 0.14:
							continue
						var a2: float = clampf((1.0 - (d - 0.68) / 0.34) * 0.55 + 0.35, 0.0, 0.9)
						img.set_pixel(px, py, Color(dark.r, dark.g, dark.b, a2))
						touched = true
				if touched:
					tile.tex.update(img)
	blood_stains += 1
	# cap the number of live tiles so a long run cannot grow without bound
	if blood_tiles.size() > 240:
		var oldest: String = str(blood_tiles.keys()[0])
		var dead: Dictionary = blood_tiles[oldest]
		if is_instance_valid(dead.node):
			dead.node.queue_free()
		blood_tiles.erase(oldest)
	return true


func _on_obstacle_top(x: float, y: float) -> bool:
	for o in world.obstacles:
		if absf(y - o.position.y) <= 6.0 and x >= o.position.x - 2.0 and x <= o.position.x + o.size.x + 2.0:
			return true
	return false


func add_wall_decal(o: Rect2, side: int, y: float, r: float) -> void:
	var sp := Sprite2D.new()
	sp.texture = blood_wall_tex[randi() % blood_wall_tex.size()]
	var face_x: float = o.position.x if side < 0 else o.position.x + o.size.x
	var sx: float = clampf(r / 15.0, 0.3, 1.5)
	var sy: float = clampf(r / 20.0, 0.35, 1.7)
	# the splat belongs on the face, not hanging off it: pull it inward by half a width
	sp.position = Vector2(face_x - float(side) * (sp.texture.get_width() * sx * 0.5 - 2.0), y)
	sp.flip_h = side > 0
	sp.rotation = randf_range(-0.05, 0.05)
	sp.scale = Vector2(sx, sy)
	sp.modulate = Color(0.85 + randf() * 0.2, 0.85, 0.9, 0.92)
	sp.z_index = -3
	blood_root.add_child(sp)
	wall_decals.append(sp)
	blood_stains += 1
	if wall_decals.size() > WALL_DECAL_CAP:
		var old: Node = wall_decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


const BLOOD_TONES := [Color(0.46, 0.02, 0.03), Color(0.62, 0.03, 0.05), Color(0.78, 0.06, 0.08), Color(0.9, 0.12, 0.13)]


func _blood_tone() -> Color:
	return BLOOD_TONES[randi() % BLOOD_TONES.size()]


func blood_droplet(pos: Vector2, vx: float, vy: float, size: float, life: float, trail: bool = false) -> Dictionary:
	var p := _particle(pos, _blood_tone(), size, life)
	p["node"].texture = blood_trail_tex if trail else blood_drop_tex
	p["vx"] = vx
	p["vy"] = vy
	p["gravity"] = 0.5
	p["drag"] = 0.04
	p["splash"] = true
	if trail:
		p["align_vel"] = true
		p["node"].rotation = Vector2(vx, vy).angle()
	return p


func blood_jet(pos: Vector2, dirx: float, diry: float, power: float = 1.0) -> void:
	# arterial spurt: fast droplets that arc out of a stump and land as puddles
	blood_jets += 1
	var n: int = int(7.0 * power)
	for i in n:
		var sp: float = randf_range(2.4, 6.4) * power
		blood_droplet(pos, dirx * sp + randf_range(-0.7, 0.7), diry * sp + randf_range(-2.0, 0.2),
			randf_range(1.5, 3.2), randf_range(0.8, 1.6), i % 3 == 0)
	for i in 3:
		var mist := _particle(pos, Color(0.55, 0.03, 0.05, 0.16), randf_range(1.0, 1.8), randf_range(0.10, 0.18))
		mist["node"].texture = blood_soft_tex
		mist["vx"] = dirx * randf_range(2.5, 5.0) + randf_range(-0.6, 0.6)
		mist["vy"] = randf_range(-2.2, -0.4)
		mist["gravity"] = -0.02
	if randf() < 0.85:
		add_decal(pos.x + dirx * randf_range(18, 70), GROUND_Y, 3.2 + randf() * 4.0, dirx)


func blood_spray(pos: Vector2, dir: float, amount: float) -> void:
	# directional cone: fast core, slowed tail, a couple of stretched streaks
	var n: int = maxi(2, int(round(7.0 * amount)))
	for i in n:
		var sp: float = randf_range(2.0, 7.5) * maxf(0.6, amount)
		var spread: float = randf_range(-0.55, 0.55)
		blood_droplet(pos + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5)),
			dir * sp + spread, randf_range(-5.0, -0.4) + spread * 0.8,
			randf_range(1.2, 2.8), randf_range(0.34, 0.7), i < 3)
	for i in 2:
		var mist := _particle(pos, Color(0.6, 0.04, 0.05, 0.15), randf_range(0.9, 1.6), randf_range(0.09, 0.16))
		mist["node"].texture = blood_soft_tex
		mist["vx"] = dir * randf_range(2.4, 5.5)
		mist["vy"] = randf_range(-1.6, -0.2)
		mist["gravity"] = -0.03
	if randf() < 0.45:
		add_decal(pos.x + randf_range(-12, 12) + dir * randf_range(4, 26), GROUND_Y, 4.0 + randf() * 5.0, dir)


func blood_burst(pos: Vector2, dir: float, density: float = 1.0) -> void:
	# density < 1 keeps a hit readable: full bursts cover the body in a red cloud
	for i in int(24.0 * density):
		var sp: float = randf_range(1.8, 7.0)
		var up: float = randf_range(-7.0, -0.8)
		blood_droplet(pos, dir * sp + randf_range(-2.6, 2.6), up,
			randf_range(1.5, 3.4), randf_range(0.7, 1.4), i % 4 == 0)
	for i in int(6.0 * density):
		var mist := _particle(pos, Color(0.58, 0.03, 0.04, 0.13), randf_range(0.55, 0.95) * (0.6 + 0.4 * density), randf_range(0.1, 0.16))
		mist["node"].texture = blood_soft_tex
		mist["vx"] = dir * randf_range(2.6, 6.0) + randf_range(-0.9, 0.9)
		mist["vy"] = randf_range(-2.4, -0.2)
		mist["gravity"] = -0.02
	for i in int(5.0 * density):
		add_decal(pos.x + randf_range(-26, 26), GROUND_Y, 7.0 + randf() * 11.0, dir)
	shake = maxf(shake, 3.2)


func spawn_gib(t: String, pos: Vector2, dir: float, col: Color, gw: float, gh: float, variant: String = "normal", skin_tex: Texture2D = null) -> void:
	# debris keeps the anatomy art and its outline, like the canvas limbs that
	# lie around after a sever
	var root := Node2D.new()
	root.position = pos
	root.z_index = 5
	var tex: Texture2D = skin_tex
	if tex == null and anatomy_tex.has(variant) and anatomy_tex[variant].has(t):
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
		var p := _particle(pos, col, randf_range(1.4, 2.8), randf_range(0.5, 1.1))
		p["node"].rotation = randf_range(0.0, TAU)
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


func spawn_casing(pos: Vector2, dir: float) -> void:
	var s := Sprite2D.new()
	s.texture = white_tex
	s.modulate = Color(0.85, 0.68, 0.3)
	s.scale = Vector2(1.1, 2.4)
	s.position = pos
	s.z_index = 6
	fx_root.add_child(s)
	casings.append({node = s, vx = -dir * randf_range(0.6, 1.4), vy = randf_range(-3.0, -1.6),
		rot = randf_range(-0.4, 0.4), grounded = false})
	if casings.size() > 40:
		var old: Dictionary = casings.pop_front()
		if is_instance_valid(old.node):
			old.node.queue_free()


func spawn_impact(pos: Vector2, dir: float, hard: bool = false) -> void:
	# grey dust + a couple of sparks so wall hits read as impacts
	var n: int = 6 if hard else 3
	for i in n:
		var p := _particle(pos + Vector2(randf_range(-2, 2), randf_range(-3, 3)),
			Color(0.55, 0.53, 0.5, 0.75), randf_range(1.4, 3.0), randf_range(0.25, 0.5))
		p["node"].texture = smoke_soft_tex
		p["vx"] = -dir * randf_range(0.2, 1.4) + randf_range(-0.4, 0.4)
		p["vy"] = randf_range(-2.2, -0.2)
		p["gravity"] = -0.05
		p["drag"] = 0.1
	if randf() < 0.6:
		var sp := _particle(pos, Color(1.0, 0.85, 0.45), 1.2, 0.14)
		sp["vx"] = -dir * randf_range(0.6, 2.2)
		sp["vy"] = randf_range(-1.6, 0.4)
		sp["gravity"] = 0.4


func spawn_muzzle_smoke(dir: float) -> void:
	for i in 2:
		var p := _particle(player.position + Vector2(dir * 26.0, -8.0 + randf_range(-1.5, 1.5)),
			Color(0.7, 0.68, 0.66, 0.45), randf_range(2.0, 3.4), randf_range(0.25, 0.45))
		p["node"].texture = smoke_soft_tex
		p["vx"] = dir * randf_range(1.0, 2.6)
		p["vy"] = randf_range(-1.4, -0.2)
		p["gravity"] = -0.03
		p["drag"] = 0.08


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
	s.texture = hitmark_tex
	s.modulate = Color(1, 0.92, 0.9, 0.95) if not sever else Color(1.0, 0.12, 0.12)
	s.scale = Vector2(1.6, 1.6) if sever else Vector2(1.1, 1.1)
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
	if now_ms - last_switch_ms < 120:
		return
	last_switch_ms = now_ms
	var i: int = weapon_index
	for n in WEAPONS.size():
		i = (i + step + WEAPONS.size()) % WEAPONS.size()
		if WEAPONS[i].id == "rocket" and not rocket_unlocked:
			continue
		select_weapon(i)
		# the bridge only pushes every 0.4 s; push right away so the HUD and any
		# automated probe see the new weapon immediately
		_push_state()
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
	audio.play("shot_" + str(w.id), player.position)
	mags[w.id] = int(mags[w.id]) - 1
	if int(mags[w.id]) <= 0:
		start_reload(w)
	for i in int(w.pellets):
		var a: float = player.aim_angle + (randf() - 0.5) * float(w.spread) * 2.0
		var origin: Vector2 = player.position + Vector2(0, -8) + Vector2(cos(a), sin(a)) * 22.0
		projectiles.append({
			pos = origin, vx = cos(a) * float(w.speed), vy = sin(a) * float(w.speed),
			life = float(w.life), dmg = float(w.dmg), pierce = int(w.pierce), hit = {},
			caliber = float(w.caliber), id = w.id, hits = 0, energy = float(w.dmg),
			gravity = float(w.get("gravity", 0.0)), pass_loss = float(w.get("pass_loss", 0.42)),
			falloff = w.falloff, bone_pen = float(w.bone_pen), hit_z = {},
		})
	muzzle = 7.0
	recoil = 1.0
	spawn_muzzle_smoke(cos(player.aim_angle))
	spawn_casing(player.position + Vector2(-cos(player.aim_angle) * 4.0, -10.0), -cos(player.aim_angle))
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
		audio.play("flame", player.position + Vector2(cos(player.aim_angle) * 30.0, -8.0), -4.0)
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
		audio.play("chainsaw", player.position, -2.0, 0.94 + randf() * 0.12)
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
			energy = 0.0, gravity = 0.02, hit_z = {},
		})
		audio.play("rocket", player.position, -1.0)
		shake = maxf(shake, 3.0)
		cam_kick_v.x -= cos(a) * 3.0
		cam_kick_v.y -= sin(a) * 2.0
	else:
		chainsaw_active = false


func _chainsaw_strike(w: Dictionary) -> void:
	var a: float = player.aim_angle
	var start: Vector2 = player.position + Vector2(0, -8) + Vector2(cos(a), sin(a)) * 12.0
	var end: Vector2 = player.position + Vector2(0, -8) + Vector2(cos(a), sin(a)) * 56.0
	if horde != null:
		var rust_hits := 0
		for i in 4:
			var saw_index: int = horde.damage_segment(start, end, 8.0, float(w.dmg))
			if saw_index < 0:
				break
			rust_hits += 1
			blood_burst(horde.last_hit(), 0.18)
			if voxel_view != null:
				voxel_view.hit_fx(saw_index, horde.last_hit(), 0.8)
		if rust_hits > 0:
			shake = maxf(shake, 1.1 + minf(1.2, rust_hits * 0.25))
		return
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
	if horde != null:
		var cone := player.position + Vector2(cos(player.aim_angle), sin(player.aim_angle)) * FLAME_RANGE * 0.45
		horde.ignite_near(cone, FLAME_RANGE * 0.55, 1.2)
		horde.damage_radius(cone, FLAME_RANGE * 0.35, 9.0)
		return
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


# ---------------------------------------------------------------- barbed wire

## One charge, thrown at the aim like the canvas build: it lands, becomes a
## slowing field (x0.08) for one wave and recharges every three waves.
func throw_wire() -> void:
	if state != "playing" or wire_charges <= 0:
		return
	wire_charges -= 1
	wire_ready_wave = wave + WIRE_RECHARGE_WAVES
	audio.play("wire", player.position)
	var a: float = player.aim_angle
	wire_shots.append({
		pos = player.position + Vector2(cos(a) * 18.0, -10.0 + sin(a) * 18.0),
		vx = cos(a) * 6.0,
		vy = sin(a) * 6.0 - 6.0,
		life = 90.0,
	})


func deploy_wire(x: float) -> void:
	var w: float = WIRE_WIDTH
	var fx: float = clampf(x, w * 0.5 + 4.0, LEVEL_W - w * 0.5 - 4.0)
	var node := Node2D.new()
	node.set_script(load("res://scripts/wire.gd"))
	node.position = Vector2(fx, GROUND_Y)
	node.set("w", w)
	add_child(node)
	node.queue_redraw()
	wire_fields.append({node = node, x = fx, w = w, expires = wave + 1})
	audio.play("wire", Vector2(fx, GROUND_Y), -2.0, 0.88)
	for i in 6:
		var pt := _particle(Vector2(fx + randf_range(-w * 0.4, w * 0.4), GROUND_Y - 4.0), Color(0.55, 0.52, 0.5), 2.0, 0.4)
		pt["vx"] = randf_range(-0.6, 0.6)
		pt["vy"] = randf_range(-1.6, -0.4)


func _update_wire(delta: float) -> void:
	var alive: Array = []
	for sh in wire_shots:
		sh.life = float(sh.life) - delta * 60.0
		sh.vy = float(sh.vy) + 0.55 * delta * 60.0
		sh.pos = Vector2(float(sh.pos.x) + float(sh.vx) * delta * 60.0, float(sh.pos.y) + float(sh.vy) * delta * 60.0)
		if float(sh.pos.y) >= GROUND_Y or float(sh.life) <= 0.0:
			deploy_wire(float(sh.pos.x))
		else:
			alive.append(sh)
	wire_shots = alive
	var keep: Array = []
	for f in wire_fields:
		if wave > int(f.expires):
			if is_instance_valid(f.node):
				f.node.queue_free()
			continue
		keep.append(f)
		for z in zombies:
			if is_instance_valid(z) and not z.dead and absf(z.position.x - float(f.x)) < float(f.w) * 0.5 + 8.0:
				z.wire_slow = 0.16
	wire_fields = keep


func throw_grenade() -> void:
	if grenades <= 0 or state != "playing":
		return
	grenades -= 1
	audio.play("throw", player.position)
	var a: float = player.aim_angle - 0.35
	projectiles.append({
		pos = player.position + Vector2(0, -12), vx = cos(a) * 7.0, vy = sin(a) * 7.0 - 2.0,
		life = 220.0, dmg = 0.0, pierce = 0, hit = {}, grenade = true, caliber = 0.0, id = "grenade",
		energy = 0.0, gravity = 0.35, hit_z = {},
	})


func explode(pos: Vector2, radius: float, scale: float) -> void:
	audio.play("explode", pos, 2.0)
	if horde != null:
		horde.damage_radius(pos, radius, 220.0 * scale)
		_explode_fx(pos)
		return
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
	# Projectiles are swept through Godot's physics space: every substep asks the
	# direct space state for the first hit along the segment, so fast rounds cannot
	# tunnel and the hit shape is the real, rotated limb box.
	if horde != null:
		_update_projectiles_rust(delta)
		return
	var space := get_world_2d().direct_space_state
	var alive: Array = []
	for p in projectiles:
		var dead := false
		# tracer: one stretched sprite per round, kept a body-length behind it
		if not p.has("trail") or not is_instance_valid(p.get("trail")):
			var tr := Sprite2D.new()
			# a solid bright streak reads at gameplay speed; the soft blood texture
			# turned into an invisible smudge against the dark backdrop
			tr.texture = white_tex
			tr.modulate = Color(1.0, 0.93, 0.55, 0.95) if not p.get("grenade", false) else Color(0.85, 0.85, 0.85, 0.5)
			tr.z_index = 6
			fx_root.add_child(tr)
			p["trail"] = tr
		var trail: Sprite2D = p.get("trail")
		if is_instance_valid(trail):
			var tv := Vector2(float(p.vx), float(p.vy))
			if tv.length() > 0.001:
				var tw: float = maxf(1.0, float(trail.texture.get_width()))
				trail.position = p.pos - tv.normalized() * 9.0
				trail.rotation = tv.angle()
				trail.scale = Vector2(clampf(tv.length() * 2.2, 18.0, 44.0) / tw, 2.2 / maxf(1.0, float(trail.texture.get_height())))
		var budget: float = delta * 60.0
		var guard := 0
		while budget > 0.0005 and not dead and guard < 10:
			guard += 1
			var grav: float = float(p.get("gravity", 0.0))
			p.vy = float(p.vy) + grav * minf(budget, 1.0)
			var v := Vector2(float(p.vx), float(p.vy))
			var seg: float = minf(v.length(), 7.0)
			if v.length() < 0.0001:
				dead = true
				break
			var to: Vector2 = p.pos + v.normalized() * seg
			var q := PhysicsRayQueryParameters2D.create(p.pos, to, 3)
			q.collide_with_areas = true
			q.collide_with_bodies = true
			q.hit_from_inside = true
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty():
				p.pos = to
				budget -= seg / maxf(v.length(), 0.001)
				continue
			var col: Object = hit.get("collider", null)
			var at: Vector2 = hit.get("position", to)
			p.pos = at
			if col != null and col.has_meta("limb"):
				var z: Node = col.get_meta("zombie")
				var lt: String = str(col.get_meta("limb"))
				var seen: Dictionary = p.get("hit_z", {})
				var zid: int = z.get_instance_id() if is_instance_valid(z) else 0
				if p.get("rocket", false):
					explode(at, 110.0, 1.25)
					dead = true
					continue
				if is_instance_valid(z) and not z.dead and z.limbs[lt].active and not seen.has(zid):
					seen[zid] = true
					p["hit_z"] = seen
					var fall: float = 1.0
					var table: Array = p.get("falloff", [1.0])
					if not table.is_empty():
						fall = float(table[mini(int(p.get("hits", 0)), table.size() - 1)])
					p["hits"] = int(p.get("hits", 0)) + 1
					var dmg: float = float(p.energy) * fall
					z.apply_damage(lt, dmg, signf(float(p.vx)), float(p.caliber), at, false,
						float(p.get("bone_pen", 1.0)))
					player_hitstop(1)
					# muscle and bone eat the round: less energy and speed behind it
					p.energy = float(p.energy) * float(p.get("pass_loss", 0.42))
					p.vx = float(p.vx) * 0.86
					p.vy = float(p.vy) * 0.86
					p.pierce = int(p.pierce) - 1
					if int(p.pierce) <= 0 or float(p.energy) < 1.5:
						dead = true
					else:
						p.pos = at + v.normalized() * 0.9
						budget -= seg / maxf(v.length(), 0.001)
					continue
				p.pos = at + v.normalized() * 0.9
				budget -= seg / maxf(v.length(), 0.001)
				continue
			# world geometry
			if not p.get("rocket", false) and not p.get("grenade", false):
				spawn_impact(at, signf(float(p.vx)))
			if p.get("rocket", false):
				explode(at, 110.0, 1.25)
			elif p.get("grenade", false):
				explode(at, 110.0, 1.11)
			dead = true
		p.life -= delta * 60.0
		if p.life <= 0.0:
			dead = true
		if not dead:
			alive.append(p)
		elif p.has("trail") and is_instance_valid(p.get("trail")):
			p["trail"].queue_free()
	projectiles = alive


## Projectiles against the Rust horde: same sweep, same energy/pierce rules, but
## the hit test is one damage_segment call instead of a physics raycast against
## per-limb collision shapes.
func _update_projectiles_rust(delta: float) -> void:
	var alive: Array = []
	for p in projectiles:
		var dead := false
		if not p.has("trail") or not is_instance_valid(p.get("trail")):
			var tr := Sprite2D.new()
			# a solid bright streak reads at gameplay speed; the soft blood texture
			# turned into an invisible smudge against the dark backdrop
			tr.texture = white_tex
			tr.modulate = Color(1.0, 0.93, 0.55, 0.95) if not p.get("grenade", false) else Color(0.85, 0.85, 0.85, 0.5)
			tr.z_index = 6
			fx_root.add_child(tr)
			p["trail"] = tr
		var trail: Sprite2D = p.get("trail")
		if is_instance_valid(trail):
			var tv := Vector2(float(p.vx), float(p.vy))
			if tv.length() > 0.001:
				var tw: float = maxf(1.0, float(trail.texture.get_width()))
				trail.position = p.pos - tv.normalized() * 9.0
				trail.rotation = tv.angle()
				trail.scale = Vector2(clampf(tv.length() * 2.2, 18.0, 44.0) / tw, 2.2 / maxf(1.0, float(trail.texture.get_height())))
		var budget: float = delta * 60.0
		var guard := 0
		while budget > 0.0005 and not dead and guard < 10:
			guard += 1
			var grav: float = float(p.get("gravity", 0.0))
			p.vy = float(p.vy) + grav * minf(budget, 1.0)
			var v := Vector2(float(p.vx), float(p.vy))
			var seg: float = minf(v.length(), 7.0)
			if v.length() < 0.0001:
				dead = true
				break
			var to: Vector2 = p.pos + v.normalized() * seg
			if _hit_wall(to):
				p.pos = to
				if not p.get("rocket", false) and not p.get("grenade", false):
					spawn_impact(to, signf(float(p.vx)))
				if p.get("rocket", false):
					explode(to, 110.0, 1.25)
				elif p.get("grenade", false):
					explode(to, 110.0, 1.11)
				dead = true
				break
			var hit_index: int = horde.damage_segment(p.pos, to, 3.0, float(p.energy))
			if hit_index >= 0:
				var at: Vector2 = horde.last_hit()
				blood_burst(at, 0.22, 0.45)
				if voxel_view != null:
					voxel_view.hit_fx(hit_index, at, 1.0)
				player_hitstop(1)
				if p.get("rocket", false):
					explode(at, 110.0, 1.25)
					dead = true
					break
				p.energy = float(p.energy) * float(p.get("pass_loss", 0.42))
				p.vx = float(p.vx) * 0.86
				p.vy = float(p.vy) * 0.86
				p.pierce = int(p.pierce) - 1
				if int(p.pierce) <= 0 or float(p.energy) < 1.5:
					dead = true
					break
				p.pos = at + v.normalized() * 0.9
				budget -= seg / maxf(v.length(), 0.001)
				continue
			p.pos = to
			budget -= seg / maxf(v.length(), 0.001)
		p.life -= delta * 60.0
		if p.life <= 0.0:
			dead = true
		if not dead:
			alive.append(p)
		elif p.has("trail") and is_instance_valid(p.get("trail")):
			p["trail"].queue_free()
	projectiles = alive


func _explode_fx(pos: Vector2) -> void:
	if voxel_view != null:
		var i := 0
		while i < 4:
			voxel_view.blood_from_2d(pos + Vector2(randf_range(-40.0, 40.0), randf_range(-20.0, 10.0)), 1.6)
			i += 1
	for i in 26:
		var p := _particle(pos, Color(1.0, 0.6 + randf() * 0.3, 0.15), randf_range(3.0, 7.0), randf_range(0.35, 0.7))
		p["vx"] = randf_range(-6, 6)
		p["vy"] = randf_range(-7, 2)
	for i in 8:
		add_decal(pos.x + randf_range(-30, 30), GROUND_Y, 9.0 + randf_range(0.0, 12.0))
	add_ground_fire(pos, 34.0, 6.0)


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
	var fall: float = 1.0
	var table: Array = p.get("falloff", [1.0])
	if not table.is_empty():
		fall = float(table[mini(int(p.get("hits", 0)), table.size() - 1)])
	p["hits"] = int(p.get("hits", 0)) + 1
	var dmg: float = float(p.dmg) * fall
	if best_t == "head":
		dmg *= HEAD_DAMAGE_MULT
	var had: bool = best_z.limbs[best_t].active
	best_z.apply_damage(best_t, dmg, signf(p.vx), float(p.caliber), p.pos, false, float(p.get("bone_pen", 1.0)))
	if had and not best_z.limbs[best_t].active:
		audio.play("sever", p.pos, -1.0)
	else:
		audio.play("hit", p.pos, -5.0, 0.9 + randf() * 0.2)
	player_hitstop(1)
	return true


func player_hitstop(_frames: int) -> void:
	hitstop = maxf(hitstop, 22.0)


# ---------------------------------------------------------------- loop

var bridge_timer := 0.0

func _process(delta: float) -> void:
	if debug_freeze:
		return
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
		delta *= 0.12
	sim_time += delta * 1000.0
	muzzle = maxf(0.0, muzzle - delta * 60.0)
	recoil = maxf(0.0, recoil - delta * 7.0)
	shake = maxf(0.0, shake - delta * 60.0 * 0.35)
	cam_kick += cam_kick_v
	cam_kick *= 0.86
	cam_kick_v *= 0.82

	update_reload(delta)
	_update_fire(delta)
	_update_wire(delta)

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
	if horde != null:
		horde.set_target(player.position)
		horde.set_avoid(player.position, 18.0)
		horde_attack_cd = maxf(0.0, horde_attack_cd - delta)
		if horde_attack_cd <= 0.0 and state == "playing":
			var attackers: int = mini(horde.enemies_near(player.position, 56.0), 6)
			if attackers > 0:
				horde_attack_cd = 0.95
				if sim_time >= player.invuln_until:
					var bite: float = (7.0 + randf() * 4.0) * float(attackers)
					player.take_damage(bite, 1.0 if randf() > 0.5 else -1.0)
		for death_pos in horde.take_kills():
			kills += 1
			hitstop = maxf(hitstop, 55.0)
			shake = maxf(shake, 3.0)
			blood_burst(death_pos + Vector2(0, -8), 0.4, 0.9)
			if voxel_view != null:
				voxel_view.pool_from_2d(death_pos)
			spawn_money(death_pos)
	for z in zombies:
		if is_instance_valid(z) and not z.dead:
			pass
	_separate_zombies()
	_separate_from_player()
	update_projectiles(delta)
	_update_camera(delta)
	if voxel_view != null:
		voxel_view.sync(delta)
	_update_hud()


func _update_waves(delta: float) -> void:
	if spawn_queue > 0:
		spawn_delay -= delta * 1000.0
		if spawn_delay <= 0.0:
			spawn_zombie()
			spawn_queue -= 1
			spawn_delay = 110.0
	var alive := 0
	if horde != null:
		alive = horde.alive_count()
		if voxel_view != null:
			alive = voxel_view.visible_bodies()
	else:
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
	if horde != null:
		return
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
	if horde != null:
		return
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
			if absf(dx) < min_d and absf(b.position.y - a.position.y) < 44.0:
				var push: float = (min_d - absf(dx)) * 0.5
				var dir: float = 1.0 if dx >= 0.0 else -1.0
				if absf(dx) < 0.6:
					# exactly stacked: without a tie-break both keep the same side
					# and the pair stays glued together forever
					dir = 1.0 if a.get_instance_id() < b.get_instance_id() else -1.0
				a.position.x -= dir * push * 0.92
				b.position.x += dir * push * 0.92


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
	# shell casings bounce once and settle
	for c in casings:
		if not is_instance_valid(c.node):
			continue
		if c.grounded:
			continue
		c.node.position.x += c.vx * delta * 60.0
		c.vy += 0.5 * delta * 60.0
		c.node.position.y += c.vy * delta * 60.0
		c.node.rotation += c.rot * delta * 60.0
		if c.node.position.y > GROUND_Y - 1.0:
			c.node.position.y = GROUND_Y - 1.0
			c.vy = -c.vy * 0.35
			c.vx *= 0.5
			c.rot *= 0.5
			if absf(c.vy) < 0.6:
				c.grounded = true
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
		var ground_y: float = GROUND_Y - 1.0
		var next_y: float = p.node.position.y + p.vy * delta * 60.0
		if next_y >= ground_y and p.get("splash", false) and p.get("gravity", 0.0) > 0.0:
			p.node.position.y = ground_y
			if randf() < 0.55:
				add_decal(p.node.position.x, GROUND_Y, clampf(p.size * 1.7, 2.0, 6.0), signf(p.vx))
			p.life = minf(p.life, 0.06)
		else:
			p.node.position.y = minf(next_y, ground_y)
		if p.vy < 0.0:
			p.vy += p.get("gravity", 0.35) * delta * 60.0
		var drag: float = p.get("drag", 0.0)
		if drag > 0.0:
			p.vx *= 1.0 - clampf(drag * delta * 60.0, 0.0, 0.5)
		var k: float = clampf(p.life / p.max_life, 0.0, 1.0)
		if p.get("align_vel", false):
			var v := Vector2(p.vx, p.vy)
			p.node.rotation = v.angle()
			p.node.scale = Vector2(clampf(p.size * (1.0 + v.length() * 0.12), 1.0, 4.2), p.size * 0.6) * (0.5 + k * 0.7)
		else:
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
	if horde != null:
		alive = horde.alive_count()
	else:
		for z in zombies:
			if is_instance_valid(z) and not z.dead:
				alive += 1
	hud.alive_text.text = str(alive)
	hud.kills_text.text = str(kills)
	hud.weapon_text.text = w.name
	var name_len: int = str(w.name).length()
	hud.weapon_text.add_theme_font_size_override("font_size", 14 if name_len <= 7 else (12 if name_len <= 9 else 10))
	if hud.weapon_icon != null and weapon_icons.has(w.id):
		hud.weapon_icon.texture = weapon_icons[w.id]
	if int(w.mag) > 0:
		hud.ammo_text.text = "%d/%d" % [int(mags[w.id]), int(w.mag)]
	else:
		hud.ammo_text.text = "--"
	if w.id == "flamethrower":
		hud.ammo_text.text = "%d" % int(mags[w.id])
	hud.grenade_text.text = "x%d" % grenades
	hud.set_wire(wire_charges)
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
			KEY_B:
				throw_wire()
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
	if horde != null:
		alive = horde.alive_count()
		if voxel_view != null:
			alive = voxel_view.visible_bodies()
	var data := {
		"state": state, "wave": wave, "waveTotal": wave_total, "kills": kills,
		"hp": round(player.hp * 10.0) / 10.0, "zombies": alive,
		"fps": Engine.get_frames_per_second(), "weapon": current_weapon().name,
		"ammo": int(mags.get(current_weapon().id, 0)), "grenades": grenades,
		"engine": "godot", "version": "0.3.3",
		"gibs": gibs.size(), "decals": decals.size(), "corpses": corpses.size(),
		"projectiles": projectiles.size(), "particles": particles.size(),
		"target": _nearest_target_viewport(),
		"wounds": _count_wounds(),
		"fire": {"burning": _count_burning(), "ground": ground_fires.size(), "embers": 0,
			"char": _max_char(), "mod": _skin_modulate_sample(),
			"wall": wall_decals.size(), "jets": blood_jets, "stains": blood_stains},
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
	for k in blood_tiles.keys():
		var t: Dictionary = blood_tiles[k]
		if is_instance_valid(t.node):
			t.node.queue_free()
	blood_tiles.clear()
	for pr in projectiles:
		if pr.has("trail") and is_instance_valid(pr.get("trail")):
			pr["trail"].queue_free()
	projectiles.clear()
	for c in casings:
		if is_instance_valid(c.node):
			c.node.queue_free()
	casings.clear()


func _run_scenario(name: String) -> void:
	seed(1337)
	_clear_world()
	player.position = Vector2(480.0, GROUND_Y - player.h * 0.5)
	player.hp = player.max_hp
	spawn_queue = 0
	wave = 1
	kills = 0
	match name:
		"one_zombie", "gore_layers", "fire_flame", "blast_rocket", "horde_10", "touch_demo", "blood_demo", "stumps":
			var count: int = {"horde_10": 10, "touch_demo": 3, "blood_demo": 5, "stumps": 3, "gore_layers": 3}.get(name, 1)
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
			if name == "gore_layers":
				# left: skin torn; middle: bone exposed; right: bone gone, organ showing
				var gi := 0
				for z4 in zombies:
					var edge: Vector2 = Vector2(-10.0, 2.0) if gi == 0 else (Vector2(2.0, -4.0) if gi == 1 else Vector2(8.0, 6.0))
					var w: Dictionary = z4._wound_at("torso", z4.limb_pos("torso") + edge, 5.6)
					w.skin_hp = 0.0
					if gi >= 1:
						w.bone_hp = 0.0
					if gi >= 2:
						var hw: Dictionary = z4._wound_at("head", z4.limb_pos("head") + Vector2(0.0, -7.0), 4.6)
						hw.skin_hp = 0.0
						hw.bone_hp = 0.0
						var aw: Dictionary = z4._wound_at("armR", z4.limb_pos("armR"), 3.4)
						aw.skin_hp = 0.0
					z4._refresh_render()
					gi += 1
			if name == "stumps":
				var si := 0
				for z3 in zombies:
					if si == 0:
						z3.sever("armL", -1.0)
						z3.sever("legR", 1.0)
					elif si == 1:
						z3.sever("head", -1.0)
					else:
						z3.sever("armR", 1.0)
					si += 1
			if name == "blood_demo":
				# 5 bodies: pools, severed stumps, arterial jets, wall splatter
				var idx := 0
				for z2 in zombies:
					if idx == 0:
						z2.limbs["armL"].active = false
						z2.limbs["legR"].active = false
						z2.bleed = 600.0
					elif idx == 1:
						z2.limbs["head"].active = false
						z2.bleed = 400.0
					elif idx == 2:
						z2.limbs["torso"].bone_hp = 0.0
					blood_burst(z2.position + Vector2(0, -10), 1.0)
					blood_jet(z2.position + Vector2(0, -18), 1.0, -0.6, 1.4)
					add_decal(z2.position.x + randf_range(-26, 26), GROUND_Y, 8.0 + randf() * 10.0, -1.0)
					idx += 1
				for o in world.obstacles:
					if o.size.y > 40.0:
						add_wall_decal(o, -1, o.position.y + o.size.y * 0.55, 10.0)
						add_wall_decal(o, 1, o.position.y + o.size.y * 0.7, 9.0)
						break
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
			var by_id := false
			for wi in WEAPONS.size():
				if str(WEAPONS[wi].id) == sarg:
					select_weapon(wi)
					by_id = true
					break
			if not by_id:
				select_weapon(int(arg))
		"dummy":
			var dz := Node2D.new()
			dz.set_script(load("res://scripts/zombie.gd"))
			dz.setup(self, player, "normal", player.position.x + 170.0)
			zombies_root.add_child(dz)
			zombies.append(dz)
			dz.frozen = true
			dz.position = Vector2(player.position.x + 170.0, GROUND_Y - dz.h * 0.5)
		"shoot":
			last_shoot = -99999.0
			shoot()
		"unfreeze":
			debug_freeze = false
		"blood_freeze":
			_clear_world()
			var bz := Node2D.new()
			bz.set_script(load("res://scripts/zombie.gd"))
			bz.setup(self, player, "normal", player.position.x + 130.0)
			bz.frozen = true
			zombies_root.add_child(bz)
			zombies.append(bz)
			bz.position.y = GROUND_Y - bz.h * 0.5
			bz._refresh_render()
			player.aim_locked = true
			player.aim_angle = (bz.limb_pos("torso") - (player.position + Vector2(0, -8))).angle()
			select_weapon(1)
			mags["shotgun"] = 8
			reload_timer = 0.0
			last_shoot = -99999.0
			shoot()
			var frames: int = int(arg) if arg > 0.0 else 10
			for i in frames:
				_process(1.0 / 60.0)
			debug_freeze = true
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
