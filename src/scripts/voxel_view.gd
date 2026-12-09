extends Node3D
## Pseudo-2D presentation: everything the player sees is 3D, the gameplay is the
## same 2D data as before. The 2D camera stays the source of truth; an
## orthographic Camera3D mirrors it, the level is rebuilt as boxes from
## `world.obstacles`, and the characters are voxel bodies.

const VoxelBodyScript := preload("res://scripts/voxel_body.gd")

const SHADOWS := true
const FACE_SHADE := [0.94, 0.66, 1.45, 0.38, 1.0, 0.58]
const FACE_DIRS := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
## Presentation knobs: pitch looks down at the scene, char_yaw turns the bodies,
## perspective gives the scene vanishing lines instead of an isometric feel.
var pitch_deg := 18.0
var char_yaw := 1.05
var use_perspective := false
var fov_deg := 26.0
var cam_dist := 260.0
const Z_PLAYER := 4.0
const Z_ZOMBIE := 0.0
const Z_LEVEL := -46.0
const Z_BACK := -88.0

const PALETTES := [
	{"head": Color(0.45, 0.72, 0.42), "torso": Color(0.29, 0.48, 0.29), "arms": Color(0.47, 0.75, 0.47), "legs": Color(0.23, 0.35, 0.23)},
	{"head": Color(0.62, 0.67, 0.42), "torso": Color(0.43, 0.49, 0.27), "arms": Color(0.67, 0.73, 0.47), "legs": Color(0.30, 0.36, 0.21)},
	{"head": Color(0.50, 0.56, 0.62), "torso": Color(0.29, 0.35, 0.43), "arms": Color(0.55, 0.62, 0.68), "legs": Color(0.22, 0.28, 0.36)},
	{"head": Color(0.55, 0.60, 0.37), "torso": Color(0.36, 0.29, 0.23), "arms": Color(0.60, 0.66, 0.47), "legs": Color(0.23, 0.18, 0.14)},
]

var main: Node
var cam: Camera3D
var level_root: Node3D
var template_root: Node3D
var templates: Array[Node3D] = []
var actors: Array[Node3D] = []
var actor_alpha: PackedFloat32Array = PackedFloat32Array()
var actor_lost: Array[int] = []
var player_actor: Node3D
var gun_root: Node3D
var muzzle_flash: MeshInstance3D
var flash_mat: StandardMaterial3D
var soft_tex: ImageTexture
const DEBRIS_CAP := 64
var flash_time: PackedFloat32Array = PackedFloat32Array()
var player_template: Node3D
var debris: Array[Node3D] = []
var blood_floor: MultiMeshInstance3D
var blood_wall: MultiMeshInstance3D
var blood_floor_slot := 0
var blood_wall_slot := 0
var _blood_hidden := Transform3D(Basis(), Vector3(0.0, -10000.0, 0.0))
var _blood_rng := RandomNumberGenerator.new()
var contact: MultiMeshInstance3D
const CONTACT_SLOTS := 620
var _contact_floor := 0.0
## Only the zombies you actually shoot get their own voxel meshes.
const CARVE_BUDGET := 24
var unique: PackedByteArray = PackedByteArray()
var unique_order: Array[int] = []
var flat: StandardMaterial3D


func setup(game: Node) -> void:
	main = game
	flat = StandardMaterial3D.new()
	flat.vertex_color_use_as_albedo = true
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.position = Vector3(0.0, 0.0, 120.0)
	add_child(cam)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -34.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = SHADOWS
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 260.0
	add_child(sun)

	template_root = Node3D.new()
	template_root.visible = false
	add_child(template_root)
	for palette in PALETTES:
		var body := VoxelBodyScript.new()
		body.build_humanoid(palette, true)
		template_root.add_child(body)
		body.rebuild_all()
		templates.append(body)

	player_template = VoxelBodyScript.new()
	player_template.build_humanoid({
		"head": Color(0.86, 0.70, 0.56),
		"torso": Color(0.30, 0.50, 0.82),
		"arms": Color(0.86, 0.70, 0.56),
		"legs": Color(0.20, 0.22, 0.30),
	}, true)
	template_root.add_child(player_template)
	player_template.rebuild_all()
	player_template.paint("head", [Vector3i(2, 5, 5), Vector3i(5, 5, 5)], Color(0.10, 0.09, 0.10))

	player_actor = player_template.duplicate() as Node3D
	add_child(player_actor)
	_decorate_player()

	_build_level()
	_setup_environment()
	_setup_blood()
	_setup_contact()


