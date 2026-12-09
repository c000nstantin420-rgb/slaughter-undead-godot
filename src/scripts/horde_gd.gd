extends Node2D
## GDScript horde backend — same public API as the Rust `HordeRenderer`, so
## `main.gd` can run either one without touching a single call site.
##
## Why it exists: a GDExtension is a native library with no web build, so the
## browser needs a pure-GDScript horde. It keeps the two things that made the
## Rust version fast, in the language we have:
##   * state in flat Packed arrays (no node, no Dictionary per zombie),
##   * one MultiMesh for the whole crowd -> one draw call.
##
## Limbs are instances of a 1x1 QuadMesh scaled per instance, coloured per variant.

# head, torso, armL, armR, legL, legR
const LIMB_W := [16.0, 20.0, 8.0, 8.0, 9.0, 9.0]
const LIMB_H := [16.0, 24.0, 18.0, 18.0, 20.0, 20.0]
const LIMB_OX := [0.0, 0.0, -12.5, 12.5, -6.0, 6.0]
const LIMB_OY := [-30.0, -12.0, -16.0, -16.0, 10.0, 10.0]
const LIMB_HP := [30.0, 50.0, 20.0, 20.0, 25.0, 25.0]
const LIMB_MULT := [2.0, 1.0, 0.5, 0.5, 0.5, 0.5]

# normal, sprint, tank, crawler
const VAR_HP := [1.0, 0.8, 1.6, 0.75]
const VAR_SPEED := [62.0, 100.0, 40.0, 62.0]
const VAR_SCALE := [1.0, 0.92, 1.18, 0.95]
const ZCOL := [
	[Color(0.416, 0.690, 0.416), Color(0.290, 0.478, 0.290), Color(0.471, 0.753, 0.471), Color(0.471, 0.753, 0.471), Color(0.227, 0.353, 0.227), Color(0.227, 0.353, 0.227)],
	[Color(0.604, 0.659, 0.416), Color(0.416, 0.478, 0.267), Color(0.667, 0.729, 0.471), Color(0.667, 0.729, 0.471), Color(0.290, 0.353, 0.204), Color(0.290, 0.353, 0.204)],
	[Color(0.478, 0.541, 0.604), Color(0.282, 0.345, 0.416), Color(0.541, 0.604, 0.667), Color(0.541, 0.604, 0.667), Color(0.220, 0.282, 0.353), Color(0.220, 0.282, 0.353)],
	[Color(0.549, 0.604, 0.369), Color(0.361, 0.290, 0.227), Color(0.604, 0.659, 0.471), Color(0.604, 0.659, 0.471), Color(0.227, 0.180, 0.141), Color(0.227, 0.180, 0.141)],
]

# Each unordered pair is visited once: the own cell plus the four neighbours that
# come later in the dictionary order (right, below, below-right, below-left).
const PAIR_OFFSETS := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]
const SEPARATION_RADIUS := 15.5
const SEPARATION_PUSH := 40.0
const CELL := 20.0
const BODY_HALF_W := 7.0
const BODY_HALF_H := 16.0
const MAX_ZOMBIES := 2000

# --- state (struct of arrays, index = zombie) ---
var _n := 0
var _alive_total := 0
var _xs := PackedFloat32Array()
var _ys := PackedFloat32Array()
var _facing := PackedFloat32Array()
var _phase := PackedFloat32Array()
var _burn := PackedFloat32Array()
var _variant := PackedByteArray()
var _alive := PackedByteArray()
var _crawl := PackedByteArray()
var _hidden := PackedByteArray()
var _limb_hp := PackedFloat32Array()      # 6 per zombie
var _limb_on := PackedByteArray()         # 6 per zombie

# --- world ---
var _target := Vector2.ZERO
var _view := Rect2()
var _cull := false
var _ground_y := NAN
var _obstacles := PackedFloat32Array()
var _avoid := Vector2.ZERO
var _avoid_r := 0.0
var _speed_scale := 1.0
var active := true

