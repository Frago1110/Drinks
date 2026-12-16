extends RefCounted
## Sons générés par le code (aucun fichier audio nécessaire).

const RATE := 22050


static func _make(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = samples.size()
	return s


static func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


## Battement de coeur (lub-dub grave).
static func heartbeat() -> AudioStreamWAV:
	var b := _buf(0.55)
	for i in b.size():
		var t := float(i) / RATE
		var v := 0.0
		for start in [0.0, 0.22]:
			var dt: float = t - start
			if dt >= 0.0:
				var amp := 1.0 if start == 0.0 else 0.7
				v += sin(TAU * (48.0 + 30.0 * exp(-dt * 30.0)) * dt) * exp(-dt * 18.0) * amp
		b[i] = v * 0.9
	return _make(b)


## Pas lourd (sol en bois).
static func thud() -> AudioStreamWAV:
	var b := _buf(0.18)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.15)
		b[i] = (sin(TAU * 85.0 * t) * 0.8 + lp * 0.6) * exp(-t * 28.0)
	return _make(b)


## Accord dissonant quand elle te repère.
static func stinger() -> AudioStreamWAV:
	var b := _buf(1.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var freqs: Array[float] = [110.0, 116.5, 164.8, 233.1, 349.2, 370.0]
	for i in b.size():
		var t := float(i) / RATE
		var env := minf(t * 40.0, 1.0) * exp(-t * 1.6)
		var v := 0.0
		for f in freqs:
			var ph := fmod(f * t, 1.0)
			v += (ph * 2.0 - 1.0) * 0.18
		v += rng.randf_range(-1.0, 1.0) * 0.25 * exp(-t * 6.0)
		v *= 1.0 + 0.4 * sin(TAU * 9.0 * t)
		b[i] = clampf(v * env * 1.4, -1.0, 1.0)
	return _make(b)


## Cri strident pour le jumpscare.
static func scream() -> AudioStreamWAV:
	var b := _buf(1.1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var f := 950.0 - 450.0 * t + 60.0 * sin(TAU * 7.0 * t)
		ph += f / RATE
		var saw := fmod(ph, 1.0) * 2.0 - 1.0
		var v := saw * 0.7 + rng.randf_range(-1.0, 1.0) * 0.45
		var env := minf(t * 60.0, 1.0) * clampf((1.1 - t) * 3.0, 0.0, 1.0)
		b[i] = clampf(v * env * 1.8, -1.0, 1.0)
	return _make(b)


## Bruit de fouille (froissements), en boucle.
static func rummage() -> AudioStreamWAV:
	var b := _buf(0.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
		var burst := pow(absf(sin(TAU * 5.0 * t + sin(TAU * 1.3 * t) * 2.0)), 6.0)
		b[i] = lp * (0.15 + burst * 0.6)
	return _make(b, true)


## "Pling" quand on trouve une bière.
static func found() -> AudioStreamWAV:
	var b := _buf(0.7)
	for i in b.size():
		var t := float(i) / RATE
		var v := sin(TAU * 880.0 * t) * exp(-t * 6.0)
		if t > 0.09:
			v += sin(TAU * 1318.5 * (t - 0.09)) * exp(-(t - 0.09) * 5.0)
		b[i] = v * 0.45
	return _make(b)


## Grincement de porte de placard.
static func creak() -> AudioStreamWAV:
	var b := _buf(0.6)
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var f := 260.0 + 220.0 * t + 40.0 * sin(TAU * 23.0 * t)
		ph += f / RATE
		var v := (fmod(ph, 1.0) * 2.0 - 1.0) * (0.5 + 0.5 * sin(TAU * 31.0 * t))
		b[i] = v * 0.35 * sin(PI * t / 0.6)
	return _make(b)


## Bébé qui pleure (« ouiiiin »), en boucle.
static func baby_cry() -> AudioStreamWAV:
	var b := _buf(2.4)
	var ph := 0.0
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var cyc := fmod(t, 1.2)
		var on := clampf(cyc * 12.0, 0.0, 1.0) * clampf((0.95 - cyc) * 8.0, 0.0, 1.0)
		var f := 430.0 + 90.0 * sin(PI * cyc / 0.95) + 18.0 * sin(TAU * 6.5 * t)
		ph += f / RATE
		var x := fmod(ph, 1.0)
		var v := 0.0
		for h in [1.0, 2.0, 3.0, 4.0, 5.0]:
			v += sin(TAU * x * h) / (h * 0.9)
		lp = lerpf(lp, v, 0.35)
		b[i] = lp * on * 0.32
	return _make(b, true)


## Sonnerie de réveil (en boucle).
static func alarm() -> AudioStreamWAV:
	var b := _buf(0.5)
	for i in b.size():
		var t := float(i) / RATE
		var gate := 1.0 if fmod(t, 0.125) < 0.07 else 0.0
		b[i] = (sin(TAU * 2100.0 * t) * 0.6 + sin(TAU * 4200.0 * t) * 0.2) * gate * 0.5
	return _make(b, true)


## Petite radio qui crache de la musique (en boucle).
static func radio() -> AudioStreamWAV:
	var b := _buf(2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var notes: Array[float] = [392.0, 440.0, 523.3, 440.0, 587.3, 523.3, 440.0, 392.0]
	for i in b.size():
		var t := float(i) / RATE
		var n := notes[int(t / 0.25) % notes.size()]
		var lt := fmod(t, 0.25)
		var v := signf(sin(TAU * n * t)) * 0.3 * exp(-lt * 6.0)
		v += sin(TAU * 98.0 * t) * 0.3 * (1.0 if fmod(t, 0.5) < 0.2 else 0.2)
		v += rng.randf_range(-1.0, 1.0) * 0.06
		b[i] = v * 0.5
	return _make(b, true)


## Explosion de pétard.
static func bang() -> AudioStreamWAV:
	var b := _buf(0.9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.5)
		b[i] = clampf((lp * 1.6 + sin(TAU * 60.0 * t) * 0.8) * exp(-t * 7.0), -1.0, 1.0)
	return _make(b)


## Mèche qui grésille.
static func fuse() -> AudioStreamWAV:
	var b := _buf(0.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 44
	for i in b.size():
		b[i] = rng.randf_range(-1.0, 1.0) * 0.18 * (0.6 + 0.4 * sin(TAU * 37.0 * float(i) / RATE))
	return _make(b, true)


## Objet ramassé.
static func pickup() -> AudioStreamWAV:
	var b := _buf(0.35)
	for i in b.size():
		var t := float(i) / RATE
		var f := 660.0 if t < 0.1 else 990.0
		b[i] = sin(TAU * f * t) * exp(-fmod(t, 0.1) * 12.0) * 0.4
	return _make(b)


## Atout activé / objectif accompli.
static func power() -> AudioStreamWAV:
	var b := _buf(0.8)
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		ph += (300.0 + 900.0 * t) / RATE
		b[i] = (sin(TAU * ph) * 0.4 + sin(TAU * ph * 1.5) * 0.2) * sin(PI * t / 0.8)
	return _make(b)


## Sonnette « ding-dong ».
static func doorbell() -> AudioStreamWAV:
	var b := _buf(1.6)
	for i in b.size():
		var t := float(i) / RATE
		var v := 0.0
		if t < 0.7:
			v = (sin(TAU * 784.0 * t) + 0.4 * sin(TAU * 1568.0 * t)) * exp(-t * 3.0)
		var t2 := t - 0.6
		if t2 > 0.0:
			v += (sin(TAU * 622.3 * t2) + 0.4 * sin(TAU * 1244.6 * t2)) * exp(-t2 * 2.5)
		b[i] = v * 0.35
	return _make(b)


## Téléphone qui sonne (en boucle).
static func phone_ring() -> AudioStreamWAV:
	var b := _buf(2.0)
	for i in b.size():
		var t := float(i) / RATE
		var gate := 1.0 if t < 1.0 and fmod(t, 0.1) < 0.05 else 0.0
		b[i] = (sin(TAU * 1300.0 * t) * 0.5 + sin(TAU * 1700.0 * t) * 0.4) * gate * 0.3
	return _make(b, true)


## Chien qui aboie au loin (en boucle).
static func dog_bark() -> AudioStreamWAV:
	var b := _buf(1.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var v := 0.0
		for start in [0.0, 0.32, 1.05]:
			var dt: float = t - start
			if dt >= 0.0 and dt < 0.2:
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
				var f := 420.0 - dt * 900.0
				v += (signf(sin(TAU * f * dt)) * 0.35 + lp * 0.6) * sin(PI * dt / 0.2)
		b[i] = v * 0.45
	return _make(b, true)


## Coupure de courant (le courant qui tombe).
static func power_down() -> AudioStreamWAV:
	var b := _buf(1.2)
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		ph += (120.0 * exp(-t * 2.5) + 20.0) / RATE
		b[i] = (sin(TAU * ph) * 0.5 + signf(sin(TAU * ph * 2.0)) * 0.15) * exp(-t * 1.8) * 0.6
	return _make(b)


## Craquement de glace (bière glacée).
static func ice() -> AudioStreamWAV:
	var b := _buf(0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 66
	for i in b.size():
		var t := float(i) / RATE
		var crack := rng.randf_range(-1.0, 1.0) * (1.0 if rng.randf() < 0.08 else 0.15)
		b[i] = (crack * 0.5 + sin(TAU * 2600.0 * t) * 0.15) * exp(-t * 6.0)
	return _make(b)


## Chasse d'eau.
static func flush() -> AudioStreamWAV:
	var b := _buf(1.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.08)
		b[i] = lp * 1.4 * sin(PI * minf(t / 1.6, 1.0)) * (0.7 + 0.3 * sin(TAU * 3.0 * t))
	return _make(b)


## Petite fanfare de succès débloqué.
static func achievement() -> AudioStreamWAV:
	var b := _buf(0.9)
	var notes: Array[float] = [523.3, 659.3, 784.0, 1046.5]
	for i in b.size():
		var t := float(i) / RATE
		var k := mini(int(t / 0.12), notes.size() - 1)
		var lt := t - k * 0.12
		b[i] = (sin(TAU * notes[k] * t) * 0.35 + sin(TAU * notes[k] * 2.0 * t) * 0.1) * exp(-lt * (3.0 if k == notes.size() - 1 else 9.0))
	return _make(b)


## Foule du match à la télé (en boucle) : rumeur + vagues d'enthousiasme.
static func crowd() -> AudioStreamWAV:
	var b := _buf(6.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 88
	var lp := 0.0
	var lp2 := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.06)
		lp2 = lerpf(lp2, lp, 0.3)
		var swell := 0.55 + 0.25 * sin(TAU * t / 6.0) + 0.2 * maxf(0.0, sin(TAU * t / 3.0 + 1.0))
		b[i] = lp2 * 2.2 * swell
	# fondu pour une boucle sans clic
	var f := int(0.05 * RATE)
	for i in f:
		var k := float(i) / f
		b[i] *= k
		b[b.size() - 1 - i] *= k
	return _make(b, true)
