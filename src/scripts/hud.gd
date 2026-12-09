extends CanvasLayer
## HUD in the canvas style: dark pills on a thin top bar, green health bar,
## wave / body / kill counters, weapon + grenade pills, centre banner.

var hp_bar: ColorRect
var hp_bar_bg: ColorRect
var hp_text: Label
var wave_text: Label
var alive_text: Label
var kills_text: Label
var weapon_text: Label
var weapon_icon: TextureRect
var ammo_text: Label
var reload_bg: ColorRect
var reload_fill: ColorRect
var banner: Label
var banner_timer := 0.0
var fps_text: Label
var stick_move: Control
var stick_aim: Control
var grenade_text: Label
var wire_text: Label
var sound_btn: Button
var prev_btn: Button
var next_btn: Button
var vignette: TextureRect


func _ready() -> void:
	layer = 20
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root)

	# hurt vignette sits behind every HUD element
	vignette = TextureRect.new()
	vignette.texture = _make_vignette()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.modulate = Color(1, 1, 1, 0)
	root.add_child(vignette)

	# top hairline with the green tick from the canvas HUD
	var bar := ColorRect.new()
	bar.color = Color(0.35, 0.35, 0.42, 0.55)
	bar.position = Vector2(0, 10)
	bar.size = Vector2(780, 1)
	root.add_child(bar)
	var tick := ColorRect.new()
	tick.color = Color("#30d158")
	tick.position = Vector2(14, 4)
	tick.size = Vector2(3, 13)
	root.add_child(tick)

	# HP pill
	var hp_pill := _pill(root, Vector2(24, 18), Vector2(206, 34))
	var hp_label := _label(hp_pill, Vector2(12, 8), 12, Color(0.62, 0.62, 0.68))
	hp_label.text = "HP"
	hp_bar_bg = ColorRect.new()
	hp_bar_bg.color = Color(0.05, 0.05, 0.08, 0.95)
	hp_bar_bg.position = Vector2(40, 13)
	hp_bar_bg.size = Vector2(118, 8)
	hp_pill.add_child(hp_bar_bg)
	hp_bar = ColorRect.new()
	hp_bar.color = Color("#30d158")
	hp_bar.position = Vector2(40, 13)
	hp_bar.size = Vector2(118, 8)
	hp_pill.add_child(hp_bar)
	hp_text = _label(hp_pill, Vector2(164, 8), 12, Color(0.95, 0.95, 0.97))

	# counters
	var wave_pill := _pill(root, Vector2(238, 18), Vector2(96, 34))
	_labels_in(wave_pill, "WAVE")
	wave_text = _centre_label(wave_pill, 15, Color(0.97, 0.97, 0.99), 96.0)

	var body_pill := _pill(root, Vector2(342, 18), Vector2(120, 34))
	_labels_in(body_pill, "ZOMBIES")
	alive_text = _centre_label(body_pill, 15, Color(0.97, 0.97, 0.99), 120.0)

	var kill_pill := _pill(root, Vector2(470, 18), Vector2(96, 34))
	_labels_in(kill_pill, "KILLS")
	kills_text = _centre_label(kill_pill, 15, Color(0.97, 0.97, 0.99), 96.0)

	# weapon pill (bottom right, like the touch action button)
	var wp_pill := _pill(root, Vector2(498, 408), Vector2(142, 46), Color("#0a84ff"), 0.20)
	weapon_text = _label(wp_pill, Vector2(10, 6), 14, Color("#4da3ff"))
	ammo_text = _label(wp_pill, Vector2(10, 24), 12, Color(0.85, 0.9, 1.0))
	weapon_icon = TextureRect.new()
	weapon_icon.position = Vector2(100, 10)
	weapon_icon.size = Vector2(36, 18)
	weapon_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	weapon_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	weapon_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	wp_pill.add_child(weapon_icon)
	reload_bg = ColorRect.new()
	reload_bg.color = Color(0.1, 0.16, 0.25, 0.9)
	reload_bg.position = Vector2(10, 40)
	reload_bg.size = Vector2(122, 4)
	reload_bg.visible = false
	wp_pill.add_child(reload_bg)
	reload_fill = ColorRect.new()
	reload_fill.color = Color("#4da3ff")
	reload_fill.position = Vector2(10, 40)
	reload_fill.size = Vector2(0, 4)
	wp_pill.add_child(reload_fill)

	# weapon prev / next buttons, big enough for a thumb
	prev_btn = _touch_button(root, Vector2(452, 408), Vector2(42, 46), "<")
	next_btn = _touch_button(root, Vector2(712, 408), Vector2(42, 46), ">")
	var gr_pill := _pill(root, Vector2(646, 408), Vector2(60, 46), Color("#ff9f0a"), 0.22)
	grenade_text = _centre_label(gr_pill, 16, Color("#ffb340"), 60.0)
	grenade_text.position.y = 12

	# wire charge sits above the grenade pill, like the canvas action cluster
	var wire_pill := _pill(root, Vector2(398, 408), Vector2(46, 46), Color("#c2c6cf"), 0.22)
	wire_text = _centre_label(wire_pill, 16, Color("#d8dbe2"), 46.0)
	wire_text.position.y = 10
	var wire_cap := Label.new()
	wire_cap.text = "WIRE"
	wire_cap.position = Vector2(0, 30)
	wire_cap.size = Vector2(46, 12)
	wire_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wire_cap.add_theme_font_size_override("font_size", 8)
	wire_cap.add_theme_color_override("font_color", Color(0.6, 0.62, 0.68))
	wire_pill.add_child(wire_cap)
	wire_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	sound_btn = Button.new()
	sound_btn.text = "SND"
	sound_btn.position = Vector2(706, 18)
	sound_btn.size = Vector2(50, 34)
	sound_btn.focus_mode = Control.FOCUS_NONE
	sound_btn.add_theme_font_size_override("font_size", 11)
	var sbs := StyleBoxFlat.new()
	sbs.bg_color = Color(0.03, 0.03, 0.05, 0.72)
	sbs.border_color = Color(1, 1, 1, 0.10)
	sbs.set_border_width_all(1)
	sbs.set_corner_radius_all(9)
	sound_btn.add_theme_stylebox_override("normal", sbs)
	sound_btn.add_theme_stylebox_override("hover", sbs)
	sound_btn.add_theme_stylebox_override("pressed", sbs)
	sound_btn.add_theme_color_override("font_color", Color(0.80, 0.82, 0.86))
	root.add_child(sound_btn)

	banner = _label(root, Vector2(0, 120), 30, Color(0.93, 0.93, 0.95, 0.92))
	banner.size = Vector2(780, 44)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.visible = false

	fps_text = _label(root, Vector2(672, 468), 11, Color(0.42, 0.42, 0.46))

	stick_move = Control.new()
	stick_move.set_script(load("res://scripts/stick.gd"))
	stick_move.visible = false
	root.add_child(stick_move)
	stick_aim = Control.new()
	stick_aim.set_script(load("res://scripts/stick.gd"))
	stick_aim.base_color = Color(0.35, 0.65, 1.0, 0.45)
	stick_aim.visible = false
	root.add_child(stick_aim)