# --- render ---
var _mm: MultiMesh
var _mmi: MultiMeshInstance2D
var _capacity := 0
var _last_used := 0
var _drawn := 0

# --- metrics ---
var _step_us := 0
var _sync_us := 0
var _last_hit := Vector2.ZERO
var _kills := PackedVector2Array()


# ------------------------------------------------------------------ public API

func configure(capacity: int) -> void:
	ensure(capacity)


func count() -> int:
	return _n


func alive_count() -> int:
	return _alive_total


func drawn() -> int:
	return _drawn


func step_ms() -> float:
	return float(_step_us) / 1000.0


func sync_ms() -> float:
	return float(_sync_us) / 1000.0


func last_hit() -> Vector2:
	return _last_hit


func take_kills() -> PackedVector2Array:
	var out := _kills
	_kills = PackedVector2Array()
	return out


func set_target(position: Vector2) -> void:
	_target = position


## Turn the 2D MultiMesh off when a 3D presenter draws the horde instead.
func set_rendering(enabled: bool) -> void:
	if _mmi != null:
		_mmi.visible = enabled


func set_active(value: bool) -> void:
	active = value


func set_speed_scale(value: float) -> void:
	_speed_scale = maxf(0.0, value)


func set_cull_rect(rect: Rect2) -> void:
	_view = rect
	_cull = rect.size.x > 0.0 and rect.size.y > 0.0


func set_ground(y: float) -> void:
	_ground_y = y


func set_obstacles(rects: PackedFloat32Array) -> void:
	_obstacles = rects


func set_avoid(position: Vector2, radius: float) -> void:
	_avoid = position
	_avoid_r = radius


func clear() -> void:
	_n = 0
	_alive_total = 0
	_kills = PackedVector2Array()
	_last_used = 0


func spawn_at(position: Vector2, variant: int) -> int:
	_spawn(position.x, position.y, clampi(variant, 0, 3))
	return _n - 1


func spawn_burst(amount: int, area: Rect2) -> int:
	var spawned := 0
	var i := 0
	while i < maxi(0, amount):
		var roll := randf()
		var variant := 0
		if roll < 0.16:
			variant = 2
		elif roll < 0.30:
			variant = 3
		elif roll < 0.50:
			variant = 1
		_spawn(area.position.x + randf() * area.size.x, area.position.y + randf() * area.size.y, variant)
		spawned += 1
		i += 1
	return spawned


## Bit i set = limb i is still attached (head, torso, armL, armR, legL, legR).
func limb_mask(index: int) -> int:
	if index < 0 or index >= _n:
		return 0
	var base := index * 6
	var mask := 0
	var limb := 0
	while limb < 6:
		if _limb_on[base + limb] == 1:
			mask |= 1 << limb
		limb += 1
	return mask


func variant_of(index: int) -> int:
	if index < 0 or index >= _n:
		return 0
	return _variant[index]


func phase_of(index: int) -> float:
	if index < 0 or index >= _n:
		return 0.0
	return _phase[index]


func facing_of(index: int) -> float:
	if index < 0 or index >= _n:
		return 1.0
	return _facing[index]


## Push a body back on hit: small, so separation does not fight it.
func nudge(index: int, dx: float) -> void:
	if index < 0 or index >= _n:
		return
	_xs[index] = clampf(_xs[index] + dx, 0.0, 40000.0)


func is_alive(index: int) -> bool:
	if index < 0 or index >= _n:
		return false
	return _alive[index] == 1


func x_of(index: int) -> float:
	if index < 0 or index >= _n:
		return 0.0
	return _xs[index]


func y_of(index: int) -> float:
	if index < 0 or index >= _n:
		return 0.0
	return _ys[index]


func positions() -> PackedVector2Array:
	var out := PackedVector2Array()
	var i := 0
	while i < _n:
		if _alive[i] == 1:
			out.append(Vector2(_xs[i], _ys[i]))
		i += 1
	return out


