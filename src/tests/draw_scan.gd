extends SceneTree
## Draw-path smoke run for tools/error_scan.py.
##
## Boots the real scene, starts a wave, forces every procedural draw path
## (body parts, muzzle flash, blood, fire, corpses) and quits. Anything the
## renderer rejects lands on stderr as "ERROR: ...", which the scanner counts.
##
## Run: godot --headless --path . --script tests/draw_scan.gd

const FRAMES := 200

func _initialize() -> void:
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.start_game()
	await physics_frame
	for i in 6:
		scene.spawn_zombie()
	# hurt flash, muzzle flash and a weapon change all have their own draw code
	scene.player.take_damage(15.0, 1.0)
	scene.select_weapon(1)
	for i in FRAMES:
		if i % 40 == 0:
			scene.muzzle = 6.0
			scene.last_shoot = -99999.0
			scene.shoot()
		if i % 55 == 0:
			scene.player.take_damage(4.0, -1.0)
		await process_frame
	print("DRAW_SCAN done frames=%d zombies=%d corpses=%d casings=%d" % [
		FRAMES, scene.zombies.size(), scene.corpses.size(), scene.casings.size()])
	quit(0)
