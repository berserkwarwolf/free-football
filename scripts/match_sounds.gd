extends Node
class_name MatchSounds
# Original, synthesized non-musical ball and whistle sounds. No external assets.
var player: AudioStreamPlayer
var effects: Dictionary = {}

func _ready() -> void:
	player = AudioStreamPlayer.new()
	add_child(player)
	player.volume_db = -12
	effects["kick"] = _clip(0.13, false)
	effects["whistle"] = _clip(0.29, true)

func play_effect(effect: String) -> void:
	if player and effects.has(effect) and DisplayServer.get_name() != "headless":
		player.stream = effects[effect]
		player.play()

func _clip(duration: float, whistle: bool) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	var samples := int(duration*rate)
	data.resize(samples*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 117
	for i in range(samples):
		var t := float(i)/rate
		var env := minf(1.0,t*250.0)*pow(1.0-t/duration,1.5)
		var v: float
		if whistle:
			v = (sin(TAU*2350.0*t + sin(TAU*24.0*t)*0.6)*0.5+sin(TAU*3120.0*t)*0.16)*env
		else:
			v = (sin(TAU*(145.0-380.0*t)*t)*0.5+rng.randf_range(-1,1)*0.55)*env
		data.encode_s16(i*2,int(clampf(v,-1,1)*25000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav
