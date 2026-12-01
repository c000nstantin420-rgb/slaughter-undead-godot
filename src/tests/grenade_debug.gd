extends SceneTree

func _initialize() -> void:
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.start_game()
	var z = load("res://scripts/zombie.gd").new()
	z.setup(scene, scene.player, "normal", scene.player.position.x + 200.0)
	scene.zombies_root.add_child(z)
	scene.zombies.append(z)
	z.position = Vector2(scene.player.position.x + 200.0, scene.GROUND_Y - z.h * 0.5)
	scene.player.invuln_until = 1e12
	print("player=", scene.player.position, " zombie=", z.position)
	scene.grenades = 3
	scene.throw_grenade()
	print("projectiles after throw: ", scene.projectiles.size())
	for i in 60:
		scene.update_projectiles(1.0 / 60.0)
		if i % 6 == 0 and scene.projectiles.size() > 0:
			var p = scene.projectiles[0]
			print("f", i, " pos=", p.pos, " vy=", p.vy, " life=", p.life)
		if scene.projectiles.size() == 0:
			print("projectile gone at frame ", i)
			break
	print("zombie dead=", z.dead, " torso hp=", z.limbs["torso"].hp, " pos=", z.position)
	quit(0)
