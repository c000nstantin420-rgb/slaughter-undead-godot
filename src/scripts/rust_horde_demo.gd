extends Node2D
## Playable micro-demo for the Rust horde backend.
##
##   godot --path . rust_horde_demo.tscn
##
## WASD moves, the mouse aims, the gun fires itself. Everything about the horde —
## movement, separation, limb damage, drawing — happens in Rust; this script only
## feeds the target, the bullets and the player.

const HORDE_SIZE := 400
const BULLET_SPEED := 900.0
const BULLET_DAMAGE := 14.0
const FIRE_INTERVAL := 0.06
const PLAYER_SPEED := 210.0
const CONTACT_DAMAGE := 9.0
const MAX_HP := 100.0

var horde: Node2D
var player := Vector2(320, 260)
var aim := Vector2.RIGHT
var hp := MAX_HP
var kills := 0
var shoot_t := 0.0
var bullets: Array[Dictionary] = []
var hud: Label
var dead := false


func _ready() -> void:
	if not ClassDB.class_exists("HordeRenderer"):
		push_error("HordeRenderer missing: cd rust && cargo build --release, then restart the editor")
		return
	horde = ClassDB.instantiate("HordeRenderer")
	add_child(horde)
	horde.configure(HORDE_SIZE * 2)
	horde.spawn_burst(HORDE_SIZE, Rect2(40, 40, 560, 120))
	hud = Label.new()
	hud.position = Vector2(8, 6)
	hud.add_theme_color_override("font_color", Color(0.9, 0.95, 0.9))
	add_child(hud)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		aim = (get_global_mouse_position() - player).normalized()


func _process(delta: float) -> void:
	if horde == null or dead:
		return
	var move := Vector2(
		Input.get_axis("ui_left", "ui_right"),
		Input.get_axis("ui_up", "ui_down"),
	)
	player += move.normalized() * PLAYER_SPEED * delta
	player = player.clamp(Vector2(16, 16), Vector2(624, 344))
	horde.set_target(player)
	horde.set_cull_rect(Rect2(0, 0, 640, 360))

	# shooting
	shoot_t -= delta
	if shoot_t <= 0.0:
		shoot_t = FIRE_INTERVAL
		bullets.append({ "pos": player, "dir": aim, "life": 0.8 })

	for i in range(bullets.size() - 1, -1, -1):
		var b: Dictionary = bullets[i]
		var from: Vector2 = b["pos"]
		var to: Vector2 = from + b["dir"] * BULLET_SPEED * delta
		var hit: int = horde.damage_segment(from, to, 2.5, BULLET_DAMAGE)
		if hit >= 0:
			kills += 1
			bullets.remove_at(i)
			continue
		b["pos"] = to
		b["life"] -= delta
		if b["life"] <= 0.0 or to.x < 0 or to.x > 640 or to.y < 0 or to.y > 360:
			bullets.remove_at(i)

	if horde.enemies_near(player, 16.0) > 0:
		hp -= CONTACT_DAMAGE * delta
		if hp <= 0.0:
			hp = 0.0
			dead = true

	if horde.alive_count() < 40:
		horde.spawn_burst(120, Rect2(40, 30, 560, 60))

	hud.text = "fps %d   zombies %d   kills %d   hp %d   rust step %.2f ms" % [
		Engine.get_frames_per_second(), horde.alive_count(), kills, int(hp), horde.step_ms(),
	]
	queue_redraw()


func _draw() -> void:
	for b in bullets:
		var p: Vector2 = b["pos"]
		draw_line(p, p - b["dir"] * 9.0, Color(1.0, 0.92, 0.5), 1.5)
	draw_circle(player, 7.0, Color(0.35, 0.6, 1.0))
	draw_line(player, player + aim * 14.0, Color(0.8, 0.9, 1.0), 2.0)
	if dead:
		draw_rect(Rect2(0, 0, 640, 360), Color(0, 0, 0, 0.55))
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(250, 180), "DEAD - %d kills" % kills, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.9, 0.3, 0.3))
