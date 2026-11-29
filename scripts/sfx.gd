class_name Sfx
extends Node

var muted: bool = false
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _cursor: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.volume_db = -15.0
		add_child(p)
		_players.append(p)
	_streams["step"] = _make_step()
	_streams["block"] = _make_block()
	_streams["mark"] = _make_mark()
	_streams["paper"] = _make_paper()
	_streams["win"] = _make_win()
	_streams["ui"] = _make_ui()


func play(name: String, volume_db: float = 0.0) -> void:
	if muted:
		return
	if not _streams.has(name):
		return
	var p := _players[_cursor % _players.size()]
	_cursor += 1
	p.stream = _streams[name]
	p.volume_db = -15.0 + volume_db
	p.play()


func _wav(duration: float, gen: Callable) -> AudioStreamWAV:
	var rate := 22050
	var n := int(duration * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(rate)
		var s: float = clampf(float(gen.call(t, duration, i, rate)), -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


func _make_step() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 112
	var lp := 0.0
	return _wav(0.12, func(t: float, d: float, _i: int, _rate: int) -> float:
		var k := t / d
		var env := exp(-k * 7.0) * (1.0 - k)
		var noise := rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.18
		return (sin(TAU * 92.0 * t) * 0.26 + lp * 0.55) * env * 0.9
	)


func _make_block() -> AudioStreamWAV:
	return _wav(0.16, func(t: float, d: float, _i: int, _rate: int) -> float:
		var k := t / d
		var env := exp(-k * 10.0) * (1.0 - k)
		return (sin(TAU * 68.0 * t) * 0.55 + sin(TAU * 43.0 * t) * 0.3) * env
	)


func _make_mark() -> AudioStreamWAV:
	return _wav(0.075, func(t: float, d: float, _i: int, _rate: int) -> float:
		var k := t / d
		var env := exp(-k * 12.0)
		return (sin(TAU * 1320.0 * t) * 0.25 + sin(TAU * 880.0 * t) * 0.12) * env
	)


func _make_paper() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 778
	var lp := 0.0
	return _wav(0.28, func(t: float, d: float, _i: int, _rate: int) -> float:
		var k := t / d
		var env := sin(k * PI)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.26
		return lp * env * 0.45
	)


func _make_win() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 543
	var notes := [392.0, 523.25, 659.25, 783.99]
	return _wav(1.9, func(t: float, d: float, _i: int, _rate: int) -> float:
		var k := t / d
		var env := minf(k / 0.04, 1.0) * exp(-k * 2.0)
		var s := 0.0
		for n in range(notes.size()):
			var start := n * 0.11
			if t >= start:
				var tt := t - start
				var e2 := minf(tt / 0.03, 1.0) * exp(-tt * 1.6)
				s += sin(TAU * notes[n] * tt) * e2 * 0.13
		var shimmer := sin(TAU * 1568.0 * t) * 0.03 * exp(-k * 3.0)
		return (s + shimmer) * (0.7 + 0.3 * env)
	)


func _make_ui() -> AudioStreamWAV:
	return _wav(0.055, func(t: float, d: float, _i: int, _rate: int) -> float:
		var k := t / d
		return sin(TAU * 740.0 * t) * 0.16 * exp(-k * 16.0)
	)
