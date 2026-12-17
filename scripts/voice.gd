extends Node
## Chat vocal de proximité (en ligne) : le micro est compressé (16 kHz, µ-law 8 bits ≈ 16 Ko/s)
## et envoyé directement aux autres joueurs. Chaque voix sort de la bouche du daron qui parle,
## donc on n'entend que ceux qui sont proches. Et ta femme t'entend aussi parler...

const RATE := 16000
const CHUNK := 640          # 40 ms
const OPEN_MIC_THRESHOLD := 0.02

var main
var _mic_player: AudioStreamPlayer
var _capture: AudioEffectCapture
var _bus := -1
var _ratio := 3.0
var _acc := 0.0
var _out := PackedByteArray()
var _decode := PackedFloat32Array()
var _voices: Dictionary = {}   # id -> {player, playback, t}
var talking := false
var _level := 0.0
var _hold := 0.0


func setup(m) -> void:
	main = m
	name = "Voice"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_decode.resize(256)
	for b in 256:
		var mag := (pow(256.0, float(b & 0x7F) / 127.0) - 1.0) / 255.0
		_decode[b] = -mag if (b & 0x80) else mag


func _ensure_mic() -> bool:
	if _mic_player:
		return true
	if not ProjectSettings.get_setting("audio/driver/enable_input", false):
		return false
	_bus = AudioServer.get_bus_index("Micro")
	if _bus < 0:
		AudioServer.add_bus()
		_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus, "Micro")
		AudioServer.set_bus_mute(_bus, true)
		_capture = AudioEffectCapture.new()
		_capture.buffer_length = 0.5
		AudioServer.add_bus_effect(_bus, _capture)
	else:
		_capture = AudioServer.get_bus_effect(_bus, 0)
	_mic_player = AudioStreamPlayer.new()
	_mic_player.stream = AudioStreamMicrophone.new()
	_mic_player.bus = &"Micro"
	add_child(_mic_player)
	_ratio = AudioServer.get_mix_rate() / float(RATE)
	return true


func _enc(x: float) -> int:
	var sgn := 0x80 if x < 0.0 else 0
	var m := log(1.0 + 255.0 * minf(absf(x), 1.0)) / log(256.0)
	return sgn | int(m * 127.0)


func _process(delta: float) -> void:
	var online: bool = Net.is_online() and Net.in_game
	var enabled := online and Settings.voice_mode != 2
	if not enabled:
		if _mic_player and _mic_player.playing:
			_mic_player.stop()
		talking = false
		_update_hud()
		return
	if not _ensure_mic():
		return
	if not _mic_player.playing:
		_mic_player.play()
	var frames := _capture.get_frames_available()
	if frames <= 0:
		return
	var buf := _capture.get_buffer(frames)
	var want := Settings.voice_mode == 1 or Input.is_action_pressed("talk")
	var sumsq := 0.0
	var n := 0
	for i in buf.size():
		_acc += 1.0
		if _acc >= _ratio:
			_acc -= _ratio
			var v := (buf[i].x + buf[i].y) * 0.5
			sumsq += v * v
			n += 1
			if want:
				_out.append(_enc(v * 1.6))
	_level = sqrt(sumsq / maxf(1.0, n))
	if Settings.voice_mode == 1:
		# micro ouvert : on n'envoie que quand on parle vraiment
		if _level > OPEN_MIC_THRESHOLD:
			_hold = 0.4
		_hold -= delta
		want = _hold > 0.0
	talking = want and _level > OPEN_MIC_THRESHOLD * 0.5
	if not want:
		_out.clear()
	while _out.size() >= CHUNK:
		var pkt := _out.slice(0, CHUNK)
		_out = _out.slice(CHUNK)
		_voice.rpc(pkt)
	# parler fait du bruit : ta femme peut t'entendre !
	if talking and main and main.player and main.is_playing():
		main.player.make_noise(clampf(_level * 120.0, 2.0, 6.0))
	_update_hud()


func _update_hud() -> void:
	if main and main.hud and main.hud.has_method("set_talking"):
		main.hud.set_talking(talking)


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _voice(pkt: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	if Settings.voice_mode == 2:
		return
	var v: Dictionary = _voices.get(id, {})
	if v.is_empty() or not is_instance_valid(v["player"]):
		v = _make_voice(id)
		if v.is_empty():
			return
		_voices[id] = v
	var pb: AudioStreamGeneratorPlayback = v["playback"]
	if pb == null:
		return
	var vol := Settings.voice_volume
	var room := pb.get_frames_available()
	var sumsq := 0.0
	for i in mini(pkt.size(), room):
		var s := _decode[pkt[i]] * vol
		sumsq += s * s
		pb.push_frame(Vector2(s, s))
	v["t"] = 0.3
	var pup = main.puppets.get(id)
	if pup and pup.has_method("set_talking"):
		pup.set_talking(true)
	# l'hôte : la voix d'un autre daron fait aussi du bruit pour les femmes
	if Net.is_host() and pup and main.is_playing():
		var lvl := sqrt(sumsq / maxf(1.0, pkt.size()))
		if lvl > OPEN_MIC_THRESHOLD * 0.5:
			pup.noise = maxf(pup.noise, clampf(lvl * 120.0, 2.0, 6.0))


func _make_voice(id: int) -> Dictionary:
	var pup = main.puppets.get(id)
	if pup == null or not is_instance_valid(pup):
		return {}
	var p := AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.4
	p.stream = gen
	p.unit_size = 3.5
	p.max_distance = 22.0
	p.position = Vector3(0, 1.6, 0)
	p.bus = &"Master"
	pup.add_child(p)
	p.play()
	return {"player": p, "playback": p.get_stream_playback(), "t": 0.0}


func clear() -> void:
	for id in _voices:
		var v: Dictionary = _voices[id]
		if is_instance_valid(v["player"]):
			v["player"].queue_free()
	_voices.clear()
