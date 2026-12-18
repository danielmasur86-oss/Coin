extends Node
## Proceduralny dźwięk (bez plików audio): silnik auta gracza z biegami,
## syrena najbliższego radiowozu w pościgu, pisk opon, uderzenia i szum miasta.
## Wszystko syntetyzowane w AudioStreamGenerator.

const RATE := 22050.0

var main
var _player: AudioStreamPlayer
var _pb: AudioStreamGeneratorPlayback
var _rng := RandomNumberGenerator.new()

# Stan syntezy.
var _eng_phase := 0.0
var _eng_freq := 30.0
var _eng_amp := 0.0
var _eng_lp := 0.0
var _eng_lp2 := 0.0
var _siren_phase := 0.0
var _siren_t := 0.0
var _siren_amp := 0.0
var _squeal_phase := 0.0
var _squeal_amp := 0.0
var _sq_t := 0.0
var _crash_env := 0.0
var _crash_phase := 0.0
var _crash_lp := 0.0
var _amb_lp := 0.0
var _amb_lp2 := 0.0
var _rain_lp := 0.0
var _rain_amp := 0.0
var _gear_dip := 0.0
var _shot_env := 0.0
var _shot_decay := 0.9993
var _shot_lp := 0.0
var _shot_bright := 0.6
var _moan_amp := 0.0
var _t_moan := 0.0
var _moan_phase := 0.0
var _moan_t := 0.0
var _moan_lp := 0.0
var _last_gear := 1

# Cele (wygładzane per próbka).
var _t_freq := 30.0
var _t_amp := 0.0
var _t_bright := 0.3
var _t_siren := 0.0
var _t_squeal := 0.0


func _ready() -> void:
	_rng.randomize()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.12
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	# W przeglądarce domyślnie grane są „sample”; generator wymaga trybu strumienia.
	_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_player.volume_db = -4.0
	add_child(_player)
	_player.play()
	_pb = _player.get_stream_playback()


func crash(strength: float) -> void:
	_crash_env = maxf(_crash_env, clampf(strength / 14.0, 0.25, 1.0))


## Wystrzał: krótki, ostry szum z niskim „hukiem” (strzelba dłużej i niżej).
func gunshot(kind: String) -> void:
	_shot_env = 1.0
	match kind:
		"shotgun":
			_shot_decay = 0.99955
			_shot_bright = 0.45
		"rifle":
			_shot_decay = 0.9994
			_shot_bright = 0.75
		"smg":
			_shot_decay = 0.9991
			_shot_bright = 0.8
		_:
			_shot_decay = 0.9992
			_shot_bright = 0.7
	_crash_env = maxf(_crash_env, 0.18 if kind != "shotgun" else 0.35)


## Jęki zombie: 0..1 (blisko = głośniej).
func set_moan(v: float) -> void:
	_t_moan = clampf(v, 0.0, 1.0)


func _process(_delta: float) -> void:
	_update_targets()
	_fill()


func _update_targets() -> void:
	var car = main.player_car if main else null
	if car:
		var r: float = car.rpm()
		var g: int = car.gear
		if g != _last_gear:
			_gear_dip = 1.0
			_last_gear = g
		var th: float = car.throttle_amount()
		# Czterocylindrowy silnik: częstotliwość zapłonu = obroty/30.
		var rpm_real := lerpf(850.0, 6800.0, r)
		_t_freq = rpm_real / 30.0
		_t_amp = 0.16 + th * 0.24
		_t_bright = 0.18 + th * 0.55 + r * 0.25
		var slip: float = car.side_slip()
		var spd: float = absf(car.forward_speed())
		var sq := clampf((slip - 3.5) / 6.0, 0.0, 1.0)
		if car.handbrake_on:
			sq = maxf(sq, clampf(spd / 15.0, 0.3, 1.0))
		if car._braking and spd > 8.0 and not car.handbrake_on:
			sq = maxf(sq, 0.35 * clampf((spd - 8.0) / 15.0, 0.0, 1.0))
		_t_squeal = sq
	else:
		_t_amp = 0.0
		_t_squeal = 0.0
	# Syrena najbliższego radiowozu w pościgu.
	var best := INF
	if main:
		var lp: Vector3 = main.get_player_target().global_position
		for p in main.police:
			if is_instance_valid(p) and p.mode == p.Mode.POLICE:
				best = minf(best, p.global_position.distance_to(lp))
	_t_siren = clampf(1.0 - best / 140.0, 0.0, 1.0)
	_t_siren *= _t_siren


