extends Node
## Procedural audio. Every effect is synthesised into an AudioStreamWAV at boot,
## so the project ships without a single .wav/.ogg asset — same idea as the
## canvas build's WebAudio synth.
##
## Use: main.audio.play("shot_shotgun", position)
##      main.audio.set_muted(true)

const RATE := 22050
const VOICES := 14

var muted := false

var _bank: Dictionary = {}
var _voices: Array = []
var _next := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 90210
	for i in VOICES:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 1500.0
		p.attenuation = 0.55
		p.panning_strength = 0.9
		add_child(p)
		_voices.append(p)


func warm() -> void:
	# build every stream once, up front, so the first shot never hitches
	for id in [
		"shot_pistol", "shot_shotgun", "shot_rifle", "rocket", "chainsaw", "flame",
		"hit", "sever", "zombie_hurt", "player_hurt", "throw", "explode",
		"wave", "death", "pickup", "click", "wire",
	]:
		_stream(id)


func set_muted(v: bool) -> void:
	muted = v
	if muted:
		for p in _voices:
			p.stop()


func play(id: String, at: Vector2 = Vector2.ZERO, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if muted:
		return
	var stream: AudioStreamWAV = _stream(id)
	if stream == null:
		return
	var p: AudioStreamPlayer2D = _voices[_next]
	_next = (_next + 1) % _voices.size()
	p.stream = stream
	p.global_position = _world(at)
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()


func _world(at: Vector2) -> Vector2:
	# zero means "at the player": keeps UI sounds centred and audible
	if at == Vector2.ZERO:
		var main = get_parent()
		if main != null and main.player != null:
			return main.player.position
	return at


# ------------------------------------------------------------------ bank

func _stream(id: String) -> AudioStreamWAV:
	if _bank.has(id):
		return _bank[id]
	var data: PackedFloat32Array
	match id:
		"shot_pistol":
			data = _mix(_noise(0.10, 2400.0, 420.0, 0.60, 2.6), _tone("square", 200.0, 52.0, 0.10, 0.34, 2.2))
		"shot_shotgun":
			data = _mix(_noise(0.26, 1500.0, 190.0, 0.78, 2.2), _tone("sine", 120.0, 38.0, 0.24, 0.55, 1.8))
		"shot_rifle":
			data = _mix(_noise(0.06, 3200.0, 1100.0, 0.45, 3.0), _tone("square", 260.0, 90.0, 0.06, 0.26, 2.6))
		"rocket":
			data = _mix(_tone("saw", 150.0, 780.0, 0.32, 0.30, 1.4), _noise(0.34, 700.0, 2600.0, 0.30, 1.6))
		"chainsaw":
			data = _mix(_tone("saw", 82.0, 92.0, 0.16, 0.42, 0.6, 44.0), _noise(0.16, 300.0, 260.0, 0.22, 0.8))
		"flame":
			data = _noise(0.22, 760.0, 380.0, 0.34, 1.0)
		"hit":
			data = _noise(0.05, 2600.0, 1200.0, 0.45, 3.4)
		"sever":
			data = _mix(_noise(0.18, 900.0, 180.0, 0.55, 2.4), _tone("saw", 150.0, 55.0, 0.18, 0.34, 2.0))
		"zombie_hurt":
			data = _mix(_tone("saw", 128.0, 88.0, 0.24, 0.30, 1.6, 26.0), _noise(0.20, 600.0, 300.0, 0.14, 2.0))
		"player_hurt":
			data = _mix(_tone("square", 320.0, 150.0, 0.20, 0.30, 1.8), _noise(0.16, 1400.0, 500.0, 0.24, 2.2))
		"throw":
			data = _noise(0.14, 900.0, 300.0, 0.30, 2.0)
		"wire":
			data = _mix(_noise(0.18, 1600.0, 500.0, 0.34, 2.2), _tone("square", 420.0, 180.0, 0.12, 0.16, 2.4))
		"explode":
			data = _mix(_noise(0.65, 620.0, 55.0, 0.85, 1.5), _tone("sine", 90.0, 28.0, 0.55, 0.6, 1.3))
		"wave":
			data = _arp([392.0, 494.0, 587.0], 0.13, 0.34, "square")
		"death":
			data = _arp([330.0, 247.0, 165.0, 110.0], 0.19, 0.38, "saw")
		"pickup":
			data = _arp([660.0, 880.0], 0.09, 0.32, "square")
		"click":
			data = _tone("square", 1300.0, 900.0, 0.03, 0.18, 3.0)
		_:
			return null
	_bank[id] = _wav(data)
	return _bank[id]


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	return s


# --------------------------------------------------------------- synthesis

func _noise(dur: float, f0: float, f1: float, vol: float, decay: float) -> PackedFloat32Array:
	var n: int = maxi(1, int(dur * RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var band := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f: float = lerpf(f0, f1, t)
		var fc: float = 2.0 * sin(PI * minf(f, float(RATE) * 0.45) / float(RATE))
		var white: float = _rng.randf_range(-1.0, 1.0)
		low += fc * band
		var high: float = white - low - 0.75 * band
		band += fc * high
		out[i] = band * vol * pow(1.0 - t, decay)
	return out


func _tone(kind: String, f0: float, f1: float, dur: float, vol: float, decay: float, vib: float = 0.0) -> PackedFloat32Array:
	var n: int = maxi(1, int(dur * RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f: float = lerpf(f0, f1, t)
		if vib > 0.0:
			f *= 1.0 + sin(t * vib) * 0.08
		phase += TAU * f / float(RATE)
		var s := 0.0
		match kind:
			"sine":
				s = sin(phase)
			"square":
				s = 1.0 if sin(phase) >= 0.0 else -1.0
			"saw":
				s = 2.0 * (phase / TAU - floor(phase / TAU + 0.5))
		out[i] = s * vol * pow(1.0 - t, decay)
	return out


func _arp(notes: Array, step: float, vol: float, kind: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for n in notes:
		var part := _tone(kind, float(n), float(n), step, vol, 1.2)
		out.append_array(part)
	return out


func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n: int = maxi(a.size(), b.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var v := 0.0
		if i < a.size():
			v += a[i]
		if i < b.size():
			v += b[i]
		out[i] = v * 0.85
	return out