func enemies_near(center: Vector2, radius: float) -> int:
	var r2 := radius * radius
	var hits := 0
	var i := 0
	while i < _n:
		if _alive[i] == 1:
			var dx := _xs[i] - center.x
			var dy := _ys[i] - center.y
			if dx * dx + dy * dy <= r2:
				hits += 1
		i += 1
	return hits


func ignite(index: int, seconds: float) -> void:
	if index >= 0 and index < _n:
		_burn[index] = maxf(_burn[index], seconds)


func ignite_near(center: Vector2, radius: float, seconds: float) -> int:
	var r2 := radius * radius
	var n := 0
	var i := 0
	while i < _n:
		if _alive[i] == 1:
			var dx := _xs[i] - center.x
			var dy := _ys[i] - center.y
			if dx * dx + dy * dy <= r2:
				_burn[i] = maxf(_burn[i], seconds)
				n += 1
		i += 1
	return n


func damage_radius(center: Vector2, radius: float, damage: float) -> int:
	_last_hit = center
	var r2 := radius * radius
	var kills := 0
	var i := 0
	while i < _n:
		if _alive[i] == 1:
			var dx := _xs[i] - center.x
			var dy := _ys[i] - 12.0 - center.y
			if dx * dx + dy * dy <= r2:
				if _damage_limb(i, _pick_limb(i, center.x, center.y), damage):
					kills += 1
		i += 1
	return kills


func damage_segment(from: Vector2, to: Vector2, width: float, damage: float) -> int:
	var dx := to.x - from.x
	var dy := to.y - from.y
	var len2 := dx * dx + dy * dy
	if len2 <= 0.0001:
		return -1
	var best := -1
	var best_t := 2.0
	var limit := width + 12.0
	var limit2 := limit * limit
	var i := 0
	while i < _n:
		if _alive[i] == 1:
			var px := _xs[i] - from.x
			var py := _ys[i] - 12.0 - from.y
			var t := clampf((px * dx + py * dy) / len2, 0.0, 1.0)
			var cx := px - t * dx
			var cy := py - t * dy
			if cx * cx + cy * cy <= limit2 and t < best_t:
				best_t = t
				best = i
		i += 1
	if best >= 0:
		_last_hit = from + Vector2(dx, dy) * best_t
		_damage_limb(best, _pick_limb(best, _last_hit.x, _last_hit.y), damage)
	return best


# ------------------------------------------------------------------- internals

func _spawn(x: float, y: float, variant: int) -> void:
	if _n >= _capacity:
		ensure(_n + 1)
	var i := _n
	_n += 1
	_xs[i] = x
	_ys[i] = y
	_facing[i] = 1.0
	_phase[i] = randf() * TAU
	_burn[i] = 0.0
	_variant[i] = variant
	_alive[i] = 1
	_alive_total += 1
	_crawl[i] = 0
	var mult: float = VAR_HP[variant]
	var base := i * 6
	var limb := 0
	while limb < 6:
		_limb_hp[base + limb] = LIMB_HP[limb] * mult
		_limb_on[base + limb] = 1
		_mm.set_instance_color(base + limb, ZCOL[variant][limb])
		limb += 1


func _speed(i: int) -> float:
	var variant := _variant[i]
	var base: float = VAR_SPEED[variant]
	var base6 := i * 6
	var legs := _limb_on[base6 + 4] + _limb_on[base6 + 5]
	var arms := _limb_on[base6 + 2] + _limb_on[base6 + 3]
	var speed := base
	if legs == 0:
		speed = base * 0.35
	elif legs == 1:
		speed = base * 0.6
	if arms == 0 and legs > 0:
		speed *= 0.8
	if _crawl[i] == 1:
		speed = base * 0.45
	return speed