func _setup_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.055, 0.06, 0.075)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.58, 0.68)
	e.ambient_light_energy = 0.55
	env.environment = e
	add_child(env)


func _build_level() -> void:
	level_root = Node3D.new()
	add_child(level_root)
	var obstacles: Array = main.world.obstacles
	var level_w := float(main.LEVEL_W)

	# floor slab across the whole level
	_box(Vector3(level_w * 0.5, -(float(main.GROUND_Y) + 9.0), Z_LEVEL), Vector3(level_w, 18.0, 52.0), Color(0.24, 0.22, 0.29))
	_box(Vector3(level_w * 0.5, -(float(main.GROUND_Y) + 178.0), Z_LEVEL), Vector3(level_w, 320.0, 56.0), Color(0.115, 0.105, 0.135))

	# backdrop: one wide slab plus voxel pillars that actually have tops
	_box(Vector3(level_w * 0.5, -float(main.GROUND_Y) + 150.0, Z_BACK), Vector3(level_w, 400.0, 8.0), Color(0.06, 0.065, 0.085))
	_build_static_details(level_w)


func _box(center: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	node.material_override = mat
	node.position = center
	level_root.add_child(node)
	return node


## Static level detail (crates + skyline) in one mesh and one draw call.
func _build_static_details(level_w: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var index := 0
	for o in main.world.obstacles:
		var rect: Rect2 = o
		_append_voxel_box(
			st,
			Vector3(rect.position.x + rect.size.x * 0.5, -(rect.position.y + rect.size.y * 0.5), Z_LEVEL + 6.0),
			Vector3(rect.size.x, rect.size.y, 30.0), 11.0,
			Color(0.36, 0.23, 0.15), Color(0.20, 0.13, 0.09), index
		)
		index += 1
	var x := 0.0
	var pillar := 0
	while x < level_w:
		var h := 200.0 + float((pillar * 37) % 90)
		var w := 26.0 + float((pillar * 13) % 20)
		var yaw := 0.16 * float((pillar % 3) - 1)
		_append_voxel_box(
			st,
			Vector3(x + w * 0.5, -float(main.GROUND_Y) + h * 0.5, Z_BACK + 12.0),
			Vector3(w, h, 12.0), 12.0,
			Color(0.105, 0.11, 0.145), Color(0.075, 0.08, 0.105), pillar + 77, yaw
		)
		x += 96.0
		pillar += 1
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level_root.add_child(node)


## Fills a box with voxel cells, chips the corners and emits only the exposed
## faces, so a crate reads as built from blocks instead of a placeholder cube.
func _append_voxel_box(st: SurfaceTool, center: Vector3, size: Vector3, cell: float,
		surface_col: Color, inner_col: Color, seed_value: int, yaw := 0.0) -> void:
	var nx := int(ceil(size.x / cell))
	var ny := int(ceil(size.y / cell))
	var nz := int(ceil(size.z / cell))
	if nx < 1 or ny < 1 or nz < 1:
		return
	var basis := Basis(Vector3.UP, yaw)
	var corner := Vector3(float(nx), float(ny), float(nz)) * cell * 0.5
	var filled := {}
	var x := 0
	while x < nx:
		var y := 0
		while y < ny:
			var z := 0
			while z < nz:
				var edge := x == 0 or y == 0 or z == 0 or x == nx - 1 or y == ny - 1 or z == nz - 1
				var hashed := ((x * 73856093) ^ (y * 19349663) ^ (z * 83492791) ^ (seed_value * 2654435761)) & 0xFF
				if not (edge and hashed % 100 < 7):
					filled[Vector3i(x, y, z)] = true
				z += 1
			y += 1
		x += 1
	for key in filled.keys():
		var cell_pos: Vector3i = key
		var depth := mini(mini(cell_pos.x, nx - 1 - cell_pos.x), mini(mini(cell_pos.y, ny - 1 - cell_pos.y), mini(cell_pos.z, nz - 1 - cell_pos.z)))
		var base: Color = surface_col if depth == 0 else inner_col
		if cell_pos.y == 0:
			base = base.darkened(0.45)
		var local := Vector3(float(cell_pos.x) + 0.5, float(cell_pos.y) + 0.5, float(cell_pos.z) + 0.5) * cell - corner
		for face in 6:
			var dir: Vector3i = FACE_DIRS[face]
			if filled.has(cell_pos + dir):
				continue
			var anchor := local + Vector3(dir) * cell * 0.5
			var shade: float = FACE_SHADE[face]
			var jitter := 0.92 + 0.16 * float(((cell_pos.x * 31 + cell_pos.y * 17 + cell_pos.z * 7 + seed_value) & 0xFF) / 255.0)
			var tint := Color(base.r, base.g, base.b) * (shade * jitter)
			var quad := _face_quad(anchor, cell, face)
			st.set_color(tint)
			st.set_normal(Vector3(dir))
			# clockwise front faces, same as the bodies
			st.add_vertex(center + basis * quad[0])
			st.add_vertex(center + basis * quad[2])
			st.add_vertex(center + basis * quad[1])
			st.add_vertex(center + basis * quad[0])
			st.add_vertex(center + basis * quad[3])
			st.add_vertex(center + basis * quad[2])


func _face_quad(anchor: Vector3, cell: float, face: int) -> Array:
	var h := cell * 0.5
	match face:
		0:
			return [anchor + Vector3(h, -h, -h), anchor + Vector3(h, h, -h), anchor + Vector3(h, h, h), anchor + Vector3(h, -h, h)]
		1:
			return [anchor + Vector3(-h, -h, h), anchor + Vector3(-h, h, h), anchor + Vector3(-h, h, -h), anchor + Vector3(-h, -h, -h)]
		2:
			return [anchor + Vector3(-h, h, -h), anchor + Vector3(-h, h, h), anchor + Vector3(h, h, h), anchor + Vector3(h, h, -h)]
		3:
			return [anchor + Vector3(-h, -h, h), anchor + Vector3(-h, -h, -h), anchor + Vector3(h, -h, -h), anchor + Vector3(h, -h, h)]
		4:
			return [anchor + Vector3(-h, -h, h), anchor + Vector3(h, -h, h), anchor + Vector3(h, h, h), anchor + Vector3(-h, h, h)]
		_:
			return [anchor + Vector3(-h, -h, -h), anchor + Vector3(-h, h, -h), anchor + Vector3(h, h, -h), anchor + Vector3(h, -h, -h)]


## 2D world (y down) -> 3D (y up). Feet of a body sit at the 2D y + half height.
func to_3d(x: float, y_feet: float, z: float) -> Vector3:
	return Vector3(x, -y_feet, z)


func _decorate_player() -> void:
	var gun_mat := StandardMaterial3D.new()
	gun_mat.albedo_color = Color(0.60, 0.62, 0.68)
	gun_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gun_root = Node3D.new()
	gun_root.position = Vector3(0.0, 20.0, 6.0)
	player_actor.add_child(gun_root)
	var parent: Node3D = gun_root
	var barrel := MeshInstance3D.new()
	var barrel_mesh := BoxMesh.new()
	barrel_mesh.size = Vector3(20.0, 4.5, 4.0)
	barrel.mesh = barrel_mesh
	barrel.material_override = gun_mat
	barrel.position = Vector3(9.0, 0.0, 0.0)
	barrel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(barrel)
	var grip := MeshInstance3D.new()
	var grip_mesh := BoxMesh.new()
	grip_mesh.size = Vector3(4.0, 7.0, 4.0)
	grip.mesh = grip_mesh
	grip.material_override = gun_mat
	grip.position = Vector3(3.0, -5.0, 0.0)
	grip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(grip)

	flash_mat = StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1.0, 0.88, 0.45)
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_texture = soft_tex
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD

	var flash_mesh := QuadMesh.new()
	flash_mesh.size = Vector2(24.0, 24.0)
	muzzle_flash = MeshInstance3D.new()
	muzzle_flash.mesh = flash_mesh
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1.0, 0.86, 0.42)
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	muzzle_flash.material_override = flash_mat
	muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle_flash.visible = false
	add_child(muzzle_flash)

	var outline := StandardMaterial3D.new()
	outline.albedo_color = Color(0.93, 0.85, 0.66)
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.cull_mode = BaseMaterial3D.CULL_FRONT
	for part_name in ["head", "torso", "armL", "armR", "legL", "legR"]:
		var part := player_actor.get_node_or_null(part_name) as MeshInstance3D
		if part == null:
			continue
		var hull := MeshInstance3D.new()
		hull.mesh = part.mesh
		hull.material_override = outline
		hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		outline.grow = true
		outline.grow_amount = 1.6
		part.add_child(hull)


