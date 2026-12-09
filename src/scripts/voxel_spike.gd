extends Node3D

const VoxelBodyScript := preload("res://scripts/voxel_body.gd")
## Spike: pseudo-2D (orthographic 3D from the side) with voxel bodies whose three
## layers - skin, bone, organs - can be carved and whose parts can fall off.
##
##   godot --path . voxel_spike.tscn
##
## Click carves, K detaches a part, N spawns clones for the stress test,
## mouse wheel zooms.

const CARVE_RADIUS := 9.0
const CLONE_STEP := 60.0

var camera: Camera3D
var player_body: Node3D
var zombie_body: Node3D
var hud: Label
var debris: Array[Node3D] = []
var clones: Array[Node3D] = []
var ground: MeshInstance3D
var zoom := 110.0


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.055, 0.06, 0.075))

	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = zoom
	# a few degrees of downward pitch: still a side view, but the top faces of the
	# voxels show up, which is what makes the bodies read as blocks
	camera.position = Vector3(0.0, 46.0, 120.0)
	add_child(camera)
	camera.look_at(Vector3(0.0, 22.0, 0.0))

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.055, 0.06, 0.075)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.85)
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)

	# floor: one flat box, unshaded, so the look stays flat
	ground = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(900.0, 4.0, 120.0)
	ground.mesh = box
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.16, 0.15, 0.19)
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground.material_override = gm
	ground.position = Vector3(0.0, -2.0, 0.0)
	add_child(ground)

	# a darker back wall so the depth reads, but still flat
	var wall := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(900.0, 400.0)
	wall.mesh = quad
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.09, 0.10, 0.13)
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wall.material_override = wm
	wall.position = Vector3(0.0, 120.0, -40.0)
	add_child(wall)

	player_body = VoxelBodyScript.new()
	player_body.build_humanoid({
		"head": Color(0.86, 0.70, 0.56),
		"torso": Color(0.30, 0.50, 0.82),
		"arms": Color(0.86, 0.70, 0.56),
		"legs": Color(0.20, 0.22, 0.30),
	}, true)
	player_body.position = Vector3(-70.0, 0.0, 0.0)
	player_body.rotation.y = -0.30
	add_child(player_body)
	player_body.rebuild_all()
	player_body.paint("head", [Vector3i(2, 5, 5), Vector3i(5, 5, 5)], Color(0.10, 0.09, 0.10))

	zombie_body = VoxelBodyScript.new()
	zombie_body.build_humanoid({
		"head": Color(0.45, 0.72, 0.42),
		"torso": Color(0.29, 0.48, 0.29),
		"arms": Color(0.47, 0.75, 0.47),
		"legs": Color(0.23, 0.35, 0.23),
	}, true)
	zombie_body.position = Vector3(12.0, 0.0, 0.0)
	zombie_body.rotation.y = 0.42
	add_child(zombie_body)
	zombie_body.rebuild_all()
	zombie_body.paint("head", [Vector3i(2, 5, 5), Vector3i(5, 5, 5)], Color(0.85, 0.80, 0.55))
	zombie_body.paint("head", [Vector3i(3, 2, 5), Vector3i(4, 2, 5)], Color(0.35, 0.10, 0.10))

	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(12, 8)
	hud.add_theme_color_override("font_color", Color(0.92, 0.94, 0.9))
	layer.add_child(hud)

	var hint := Label.new()
	hint.position = Vector2(12, 470)
	hint.text = "Klick: rein schneiden (Haut → Knochen → Organe)   K: Teil abreißen   N: 100 Klone   Mausrad: Zoom"
	hint.add_theme_color_override("font_color", Color(0.6, 0.62, 0.68))
	layer.add_child(hint)


func _process(delta: float) -> void:
	_update_debris(delta)
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var objects := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	hud.text = "fps %d   draw calls %d   objects %d   primitives %d   klone %d   z %d" % [
		Engine.get_frames_per_second(), int(draws), int(objects), int(prims), clones.size(), int(camera.size),
	]


func _update_debris(delta: float) -> void:
	var gone: Array[Node3D] = []
	for node in debris:
		var vel: Vector3 = node.get_meta("vel", Vector3.ZERO)
		var spin: Vector3 = node.get_meta("spin", Vector3.ZERO)
		var life: float = node.get_meta("life", 0.0)
		vel.y -= 260.0 * delta
		node.position += vel * delta
		node.rotation += spin * delta
		if node.position.y < 0.0:
			node.position.y = 0.0
			vel.y = absf(vel.y) * 0.35
			vel.x *= 0.7
			node.set_meta("vel", vel)
		life -= delta
		node.set_meta("life", life)
		if life < 0.6:
			node.scale = Vector3.ONE * maxf(0.0, life / 0.6)
		if life <= 0.0:
			gone.append(node)
	for node in gone:
		debris.erase(node)
		node.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			carve_at_mouse(event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.size = maxf(40.0, camera.size - 8.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.size = minf(400.0, camera.size + 8.0)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_K:
		detach_random()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_N:
		spawn_clones(100)


func carve_at_mouse(mouse: Vector2) -> void:
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	# everything lives on the z = 0 plane
	var t := -from.z / dir.z if absf(dir.z) > 0.0001 else 0.0
	var point := from + dir * t
	var hit := carve_world(point)
	if hit == 0:
		# fall back to the nearest body if the click missed the plane
		hit = carve_world(zombie_body.global_position + Vector3(0, 26, 0))


func carve_world(point: Vector3) -> int:
	var hits: int = zombie_body.carve(point, CARVE_RADIUS)
	if hits == 0:
		hits = player_body.carve(point, CARVE_RADIUS)
	return hits


func detach_random() -> void:
	var names: Array = zombie_body.part_names()
	if names.is_empty():
		return
	var pick: String = names[randi() % names.size()]
	var node: Node3D = zombie_body.detach(pick, Vector3(randf_range(-90, 90), 220.0, randf_range(-40, 40)))
	if node != null:
		debris.append(node)


func spawn_clones(count: int) -> void:
	var made := 0
	while made < count:
		var copy := zombie_body.duplicate() as Node3D
		var col := clones.size() % 10
		var row := int(clones.size() / 10)
		copy.position = Vector3(-260.0 + col * CLONE_STEP, 0.0, -20.0 - row * 10.0)
		copy.rotation.y = randf_range(-0.5, 0.5)
		add_child(copy)
		clones.append(copy)
		made += 1


func clear_clones() -> void:
	for copy in clones:
		copy.queue_free()
	clones.clear()
