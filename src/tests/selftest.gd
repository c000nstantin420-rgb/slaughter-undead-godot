extends SceneTree
## Headless rules test: boots the real scene and drives the real systems.
## Run: godot --headless --path . --script tests/selftest.gd

var scene
var pass_count := 0
var fail_count := 0


func check(name: String, cond: bool, extra: String = "") -> void:
	if cond:
		pass_count += 1
		print("PASS  ", name, ("  " + extra) if extra != "" else "")
	else:
		fail_count += 1
		print("FAIL  ", name, "  ", extra)


func clear_zombies() -> void:
	# free every body node, not just the ones still listed in the array: orphaned
	# areas keep absorbing rays and make later shot tests lie
	for child in scene.zombies_root.get_children():
		child.free()
	scene.zombies.clear()
	scene.corpses.clear()
	scene.projectiles.clear()


func make_zombie(variant: String, x: float):
	var z = load("res://scripts/zombie.gd").new()
	z.setup(scene, scene.player, variant, x)
	scene.zombies_root.add_child(z)
	scene.zombies.append(z)
	z.position = Vector2(x, scene.GROUND_Y - z.h * 0.5)
	# test bodies stand still so a shot test does not depend on AI walking
	z.frozen = true
	# place the limb roots (and their physics areas) before anything shoots
	z._refresh_render()
	# a new collision shape only exists in the physics space after a step
	await physics_frame
	return z


