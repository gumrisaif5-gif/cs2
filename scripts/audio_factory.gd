extends Node
## Fully procedural audio: no external assets required.
## Generates 16-bit PCM WAV streams at startup and pools players for low latency.

const SAMPLE_RATE := 22050

var streams: Dictionary = {}

var _ui_players: Array[AudioStreamPlayer] = []
var _world_players: Array[AudioStreamPlayer3D] = []
var _ambient: AudioStreamPlayer
var _next_world := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 0x51A7C0DE
	_build_streams()
	_create_pools()
	_start_ambient()


func _build_streams() -> void:
	streams["rifle"] = _make_gunshot(0.34, 64.0, 1.0, 0.42)
	streams["pistol"] = _make_gunshot(0.24, 92.0, 0.82, 0.55)
	streams["bot_rifle"] = _make_gunshot(0.30, 74.0, 0.8, 0.5)
	streams["hit"] = _make_hit(false)
	streams["headshot"] = _make_hit(true)
	streams["reload"] = _make_reload()
	streams["footstep"] = _make_footstep()
	streams["hurt"] = _make_hurt()
	streams["death"] = _make_death()
	streams["click"] = _make_click()
	streams["spawn"] = _make_spawn()
	streams["empty"] = _make_empty()
	streams["ambient"] = _make_ambient()


func _create_pools() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_ui_players.append(p)
	for i in 20:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.max_distance = 80.0
		p3.unit_size = 5.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p3)
		_world_players.append(p3)
	_ambient = AudioStreamPlayer.new()
	_ambient.bus = "Music"
	_ambient.volume_db = -21.0
	add_child(_ambient)


func _start_ambient() -> void:
	if streams.has("ambient"):
		_ambient.stream = streams["ambient"]
		_ambient.play()


