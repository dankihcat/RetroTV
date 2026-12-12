class_name AnalogTVAudio
extends Node
## The sound of an analog TV set, driven by an AnalogTV node. Two sources, as in a real set:
## - the speaker: the programme sound (routed here with route() or programme_players) plus what disturbed FM sound
##   reception adds: hiss and dropouts past the FM threshold, a buzz made from the video itself (mistuning,
##   overload, weak signal), clicks with the interference sparks. It plays through a small-speaker band filter and
##   the volume knob.
## - the chassis: the line-output transformer's whistle at the line frequency, which sinks and warbles as line
##   sync gets unsteady.
## The reasoning behind each sound is in README.md, "Sound".

const LINE_HZ := 15625.0
const LOST_LINE_HZ := 15150.0  # where the free-running line oscillator, and its whistle, sink with sync gone
const LOWEST_LINE_HZ := 14800.0  # the whistle never swings below this
const _FIELD_LINES := 312.5
const _LINE_COLUMNS := 443.0  # a whole line with its blanking, in picture columns (AnalogTV._LINE_PERIOD)
const SLIP_GAIN := 2.0  # how much wider the whistle's pitch swings than the picture's line slips (1 column ≈ 70 Hz)
const _BLANK_LINES := 25  # field blanking, the first 8 of them with the broad field-sync pulses
const _SYNC := -0.43  # sync level below blanking, with white at 1
const BUZZ_MAX := 25.0  # mistuning buzz gain, reached at 50%; the speaker saturates it
const BUZZ_LEVEL := 0.5  # loudness of the saturated buzz, before mistuning fades it out

## The AnalogTV whose settings and picture drive the sound.
@export var tv: AnalogTV:
	set(value):
		if tv:
			tv.sparked.disconnect(_on_sparked)
			tv.jumped.disconnect(_on_jumped)
		tv = value
		_rows_material.set_shader_parameter("picture", tv.get_source_texture() if tv else null)
		if tv:
			tv.sparked.connect(_on_sparked)
			tv.jumped.connect(_on_jumped)
## The set's volume knob: it scales everything from the speaker, not the chassis whistle.
@export_range(0.0, 1.0) var volume := 0.8
## Level of the chassis whistle; 0 turns it off.
@export_range(0.0, 1.0) var whistle := 0.3
## Ignore the reception faults, as when comparing with the clean signal; the chassis keeps whistling.
@export var clean := false
## Players carrying the programme sound (VideoStreamPlayer, AudioStreamPlayer, ...); _ready() routes them here.
@export var programme_players: Array[Node] = []
## The bus the set's sound ends up on.
@export var output_bus: StringName = &"Master":
	set(value):
		output_bus = value
		AudioServer.set_bus_send(AudioServer.get_bus_index(_speaker_bus), value)
		_chassis.bus = value

static var _count := 0

var _speaker_bus: StringName
var _programme_bus: StringName
var _knob := AudioEffectAmplify.new()
var _programme_gain := AudioEffectAmplify.new()
var _programme_distortion := AudioEffectDistortion.new()
var _speaker := AudioStreamPlayer.new()
var _chassis := AudioStreamPlayer.new()
var _speaker_out: AudioStreamGeneratorPlayback
var _chassis_out: AudioStreamGeneratorPlayback
var _rows := SubViewport.new()  # the source picture's row brightness, for the video buzz
var _rows_material := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
var _rate := 44100.0
var _smooth := 0.0  # per-sample step of the level changes (20 ms)
var _deemphasis := 0.0  # the FM receiver's 50 µs de-emphasis, per sample
var _click_decay := 0.0  # a click dies away in a few ms

# Levels the speaker and chassis glide to, set each frame.
var _hiss_to := 0.0
var _buzz_to := 0.0
var _buzz_out_to := BUZZ_LEVEL
var _whistle_to := 0.0
var _line_hz_to := LINE_HZ

