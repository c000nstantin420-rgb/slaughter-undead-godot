extends SceneTree

func _initialize() -> void:
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.start_game()
	var z = load("res://scripts/zombie.gd").new()
	z.setup(scene, scene.player, "normal", scene.player.position.x + 100.0)
	scene.zombies_root.add_child(z)
	scene.zombies.append(z)
	z.position = Vector2(scene.player.position.x + 100.0, scene.GROUND_Y - z.h * 0.5)
	scene.player.aim_angle = 0.0
	print("zombie at ", z.position, " torso rect ", z.limb_rect("torso"))
	scene.sim_time += 300.0
	scene.shoot()
	print("projectiles ", scene.projectiles.size())
	for i in 20:
		scene.update_projectiles(1.0 / 60.0)
		if scene.projectiles.size() == 0:
			print("all gone at frame ", i)
			break
	print("wounds=", z.wound_list.size(), " torso hp=", z.limbs["torso"].hp, " bone=", z.regions["torso"].bone_hp)
	quit(0)
