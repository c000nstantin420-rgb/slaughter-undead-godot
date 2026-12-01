extends CanvasLayer
## HUD: health, wave, kills, weapon + ammo, banners. Mirrors the canvas HUD.

var hp_bar: ColorRect
var hp_bar_bg: ColorRect
var hp_text: Label
var wave_text: Label
var alive_text: Label
var kills_text: Label
var weapon_text: Label
var ammo_text: Label
var reload_bg: ColorRect
var reload_fill: ColorRect
var banner: Label
var banner_timer := 0.0
var fps_text: Label
var stick_move: ColorRect
var stick_aim: ColorRect


func _ready() -> void:
	layer = 20
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# health
	hp_bar_bg = ColorRect.new()
	hp_bar_bg.color = Color(0.12, 0.05, 0.06, 0.9)
	hp_bar_bg.position = Vector2(18, 18)
	hp_bar_bg.size = Vector2(210, 16)
	root.add_child(hp_bar_bg)

	hp_bar = ColorRect.new()
	hp_bar.color = Color("#e51f26")
	hp_bar.position = Vector2(20, 20)
	hp_bar.size = Vector2(206, 12)
	root.add_child(hp_bar)

	hp_text = _label(root, Vector2(20, 38), 12, Color(0.85, 0.75, 0.75))
	wave_text = _label(root, Vector2(300, 16), 20, Color("#f2e9e0"))
	alive_text = _label(root, Vector2(300, 42), 12, Color(0.72, 0.66, 0.66))
	kills_text = _label(root, Vector2(620, 16), 18, Color("#f2e9e0"))
	weapon_text = _label(root, Vector2(18, 430), 18, Color("#f2e9e0"))
	ammo_text = _label(root, Vector2(18, 452), 16, Color("#d8c9a0"))
	reload_bg = ColorRect.new()
	reload_bg.color = Color(0.1, 0.09, 0.1, 0.85)
	reload_bg.position = Vector2(120, 458)
	reload_bg.size = Vector2(120, 8)
	reload_bg.visible = false
	root.add_child(reload_bg)
	reload_fill = ColorRect.new()
	reload_fill.color = Color("#ffd36b")
	reload_fill.position = Vector2(121, 459)
	reload_fill.size = Vector2(0, 6)
	root.add_child(reload_fill)

	banner = _label(root, Vector2(0, 150), 34, Color("#f2e9e0"))
	banner.size = Vector2(780, 40)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.visible = false

	fps_text = _label(root, Vector2(700, 466), 11, Color(0.5, 0.48, 0.48))

	stick_move = ColorRect.new()
	stick_move.color = Color(0.9, 0.9, 0.95, 0.28)
	stick_move.size = Vector2(46, 46)
	stick_move.visible = false
	root.add_child(stick_move)
	stick_aim = ColorRect.new()
	stick_aim.color = Color(1.0, 0.35, 0.3, 0.30)
	stick_aim.size = Vector2(46, 46)
	stick_aim.visible = false
	root.add_child(stick_aim)


func _label(parent: Control, pos: Vector2, size: int, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(l)
	return l


func update_hud(p) -> void:
	if p == null:
		return
	var frac: float = clampf(p.hp / p.max_hp, 0.0, 1.0)
	hp_bar.size.x = 206.0 * frac
	hp_bar.color = Color("#e51f26").lerp(Color("#ffd36b"), clampf(frac * 1.4, 0.0, 1.0))
	hp_text.text = "HP %d" % int(ceil(p.hp))


func show_stick(is_aim: bool, origin: Vector2, vec: Vector2) -> void:
	var knob: ColorRect = stick_aim if is_aim else stick_move
	knob.visible = true
	knob.position = origin + vec * 46.0 - Vector2(23, 23)


func hide_stick(is_aim: bool) -> void:
	if is_aim:
		stick_aim.visible = false
	else:
		stick_move.visible = false


func show_banner(text: String, ms: float = 1600.0) -> void:
	banner.text = text
	banner.visible = true
	banner_timer = ms / 1000.0


func _process(delta: float) -> void:
	if banner_timer > 0.0:
		banner_timer -= delta
		if banner_timer <= 0.0:
			banner.visible = false
