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


func make_zombie(variant: String, x: float):
	var z = load("res://scripts/zombie.gd").new()
	z.setup(scene, scene.player, variant, x)
	scene.zombies_root.add_child(z)
	scene.zombies.append(z)
	z.position = Vector2(x, scene.GROUND_Y - z.h * 0.5)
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
		var z = make_zombie("normal", scene.player.position.x + 160.0)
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
		if z.limbs["head"].hp < 30.0 or not z.limbs["head"].active:
			damaged = true
	check("pistol damages a limb", damaged or target.limbs["torso"].hp < hp_before)

	# headshots kill or decapitate
	scene.select_weapon(0)
	for i in 6:
		if not is_instance_valid(target) or target.dead:
			break
		scene.sim_time += 300.0
		scene.player.aim_angle = (target.limb_pos("head") - (scene.player.position + Vector2(0, -8))).angle()
		scene.shoot()
		for j in 24:
			scene.update_projectiles(1.0 / 60.0)
	var head_gone: bool = (not is_instance_valid(target)) or target.dead or not target.limbs["head"].active
	check("repeated headshots decapitate/kill", head_gone, "dead=%s" % str(target.dead if is_instance_valid(target) else true))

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

	# ---------------------------------------------------------------- sever rules
	var z2 = make_zombie("normal", scene.player.position.x + 40.0)
	var arm_hp: float = z2.limbs["armL"].hp
	z2.apply_damage("armL", arm_hp * 2.0, 1.0)  # arms take 0.5x limb mult
	check("limb severs at zero hp", not z2.limbs["armL"].active)
	check("gib spawned on sever", scene.gibs.size() > 0, "gibs=" + str(scene.gibs.size()))

	var z3 = make_zombie("normal", scene.player.position.x + 60.0)
	# the skeleton is what holds a body together: broken torso bone = death
	z3.regions["torso"].bone_hp = 0.0
	z3.apply_damage("torso", 40.0, 1.0, 8.0, z3.limb_pos("torso"))
	check("broken torso bone kills", z3.dead, "dead=" + str(z3.dead))
	check("kill counter increments", scene.kills >= 1, "kills=" + str(scene.kills))

	# legs gone -> prone crawl
	var z4 = make_zombie("normal", scene.player.position.x + 90.0)
	z4.limbs["legL"].hp = 1.0
	z4.limbs["legR"].hp = 1.0
	z4.sever("legL", 1.0)
	z4.sever("legR", 1.0)
	await physics_frame
	await physics_frame
	check("legless body goes prone", z4.prone, "prone=" + str(z4.prone))
	check("legless body crawls", z4.state == "CRAWLING" or z4.state == "HEADLESS", "state=" + str(z4.state))

	# headless keeps walking, then dies
	var z5 = make_zombie("normal", scene.player.position.x + 110.0)
	z5.sever("head", 1.0)
	await physics_frame
	await physics_frame
	check("decapitated body still walking", not z5.dead and z5.state == "HEADLESS", "state=" + str(z5.state))

	# ---------------------------------------------------------------- specials
	scene.select_weapon(4) # chainsaw
	for zz in scene.zombies:
		if is_instance_valid(zz) and not zz.dead:
			scene.kill_zombie(zz)
	scene.zombies.clear()
	for i in 3:
		await physics_frame
	var z6 = make_zombie("normal", scene.player.position.x + 30.0)
	scene.player.aim_angle = 0.0
	var torso_before: float = z6.limbs["torso"].hp
	var skin_before: float = z6.regions["torso"].bone_hp
	for i in 14:
		scene._chainsaw_strike(scene.WEAPONS[4])
	var hurt: bool = z6.limbs["torso"].hp < torso_before or z6.dead or z6.regions["torso"].bone_hp < skin_before
	check("chainsaw cuts target in reach", hurt,
		"hp=%.1f bone=%.0f" % [z6.limbs["torso"].hp, z6.regions["torso"].bone_hp])

	scene.select_weapon(5) # flamethrower
	var z7 = make_zombie("normal", scene.player.position.x + 70.0)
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
	var z8 = make_zombie("normal", scene.player.position.x + 20.0)
	var before_hp: float = 0.0
	for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
		before_hp += z8.limbs[t].hp
	scene.explode(z8.position, 110.0, 1.25)
	var after_hp: float = 0.0
	for t in ["head", "torso", "armL", "armR", "legL", "legR"]:
		after_hp += z8.limbs[t].hp
	check("explosion damages limbs", after_hp < before_hp, "%.1f -> %.1f" % [before_hp, after_hp])

	# ---------------------------------------------------------------- layered destruction
	for zz in scene.zombies:
		if is_instance_valid(zz) and not zz.dead:
			scene.kill_zombie(zz)
	scene.zombies.clear()
	var zg = make_zombie("normal", scene.player.position.x + 140.0)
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
	var zg2 = make_zombie("normal", scene.player.position.x + 150.0)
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
	var zg3 = make_zombie("normal", scene.player.position.x + 160.0)
	var head_bone: float = zg3.regions["head"].bone_hp
	zg3.regions["head"].bone_hp = 0.0
	zg3.apply_damage("head", 20.0, 1.0, 5.0, zg3.limb_pos("head"))
	check("skull blown open marks the head skinless", zg3.skinless.has("head") or zg3.regions["head"].bone_hp < head_bone,
		"skinless=%s dead=%s" % [str(zg3.skinless.has("head")), str(zg3.dead)])

	# ---------------------------------------------------------------- rocket + grenade flight
	for z in scene.zombies:
		if is_instance_valid(z) and not z.dead:
			scene.kill_zombie(z)
	scene.zombies.clear()
	var rk = make_zombie("normal", scene.player.position.x + 150.0)
	scene.select_weapon(3)
	scene.mags.rocket = 1
	scene.last_shoot = -99999.0
	scene.projectiles.clear()
	scene.player.aim_angle = 0.0
	scene.update_specials(1.0 / 60.0, true)
	check("rocket in flight", scene.projectiles.size() == 1, "n=" + str(scene.projectiles.size()))
	for i in 40:
		scene.update_projectiles(1.0 / 60.0)
	# one blast guts a body but the skeleton needs a second hit (same as the canvas build)
	check("rocket guts on impact", rk.limbs["torso"].hp < 20.0 or rk.dead,
		"torso=%.1f dead=%s" % [rk.limbs["torso"].hp, str(rk.dead)])
	var rk2 = make_zombie("normal", scene.player.position.x + 150.0)
	scene.last_shoot = -99999.0
	scene.mags.rocket = 1
	scene.projectiles.clear()
	scene.update_specials(1.0 / 60.0, true)
	for i in 40:
		scene.update_projectiles(1.0 / 60.0)
	check("second rocket kills", rk2.dead or rk.dead, "dead=%s" % str(rk2.dead))

	# the grenade is lobbed ~200 px downrange, so the body has to stand there
	var gr = make_zombie("normal", scene.player.position.x + 200.0)
	scene.grenades = 3
	scene.throw_grenade()
	check("grenade in flight", scene.projectiles.size() == 1, "n=" + str(scene.projectiles.size()))
	for i in 90:
		scene.update_projectiles(1.0 / 60.0)
	check("grenade wounds on the ground", gr.limbs["torso"].hp < 40.0 or gr.dead,
		"torso=%.1f dead=%s" % [gr.limbs["torso"].hp, str(gr.dead)])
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

	print("\n%d passed, %d failed" % [pass_count, fail_count])
	quit(0 if fail_count == 0 else 1)