func _setup_contact() -> void:
	# soft blob texture, generated once - a hard quad would read as a decal
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var py := 0
	while py < 64:
		var px := 0
		while px < 64:
			var d := Vector2(float(px) - 31.5, float(py) - 31.5).length() / 31.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(px, py, Color(0.0, 0.0, 0.0, pow(a, 1.4) * 0.95))
			px += 1
		py += 1
	var tex := ImageTexture.create_from_image(img)
	soft_tex = tex

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	mm.mesh = quad
	mm.instance_count = CONTACT_SLOTS
	var slot := 0
	while slot < CONTACT_SLOTS:
		mm.set_instance_transform(slot, _blood_hidden)
		mm.set_instance_color(slot, Color(1, 1, 1, 0.0))
		slot += 1
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	contact = node
	_contact_floor = -float(main.GROUND_Y) + 0.18


func _contact_blob(slot: int, x: float, z: float, width: float, depth: float, alpha: float) -> void:
	if contact == null:
		return
	var basis := Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(width, depth, 1.0))
	contact.multimesh.set_instance_transform(slot, Transform3D(basis, Vector3(x, _contact_floor, z)))
	contact.multimesh.set_instance_color(slot, Color(1, 1, 1, alpha))


func _setup_blood() -> void:
	_blood_rng.seed = 0xA11CE
	blood_floor = _blood_layer(260)
	blood_wall = _blood_layer(120)