func play_ui(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not streams.has(sound):
		return
	var chosen: AudioStreamPlayer = null
	for p in _ui_players:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _ui_players[0]
	chosen.stream = streams[sound]
	chosen.volume_db = volume_db
	chosen.pitch_scale = pitch
	chosen.play()


func play_3d(sound: String, position: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not streams.has(sound) or _world_players.is_empty():
		return
	var chosen: AudioStreamPlayer3D = null
	for p in _world_players:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _world_players[_next_world % _world_players.size()]
		_next_world += 1
	chosen.stream = streams[sound]
	chosen.global_position = position
	chosen.volume_db = volume_db
	chosen.pitch_scale = pitch
	chosen.play()


# ---------------------------------------------------------------------------
# Synthesis helpers
# ---------------------------------------------------------------------------
func _make_audio(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _make_gunshot(duration: float, thump_hz: float, power: float, brightness: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(thump_hz * 1000.0)
	var lp := 0.0
	var lp2 := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var attack := clampf(t / 0.0015, 0.0, 1.0)
		var noise := rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.32
		lp2 += (lp - lp2) * 0.12
		var high := noise - lp
		var crack := high * exp(-t * 38.0) * brightness
		var body := lp * exp(-t * 16.0) * 0.55
		var thump := sin(TAU * thump_hz * t) * exp(-t * 22.0) * 1.05
		var sub := sin(TAU * (thump_hz * 0.55) * t) * exp(-t * 14.0) * 0.55
		var sample := (crack + body + thump + sub) * power * attack
		# A little early-reflection tail for a roomy feel.
		if t > 0.075:
			sample += lp2 * exp(-(t - 0.075) * 7.0) * 0.16
		out[i] = clampf(sample, -1.0, 1.0)
	var fade := int(0.012 * SAMPLE_RATE)
	for i in fade:
		var k := float(fade - i) / float(fade)
		out[count - 1 - i] *= k
	return _make_audio(out)


func _make_hit(headshot: bool) -> AudioStreamWAV:
	var duration := 0.14 if headshot else 0.08
	var count := int(duration * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * (28.0 if headshot else 45.0))
		var f1 := 1650.0 if headshot else 1250.0
		var tone := sin(TAU * f1 * t) * 0.45
		var tone2 := sin(TAU * (f1 * 1.52) * t) * 0.22
		var click := sin(TAU * 3400.0 * t) * exp(-t * 120.0) * 0.2
		out[i] = (tone + tone2 + click) * env * 0.7
		if headshot and t < 0.035:
			out[i] += sin(TAU * 2450.0 * t) * env * 0.3
	return _make_audio(out)


func _make_reload() -> AudioStreamWAV:
	var count := int(0.5 * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99173
	var lp := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var s := 0.0
		for c in [0.02, 0.18, 0.34, 0.44]:
			var dt: float = t - float(c)
			if dt >= 0.0 and dt < 0.055:
				lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.6
				s += lp * exp(-dt * 95.0) * 0.55
				s += sin(TAU * 1750.0 * dt) * exp(-dt * 110.0) * 0.16
		out[i] = s
	return _make_audio(out)


func _make_footstep() -> AudioStreamWAV:
	var count := int(0.15 * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4471
	var lp := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.16
		var env := exp(-t * 34.0) * clampf(t / 0.008, 0.0, 1.0)
		out[i] = (lp * 0.65 + sin(TAU * 105.0 * t) * 0.35) * env * 0.7
	return _make_audio(out)


func _make_hurt() -> AudioStreamWAV:
	var count := int(0.32 * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 123987
	var lp := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.08
		var env := exp(-t * 11.0) * clampf(t / 0.01, 0.0, 1.0)
		out[i] = (sin(TAU * 130.0 * t) * 0.4 + lp * 0.75) * env * 0.55
	return _make_audio(out)


func _make_death() -> AudioStreamWAV:
	var count := int(0.7 * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 555111
	var lp := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var freq: float = lerpf(240.0, 62.0, clampf(t / 0.65, 0.0, 1.0))
		phase += TAU * freq / float(SAMPLE_RATE)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.05
		var env := exp(-t * 3.2) * clampf(t / 0.015, 0.0, 1.0)
		out[i] = (sin(phase) * 0.55 + lp * 0.4) * env * 0.65
	return _make_audio(out)


func _make_click() -> AudioStreamWAV:
	var count := int(0.045 * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		out[i] = sin(TAU * 1350.0 * t) * exp(-t * 90.0) * 0.5
	return _make_audio(out)


func _make_spawn() -> AudioStreamWAV:
	var count := int(0.42 * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var freq: float = lerpf(280.0, 920.0, clampf(t / 0.35, 0.0, 1.0))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := sin(PI * clampf(t / 0.42, 0.0, 1.0))
		out[i] = sin(phase) * env * 0.32
	return _make_audio(out)


func _make_empty() -> AudioStreamWAV:
	var count := int(0.055 * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		out[i] = (sin(TAU * 820.0 * t) * 0.45 + sin(TAU * 1540.0 * t) * 0.2) * exp(-t * 75.0)
	return _make_audio(out)


func _make_ambient() -> AudioStreamWAV:
	var duration := 6.0
	var count := int(duration * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 217031
	var lp := 0.0
	var lp2 := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.015
		lp2 += (lp - lp2) * 0.02
		var wind := lp2 * (0.55 + 0.45 * sin(TAU * 0.07 * t + 1.3))
		var hum := sin(TAU * 54.0 * t) * 0.05 + sin(TAU * 81.0 * t) * 0.025
		var pulse := 0.8 + 0.2 * sin(TAU * 0.12 * t)
		out[i] = (wind * 2.8 + hum) * pulse * 0.4
	# Blend the tail into the head so the loop does not click.
	var fade := int(0.6 * SAMPLE_RATE)
	for i in fade:
		var k := float(i) / float(fade)
		out[count - fade + i] = lerpf(out[count - fade + i], out[i], k)
	return _make_audio(out, true)