func _fill() -> void:
	if _pb == null:
		return
	var n := _pb.get_frames_available()
	if n <= 0:
		return
	var dt := 1.0 / RATE
	# We wnętrzu szum miasta i deszczu są stłumione.
	var muf := 0.3 if (main and main.indoors and not main.interiors.outside) else 1.0
	var frames := PackedVector2Array()
	frames.resize(n)
	for i in n:
		# Wygładzanie parametrów.
		_eng_freq += (_t_freq - _eng_freq) * 0.0009
		_eng_amp += (_t_amp - _eng_amp) * 0.0015
		_siren_amp += (_t_siren - _siren_amp) * 0.0005
		_squeal_amp += (_t_squeal - _squeal_amp) * 0.002
		_gear_dip = maxf(0.0, _gear_dip - dt * 4.0)

		var s := 0.0
		# --- Silnik: impulsy zapłonu (piła + harmoniczne) przez filtr dolnoprzepustowy.
		if _eng_amp > 0.002:
			var f := _eng_freq * (1.0 - _gear_dip * 0.25)
			_eng_phase = fmod(_eng_phase + f * dt, 1.0)
			var ph := _eng_phase
			var pulse := 1.0 - ph * 2.0                       # piła
			pulse += 0.6 * sin(ph * TAU * 0.5)                 # subharmoniczna (nierówna praca)
			pulse += (_rng.randf() - 0.5) * 0.35               # szum spalania
			var a := clampf(_t_bright * 0.35, 0.03, 0.5)
			_eng_lp += (pulse - _eng_lp) * a
			_eng_lp2 += (_eng_lp - _eng_lp2) * a
			s += _eng_lp2 * _eng_amp * (1.0 - _gear_dip * 0.5)
		# --- Syrena: zawodzenie 600–1300 Hz.
		if _siren_amp > 0.002:
			_siren_t += dt
			var sw := 0.5 - 0.5 * cos(_siren_t * TAU / 3.6)
			var sf := lerpf(620.0, 1300.0, sw)
			_siren_phase = fmod(_siren_phase + sf * dt, 1.0)
			var tri := 4.0 * absf(_siren_phase - 0.5) - 1.0
			s += tri * 0.22 * _siren_amp
		# --- Pisk opon: chwiejny ton ~ 1 kHz z szumem.
		if _squeal_amp > 0.002:
			_sq_t += dt
			var qf := 980.0 + sin(_sq_t * 37.0) * 40.0 + (_rng.randf() - 0.5) * 120.0
			_squeal_phase = fmod(_squeal_phase + qf * dt, 1.0)
			s += (sin(_squeal_phase * TAU) * 0.7 + (_rng.randf() - 0.5) * 0.5) * 0.12 * _squeal_amp
		# --- Uderzenie: niski „bum” + trzask.
		if _crash_env > 0.001:
			_crash_phase = fmod(_crash_phase + lerpf(45.0, 90.0, _crash_env) * dt, 1.0)
			var noise := _rng.randf() - 0.5
			_crash_lp += (noise - _crash_lp) * 0.25
			s += (sin(_crash_phase * TAU) * 0.6 + _crash_lp * 1.6) * _crash_env * 0.7
			_crash_env *= 0.99965
		# --- Wystrzał.
		if _shot_env > 0.001:
			var sn := _rng.randf() - 0.5
			_shot_lp += (sn - _shot_lp) * _shot_bright
			s += _shot_lp * 2.2 * _shot_env
			_shot_env *= _shot_decay
		# --- Jęk zombie: niski, chwiejny ton z formantem.
		_moan_amp += (_t_moan - _moan_amp) * 0.0003
		if _moan_amp > 0.01:
			_moan_t += dt
			var mf := 95.0 + 25.0 * sin(_moan_t * 0.9) + 12.0 * sin(_moan_t * 5.3)
			_moan_phase = fmod(_moan_phase + mf * dt, 1.0)
			var saw := 1.0 - _moan_phase * 2.0 + (_rng.randf() - 0.5) * 0.3
			_moan_lp += (saw - _moan_lp) * 0.06
			var gate := clampf(0.5 + 0.8 * sin(_moan_t * 0.7 + sin(_moan_t * 0.23) * 3.0), 0.0, 1.0)
			s += _moan_lp * 0.5 * _moan_amp * gate
		# --- Szum miasta (brązowy szum, bardzo cicho).
		var wn := _rng.randf() - 0.5
		_amb_lp += (wn - _amb_lp) * 0.02
		_amb_lp2 += (_amb_lp - _amb_lp2) * 0.02
		s += _amb_lp2 * 0.25 * (1.0 - Game.night * 0.5) * muf
		# --- Deszcz: szeroki szum z „trzaskami” kropli.
		_rain_amp += (Game.rain - _rain_amp) * 0.0005
		if _rain_amp > 0.01:
			var rn := _rng.randf() - 0.5
			_rain_lp += (rn - _rain_lp) * 0.45
			var drop := 0.0
			if _rng.randf() < 0.004:
				drop = (_rng.randf() - 0.5) * 1.5
			s += ((rn - _rain_lp) * 0.22 + drop * 0.12) * _rain_amp * muf
		s = clampf(s, -1.0, 1.0)
		frames[i] = Vector2(s, s)
	_pb.push_buffer(frames)