func _blood_layer(count: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	mm.mesh = quad
	mm.instance_count = count
	var slot := 0
	while slot < count:
		mm.set_instance_transform(slot, _blood_hidden)
		mm.set_instance_color(slot, Color(0.3, 0.02, 0.03, 1.0))
		slot += 1
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## Bullet/melee hit: blood on the floor and on the backdrop, plus (later) a hole.
func blood_hit(world_point: Vector3, amount: float) -> void:
	var drops := 4 + int(amount * 5.0)
	var i := 0
	while i < drops:
		var sx: float = world_point.x + _blood_rng.randf_range(-14.0, 14.0)
		var size: float = _blood_rng.randf_range(2.5, 7.5) * (0.6 + amount * 0.5)
		var yaw: float = _blood_rng.randf_range(-PI, PI)
		var basis := Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, yaw)
		basis = basis.scaled(Vector3(size, size, size))
		var pos := Vector3(sx, -float(main.GROUND_Y) + 0.35, world_point.z + _blood_rng.randf_range(-6.0, 10.0))
		blood_floor.multimesh.set_instance_transform(blood_floor_slot, Transform3D(basis, pos))
		blood_floor.multimesh.set_instance_color(blood_floor_slot, Color(0.34, 0.02, 0.035) * _blood_rng.randf_range(0.7, 1.15))
		blood_floor_slot = (blood_floor_slot + 1) % blood_floor.multimesh.instance_count
		i += 1
	if _blood_rng.randf() < 0.45:
		var wall_size: float = _blood_rng.randf_range(4.0, 11.0) * (0.6 + amount * 0.5)
		var wall_basis := Basis().scaled(Vector3(wall_size, wall_size, wall_size)).rotated(Vector3.BACK, _blood_rng.randf_range(-0.6, 0.6))
		var wall_pos := Vector3(world_point.x + _blood_rng.randf_range(-10.0, 10.0), -float(main.GROUND_Y) + _blood_rng.randf_range(4.0, 55.0), Z_BACK + 6.0)
		blood_wall.multimesh.set_instance_transform(blood_wall_slot, Transform3D(wall_basis, wall_pos))
		blood_wall.multimesh.set_instance_color(blood_wall_slot, Color(0.30, 0.02, 0.03) * _blood_rng.randf_range(0.7, 1.1))
		blood_wall_slot = (blood_wall_slot + 1) % blood_wall.multimesh.instance_count


