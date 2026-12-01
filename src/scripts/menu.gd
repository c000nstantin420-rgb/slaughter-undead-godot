extends CanvasLayer
## Main menu, pause overlay and death screen.

signal start_pressed
signal resume_pressed
signal restart_pressed

var menu_root: Control
var pause_root: Control
var over_root: Control
var over_title: Label
var over_sub: Label
var menu_bg: ColorRect
var title: Label
var subtitle: Label
var hint: Label


func _ready() -> void:
	layer = 30
	menu_root = _full_root()
	pause_root = _full_root()
	over_root = _full_root()

	# ---------- main menu ----------
	menu_bg = ColorRect.new()
	menu_bg.color = Color(0.05, 0.04, 0.05, 1.0)
	menu_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_root.add_child(menu_bg)

	title = _big_label(menu_root, "SLAUGHTER", 68, Color("#e51f26"), 92)
	title = _big_label(menu_root, "UNDEAD", 68, Color("#f2e9e0"), 152)
	subtitle = _big_label(menu_root, "ONE SURVIVOR. ONE ROAD. NO MERCY.", 13, Color(0.6, 0.55, 0.55), 236)
	var btn := Button.new()
	btn.text = "START ENDLESS MODE"
	btn.position = Vector2(260, 300)
	btn.size = Vector2(260, 54)
	_style_button(btn)
	btn.pressed.connect(func() -> void: start_pressed.emit())
	menu_root.add_child(btn)

	hint = _big_label(menu_root, "A/D move   •   SPACE jump   •   MOUSE aim   •   CLICK shoot", 12, Color(0.55, 0.5, 0.5), 380)
	_big_label(menu_root, "1-6 weapons   •   R reload   •   G grenade   •   ESC pause", 12, Color(0.45, 0.42, 0.42), 402)
	_big_label(menu_root, "v0.2.0 godot", 11, Color(0.35, 0.33, 0.33), 456)

	# ---------- pause ----------
	var pause_bg := ColorRect.new()
	pause_bg.color = Color(0.02, 0.02, 0.03, 0.82)
	pause_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_root.add_child(pause_bg)
	_big_label(pause_root, "PAUSED", 48, Color("#f2e9e0"), 170)
	var resume := Button.new()
	resume.text = "RESUME"
	resume.position = Vector2(290, 250)
	resume.size = Vector2(200, 46)
	_style_button(resume)
	resume.pressed.connect(func() -> void: resume_pressed.emit())
	pause_root.add_child(resume)
	_big_label(pause_root, "ESC", 12, Color(0.5, 0.47, 0.47), 310)
	pause_root.visible = false

	# ---------- game over ----------
	var over_bg := ColorRect.new()
	over_bg.color = Color(0.12, 0.01, 0.02, 0.86)
	over_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	over_root.add_child(over_bg)
	over_title = _big_label(over_root, "YOU DIED", 56, Color("#e51f26"), 150)
	over_sub = _big_label(over_root, "", 18, Color("#f2e9e0"), 230)
	var retry := Button.new()
	retry.text = "RETRY"
	retry.position = Vector2(290, 300)
	retry.size = Vector2(200, 50)
	_style_button(retry)
	retry.pressed.connect(func() -> void: restart_pressed.emit())
	over_root.add_child(retry)
	over_root.visible = false


func _full_root() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(c)
	return c


func _big_label(parent: Control, text: String, size: int, col: Color, y: int) -> Label:
	var l := Label.new()
	l.text = text
	l.position = Vector2(0, y)
	l.size = Vector2(780, size + 12)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	parent.add_child(l)
	return l


func _style_button(b: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#1b1216")
	normal.border_color = Color("#e51f26")
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(2)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color("#2c1418")
	hover.border_color = Color("#ff453a")
	hover.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", Color("#f2e9e0"))


func show_menu() -> void:
	menu_root.visible = true
	pause_root.visible = false
	over_root.visible = false


func show_game() -> void:
	menu_root.visible = false
	pause_root.visible = false
	over_root.visible = false


func show_pause(v: bool) -> void:
	pause_root.visible = v


func show_over(waves: int, kills: int) -> void:
	over_title.text = "YOU DIED"
	over_sub.text = "Waves survived: %d    Kills: %d" % [maxi(0, waves - 1), kills]
	over_root.visible = true
