extends Node3D
## Headless-verifiable check that all six voxel face directions actually render.

const VoxelBodyScript := preload("res://scripts/voxel_body.gd")

var body: Node3D
var cam: Camera3D


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.0, 0.0, 0.0))
	body = VoxelBodyScript.new()
	body.build_humanoid({"head": Color(0.4, 0.7, 0.4), "torso": Color(0.3, 0.5, 0.3)}, true)
	body.debug_faces = true
	body.rotation.y = 0.62
	add_child(body)
	body.rebuild_all()

	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 70.0
	add_child(cam)
	cam.position = Vector3(0.0, 26.0, 120.0)
	cam.look_at(Vector3(0.0, 22.0, 0.0))


func capture(path: String) -> Dictionary:
	var image := get_viewport().get_texture().get_image()
	image.save_png(path)
	var counts := {}
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var c := image.get_pixel(x, y)
			if c.r < 0.15 and c.g < 0.15 and c.b < 0.15:
				continue
			var key := "%d%d%d" % [int(c.r > 0.5), int(c.g > 0.5), int(c.b > 0.5)]
			counts[key] = int(counts.get(key, 0)) + 1
	return {"size": [image.get_width(), image.get_height()], "colors": counts}