## Death: a pool where the body fell.
func blood_pool(world_point: Vector3) -> void:
	var i := 0
	while i < 5:
		var size: float = _blood_rng.randf_range(10.0, 26.0)
		var basis := Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, _blood_rng.randf_range(-PI, PI)).scaled(Vector3(size, size, size))
		var pos := Vector3(world_point.x + _blood_rng.randf_range(-18.0, 18.0), -float(main.GROUND_Y) + 0.4, world_point.z + _blood_rng.randf_range(-10.0, 12.0))
		blood_floor.multimesh.set_instance_transform(blood_floor_slot, Transform3D(basis, pos))
		blood_floor.multimesh.set_instance_color(blood_floor_slot, Color(0.28, 0.015, 0.03) * _blood_rng.randf_range(0.8, 1.2))
		blood_floor_slot = (blood_floor_slot + 1) % blood_floor.multimesh.instance_count
		i += 1


func sync(delta: float) -> void:
	if main.camera == null:
		return
	# the orthographic camera mirrors the 2D one exactly, so both layers line up
	var zoom: float = main.camera.zoom.y if main.camera.zoom.y != 0.0 else 1.0
	var view_h: float = float(main.get_viewport().size.y)
	var cx: float = main.camera.position.x
	var cy: float = -main.camera.position.y
	if use_perspective:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = fov_deg
	else:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = view_h / zoom
	if use_perspective:
		var wanted: float = view_h / zoom * 0.5
		cam_dist = wanted / maxf(0.05, tan(deg_to_rad(fov_deg * 0.5)))
	var pitch := deg_to_rad(pitch_deg)
	cam.position = Vector3(cx, cy + sin(pitch) * cam_dist, cos(pitch) * cam_dist)
	cam.look_at(Vector3(cx, cy, 0.0), Vector3.UP)

	var player: Node = main.player
	if player != null and player_actor != null:
		var feet: float = player.position.y + float(player.h) * 0.5
		player_actor.position = to_3d(player.position.x, feet, Z_PLAYER)
		_contact_blob(CONTACT_SLOTS - 1, player.position.x, Z_PLAYER + 2.0, 32.0, 18.0, 1.0)
		var facing: float = 1.0 if cos(float(player.aim_angle)) >= 0.0 else -1.0
		player_actor.rotation.y = facing * char_yaw
		if gun_root != null:
			# the gun follows the real aim angle, not just left/right: the 2D angle
			# maps to the view plane as (cos, -sin) because 2D y points down
			var aim: float = float(player.aim_angle)
			var base_yaw: float = 0.0 if facing >= 0.0 else PI
			gun_root.rotation.y = base_yaw - player_actor.rotation.y
			# facing left the barrel is Ry(PI) * +x, so the tilt axis is mirrored:
			# phi = -aim when facing right, phi = aim + PI when facing left
			gun_root.rotation.z = -aim if facing >= 0.0 else aim + PI
		if muzzle_flash != null:
			var firing: bool = float(main.muzzle) > 0.0 and String(main.state) == "playing"
			muzzle_flash.visible = firing
			if firing:
				var tip: Vector3 = gun_root.global_transform * Vector3(19.0, 0.0, 0.0)
				muzzle_flash.global_position = tip
				muzzle_flash.scale = Vector3.ONE * (0.75 + randf() * 0.5)
		_animate(player_actor, main.sim_time * 6.0 if player.vx != 0.0 else 0.0, 0.16)

	var horde: Node = main.horde
	if horde == null:
		return
	var count: int = horde.count()
	while actors.size() < count:
		var variant: int = horde.variant_of(actors.size())
		var actor := templates[variant].duplicate() as Node3D
		_set_shadows(actor, false)
		actor.visible = false
		add_child(actor)
		actors.append(actor)
		actor_lost.append(0)
		actor_alpha.append(1.0)
		unique.append(0)
		flash_time.append(0.0)

	var i := 0
	while i < count:
		var actor: Node3D = actors[i]
		var alive: bool = horde.is_alive(i)
		if alive:
			if actor.has_meta("gibbed"):
				# the slot was a corpse before: reset pose and allow gibs again
				actor.remove_meta("gibbed")
				actor.scale = Vector3.ONE
				actor.rotation.z = 0.0
				actor_alpha[i] = 1.0
			var zj := _z_jitter(i)
			actor.position = to_3d(horde.x_of(i), horde.y_of(i) + 20.0, Z_ZOMBIE + zj)
			_contact_blob(i, horde.x_of(i), Z_ZOMBIE + zj + 2.0, 24.0, 14.0, 0.9)
			actor.visible = true
			actor.rotation.y = horde.facing_of(i) * char_yaw
			_apply_limbs(actor, horde.limb_mask(i), i)
			_animate(actor, horde.phase_of(i), 0.28)
			if i < flash_time.size() and flash_time[i] > 0.0:
				flash_time[i] -= delta
				_set_part_material(actor, flash_mat)
			else:
				_set_part_material(actor, _body_material(horde.variant_of(i)))
		elif actor.visible:
			# corpse: fall over, shrink, disappear
			if not actor.has_meta("gibbed"):
				actor.set_meta("gibbed", true)
				_gib_burst(i)
				# a body that died while losing a limb still has to lose it
				_apply_limbs(actor, horde.limb_mask(i), i)
			actor.rotation.z = move_toward(actor.rotation.z, 1.45, delta * 4.0)
			actor_alpha[i] = maxf(0.0, actor_alpha[i] - delta * 1.6)
			actor.scale = Vector3.ONE * (0.85 + 0.15 * actor_alpha[i])
			if actor_alpha[i] <= 0.0:
				actor.visible = false
		i += 1

	_update_debris(delta)


