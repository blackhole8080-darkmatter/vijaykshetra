extends Node
## Every sound in the valley, made from numbers when the game starts, so there is nothing to download.

const RATE := 22050
var sounds := {}
var voices: Array[AudioStreamPlayer] = []
var next := 0

func _ready() -> void:
	sounds.shot = _make(0.7, func(t, r): return r * exp(-t * 26.0) * 1.0 + sin(t * TAU * (95.0 - t * 90.0)) * exp(-t * 11.0) * 0.8 + r * exp(-t * 6.0) * 0.16)
	sounds.clash = _make(0.4, func(t, r): return (sin(t * TAU * 2310) * 0.4 + sin(t * TAU * 3470) * 0.3 + sin(t * TAU * 5120) * 0.2) * exp(-t * 15.0) + r * exp(-t * 70.0) * 0.5)
	sounds.swing = _make(0.24, func(t, r): return r * sin(minf(t / 0.24, 1.0) * PI) ** 2 * 0.35)
	sounds.thud = _make(0.3, func(t, r): return sin(t * TAU * (120.0 - t * 160.0)) * exp(-t * 14.0) + r * exp(-t * 40.0) * 0.25)
	sounds.ready = _make(0.5, func(t, _r): return (sin(t * TAU * 392) + sin(t * TAU * 588) * 0.5) * exp(-t * 7.0) * 0.4)
	sounds.horn = _make(1.9, func(t, _r):
		var f := 196.0 if t < 0.6 else 294.0
		var on := minf(1.0, t * 14.0) * minf(1.0, (1.9 - t) * 3.0)
		return (sin(t * TAU * f) + sin(t * TAU * f * 2) * 0.5 + sin(t * TAU * f * 3) * 0.32 + sin(t * TAU * f * 4) * 0.16) * 0.32 * on)
	for i in 10:
		var v := AudioStreamPlayer.new()
		add_child(v)
		voices.append(v)

func _make(seconds: float, wave: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var soft := 0.0
	for i in n:
		soft = lerpf(soft, randf_range(-1.0, 1.0), 0.55)
		data.encode_s16(i * 2, int(clampf(wave.call(float(i) / RATE, soft), -1.0, 1.0) * 26000))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	return out

func play(what: String, loud := 1.0, away := 0.0) -> void:
	loud *= 1.0 / (1.0 + away * 0.05)
	if loud < 0.04 or DisplayServer.get_name() == "headless":
		return
	var v := voices[next]
	next = (next + 1) % voices.size()
	v.stream = sounds[what]
	v.volume_db = linear_to_db(loud) - 6.0
	v.pitch_scale = randf_range(0.93, 1.07) if what != "horn" else 1.0
	v.play()