func _process(delta: float) -> void:
	if not active or _n == 0:
		return
	var t0 := Time.get_ticks_usec()
	_step(minf(delta, 0.1))
	var t1 := Time.get_ticks_usec()
	_sync()
	_step_us = t1 - t0
	_sync_us = Time.get_ticks_usec() - t1


func _step(dt: float) -> void:
	var tx := _target.x
	var ty := _target.y - 12.0
	var speed_scale := _speed_scale

	# spatial hash: neighbour cells only
	var grid := {}
	var i := 0
	while i < _n:
		if _alive[i] == 1:
			var key := Vector2i(int(_xs[i] / CELL), int(_ys[i] / CELL))
			var bucket = grid.get(key)
			if bucket == null:
				grid[key] = [i]
			else:
				bucket.append(i)
		i += 1

	i = 0
	while i < _n:
		if _alive[i] == 0:
			i += 1
			continue
		var dx := tx - _xs[i]
		var dy := ty - _ys[i]
		var dist := sqrt(dx * dx + dy * dy)
		if dist > 0.001:
			var variant := _variant[i]
			var base: float = VAR_SPEED[variant]
			var base6 := i * 6
			var legs := _limb_on[base6 + 4] + _limb_on[base6 + 5]
			var speed := base
			if legs == 0:
				speed = base * 0.35
			elif legs == 1:
				speed = base * 0.6
			elif _limb_on[base6 + 2] == 0 and _limb_on[base6 + 3] == 0:
				speed = base * 0.8
			if _crawl[i] == 1:
				speed = base * 0.45
			speed *= speed_scale
			var step := minf(speed * dt, dist)
			_xs[i] += dx / dist * step
			_ys[i] += dy / dist * step
			_facing[i] = 1.0 if dx >= 0.0 else -1.0
			_phase[i] += dt * (4.0 + speed * 0.05)
		if _burn[i] > 0.0:
			_burn[i] = maxf(0.0, _burn[i] - dt)
			var base6 := i * 6
			_limb_hp[base6 + 1] -= 5.0 * dt
			_limb_hp[base6] -= 2.0 * dt
			if _limb_hp[base6 + 1] <= 0.0 and _alive[i] == 1:
				_alive[i] = 0
				_alive_total -= 1
				_kills.append(Vector2(_xs[i], _ys[i]))
		i += 1

	# Crowd spacing without pair tests: every body is pushed away from the mean x
	# of its grid cell. Pairwise separation is O(k^2) per cell and a packed horde
	# put hundreds of bodies into one bucket - 36 ms per frame at 700. This is O(n)
	# and reads the same on screen, because the ground clamp already fixes y.
	var spacing := SEPARATION_RADIUS
	var push_k := minf(1.0, dt * 60.0) * 0.5
	for key in grid:
		var bucket = grid[key]
		var members: int = bucket.size()
		if members < 2:
			continue
		var mean_x := 0.0
		for idx in bucket:
			mean_x += _xs[idx]
		mean_x /= float(members)
		for idx in bucket:
			var dx := _xs[idx] - mean_x
			var adx := absf(dx)
			if adx >= spacing:
				continue
			var dir := 1.0 if dx >= 0.0 else -1.0
			_xs[idx] += dir * (spacing - adx) * push_k

	# obstacles: horizontal only (the ground owns y). Walking the rects through
	# the grid touches the few bodies near a crate instead of all N times 33 rects.
	if not _obstacles.is_empty():
		var count_rects := _obstacles.size() / 4
		var r := 0
		while r < count_rects:
			var o := r * 4
			var ox2 := _obstacles[o]
			var oy2 := _obstacles[o + 1]
			var ow := _obstacles[o + 2]
			var oh := _obstacles[o + 3]
			var c0 := Vector2i(int(ox2 / CELL), int(oy2 / CELL))
			var c1 := Vector2i(int((ox2 + ow) / CELL), int((oy2 + oh) / CELL))
			var cy := c0.y
			while cy <= c1.y:
				var cx := c0.x
				while cx <= c1.x:
					var cell = grid.get(Vector2i(cx, cy))
					if cell != null:
						for index in cell:
							if _alive[index] == 0:
								continue
							var left := _xs[index] - BODY_HALF_W
							var right := _xs[index] + BODY_HALF_W
							var top := _ys[index] - 10.0 - BODY_HALF_H
							var bottom := _ys[index] - 10.0 + BODY_HALF_H
							if right > ox2 and left < ox2 + ow and bottom > oy2 and top < oy2 + oh:
								var push_left := right - ox2
								var push_right := ox2 + ow - left
								if push_left < push_right:
									_xs[index] -= push_left
								else:
									_xs[index] += push_right
					cx += 1
				cy += 1
			r += 1

	# ground line
	if not is_nan(_ground_y):
		var ground := _ground_y - 20.0
		i = 0
		while i < _n:
			if _alive[i] == 1:
				_ys[i] = ground
			i += 1

	# keep out of the player
	if _avoid_r > 0.0:
		var ax := _avoid.x
		var ay := _avoid.y
		var ar2 := _avoid_r * _avoid_r
		i = 0
		while i < _n:
			if _alive[i] == 1:
				var dx := _xs[i] - ax
				var dy := _ys[i] - ay
				var d2 := dx * dx + dy * dy
				if d2 > 0.0001 and d2 < ar2:
					var d := sqrt(d2)
					_xs[i] = ax + dx / d * _avoid_r
					_ys[i] = ay + dy / d * _avoid_r
			i += 1