func _apply_limbs(actor: Node3D, mask: int, index: int) -> void:
	var names := ["head", "torso", "armL", "armR", "legL", "legR"]
	var limb := 0
	while limb < 6:
		var node := actor.get_node_or_null(names[limb]) as Node3D
		if node != null:
			var attached: bool = (mask & (1 << limb)) != 0
			if node.visible and not attached:
				actor_lost[index] |= 1 << limb
				var variant: int = 0
				if main.horde != null:
					variant = int(main.horde.variant_of(index))
				_shatter_limb(node, variant, String(names[limb]))
				_spawn_debris(node)
			node.visible = attached
		limb += 1


func _animate(actor: Node3D, phase: float, amount: float) -> void:
	var swing := sin(phase) * amount
	var arm_l := actor.get_node_or_null("armL") as Node3D
	var arm_r := actor.get_node_or_null("armR") as Node3D
	var leg_l := actor.get_node_or_null("legL") as Node3D
	var leg_r := actor.get_node_or_null("legR") as Node3D
	if arm_l != null:
		arm_l.rotation.x = swing
	if arm_r != null:
		arm_r.rotation.x = -swing
	if leg_l != null:
		leg_l.rotation.x = -swing * 0.8
	if leg_r != null:
		leg_r.rotation.x = swing * 0.8


## Voxel chunks of the body flying off on death - the 3D half of the gore.
## Debris is capped: 90 chunks cost 90 draw calls and drop the software renderer
## to single digits on its own.
func _add_debris(node: Node3D) -> void:
	debris.append(node)
	while debris.size() > DEBRIS_CAP:
		var old: Node3D = debris.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func _gib_burst(index: int) -> void:
	var variant: int = int(main.horde.variant_of(index)) % PALETTES.size()
	var palette: Dictionary = PALETTES[variant]
	var keys := ["head", "torso", "arms", "legs"]
	var origin: Vector3 = actors[index].position
	var i := 0
	while i < 6:
		var key: String = keys[randi() % keys.size()]
		var col: Color = palette[key]
		var size := 2.5 + randf() * 4.0
		var mesh := BoxMesh.new()
		mesh.size = Vector3(size, size, size)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col.darkened(0.15)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		node.material_override = mat
		node.position = origin + Vector3(randf_range(-9.0, 9.0), randf_range(12.0, 32.0), randf_range(-2.0, 10.0))
		add_child(node)
		node.set_meta("vel", Vector3(randf_range(-110.0, 110.0), randf_range(55.0, 150.0), randf_range(-40.0, 40.0)))
		node.set_meta("spin", Vector3(randf_range(-7.0, 7.0), randf_range(-7.0, 7.0), randf_range(-7.0, 7.0)))
		node.set_meta("life", 2.4)
		_add_debris(node)
		i += 1


