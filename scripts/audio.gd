extends Node
## Procedural 5-layer destruction audio. No audio files, no licence risk.
## Layers: anticipation creak, transient crack, body crunch, sub-weight thump,
## scale rumble tail. Miniature clarity on top, blockbuster weight below.
## 12 voices with priority stealing, per-material cooldown, explosion ducking,
## limiter on Master, shared reverb on the boom bus.

var players: Array[AudioStreamPlayer] = []
var player_priority: Array[int] = []
var streams: Dictionary = {}
var last_material_msec: Dictionary = {}
var duck_until_msec: int = 0

const PRIORITY := {"boom": 4, "rumble": 4, "thud": 3, "sub": 3, "shatter": 2, "crunch": 2, "creak": 1, "crack": 1, "beep": 2, "click": 1}

func _ready() -> void:
	_setup_buses()
	for i in 12:
		var player := AudioStreamPlayer.new()
		add_child(player)
		players.append(player)
		player_priority.append(0)
	streams["crack"] = _make_burst(0.12, 0.9, 0.25)
	streams["crunch"] = _make_burst(0.28, 0.55, 0.6)
	streams["thud"] = _make_burst(0.35, 0.25, 0.9)
	streams["boom"] = _make_burst(0.7, 0.12, 1.0)
	streams["shatter"] = _make_burst(0.3, 0.95, 0.15)
	streams["rumble"] = _make_burst(1.4, 0.05, 1.0)
	streams["sub"] = _make_sub(55.0, 0.45)
	streams["creak"] = _make_creak()
	streams["beep"] = _make_tone(880.0, 0.09)
	streams["click"] = _make_tone(520.0, 0.05)