func _pick_limb(index: int, px: float, py: float) -> int:
	var base := index * 6
	var scale: float = VAR_SCALE[_variant[index]]
	var facing := _facing[index]
	var swing_src := sin(_phase[index])
	var best := 1
	var best_d := INF
	var limb := 0
	while limb < 6:
		if _limb_on[base + limb] == 1:
			var swing := 0.0
			if limb == 2:
				swing = -0.35 * swing_src
			elif limb == 3:
				swing = 0.35 * swing_src
			elif limb == 4:
				swing = 0.30 * swing_src
			elif limb == 5:
				swing = -0.30 * swing_src
			var ox: float = LIMB_OX[limb] * facing
			var oy: float = LIMB_OY[limb]
			var cs := cos(swing)
			var sn := sin(swing)
			var lx: float = _xs[index] + (ox * cs - oy * sn) * scale
			var ly: float = _ys[index] + (ox * sn + oy * cs) * scale
			var dx: float = absf(px - lx) - LIMB_W[limb] * scale * 0.5
			var dy: float = absf(py - ly) - LIMB_H[limb] * scale * 0.5
			var d: float = maxf(0.0, dx) + maxf(0.0, dy)
			if d < best_d:
				best_d = d
				best = limb
		limb += 1
	return best


func _damage_limb(index: int, limb: int, damage: float) -> bool:
	if _alive[index] == 0:
		return false
	var slot := index * 6 + limb
	if _limb_on[slot] == 0:
		return false
	_limb_hp[slot] -= damage * LIMB_MULT[limb]
	if _limb_hp[slot] > 0.0:
		return false
	_limb_on[slot] = 0
	var hidden := Transform2D(0.0, Vector2.ZERO, 0.0, Vector2(-9999.0, -9999.0))
	_mm.set_instance_transform_2d(slot, hidden)
	if limb == 0 or limb == 1:
		_alive[index] = 0
		_alive_total -= 1
		_kills.append(Vector2(_xs[index], _ys[index]))
		var base := index * 6
		var other := 0
		while other < 6:
			_mm.set_instance_transform_2d(base + other, hidden)
			other += 1
		_hidden[index] = 1
		return true
	if _limb_on[index * 6 + 4] == 0 and _limb_on[index * 6 + 5] == 0:
		_crawl[index] = 1
	return false