## Chunks of a limb that just came off: the 3D half of dismemberment.
func _shatter_limb(source: Node3D, variant: int, part_name: String) -> void:
	var palette: Dictionary = PALETTES[variant % PALETTES.size()]
	var key := "head"
	if part_name.begins_with("arm"):
		key = "arms"
	elif part_name.begins_with("leg"):
		key = "legs"
	elif part_name == "torso":
		key = "torso"
	var col: Color = palette[key]
	var origin: Vector3 = (source as Node3D).global_position
	var i := 0
	while i < 3:
		var size := 2.0 + randf() * 3.0
		var mesh := BoxMesh.new()
		mesh.size = Vector3(size, size * 1.6, size)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col.darkened(0.2 + randf() * 0.2)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		node.material_override = mat
		node.position = origin + Vector3(randf_range(-4.0, 4.0), randf_range(-6.0, 6.0), randf_range(-3.0, 5.0))
		add_child(node)
		node.set_meta("vel", Vector3(randf_range(-120.0, 120.0), randf_range(40.0, 140.0), randf_range(-30.0, 30.0)))
		node.set_meta("spin", Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0)))
		node.set_meta("life", 2.0)
		_add_debris(node)
		i += 1


func _spawn_debris(source: Node3D) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = (source as MeshInstance3D).mesh
	piece.material_override = flat
	piece.global_position = source.global_position
	piece.scale = source.scale
	add_child(piece)
	piece.set_meta("vel", Vector3(randf_range(-60, 60), randf_range(80, 160), randf_range(-20, 40)))
	piece.set_meta("spin", Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3)))
	piece.set_meta("life", 2.2)
	debris.append(piece)


## Hit hook from the gameplay: blood on the surface plus a real voxel hole,
## as long as the carve budget lasts.
func hit_fx(index: int, at_2d: Vector2, amount: float) -> void:
	var world := Vector3(at_2d.x, -at_2d.y, Z_ZOMBIE + 4.0)
	blood_hit(world, amount)
	carve_actor(index, world)
	if index >= 0 and index < flash_time.size():
		flash_time[index] = 0.07
	# small pieces fly out of every hit, so shooting looks like it is breaking
	# the body instead of only painting the floor
	var variant: int = 0
	if main.horde != null:
		variant = int(main.horde.variant_of(index))
	var palette: Dictionary = PALETTES[variant % PALETTES.size()]
	var i := 0
	while i < 2:
		var size := 1.6 + randf() * 2.2
		var mesh := BoxMesh.new()
		mesh.size = Vector3(size, size, size)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = (palette["torso"] as Color).darkened(0.25)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		node.material_override = mat
		node.position = world + Vector3(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), 0.0)
		add_child(node)
		node.set_meta("vel", Vector3(randf_range(-90.0, 90.0), randf_range(30.0, 120.0), randf_range(-20.0, 20.0)))
		node.set_meta("spin", Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)))
		node.set_meta("life", 1.6)
		_add_debris(node)
		i += 1
	if main.horde != null and main.horde.has_method("nudge"):
		var dir: float = 1.0 if at_2d.x >= float(main.player.position.x) else -1.0
		main.horde.nudge(index, dir * 1.2)


## Bodies the player can actually see: alive plus corpses still fading.
func visible_bodies() -> int:
	var total := 0
	var horde: Node = main.horde
	if horde != null:
		total = horde.alive_count()
	var i := 0
	while i < actors.size():
		if actor_alpha[i] > 0.05 and actors[i].visible and (horde == null or not horde.is_alive(i)):
			total += 1
		i += 1
	return total


