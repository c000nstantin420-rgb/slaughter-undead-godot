extends Node2D
## Measures the Rust horde backend on this machine, escalating counts.
##
##   godot --path . --headless rust_horde_bench.tscn      (logic only)
##   godot --path . rust_horde_bench.tscn                 (rendering)
##
## Prints RESULT lines as JSON plus BENCH_DONE; quits itself.

const COUNTS := [500, 1000, 2000, 4000]
const HOLD_SEC := 4.0
const WARMUP_SEC := 0.8
const VIEW := Rect2(0, 0, 640, 360)

var horde: Node2D
var count_index := 0
var phase := "warmup"
var phase_t := 0.0
var fps_samples: Array[float] = []
var angle := 0.0
var player: Node2D


func _ready() -> void:
	if not ClassDB.class_exists("HordeRenderer"):
		push_error("HordeRenderer is missing: build the Rust extension (cd rust && cargo build --release) and restart")
		get_tree().quit(1)
		return
	horde = ClassDB.instantiate("HordeRenderer")
	add_child(horde)
	horde.configure(COUNTS[COUNTS.size() - 1])
	horde.set_cull_rect(VIEW)
	player = Node2D.new()
	player.position = VIEW.get_center()
	add_child(player)
	_spawn(COUNTS[0])
	Engine.max_fps = 0
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _spawn(n: int) -> void:
	horde.clear()
	horde.spawn_burst(n, VIEW.grow(-20.0))


func _process(delta: float) -> void:
	angle += delta * 0.9
	var target := VIEW.get_center() + Vector2(cos(angle) * 110.0, sin(angle) * 70.0)
	player.position = target
	horde.set_target(target)

	fps_samples.append(Engine.get_frames_per_second())
	phase_t += delta
	if phase == "warmup" and phase_t >= WARMUP_SEC:
		phase = "hold"
		phase_t = 0.0
		fps_samples.clear()
	elif phase == "hold" and phase_t >= HOLD_SEC:
		_report()
		phase = "warmup"
		phase_t = 0.0
		count_index += 1
		if count_index >= COUNTS.size():
			print("BENCH_DONE")
			get_tree().quit()
			return
		_spawn(COUNTS[count_index])


func _report() -> void:
	var sorted := fps_samples.duplicate()
	sorted.sort()
	var median: float = sorted[sorted.size() / 2] if sorted.size() > 0 else 0.0
	print("RESULT %s" % JSON.stringify({
		"backend": "rust",
		"headless": DisplayServer.get_name() == "headless",
		"n": COUNTS[count_index],
		"fps_median": snappedf(median, 0.1),
		"frames": fps_samples.size(),
		"alive": horde.alive_count(),
		"drawn": horde.drawn(),
		"step_ms": snappedf(horde.step_ms(), 0.001),
	}))