func _sync() -> void:
	if _mm == null:
		return
	var view_pos := _view.position
	var view_end := _view.position + _view.size
	var cull := _cull
	var hidden := Transform2D(0.0, Vector2.ZERO, 0.0, Vector2(-9999.0, -9999.0))
	var drawn_count := 0
	var i := 0
	while i < _n:
		var visible := _alive[i] == 1
		if visible and cull:
			visible = _xs[i] >= view_pos.x and _xs[i] <= view_end.x and _ys[i] >= view_pos.y and _ys[i] <= view_end.y
		if not visible:
			# dead bodies and off-screen bodies are parked once, not every frame
			if _hidden[i] == 0:
				var base_h := i * 6
				var limb_h := 0
				while limb_h < 6:
					_mm.set_instance_transform_2d(base_h + limb_h, hidden)
					limb_h += 1
				_hidden[i] = 1
			i += 1
			continue
		_hidden[i] = 0
		drawn_count += 1
		var base := i * 6
		var scale: float = VAR_SCALE[_variant[i]]
		var facing := _facing[i]
		var swing_src := sin(_phase[i])
		var zx := _xs[i]
		var zy := _ys[i]
		var limb2 := 0
		while limb2 < 6:
			if _limb_on[base + limb2] == 1:
				var swing := 0.0
				if limb2 == 2:
					swing = -0.35 * swing_src
				elif limb2 == 3:
					swing = 0.35 * swing_src
				elif limb2 == 4:
					swing = 0.30 * swing_src
				elif limb2 == 5:
					swing = -0.30 * swing_src
				var ox: float = LIMB_OX[limb2] * facing
				var oy: float = LIMB_OY[limb2]
				var cs := cos(swing)
				var sn := sin(swing)
				var lx: float = zx + (ox * cs - oy * sn) * scale
				var ly: float = zy + (ox * sn + oy * cs) * scale
				_mm.set_instance_transform_2d(base + limb2, Transform2D(swing, Vector2(LIMB_W[limb2] * scale, LIMB_H[limb2] * scale), 0.0, Vector2(lx, ly)))
			limb2 += 1
		i += 1
	var slot := _n * 6
	while slot < _last_used:
		_mm.set_instance_transform_2d(slot, hidden)
		slot += 1
	_last_used = _n * 6
	_drawn = drawn_count


func ensure(capacity: int) -> void:
	if _mm == null:
		_mm = MultiMesh.new()
		_mm.transform_format = MultiMesh.TRANSFORM_2D
		_mm.use_colors = true
		var quad := QuadMesh.new()
		quad.size = Vector2(1.0, 1.0)
		_mm.mesh = quad
		_mmi = MultiMeshInstance2D.new()
		_mmi.name = "HordeMesh"
		_mmi.multimesh = _mm
		add_child(_mmi)
	var need_zombies := mini(maxi(maxi(capacity, _n), 16), MAX_ZOMBIES)
	var needed := need_zombies * 6
	if _mm.instance_count < needed:
		var target := mini((needed + 1535) / 1536 * 1536, MAX_ZOMBIES * 6)
		_mm.instance_count = 0
		_mm.transform_format = MultiMesh.TRANSFORM_2D
		_mm.use_colors = true
		_mm.instance_count = target
		var slots := target
		var zombies := slots / 6
		_xs.resize(zombies)
		_ys.resize(zombies)
		_facing.resize(zombies)
		_phase.resize(zombies)
		_burn.resize(zombies)
		_variant.resize(zombies)
		_alive.resize(zombies)
		_crawl.resize(zombies)
		_hidden.resize(zombies)
		_limb_hp.resize(slots)
		_limb_on.resize(slots)
		_capacity = zombies
		# instance_count = 0 dropped every colour: put them back
		var i := 0
		while i < _n:
			var variant := _variant[i]
			var base := i * 6
			var limb := 0
			while limb < 6:
				_mm.set_instance_color(base + limb, ZCOL[variant][limb])
				limb += 1
			i += 1
