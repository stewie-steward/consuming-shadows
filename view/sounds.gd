extends Node
## All sounds are calculated when the game starts: a few tones with noise and a falling envelope each.
const RATE := 22050

## [seconds, noise, noise decay, noise smoothing 0..1, [frequency, end frequency, loudness, decay], ...]
const LIST := {
	"slash": [0.16, 0.6, 18.0, 0.5, [520.0, 200.0, 0.12, 14.0]],
	"slash3": [0.26, 0.8, 14.0, 0.45, [330.0, 110.0, 0.35, 10.0]],
	"shot": [0.18, 0.45, 40.0, 0.3, [330.0, 160.0, 0.5, 18.0]],
	"shot_full": [0.32, 0.6, 30.0, 0.25, [240.0, 90.0, 0.7, 12.0], [900.0, 500.0, 0.2, 14.0]],
	"hit": [0.12, 0.7, 45.0, 0.6, [170.0, 80.0, 0.6, 30.0]],
	"die": [0.24, 0.5, 16.0, 0.75, [220.0, 50.0, 0.4, 16.0]],
	"hurt": [0.25, 0.5, 25.0, 0.8, [120.0, 60.0, 0.9, 14.0]],
	"death": [1.0, 0.3, 4.0, 0.85, [110.0, 40.0, 0.9, 3.0]],
	"parry": [0.6, 0.5, 50.0, 0.1, [1568.0, 1568.0, 0.4, 7.0], [2349.0, 2349.0, 0.25, 9.0]],
	"guard": [0.1, 0.4, 40.0, 0.2, [700.0, 500.0, 0.15, 30.0]],
	"dodge": [0.14, 0.4, 20.0, 0.8],
	"dash": [0.28, 0.7, 12.0, 0.55, [400.0, 900.0, 0.2, 10.0]],
	"whirl": [0.14, 0.5, 20.0, 0.55],
	"rain": [0.7, 0.4, 4.0, 0.4, [900.0, 300.0, 0.1, 6.0]],
	"burst": [0.12, 0.6, 30.0, 0.5],
	"snare": [0.4, 0.2, 20.0, 0.3, [500.0, 120.0, 0.5, 8.0]],
	"spit": [0.2, 0.3, 20.0, 0.7, [260.0, 420.0, 0.4, 14.0]],
	"slam": [0.5, 0.7, 14.0, 0.9, [70.0, 35.0, 1.0, 8.0]],
	"gold": [0.14, 0.0, 1.0, 0.0, [1760.0, 1760.0, 0.18, 25.0], [2637.0, 2637.0, 0.1, 25.0]],
	"loot": [0.6, 0.0, 1.0, 0.0, [880.0, 880.0, 0.25, 6.0], [1320.0, 1320.0, 0.2, 5.0]],
	"take": [0.2, 0.0, 1.0, 0.0, [660.0, 990.0, 0.3, 14.0]],
	"equip": [0.15, 0.5, 40.0, 0.3, [440.0, 440.0, 0.25, 20.0]],
	"tea": [0.4, 0.0, 1.0, 0.0, [523.0, 784.0, 0.25, 6.0]],
	"lit": [1.6, 0.1, 6.0, 0.6, [392.0, 392.0, 0.35, 2.0], [587.0, 587.0, 0.25, 2.2], [784.0, 784.0, 0.18, 2.5]],
	"level": [0.9, 0.0, 1.0, 0.0, [523.0, 523.0, 0.3, 4.0], [659.0, 659.0, 0.25, 4.0], [1047.0, 1047.0, 0.2, 3.0]],
	"learn": [0.3, 0.0, 1.0, 0.0, [660.0, 1320.0, 0.3, 10.0]],
	"pop": [0.35, 0.8, 16.0, 0.7, [300.0, 60.0, 0.5, 10.0]],
	"leap": [0.18, 0.4, 20.0, 0.7, [200.0, 600.0, 0.3, 12.0]],
	"birth": [0.5, 0.3, 8.0, 0.8, [140.0, 280.0, 0.5, 6.0]],
	"blink": [0.2, 0.2, 20.0, 0.4, [900.0, 200.0, 0.25, 14.0]],
	"thorns": [0.12, 0.3, 30.0, 0.3, [1200.0, 700.0, 0.15, 30.0]],
	"pick": [0.12, 0.0, 1.0, 0.0, [600.0, 900.0, 0.3, 25.0]],
}

var volume := 0.8:
	set(v):
		volume = v
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, v)))
		AudioServer.set_bus_mute(0, v <= 0.001)
var _made := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _rnd := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rnd.seed = 7
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for n: String in LIST:
		_made[n] = _make(LIST[n])


func _make(d: Array) -> AudioStreamWAV:
	var n := int(d[0] * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var noise: float = d[1]
	var fall := exp(-float(d[2]) / RATE)
	var smooth: float = d[3]
	var low := 0.0
	var parts := d.size() - 4
	var phase := PackedFloat64Array()
	var freq := PackedFloat64Array()
	var slide := PackedFloat64Array()
	var loud := PackedFloat64Array()
	var decay := PackedFloat64Array()
	for i in parts:
		var q: Array = d[4 + i]
		phase.append(0.0)
		freq.append(TAU * float(q[0]) / RATE)
		slide.append(pow(float(q[1]) / float(q[0]), 1.0 / n))
		loud.append(float(q[2]))
		decay.append(exp(-float(q[3]) / RATE))
	for s in n:
		low = low * smooth + _rnd.randf_range(-1.0, 1.0) * (1.0 - smooth)
		var v := low * noise * (1.0 + smooth * 2.5)
		noise *= fall
		for i in parts:
			phase[i] += freq[i]
			freq[i] *= slide[i]
			v += sin(phase[i]) * loud[i]
			loud[i] *= decay[i]
		if s < 40:
			v *= s / 40.0
		if s > n - 200:
			v *= (n - s) / 200.0
		data.encode_s16(s * 2, int(clampf(v * 0.6, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w


func play(name_: String, loud := 1.0, pitch := 1.0) -> void:
	if volume <= 0.001 or not _made.has(name_):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _made[name_]
	p.volume_db = linear_to_db(clampf(loud, 0.01, 1.5))
	p.pitch_scale = clampf(pitch * _rnd.randf_range(0.97, 1.03), 0.3, 3.0)
	p.play()
