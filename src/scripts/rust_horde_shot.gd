extends Node2D
## One-shot visual proof for the Rust horde: spawns 300 zombies, lets them walk
## for a moment, saves the framebuffer and quits.
##
##   DISPLAY=:0 LIBGL_ALWAYS_SOFTWARE=1 godot --path . rust_horde_shot.tscn

const OUT := "/tmp/horde_shot.png"

var horde: Node2D
var t := 0.0


func _ready() -> void:
	if not ClassDB.class_exists("HordeRenderer"):
		push_error("HordeRenderer missing")
		get_tree().quit(1)
		return
	horde = ClassDB.instantiate("HordeRenderer")
	add_child(horde)
	horde.configure(600)
	horde.spawn_burst(300, Rect2(40, 40, 560, 240))
	horde.set_target(Vector2(320, 300))
	horde.set_cull_rect(Rect2(0, 0, 640, 360))
	RenderingServer.set_default_clear_color(Color(0.07, 0.08, 0.09))


func _process(delta: float) -> void:
	t += delta
	if t > 2.0:
		var image := get_viewport().get_texture().get_image()
		image.save_png(OUT)
		print("SHOT_SAVED %s %dx%d" % [OUT, image.get_width(), image.get_height()])
		get_tree().quit()