func _setup_buses() -> void:
	# Master limiter so 12 layered voices stay punchy instead of clipping.
	var master: int = AudioServer.get_bus_index("Master")
	var has_limiter: bool = false
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectLimiter:
			has_limiter = true
	if not has_limiter:
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -1.5
		AudioServer.add_bus_effect(master, limiter)
	for bus_name in ["SFX_Impact", "SFX_Boom", "SFX_Stress", "SFX_UI"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var index: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")
	var boom_bus: int = AudioServer.get_bus_index("SFX_Boom")
	if AudioServer.get_bus_effect_count(boom_bus) == 0:
		var reverb := AudioEffectReverb.new()
		reverb.room_size = 0.6
		reverb.damping = 0.5
		reverb.wet = 0.18
		reverb.dry = 0.9
		AudioServer.add_bus_effect(boom_bus, reverb)

func set_environment_audio(index: int) -> void:
	# 0 yard, 1 rooftop tight, 2 quarry wide, 3 snow muffled, 4 night open.
	var boom_bus: int = AudioServer.get_bus_index("SFX_Boom")
	if boom_bus < 0 or AudioServer.get_bus_effect_count(boom_bus) == 0:
		return
	var reverb: AudioEffectReverb = AudioServer.get_bus_effect(boom_bus, 0)
	match index:
		1:
			reverb.room_size = 0.35
			reverb.wet = 0.1
		2:
			reverb.room_size = 0.9
			reverb.wet = 0.28
		3:
			reverb.room_size = 0.4
			reverb.damping = 0.9
			reverb.wet = 0.06
		_:
			reverb.room_size = 0.6
			reverb.damping = 0.5
			reverb.wet = 0.18

func _make_burst(duration: float, brightness: float, weight: float) -> AudioStreamWAV:
	var rate: int = 22050
	var count: int = int(duration * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var low: float = 0.0
	for i in count:
		var t: float = float(i) / count
		var envelope: float = pow(1.0 - t, 1.6)
		var noise: float = rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, brightness)
		var sample: float = clampf((low * weight + noise * (1.0 - weight)) * envelope, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 24000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream

func _make_sub(freq: float, duration: float) -> AudioStreamWAV:
	var rate: int = 22050
	var count: int = int(duration * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t: float = float(i) / rate
		var envelope: float = pow(1.0 - float(i) / count, 1.4)
		var sample: float = sin(TAU * freq * t) * envelope
		data.encode_s16(i * 2, int(sample * 26000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream

func _make_creak() -> AudioStreamWAV:
	# Anticipation layer: slow pitch sweep with noise, like stressed timber.
	var rate: int = 22050
	var duration: float = 0.4
	var count: int = int(duration * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var phase: float = 0.0
	for i in count:
		var t: float = float(i) / count
		var freq: float = lerpf(90.0, 55.0, t) + sin(t * 40.0) * 12.0
		phase += TAU * freq / rate
		var envelope: float = sin(PI * t)
		var sample: float = (sin(phase) * 0.7 + rng.randf_range(-0.3, 0.3)) * envelope
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 15000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream

func _make_tone(freq: float, duration: float) -> AudioStreamWAV:
	var rate: int = 22050
	var count: int = int(duration * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t: float = float(i) / rate
		var envelope: float = 1.0 - float(i) / count
		data.encode_s16(i * 2, int(sin(TAU * freq * t) * envelope * 12000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream

func _bus_for(kind: String) -> String:
	match kind:
		"boom", "rumble", "sub":
			return "SFX_Boom"
		"creak":
			return "SFX_Stress"
		"click", "beep":
			return "SFX_UI"
		_:
			return "SFX_Impact"

func play(kind: String, volume_db: float = -8.0, pitch: float = 1.0) -> void:
	if not streams.has(kind):
		return
	var priority: int = int(PRIORITY.get(kind, 1))
	# Priority stealing: idle voice first, else steal the lowest priority.
	var chosen: int = -1
	var lowest: int = 99
	for i in players.size():
		if not players[i].playing:
			chosen = i
			break
		if player_priority[i] < lowest:
			lowest = player_priority[i]
			chosen = i
	if chosen < 0 or (players[chosen].playing and lowest > priority):
		return
	if kind == "boom":
		duck_until_msec = Time.get_ticks_msec() + 350
	var volume: float = volume_db
	if priority <= 1 and Time.get_ticks_msec() < duck_until_msec:
		volume -= 7.0
	var player: AudioStreamPlayer = players[chosen]
	player_priority[chosen] = priority
	player.bus = _bus_for(kind)
	player.stream = streams[kind]
	player.volume_db = clampf(volume, -32.0, -2.0)
	# Slow motion pitch around 0.55, not linear 0.25, so debris stays readable.
	var slow_factor: float = 0.55 if Engine.time_scale < 0.5 else 1.0
	player.pitch_scale = pitch * randf_range(0.93, 1.07) * slow_factor
	player.play()

func impact(material_name: String, strength: float, pitch: float, mass: float = 30.0) -> void:
	# Per-material cooldown: 20 bricks on one frame become 2 or 3 combined hits.
	var now: int = Time.get_ticks_msec()
	if int(last_material_msec.get(material_name, 0)) > now - 60 and strength < 90.0:
		return
	last_material_msec[material_name] = now
	var volume: float = clampf(-18.0 + strength * 0.08, -20.0, -4.0)
	var mass_pitch: float = clampf(1.25 - mass / 220.0, 0.65, 1.3)
	var final_pitch: float = pitch * mass_pitch
	if material_name == "glass":
		play("shatter", volume, final_pitch)
		if strength > 40.0:
			play("crack", volume - 6.0, final_pitch * 1.2)
	elif strength > 90.0:
		# Heavy break: transient, body, sub-weight, rumble tail.
		play("crunch", volume, final_pitch)
		play("thud", volume - 3.0, final_pitch * 0.8)
		play("sub", volume - 2.0, 1.0)
		play("rumble", volume - 8.0, 0.9)
	elif strength > 45.0:
		play("crunch", volume, final_pitch)
		play("thud", volume - 5.0, final_pitch * 0.85)
	else:
		play("crack", volume, final_pitch)

func creak(strength: float = 1.0) -> void:
	play("creak", clampf(-16.0 + strength * 3.0, -18.0, -8.0), randf_range(0.85, 1.1))