var _hiss := 0.0
var _buzz := 0.0
var _buzz_out := BUZZ_LEVEL
var _whistle_amp := 0.0
var _line_hz := LINE_HZ
var _noise := 22222  # white-noise generator state
var _sample := 0  # speaker samples written so far
var _clicks: Array[Vector2] = []  # due sample, strength
var _click := 0.0
var _click_sign := 1.0
var _field := PackedFloat32Array()  # video level of each line of a field, sync and blanking included
var _brightness := 0.5  # the source picture's average luma
var _video_line := 0.0
var _last_level := 0.0
var _video_buzz := 0.0
var _line_phase := 0.0
var _slips := PackedFloat32Array()  # AnalogTV.line_slips() of the latest picture
var _scan_line := 0.0  # the line of the field the line oscillator is on
var _slip_mean := 0.0  # the picture's lean, line slip averaged over a few tenths of a second
var _dropout := 0.0  # seconds left of a programme sound dropout
var _pops := 0.0


func _init() -> void:
	_count += 1
	_speaker_bus = "AnalogTV %d speaker" % _count
	_programme_bus = "AnalogTV %d programme" % _count
	var low_cut := AudioEffectHighPassFilter.new()
	low_cut.cutoff_hz = 150.0
	low_cut.db = AudioEffectFilter.FILTER_12DB
	var high_cut := AudioEffectLowPassFilter.new()
	high_cut.cutoff_hz = 7000.0
	high_cut.db = AudioEffectFilter.FILTER_12DB
	_add_bus(_speaker_bus, output_bus, [low_cut, high_cut, _knob])
	_programme_distortion.mode = AudioEffectDistortion.MODE_OVERDRIVE
	_add_bus(_programme_bus, _speaker_bus, [_programme_gain, _programme_distortion])

	_rows.size = Vector2i(1, AnalogTV.HEIGHT)
	_rows.disable_3d = true
	_rows.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_rows_material.shader = preload("res://addons/analog_tv/shaders/row_mean.gdshader")
	var rect := ColorRect.new()
	rect.size = Vector2(_rows.size)
	rect.material = _rows_material
	_rows.add_child(rect)
	add_child(_rows, false, INTERNAL_MODE_FRONT)
	_field.resize(ceili(_FIELD_LINES))
	_build_field(PackedFloat32Array())


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for bus in [_programme_bus, _speaker_bus]:
			var i := AudioServer.get_bus_index(bus)
			if i >= 0:
				AudioServer.remove_bus(i)


func _ready() -> void:
	_rate = AudioServer.get_mix_rate()
	_smooth = 1.0 - exp(-1.0 / (0.02 * _rate))
	_deemphasis = 1.0 - exp(-1.0 / (0.00005 * _rate))
	_click_decay = exp(-1.0 / (0.003 * _rate))
	for player in [_speaker, _chassis]:
		var generator := AudioStreamGenerator.new()
		generator.mix_rate = _rate
		generator.buffer_length = 0.08
		player.stream = generator
		add_child(player, false, INTERNAL_MODE_FRONT)
	_speaker.bus = _speaker_bus
	_chassis.bus = output_bus
	_speaker.play()
	_chassis.play()
	_speaker_out = _speaker.get_stream_playback()
	_chassis_out = _chassis.get_stream_playback()
	for player in programme_players:
		route(player)


## The bus programme sound goes to; route() puts a player on it.
func get_programme_bus() -> StringName:
	return _programme_bus


## Plays a VideoStreamPlayer's or AudioStreamPlayer's sound through the set.
func route(player: Node) -> void:
	player.set("bus", _programme_bus)