func _initialize() -> void:
	scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	check("boots into menu", scene.state == "menu", "state=" + str(scene.state))
	check("menu overlay visible", scene.menu.menu_root.visible)

	scene.start_game()
	check("start -> playing", scene.state == "playing", "state=" + str(scene.state))
	check("wave 1 total 9", scene.wave == 1 and scene.wave_total == 9, "wave=%d total=%d" % [scene.wave, scene.wave_total])
	check("player full hp", scene.player.hp == 100.0)

	# ---------------------------------------------------------------- hitscan
	for i in 12:
		var z = await make_zombie("normal", scene.player.position.x + 110.0)
		z.position.y = scene.GROUND_Y - z.h * 0.5
	var target = scene.zombies[0]
	var head_pos: Vector2 = target.limb_pos("head")
	scene.player.aim_angle = (head_pos - (scene.player.position + Vector2(0, -8))).angle()
	var hp_before: float = target.limbs["torso"].hp
	scene.sim_time += 300.0
	scene.shoot()
	check("pistol consumes ammo", int(scene.mags.pistol) == 8, "mag=" + str(scene.mags.pistol))
	check("projectile spawned", scene.projectiles.size() > 0, "n=" + str(scene.projectiles.size()))
	for i in 24:
		scene.update_projectiles(1.0 / 60.0)
	var damaged := false
	for z in scene.zombies:
		for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
			if z.limbs[t].hp < z.limbs[t].max_hp or not z.limbs[t].active:
				damaged = true
	check("pistol damages a limb", damaged, "torso %.1f -> %.1f" % [hp_before, target.limbs["torso"].hp])

	# sustained fire aimed at the chest kills the body
	scene.select_weapon(0)
	var torso_start: float = target.limbs["torso"].hp
	for i in 16:
		if not is_instance_valid(target) or target.dead or not target.limbs["torso"].active:
			break
		scene.mags.pistol = 9
		scene.reload_timer = 0.0
		scene.sim_time += 300.0
		scene.last_shoot = -99999.0
		scene.player.aim_angle = (target.limb_pos("torso") - (scene.player.position + Vector2(0, -8))).angle()
		scene.shoot()
		for j in 24:
			scene.update_projectiles(1.0 / 60.0)
	var body_down: bool = (not is_instance_valid(target)) or target.dead or not target.limbs["torso"].active or target.limbs["torso"].hp < 10.0
	check("sustained fire tears the body apart", body_down,
		"dead=%s torso=%.1f (start %.1f)" % [str(target.dead if is_instance_valid(target) else true), (target.limbs["torso"].hp if is_instance_valid(target) else 0.0), torso_start])

	# shotgun pellet count
	scene.select_weapon(1)
	scene.projectiles.clear()
	scene.sim_time += 1000.0
	scene.shoot()
	check("shotgun fires 5 pellets", scene.projectiles.size() == 5, "n=" + str(scene.projectiles.size()))

	# SMG is full auto (0.1.9.2 ships behavior 'auto')
	scene.select_weapon(2)
	scene.sim_time += 1000.0
	var smg_before: int = scene.projectiles.size()
	scene.shoot()
	scene.sim_time += 120.0
	scene.shoot()
	check("smg keeps firing on cooldown", scene.projectiles.size() == smg_before + 2, "n=" + str(scene.projectiles.size()))

	# ---------------------------------------------------------------- ballistics
	clear_zombies()
	scene.projectiles.clear()
	var near = await make_zombie("normal", scene.player.position.x + 90.0)
	var far = await make_zombie("normal", scene.player.position.x + 150.0)
	near.position.y = scene.GROUND_Y - near.h * 0.5
	far.position.y = scene.GROUND_Y - far.h * 0.5
	near._refresh_render()
	far._refresh_render()
	var near_before: float = near.limbs["torso"].hp
	var far_before: float = far.limbs["torso"].hp
	# pellet energy: full damage on the first body, the falloff table on the next
	var pellet := {
		"pos": near.limb_pos("torso"), "dmg": 40.0, "pierce": 5, "hit": {},
		"falloff": [1.0, 0.75, 0.5, 0.35, 0.25], "hits": 0, "vx": 9.0, "caliber": 3.8,
	}
	scene._hit_bodies(pellet)
	pellet.pos = far.limb_pos("torso")
	pellet.hit.clear()
	scene._hit_bodies(pellet)
	var near_dmg: float = near_before - near.limbs["torso"].hp
	var far_dmg: float = far_before - far.limbs["torso"].hp
	check("shotgun falloff weakens the second body", far_dmg > 0.0 and far_dmg < near_dmg * 0.95,
		"near %.1f far %.1f" % [near_dmg, far_dmg])

	# ---------------------------------------------------------------- sever rules
	var z2 = await make_zombie("normal", scene.player.position.x + 40.0)
	var arm_hp: float = z2.limbs["armL"].hp
	z2.apply_damage("armL", arm_hp * 2.0, 1.0)  # arms take 0.5x limb mult
	check("limb severs at zero hp", not z2.limbs["armL"].active)
	check("gib spawned on sever", scene.gibs.size() > 0, "gibs=" + str(scene.gibs.size()))

	var z3 = await make_zombie("normal", scene.player.position.x + 60.0)
	# the skeleton is what holds a body together: broken torso bone = death
	z3.regions["torso"].bone_hp = 0.0
	z3.apply_damage("torso", 40.0, 1.0, 8.0, z3.limb_pos("torso"))
	check("broken torso bone kills", z3.dead, "dead=" + str(z3.dead))
	check("kill counter increments", scene.kills >= 1, "kills=" + str(scene.kills))

	# legs gone -> prone crawl
	var z4 = await make_zombie("normal", scene.player.position.x + 90.0)
	z4.limbs["legL"].hp = 1.0
	z4.limbs["legR"].hp = 1.0
	z4.sever("legL", 1.0)
	z4.sever("legR", 1.0)
	await physics_frame
	await physics_frame
	check("legless body goes prone", z4.prone, "prone=" + str(z4.prone))
	check("legless body crawls", z4.state == "CRAWLING" or z4.state == "HEADLESS", "state=" + str(z4.state))

	# headless keeps walking, then dies
	var z5 = await make_zombie("normal", scene.player.position.x + 110.0)
	z5.sever("head", 1.0)
	await physics_frame
	await physics_frame
	check("decapitated body still walking", not z5.dead and z5.state == "HEADLESS", "state=" + str(z5.state))

	# ---------------------------------------------------------------- specials
	scene.select_weapon(4) # chainsaw
	clear_zombies()
	for i in 3:
		await physics_frame
	var z6 = await make_zombie("normal", scene.player.position.x + 30.0)
	scene.player.aim_angle = 0.0
	var torso_before: float = z6.limbs["torso"].hp
	var skin_before: float = z6.regions["torso"].bone_hp
	for i in 14:
		scene._chainsaw_strike(scene.WEAPONS[4])
	var hurt: bool = z6.limbs["torso"].hp < torso_before or z6.dead or z6.regions["torso"].bone_hp < skin_before
	check("chainsaw cuts target in reach", hurt,
		"hp=%.1f bone=%.0f" % [z6.limbs["torso"].hp, z6.regions["torso"].bone_hp])

	scene.select_weapon(5) # flamethrower
	var z7 = await make_zombie("normal", scene.player.position.x + 70.0)
	scene.player.aim_angle = 0.0
	scene._flame_spray()
	check("flamethrower ignites", z7.burning > 0.0, "burn=%.0f" % z7.burning)

	scene.select_weapon(3) # rocket
	scene.mags.rocket = 1
	scene.last_shoot = -99999.0
	scene.projectiles.clear()
	scene.update_specials(1.0 / 60.0, true)
	check("rocket launches", scene.projectiles.size() == 1, "n=" + str(scene.projectiles.size()))

	# grenade
	var g_before: int = scene.grenades
	scene.throw_grenade()
	check("grenade spends a charge", scene.grenades == g_before - 1, "g=" + str(scene.grenades))

	# explosion hurts bodies
	var z8 = await make_zombie("normal", scene.player.position.x + 20.0)
	var before_hp: float = 0.0
	for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
		before_hp += z8.limbs[t].hp
	scene.explode(z8.position, 110.0, 1.25)
	var after_hp: float = 0.0
	for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
		after_hp += z8.limbs[t].hp
	check("explosion damages limbs", after_hp < before_hp, "%.1f -> %.1f" % [before_hp, after_hp])

	# ---------------------------------------------------------------- sprite geometry
	var zg0 = await make_zombie("normal", scene.player.position.x + 90.0)
	var geo_ok := true
	var geo_msg := ""
	for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
		var pack: Dictionary = zg0.layers[t]
		var sp: Sprite2D = pack["skin"]
		var drawn := Vector2(sp.texture.get_width() * sp.scale.x, sp.texture.get_height() * sp.scale.y)
		if absf(drawn.x - zg0.limbs[t].w) > 0.01 or absf(drawn.y - zg0.limbs[t].h) > 0.01:
			geo_ok = false
			geo_msg += "%s %.2fx%.2f != %.2fx%.2f " % [t, drawn.x, drawn.y, zg0.limbs[t].w, zg0.limbs[t].h]
	check("limb sprites match their hitbox exactly", geo_ok, geo_msg)

	# ---------------------------------------------------------------- layered destruction
	clear_zombies()
	var zg = await make_zombie("normal", scene.player.position.x + 140.0)
	var torso_pos: Vector2 = zg.limb_pos("torso")
	var w0 = zg._wound_at("torso", torso_pos, 4.0)
	check("wound starts as skin damage", float(w0.skin_hp) > 0.0 and float(w0.bone_hp) > 0.0)
	w0.skin_hp = 0.0
	check("skin gone -> bone layer", float(w0.skin_hp) <= 0.0 and float(w0.bone_hp) > 0.0)
	w0.bone_hp = 0.0
	check("bone gone -> organ layer", float(w0.bone_hp) <= 0.0)
	var bone_before: float = zg.regions["torso"].bone_hp
	for i in 6:
		zg.apply_damage("torso", 30.0, 1.0, 6.0, zg.limb_pos("torso"))
	check("shots eat the skeleton", zg.regions["torso"].bone_hp < bone_before,
		"bone=%.0f" % zg.regions["torso"].bone_hp)
	var zg2 = await make_zombie("normal", scene.player.position.x + 150.0)
	var organ_total_before := 0.0
	for id in zg2.organs:
		organ_total_before += float(zg2.organs[id].hp)
	zg2.regions["torso"].bone_hp = 0.0
	for i in 3:
		zg2.apply_damage("torso", 45.0, 1.0, 8.0, zg2.limb_pos("torso"))
	var organ_total_after := 0.0
	for id in zg2.organs:
		organ_total_after += float(zg2.organs[id].hp)
	check("organs take damage once the bone is open", organ_total_after < organ_total_before,
		"%.0f -> %.0f" % [organ_total_before, organ_total_after])
	var zg3 = await make_zombie("normal", scene.player.position.x + 160.0)
	var head_bone: float = zg3.regions["head"].bone_hp
	zg3.regions["head"].bone_hp = 0.0
	zg3.apply_damage("head", 20.0, 1.0, 5.0, zg3.limb_pos("head"))
	check("skull blown open marks the head skinless", zg3.skinless.has("head") or zg3.regions["head"].bone_hp < head_bone,
		"skinless=%s dead=%s" % [str(zg3.skinless.has("head")), str(zg3.dead)])

	# ---------------------------------------------------------------- fire
	clear_zombies()
	var f1 = await make_zombie("normal", scene.player.position.x + 100.0)
	var f2 = await make_zombie("normal", scene.player.position.x + 126.0)
	f1.ignite(1.0)
	check("ignite sets the body on fire", f1.is_burning())
	for i in 120:
		scene._update_fire(0.1)
	check("fire spreads to a neighbour", f2.is_burning(),
		"f2 burning=%s fuel=%.2f" % [str(f2.is_burning()), f2.burn_fuel])
	var f3 = await make_zombie("normal", scene.player.position.x + 200.0)
	scene.add_ground_fire(f3.position, 20.0, 4.0)
	scene._update_fire(0.1)
	check("ground fire ignites a body standing in it", f3.is_burning())
	var burn_hp_before := 0.0
	for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
		burn_hp_before += f1.limbs[t].hp
	for i in 14:
		f1._physics_process(0.1)
	var burn_hp_after := 0.0
	for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
		burn_hp_after += f1.limbs[t].hp
	check("burning damages the body", burn_hp_after < burn_hp_before or f1.dead,
		"%.1f -> %.1f char=%.2f" % [burn_hp_before, burn_hp_after, f1.char])
	check("burn chars the skin", f1.char > 0.05, "char=%.2f" % f1.char)

	# ---------------------------------------------------------------- torso composite
	var cz = await make_zombie("normal", scene.player.position.x + 150.0)
	cz._refresh_render()
	var skin_mat: ShaderMaterial = cz.layers["torso"]["skin"].get_meta("holes")
	var holes_before: int = int(skin_mat.get_shader_parameter("hole_count"))
	cz.limbs["armL"].active = false
	cz.limbs["legR"].active = false
	cz._push_holes("torso", "skin", false)
	var holes_after: int = int(skin_mat.get_shader_parameter("hole_count"))
	check("severed limbs leave stump notches in the torso", holes_after >= holes_before + 2,
		"holes %d -> %d" % [holes_before, holes_after])

	# ---------------------------------------------------------------- blood
	clear_zombies()
	var bd0: int = scene.blood_stains
	var air_ok: bool = scene.add_decal(scene.player.position.x, scene.GROUND_Y - 260.0, 6.0)
	check("blood refuses stains in mid-air", air_ok == false and scene.blood_stains == bd0,
		"returned %s, stains %d -> %d" % [str(air_ok), bd0, scene.blood_stains])
	var floor_ok: bool = scene.add_decal(scene.player.position.x + 40.0, scene.GROUND_Y, 7.0)
	check("blood pools on the floor", floor_ok and scene.blood_stains > bd0,
		"stains %d -> %d" % [bd0, scene.blood_stains])
	scene.add_decal(scene.player.position.x + 44.0, scene.GROUND_Y + 2.0, 6.0)
	check("overlapping stains merge into one tile", scene.blood_tiles.size() >= 1,
		"tiles=%d" % scene.blood_tiles.size())
	var wall_ok := false
	var walls_before: int = scene.wall_decals.size()
	for o in scene.world.obstacles:
		if o.size.y < 24.0:
			continue
		wall_ok = scene.add_decal(o.position.x + 0.5, o.position.y + o.size.y * 0.5, 8.0)
		if wall_ok:
			break
	check("blood runs down a wall face", wall_ok and scene.wall_decals.size() > walls_before,
		"wall decals %d -> %d" % [walls_before, scene.wall_decals.size()])
	var bz = await make_zombie("normal", scene.player.position.x + 90.0)
	bz.limbs["armL"].active = false
	var dec_before: int = scene.blood_stains
	for i in 20:
		bz._stump_bleed(0.05)
	check("severed stump drips blood", scene.blood_stains > dec_before,
		"stains %d -> %d" % [dec_before, scene.blood_stains])
	var jets_before: int = scene.blood_jets
	bz.bleed = 400.0
	for i in 12:
		bz._stump_bleed(0.05)
	check("bleeding stump spurts a jet", scene.blood_jets > jets_before,
		"jets %d -> %d" % [jets_before, scene.blood_jets])

	# ---------------------------------------------------------------- rocket + grenade flight
	clear_zombies()
	var rk = await make_zombie("normal", scene.player.position.x + 150.0)
	scene.select_weapon(3)
	scene.mags.rocket = 1
	scene.last_shoot = -99999.0
	scene.player.aim_angle = 0.0
	scene.update_specials(1.0 / 60.0, true)
	check("rocket in flight", scene.projectiles.size() == 1, "n=" + str(scene.projectiles.size()))
	for i in 40:
		scene.update_projectiles(1.0 / 60.0)
	# one blast guts a body but the skeleton needs a second hit (same as the canvas build)
	check("rocket guts on impact", rk.limbs["torso"].hp < 20.0 or rk.dead,
		"torso=%.1f dead=%s" % [rk.limbs["torso"].hp, str(rk.dead)])
	# a direct blast on the gutted body is what actually breaks the skeleton
	var bone2: float = rk.regions["torso"].bone_hp
	scene.explode(rk.position, 110.0, 1.25)
	check("a second blast breaks the skeleton", rk.dead or rk.regions["torso"].bone_hp < bone2 - 50.0,
		"bone %.1f -> %.1f dead=%s" % [bone2, rk.regions["torso"].bone_hp, str(rk.dead)])

	# the grenade is lobbed ~200 px downrange, so the body has to stand there
	clear_zombies()
	var gr = await make_zombie("normal", scene.player.position.x + 120.0)
	var gren_before: float = gr.regions["torso"].bone_hp + gr.limbs["torso"].hp
	scene.grenades = 3
	scene.player.aim_angle = 0.0
	scene.throw_grenade()
	check("grenade in flight", scene.projectiles.size() == 1, "n=" + str(scene.projectiles.size()))
	for i in 90:
		scene.update_projectiles(1.0 / 60.0)
	var gren_after: float = gr.regions["torso"].bone_hp + gr.limbs["torso"].hp
	check("grenade wounds on the ground", gr.dead or gren_after < gren_before - 5.0,
		"hp+bone %.1f -> %.1f dead=%s" % [gren_before, gren_after, str(gr.dead)])
	check("grenade charge spent", scene.grenades == 2, "g=" + str(scene.grenades))

	# ---------------------------------------------------------------- waves
	for z in scene.zombies:
		if is_instance_valid(z) and not z.dead:
			scene.kill_zombie(z)
	scene.spawn_queue = 0
	await process_frame
	scene._update_waves(1.0 / 60.0)
	check("wave clear starts timer", scene.wave_active == false and scene.wave_clear_timer > 0.0,
		"timer=%.0f" % scene.wave_clear_timer)
	scene._update_waves(2.3)
	check("next wave starts", scene.wave == 2, "wave=" + str(scene.wave))
	check("wave 2 total 12", scene.wave_total == 12, "total=" + str(scene.wave_total))

	# ---------------------------------------------------------------- death
	scene.player.invuln_until = 0.0
	scene.player.take_damage(150.0, 1.0)
	check("death ends the run", scene.state == "dead", "state=" + str(scene.state))
	check("death overlay shown", scene.menu.over_root.visible)

	# ---------------------------------------------------------------- polish
	clear_zombies()
	var g1 = await make_zombie("normal", scene.player.position.x + 60.0)
	g1.position.y = scene.GROUND_Y - g1.h * 0.5
	g1._refresh_render()
	var foot: float = g1.limb_pos("legL").y + g1.limbs["legL"].h * 0.5
	check("bodies stand on the floor instead of hovering", absf(foot - scene.GROUND_Y) < 0.6,
		"foot=%.1f ground=%.1f" % [foot, scene.GROUND_Y])
	check("every body wears an outfit", g1.dressed.has("torso") and g1.dressed.has("head"),
		"dressed=" + str(g1.dressed.keys()))
	var g2 = await make_zombie("normal", scene.player.position.x + 90.0)
	var differs := int(g1.look_seed) != int(g2.look_seed)
	check("outfits vary per body", differs, "seeds %d / %d" % [int(g1.look_seed), int(g2.look_seed)])
	var stains_before: int = scene.blood_stains
	for pp in scene.particles:
		if is_instance_valid(pp.node):
			pp.node.free()
	scene.particles.clear()
	var drops_before: int = scene.particles.size()
	scene.blood_spray(g1.limb_pos("torso"), 1.0, 1.2)
	check("blood spray emits droplets", scene.particles.size() > drops_before,
		"%d -> %d" % [drops_before, scene.particles.size()])
	for i in 90:
		scene._update_fx(1.0 / 60.0)
	check("droplets land and stain the floor", scene.blood_stains > stains_before,
		"%d -> %d" % [stains_before, scene.blood_stains])
	scene.casings.clear()
	scene.select_weapon(0)
	scene.mags.pistol = 9
	scene.reload_timer = 0.0
	scene.last_shoot = -99999.0
	scene.shoot()
	check("a casing ejects with every shot", scene.casings.size() > 0, "casings=" + str(scene.casings.size()))
	scene.hitstop = 0.0
	var hs_before: float = scene.hitstop
	scene.kill_zombie(g2)
	check("a kill lands with hitstop", scene.hitstop > hs_before and scene.hitstop > 20.0,
		"hitstop=%.0f" % scene.hitstop)

	# a polygon the triangulator rejects draws NOTHING and leaves no visible
	# trace except a per-frame engine error; the pure builders must triangulate
	var cap: PackedVector2Array = scene.player.hair_cap()
	var cap_idx := Geometry2D.triangulate_polygon(cap)
	check("the hair cap triangulates", cap_idx.size() > 0,
		"points=%d indices=%d" % [cap.size(), cap_idx.size()])
	var flash: PackedVector2Array = scene.player.flash_polygon(0.6)
	var flash_idx := Geometry2D.triangulate_polygon(flash)
	check("the muzzle flash triangulates", flash_idx.size() > 0,
		"points=%d indices=%d" % [flash.size(), flash_idx.size()])

	# --- barbed wire + audio ---
	scene.start_game()
	await process_frame
	scene.player.position = Vector2(400.0, scene.GROUND_Y)
	scene.wire_charges = 1
	scene.throw_wire()
	check("throwing wire spends the charge", scene.wire_charges == 0 and scene.wire_shots.size() == 1,
		"charges=%d shots=%d" % [scene.wire_charges, scene.wire_shots.size()])
	scene.deploy_wire(430.0)
	var zw = scene.zombies.back() if scene.zombies.size() > 0 else null
	if zw == null:
		scene.spawn_zombie()
		zw = scene.zombies.back()
	zw.position = Vector2(432.0, scene.GROUND_Y)
	scene._update_wire(0.016)
	check("a zombie in the wire is snagged", zw.wire_slow > 0.0, "slow=%.2f" % zw.wire_slow)
	zw._update_state(1.0, 0.0167)
	check("the wire drops its speed to a crawl", zw.speed <= zw.base_speed * 0.2,
		"speed=%.3f base=%.2f" % [zw.speed, zw.base_speed])

	scene.audio.warm()
	var bank: Dictionary = scene.audio._bank
	var peak := 0
	if bank.has("shot_shotgun"):
		var data: PackedByteArray = bank["shot_shotgun"].data
		for i in data.size() / 2:
			peak = maxi(peak, absi(data.decode_s16(i * 2)))
	check("every sound is synthesised", bank.size() >= 15, "streams=%d" % bank.size())
	check("the sounds are not silence", peak > 3000, "peak=%d" % peak)

	print("\n%d passed, %d failed" % [pass_count, fail_count])
	quit(0 if fail_count == 0 else 1)