## Used by the perspective comparison: pitch, body yaw, projection.
func set_view(new_pitch: float, new_yaw: float, perspective: bool, new_fov: float) -> void:
	pitch_deg = new_pitch
	char_yaw = new_yaw
	use_perspective = perspective
	fov_deg = new_fov


func blood_from_2d(at_2d: Vector2, amount: float) -> void:
	blood_hit(Vector3(at_2d.x, -at_2d.y, Z_ZOMBIE), amount)


func pool_from_2d(at_2d: Vector2) -> void:
	blood_pool(Vector3(at_2d.x, -at_2d.y, Z_ZOMBIE))


func carve_actor(index: int, world_point: Vector3) -> void:
	if index < 0 or index >= actors.size():
		return
	var horde: Node = main.horde
	if horde == null or not horde.is_alive(index):
		return
	if unique[index] == 0:
		_make_unique(index, horde.variant_of(index))
	var body: Node3D = actors[index]
	body.carve(world_point, 6.0)


func _make_unique(index: int, variant: int) -> void:
	if unique_order.size() >= CARVE_BUDGET:
		# recycle a dead body's slot first: replacing a live carved zombie with a
		# fresh mesh healed it and looked like a pop
		var pick := -1
		for candidate in unique_order:
			if main.horde != null and not main.horde.is_alive(candidate):
				pick = candidate
				break
		if pick >= 0:
			unique_order.erase(pick)
		else:
			pick = unique_order.pop_front()
		_restore_plain(pick)
	var body := VoxelBodyScript.new()
	body.clone_from(templates[variant])
	_set_shadows(body, false)
	var old_actor: Node3D = actors[index]
	body.position = old_actor.position
	body.rotation = old_actor.rotation
	add_child(body)
	old_actor.queue_free()
	actors[index] = body
	unique[index] = 1
	unique_order.append(index)


func _body_material(variant: int) -> Material:
	var body: Node3D = templates[int(variant) % templates.size()]
	return body.get("material")


func _set_part_material(actor: Node3D, mat: Material) -> void:
	if mat == null:
		return
	for child in actor.get_children():
		if child is MeshInstance3D and child.name != "":
			var mi := child as MeshInstance3D
			if mi.material_override != mat:
				mi.material_override = mat


func _set_shadows(body: Node3D, enabled: bool) -> void:
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in body.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).cast_shadow = mode


func _restore_plain(index: int) -> void:
	var horde: Node = main.horde
	var variant: int = horde.variant_of(index) if horde != null else 0
	var fresh := templates[variant].duplicate() as Node3D
	var old_actor: Node3D = actors[index]
	fresh.position = old_actor.position
	fresh.rotation = old_actor.rotation
	fresh.visible = old_actor.visible
	add_child(fresh)
	old_actor.queue_free()
	actors[index] = fresh
	unique[index] = 0


## Small per-zombie depth spread: identical z made a crowd look like one sprite.
func _z_jitter(index: int) -> float:
	var hashed := (index * 2654435761) & 0xFF
	return (float(hashed) / 255.0 - 0.5) * 12.0


func _update_debris(delta: float) -> void:
	if debris.is_empty():
		return
	var gone: Array[Node3D] = []
	for node in debris:
		var vel: Vector3 = node.get_meta("vel", Vector3.ZERO)
		var spin: Vector3 = node.get_meta("spin", Vector3.ZERO)
		var life: float = node.get_meta("life", 0.0)
		vel.y -= 320.0 * delta
		node.position += vel * delta
		node.rotation += spin * delta
		if node.position.y < -float(main.GROUND_Y) + 2.0:
			node.position.y = -float(main.GROUND_Y) + 2.0
			vel.y = absf(vel.y) * 0.3
			node.set_meta("vel", vel)
		life -= delta
		node.set_meta("life", life)
		if life < 0.5:
			node.scale = node.scale * (1.0 - delta * 2.0)
		if life <= 0.0:
			gone.append(node)
	for node in gone:
		debris.erase(node)
		node.queue_free()