func _process(delta: float) -> void:
	var on := tv != null and tv.playing
	var s: AnalogTVSettings = tv.settings if tv and tv.settings and not clean else null
	var snow := s.snow if s else 0.0
	var intf := s.intf if s else 0.0
	var detuning := s.detuning() if s else Vector2.ZERO
	var lo := detuning.x  # tuned low: the sound carrier slides out at once
	var hi := detuning.y  # tuned high: the video buzz first, then the hiss

	# FM sound holds up while the picture is already snowy, then breaks down fast past its threshold. Mistuning
	# moves the sound carrier off the filter's flat top into hiss, and any buzz carried on it fades with it.
	var fm := maxf(smoothstep(0.55, 0.95, snow), maxf(smoothstep(0.8, 1.0, hi), smoothstep(0.6, 1.0, lo)))
	var off_carrier := maxf(smoothstep(0.5, 0.9, hi), lo)
	_hiss_to = (0.01 * snow + 0.3 * maxf(fm, off_carrier)) if on else 0.0
	_buzz_out_to = BUZZ_LEVEL * (1.0 - off_carrier)
	_buzz_to = (0.004 + BUZZ_MAX * smoothstep(0.0, 0.5, hi) + 0.08 * smoothstep(0.35, 1.0, snow) + (0.12 if s.inverted() else 0.0)
			+ 0.03 * intf) if on and s else (0.004 if on else 0.0)
	_dropout -= delta
	if on and _dropout <= 0.0 and _rng.randf() < 6.0 * fm * delta:
		_dropout = _rng.randf_range(0.02, 0.1)
		_queue_click(0.15 + 0.25 * _rng.randf())
	_pops += 25.0 * fm * delta * 2.0 * _rng.randf() if on else 0.0
	while _pops >= 1.0:
		_pops -= 1.0
		_queue_click(0.1 + 0.2 * _rng.randf(), _rng.randf() * delta)
	# At the low end of the fine tuning nothing of the programme is left; tuned high, it is gone from a tune of 0.90
	# (hi 0.79), fading from 0.83.
	var gain := (1.0 - 0.9 * fm) * (1.0 - maxf(lo, smoothstep(0.65, 0.79, hi))) * (0.05 if _dropout > 0.0 else 1.0)
	_programme_gain.volume_db = linear_to_db(maxf(gain, 0.0001))
	# On the filter's slope the sound carrier's FM turns partly into AM, and the programme distorts.
	_programme_distortion.drive = 0.6 * smoothstep(0.2, 1.0, hi)
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(_programme_bus), 1, _programme_distortion.drive > 0.0)
	_knob.volume_db = linear_to_db(maxf(volume, 0.0001))

	# Reading the picture back stalls the GPU a little, so only while the buzz can be heard.
	if _buzz_to > 0.01:
		var image := _rows.get_texture().get_image()
		if image:
			var rows := PackedFloat32Array()
			rows.resize(image.get_height())
			var sum := 0.0
			for y in rows.size():
				rows[y] = image.get_pixel(0, y).r
				sum += rows[y]
			_brightness = sum / rows.size()
			_build_field(rows)
	# Dark scenes buzz quietly, bright ones loudly.
	_buzz_to *= 0.15 + 0.85 * _brightness

	# Without sync the line oscillator free-runs below 15 625 Hz, pulled about by what is left of the pulses: the
	# whistle follows it line by line, by the same line periods that bend and tear the picture.
	var hs := tv.line_instability if tv and s else 0.0
	_line_hz_to = lerpf(LINE_HZ, LOST_LINE_HZ, hs)
	_slips = tv.line_slips().duplicate() if tv and s and _whistle_amp > 0.0001 else PackedFloat32Array()
	# The pitch swings around the drifted tone, not with the picture's steady lean, and wider than one line's slip
	# alone would move it, so that what the picture does can be heard.
	if not _slips.is_empty():
		var mean := 0.0
		for d in _slips:
			mean += d
		_slip_mean += (mean / _slips.size() - _slip_mean) * minf(1.0, 3.0 * delta)
		for i in _slips.size():
			_slips[i] = SLIP_GAIN * (_slips[i] - _slip_mean)
	_whistle_to = whistle

	_fill_speaker(_speaker_out.get_frames_available())
	_fill_chassis(_chassis_out.get_frames_available())