func _touch_button(parent: Control, pos: Vector2, size: Vector2, text: String) -> Button:
	var b := Button.new()
	b.position = pos
	b.size = size
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.05, 0.80)
	sb.border_color = Color(0.35, 0.65, 1.0, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(9)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	parent.add_child(b)
	return b


func _pill(parent: Control, pos: Vector2, size: Vector2, border: Color = Color(1, 1, 1, 0.10), border_a: float = 0.10) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.05, 0.72)
	sb.border_color = Color(border.r, border.g, border.b, border_a)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(9)
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	return p


func _centre_label(pill: Panel, size: int, col: Color, width: float) -> Label:
	var l := Label.new()
	l.position = Vector2(0, 14)
	l.size = Vector2(width, 20)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(l)
	return l


func _labels_in(pill: Panel, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.position = Vector2(8, 4)
	l.add_theme_font_size_override("font_size", 9)
	l.add_theme_color_override("font_color", Color(0.55, 0.55, 0.6))
	pill.add_child(l)


func _make_vignette() -> Texture2D:
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx: float = (float(x) - n * 0.5) / (n * 0.5)
			var dy: float = (float(y) - n * 0.5) / (n * 0.5)
			var d: float = clampf(sqrt(dx * dx + dy * dy) - 0.45, 0.0, 1.0) / 0.55
			img.set_pixel(x, y, Color(0.5, 0.0, 0.02, pow(d, 2.0) * 0.95))
	return ImageTexture.create_from_image(img)


func _label(parent: Control, pos: Vector2, size: int, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func update_hud(p, wid: String = "") -> void:
	if p == null:
		return
	var frac: float = clampf(p.hp / p.max_hp, 0.0, 1.0)
	if vignette != null:
		var hurt: float = clampf((0.55 - frac) / 0.55, 0.0, 1.0)
		var pulse: float = 0.85 + 0.15 * sin(Time.get_ticks_msec() / 160.0)
		vignette.modulate = Color(1, 1, 1, hurt * 0.85 * pulse)
	hp_bar.size.x = 118.0 * frac
	hp_bar.color = Color("#30d158")
	if frac <= 0.5:
		hp_bar.color = Color("#ff9f0a")
	if frac <= 0.25:
		hp_bar.color = Color("#ff453a")
	hp_text.text = "%d" % int(ceil(p.hp))


func set_wire(charges: int) -> void:
	if wire_text == null:
		return
	wire_text.text = str(charges)
	wire_text.add_theme_color_override("font_color", Color("#d8dbe2") if charges > 0 else Color(0.45, 0.45, 0.5))


func show_stick(is_aim: bool, origin: Vector2, vec: Vector2) -> void:
	var knob: Control = stick_aim if is_aim else stick_move
	knob.visible = true
	knob.position = origin - knob.size * 0.5
	knob.set_vec(vec)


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