# One field of the video signal, line by line: the field-sync pulses, the blanking, then each line's sync pulse
# and picture (an empty rows array gives a mid-grey picture).
func _build_field(rows: PackedFloat32Array) -> void:
	var active := _field.size() - _BLANK_LINES
	for line in _field.size():
		if line < 8:
			_field[line] = 0.85 * _SYNC
		elif line < _BLANK_LINES:
			_field[line] = 0.07 * _SYNC
		else:
			var luma := rows[(line - _BLANK_LINES) * rows.size() / active] if rows.size() > 0 else 0.5
			_field[line] = 0.07 * _SYNC + 0.75 * luma


func _on_sparked(sizes: PackedFloat32Array) -> void:
	if clean or tv == null:
		return
	for size in sizes:
		_queue_click(0.1 + 0.5 * size, _rng.randf() / 30.0)


# A picture jump crackles like interference: a burst of 3-7 clicks within a tenth of a second, loud enough to stand
# out of the hiss that comes with it.
func _on_jumped(size: float) -> void:
	if clean or tv == null:
		return
	for i in 3 + _rng.randi() % 5:
		_queue_click(0.6 + 0.9 * size * _rng.randf(), _rng.randf() * 0.1)


func _queue_click(strength: float, after := 0.0) -> void:
	_clicks.append(Vector2(_sample + after * _rate, strength))
	_clicks.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)


func _fill_speaker(frames: int) -> void:
	if frames <= 0:
		return
	var buffer := PackedVector2Array()
	buffer.resize(frames)
	var line_step := LINE_HZ / _rate
	var last_line := _field.size() - 1
	var due: float = _clicks[0].x if _clicks.size() > 0 else INF
	for i in frames:
		_hiss += (_hiss_to - _hiss) * _smooth
		_buzz += (_buzz_to - _buzz) * _smooth
		_buzz_out += (_buzz_out_to - _buzz_out) * _smooth
		_noise = (_noise * 1103515245 + 12345) & 0x7fffffff
		var white := float(_noise) / 1073741823.5 - 1.0
		# Video buzz: the video phase-modulates the sound carrier, and the FM detector gives back its rate of
		# change, line by line; a field repeats 50 times a second, so the buzz is built of 50 Hz harmonics.
		_video_line += line_step
		if _video_line >= _FIELD_LINES:
			_video_line -= _FIELD_LINES
		var level := _field[mini(int(_video_line), last_line)]
		_video_buzz += ((level - _last_level) * 2.0 - _video_buzz) * _deemphasis
		_last_level = level
		while _sample >= due:
			_click = maxf(_click, _clicks.pop_front().y)
			_click_sign = 1.0 if white >= 0.0 else -1.0
			due = _clicks[0].x if _clicks.size() > 0 else INF
		var x := white * (_hiss + 0.6 * _click) + _click_sign * _click * 0.5 + _buzz_out * tanh(_video_buzz * _buzz)
		_click *= _click_decay
		_sample += 1
		buffer[i] = Vector2(x, x)
	_speaker_out.push_buffer(buffer)


func _fill_chassis(frames: int) -> void:
	if frames <= 0:
		return
	var buffer := PackedVector2Array()
	buffer.resize(frames)
	var hz_step := (_line_hz_to - _line_hz) / frames
	for i in frames:
		_whistle_amp += (_whistle_to - _whistle_amp) * _smooth
		_line_hz += hz_step
		var hz := _line_hz
		if not _slips.is_empty():
			hz = clampf(hz * _LINE_COLUMNS / (_LINE_COLUMNS + _slips[mini(int(_scan_line), _slips.size() - 1)]),
					LOWEST_LINE_HZ, LINE_HZ)
		_scan_line = fmod(_scan_line + hz / _rate, _FIELD_LINES)
		_line_phase += hz / _rate
		if _line_phase >= 1.0:
			_line_phase -= 1.0
		var x := 0.3 * sin(TAU * _line_phase) * _whistle_amp
		buffer[i] = Vector2(x, x)
	_chassis_out.push_buffer(buffer)


func _add_bus(bus: StringName, send: StringName, effects: Array) -> void:
	var i := AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_send(i, send)
	for effect in effects:
		AudioServer.add_bus_effect(i, effect)
