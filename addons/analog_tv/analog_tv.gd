class_name AnalogTV
extends Node
## The analog TV signal chain: a 360×270 picture goes through ghosting, sharpness, chroma delay, sync separation
## and vertical deflection, then overload and colour killing; snow and interference ride on the signal itself. Feed it with input_texture or
## draw into source_viewport, then show output_texture anywhere (a material, a TextureRect, a 3D screen).
##
## Each stage is a 360×270 SubViewport whose ColorRect runs one shader on the previous stage's picture. A stage's
## viewport holds the previous one as a child, and Godot draws a child viewport before its parent, so the whole
## chain renders in order within one frame. Noise and interference also weaken sync, so they add to the H-sync
## stage instead of bending the picture on their own.

const WIDTH := 360
const HEIGHT := 270
const _PERIOD := HEIGHT + 22  # rolling picture: the field plus its 25-line blanking interval (22 screen lines)
const _SHADERS := "res://addons/analog_tv/shaders/"
const _LINE_PERIOD := 443.0  # a whole line with its blanking, in picture columns (P in hsync_common.gdshaderinc)
const _DRIFT_SPEED := 3600.0  # columns per second a free-running picture races sideways
const _ROLL_SPEED := 180.0  # lines per second the picture rolls while the field oscillator is off its sync
const _ENCODED_LIFT := 0.6  # encoded channel: how far the blanking is raised towards white

## Interference sparks appeared in the picture, each with a size of 0-1; AnalogTVAudio clicks with them.
signal sparked(sizes: PackedFloat32Array)
## The picture jumped off its field sync (far out of tune); size is 0-1, how far it jumped.
signal jumped(size: float)

var _input := TextureRect.new()  # before the exports: their setters use it

## The fault strengths; share one resource between several TVs, or save it as a preset.
@export var settings: AnalogTVSettings = AnalogTVSettings.new()
## Paused: the picture, the noise and the rolling stop.
@export var playing := true
## Picture to show, scaled into 360×270. Leave empty to draw your own nodes into source_viewport.
@export var input_texture: Texture2D:
	set(value):
		input_texture = value
		_input.texture = value
		_input.visible = value != null
## Keep the input's aspect ratio with black bars; off, it is stretched to 4:3.
@export var keep_aspect := true:
	set(value):
		keep_aspect = value
		_input.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if value else TextureRect.STRETCH_SCALE
## Meshes that show the output as a CRT screen. One without a ShaderMaterial override gets crt_screen.gdshader
## on its mesh UVs; one that has its own (crt_screen.gdshader set up in the editor, say) only gets its picture.
@export var screens: Array[GeometryInstance3D] = []

## The 360×270 viewport the chain starts from; 2D nodes added here become the picture.
## Picture line (0-269) the waveform monitor shows (get_scope_texture()); -1 turns it off, and it costs nothing.
var scope_line := -1:
	set(value):
		scope_line = clampi(value, -1, HEIGHT - 1)
		_vp.scope.render_target_update_mode = \
				SubViewport.UPDATE_ALWAYS if scope_line >= 0 else SubViewport.UPDATE_DISABLED
var source_viewport: SubViewport:
	get:
		return _vp.source

## How unsteady line sync is, 0-1: H-sync loss plus what snow, interference and mistuning add to it. The line
## oscillator, and with it AnalogTVAudio's whistle, drifts by this much.
var line_instability := 0.0

var _vp := {}
var _mat := {}
var _rng := RandomNumberGenerator.new()
var _bars := PackedVector4Array()
var _acc := 0.0
var _t := 0.0
var _roll_phase := 0.0  # lines the field has rolled off its sync
var _v_locked := true  # the field oscillator is locked to the field sync
var _v_bounce := 0.0  # lines the locked field bounces off its sync
var _enc_inverted := false  # encoded channel: the scrambler has flipped the video to negative
var _enc_flip_in := 25.0  # seconds until it flips again
var _vc_hue := 0.0  # Videocrypt: radians its hue is turned this frame
var _vc_sat := 1.0  # Videocrypt: its saturation this frame
# The decoder's message without a card, prerendered in its VCR-style on-screen font (fonts/render_osd.gd).
const _OSD_WAIT := preload("res://addons/analog_tv/images/osd_wait.png")
const _OSD_CARD := preload("res://addons/analog_tv/images/osd_insert_card.png")
var _osd_mode := 0  # the encoding the decoder message is for
var _osd_age := 0.0  # seconds since that encoding came on
var _enc_scroll := 0  # encoded channel: lines the front porch dashes have run up (0-3)
var _killer_on := false
var _roll_seen := false
var _seed := 0
var _drift := 0.0
var _jump := 0.0  # lines the picture has jumped off its field sync
var _burst_lost := false  # tuned high: the colour killer has cut the colour for now
var _jump_left := 0  # frames until it snaps back
var _jump_step := 0.0  # lines it rolls on each frame meanwhile
var _ticks := 0
var _slips := PackedFloat32Array()  # line_slips() of the current tick
var _slips_tick := -1


func _init() -> void:
	_bars.resize(5)
	var source := _new_viewport(Vector2i(WIDTH, HEIGHT))
	_vp.source = source
	var black_level := ColorRect.new()
	black_level.size = Vector2(WIDTH, HEIGHT)
	black_level.color = Color8(16, 16, 16)
	source.add_child(black_level)
	_input.size = Vector2(WIDTH, HEIGHT)
	_input.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_input.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_input.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_input.visible = false
	source.add_child(_input)

	var vp := source
	vp = _wrap(vp, "syster", Vector2i(HEIGHT, 2))  # a SubViewport is at least 2 px high; row 1 is unused
	for stage in ["scramble", "ghost", "sharpness", "chroma", "inversion"]:
		vp = _wrap(vp, stage)
	vp = _wrap(vp, "sync_smooth", Vector2i(WIDTH + 83, HEIGHT))
	vp = _wrap(vp, "sync_state", Vector2i(HEIGHT, 2))
	vp = _wrap(vp, "hsync")
	vp = _wrap(vp, "vroll_black", Vector2i(1, 1))
	_vp.vroll_black.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	for stage in ["vroll", "agc", "saturation"]:
		vp = _wrap(vp, stage)
	add_child(vp)

	# Inputs: each stage reads the one before; the H-sync passes all read the inversion stage's picture. Inversion
	# comes before them, so it overloads the active video only, never the blanking they add.
	_src("scramble", "source")
	_mat.scramble.set_shader_parameter("order", _vp.syster.get_texture())
	_src("ghost", "scramble")
	_src("sharpness", "ghost")
	_src("chroma", "sharpness")
	_src("inversion", "chroma")
	_src("sync_smooth", "inversion")
	_src("sync_state", "inversion")
	_mat.sync_state.set_shader_parameter("smooth_lum", _vp.sync_smooth.get_texture())
	_src("hsync", "inversion")
	_mat.hsync.set_shader_parameter("state", _vp.sync_state.get_texture())
	_src("vroll_black", "hsync")
	_src("vroll", "hsync")
	_mat.vroll.set_shader_parameter("black", _vp.vroll_black.get_texture())
	var scope := _new_viewport(Vector2i(886, 240))  # 2 px a sample of the 443-column line
	var rect := ColorRect.new()
	rect.size = Vector2(scope.size)
	rect.material = ShaderMaterial.new()
	rect.material.shader = load(_SHADERS + "scope.gdshader")
	rect.material.set_shader_parameter("src", _vp.inversion.get_texture())
	scope.add_child(rect)
	scope.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(scope)
	_vp.scope = scope
	_mat.scope = rect.material
	_src("agc", "vroll")
	_src("saturation", "agc")


func _ready() -> void:
	for screen in screens:
		if screen == null:
			continue
		var material := screen.material_override as ShaderMaterial
		if material == null:
			material = ShaderMaterial.new()
			material.shader = load(_SHADERS + "crt_screen.gdshader")
			screen.material_override = material
		material.set_shader_parameter("picture", get_output_texture())
	_tick(0.0)


## The waveform monitor's picture of scope_line, 886×240.
func get_scope_texture() -> ViewportTexture:
	return _vp.scope.get_texture()


## The chain's result, 360×270; it updates every frame by itself.
func get_output_texture() -> ViewportTexture:
	return _vp.saturation.get_texture()


## The undisturbed picture, as it enters the chain.
func get_source_texture() -> ViewportTexture:
	return _vp.source.get_texture()


## The H-sync distortion line by line, as the screen shows it: for each pair of neighbouring lines, how many
## columns longer than a true line (443 columns with its blanking) the line oscillator took over it. Empty while
## the line sync holds. Reads the sync state back from the GPU once per picture update (30 a second).
func line_slips() -> PackedFloat32Array:
	if _slips_tick == _ticks:
		return _slips
	_slips_tick = _ticks
	var out := PackedFloat32Array()
	_slips = out
	if not _mat.hsync.get_shader_parameter("on"):
		return out
	var image: Image = _vp.sync_state.get_texture().get_image()
	var slip: int = _mat.hsync.get_shader_parameter("slip")
	out.resize(HEIGHT - 1)
	var prev := 0
	for y in HEIGHT:
		var c: Color = image.get_pixel(y, 0)
		var start := (roundi(c.r * 255.0) | (roundi(c.g * 255.0) << 8)) & 511
		if y > 0:
			out[y - 1] = wrapf(start - prev, -_LINE_PERIOD / 2.0, _LINE_PERIOD / 2.0) - slip
		prev = start
	return out


func _new_viewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	return vp


func _wrap(inner: SubViewport, stage: String, size := Vector2i(WIDTH, HEIGHT)) -> SubViewport:
	var vp := _new_viewport(size)
	var material := ShaderMaterial.new()
	material.shader = load(_SHADERS + stage + ".gdshader")
	var rect := ColorRect.new()
	rect.size = Vector2(size)
	rect.material = material
	vp.add_child(rect)
	vp.add_child(inner)
	_vp[stage] = vp
	_mat[stage] = material
	return vp


func _src(stage: String, from: String) -> void:
	_mat[stage].set_shader_parameter("src", _vp[from].get_texture())


# The noise and the per-frame state advance 30 times a second, whatever the display's refresh rate.
func _process(delta: float) -> void:
	_acc += delta
	if _acc < 1.0 / 30.0:
		return
	_tick(minf(0.1, _acc))
	_acc = 0.0


func _tick(frame_dt: float) -> void:
	if settings == null:
		settings = AnalogTVSettings.new()
	var s := settings
	var dt := frame_dt if playing else 0.0
	_t += dt
	_ticks += 1
	if playing:
		_seed += 1

	# Fine tuning works through the existing stages; 0.48-0.52 is tuned. Tuned low, the chroma and sound carriers slide
	# out of the passband's top: colour and detail go and the signal sinks into snow. Tuned high, the vision carrier
	# slides down the Nyquist slope and the high video frequencies win: the picture sharpens and the colour swells,
	# then the colour drops out at once, the peaking runs away into vertical contour lines over zigzag interference,
	# sync weakens, and from there on only the zigzag changes: it swells and hardens up to the end.
	var lo := s.detuning().x
	var hi := s.detuning().y
	var snow := _add(s.snow, pow(lo, 1.5))
	# The picture's own course on the high side runs ahead: what the detuning alone would show at a tune of 0.80 it
	# shows at 0.62 (hi 0.208 -> 0.583), and the rest of it is done by 0.90 (hi 0.79). Between 0.91 and 0.93
	# (hi 0.8125-0.854) the signal goes in a short rush and the picture turns to nothing but snow.
	var hp := hi * (0.583 / 0.208) if hi < 0.208 else minf(1.0, 0.583 + (hi - 0.208) * (0.417 / 0.582))
	var grow := smoothstep(0.777, 1.0, hp)  # tuned high, from 0.75 on, the zigzag swelling and hardening
	var gone := smoothstep(0.8125, 0.854, hi)
	_strength("ghost", s.ghost)
	_mat.sharpness.set_shader_parameter("k", lerpf(s.sharp, 0.0, 0.8 * lo)
			+ (1.0 - s.sharp) * smoothstep(0.0, 0.5, hp) + 2.0 * smoothstep(0.5, 0.8, hp))
	# The zigzag lies over the whole signal: the picture, the line blanking and sync, the field blanking.
	for stage in ["sharpness", "sync_smooth", "sync_state", "hsync", "vroll", "scope"]:
		_mat[stage].set_shader_parameter("zz_contour", smoothstep(0.55, 0.8, hp))
		_mat[stage].set_shader_parameter("zz_t", _seed / 30.0)
		_mat[stage].set_shader_parameter("zz_grow", grow)
	_strength("chroma", _add(s.chroma, 0.3 * lo))

	var hs := minf(1.0, s.hsync + 0.4 * snow + 0.1 * s.intf + 0.3 * smoothstep(0.6, 0.8, hp))
	line_instability = hs
	_strength("sync_smooth", hs)
	_strength("sync_state", hs)
	_mat.sync_state.set_shader_parameter("jn", snow)
	_mat.sync_state.set_shader_parameter("seed", _seed)
	_strength("hsync", hs)
	var lift := s.hsync  # only H-sync loss raises the blanking: noise, interference and the zigzag ride on it
	for stage in ["sync_smooth", "sync_state", "hsync", "scope"]:
		_mat[stage].set_shader_parameter("lift", lift)
	# Far out of tune on the low side, with the picture nearly lost in snow, the line oscillator runs free: the
	# picture leans by a column a line and races to the right.
	var lost := smoothstep(0.75, 0.9, lo)  # how far gone into free-running snow
	var free_run := lo > 0.75
	if free_run:
		line_instability = 1.0
	if free_run and playing:
		_drift = fmod(_drift + dt * _DRIFT_SPEED, _LINE_PERIOD)
	# Discret 11, Syster and Videocrypt scramble the picture at the head end (scramble.gdshader) and leave the sync
	# alone. Sync suppression's raised blanking and split sync pulses (hsync_common.gdshaderinc) leave the set's
	# line sync at the mercy of the picture; below, enc means sync suppression.
	_mat.scramble.set_shader_parameter("mode", s.encoding())
	# The decoder first checks for a card for 3 s, then asks for one; the clock runs while paused too.
	if s.encoding() != _osd_mode:
		_osd_mode = s.encoding()
		_osd_age = 0.0
	_osd_age += frame_dt
	_mat.hsync.set_shader_parameter("osd_on", s.encoding() >= 2)
	_mat.hsync.set_shader_parameter("osd", _OSD_WAIT if _osd_age < 3.0 else _OSD_CARD)
	_mat.scramble.set_shader_parameter("seed", _seed)
	# Videocrypt's colour: the hue drifts back towards true and jumps a little each frame, the saturation flickers.
	if s.encoding() == 4 and playing:
		_vc_hue = _vc_hue * 0.92 + (_rng.randf() - 0.5) * 0.5
		_vc_sat += (0.55 + 0.7 * _rng.randf() - _vc_sat) * 0.6
	_mat.scramble.set_shader_parameter("vc_hue", _vc_hue)
	_mat.scramble.set_shader_parameter("vc_sat", _vc_sat)
	_mat.syster.set_shader_parameter("on", s.encoding() == 3)
	_mat.syster.set_shader_parameter("seed", _seed)
	var enc := s.encoding() == 1
	if enc:
		line_instability = maxf(line_instability, 0.65)
	# Encoded channel: every 20-30 s the scrambler flips the video between normal and negative.
	if not enc:
		_enc_inverted = false
		_enc_flip_in = _rng.randf_range(20.0, 30.0)
	elif playing:
		_enc_flip_in -= dt
		if _enc_flip_in <= 0.0:
			_enc_inverted = not _enc_inverted
			_enc_flip_in = _rng.randf_range(20.0, 30.0)
	var negative := s.inverted() != _enc_inverted
	_mat.inversion.set_shader_parameter("on", negative)
	var enc_lift := _ENCODED_LIFT if enc else 0.0
	for stage in ["sync_smooth", "sync_state", "hsync", "scope"]:
		_mat[stage].set_shader_parameter("enc", enc)
		_mat[stage].set_shader_parameter("enc_lift", enc_lift)
	if enc and playing:
		_enc_scroll = (_enc_scroll + 1) % 4
	_mat.hsync.set_shader_parameter("enc_scroll", _enc_scroll)
	_mat.scope.set_shader_parameter("enc_scroll", _enc_scroll)
	_mat.scope.set_shader_parameter("line", maxi(scope_line, 0))
	_mat.sync_smooth.set_shader_parameter("on", hs > 0.0 or enc)
	_mat.sync_state.set_shader_parameter("on", hs > 0.0 or enc)
	_mat.hsync.set_shader_parameter("on", hs > 0.0 or free_run or enc)
	_mat.hsync.set_shader_parameter("slip", 1 if free_run else 0)
	_mat.hsync.set_shader_parameter("drift", _drift if free_run else 0.0)

	# V-hold: vr is how unstable the field oscillator is. Locked, the picture bounces a little; now and then it slips
	# off the field sync and jumps out, so the field blanking shows as a bar near the top or the bottom, and after a
	# while it locks again, overshooting a little. The more unstable, the more often it slips and the longer it stays
	# out; at 1 it never locks, jumping from place to place. With the line oscillator running free it rolls.
	# An encoded channel unsettles the field sync a little too: the picture bounces and slips now and then.
	var vr := _add(_add(s.vroll, (0.45 + 0.2 * lost) if free_run else 0.0), 0.2 if enc else 0.0)
	var never_locks := vr >= 1.0 or free_run
	if vr <= 0.0:
		_v_locked = true
		_roll_phase = 0.0
		_v_bounce = 0.0
	elif playing:
		if _v_locked:
			_v_bounce = lerpf(_v_bounce, _rng.randf_range(-3.0, 3.0) * vr, 0.5)
			if never_locks or _rng.randf() < 3.0 * vr * vr * dt:
				_v_locked = false
				_roll_phase = _jump_out()
		elif free_run:
			_roll_phase = fmod(_roll_phase + dt * _ROLL_SPEED, _PERIOD)
		elif not never_locks and _rng.randf() < 2.0 * (1.0 - vr) * dt:
			_v_locked = true
			_roll_phase = 0.0
			_v_bounce = 10.0 * (1.0 if _rng.randf() < 0.5 else -1.0)
		elif never_locks and _rng.randf() < 0.5 * dt:
			_roll_phase = _jump_out()
	# The field sync, a long pulse, holds out longer than the line sync; far out of tune it is missed now and then,
	# the picture rolls off very fast for a few frames and snaps straight back when the set catches the pulse again.
	if playing:
		if _jump_left > 0:
			_jump_left -= 1
			_jump = _jump + _jump_step if _jump_left > 0 else 0.0
		elif _rng.randf() < 1.2 * smoothstep(0.48, 0.75, maxf(lo, hi)) * dt:
			_jump_step = _rng.randf_range(30.0, 55.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
			_jump = _jump_step
			_jump_left = _rng.randi_range(2, 4)
			jumped.emit(absf(_jump_step) * _jump_left / 220.0)
	var rolling := vr > 0.0 or _jump != 0.0
	var vs := vr if vr > 0.0 else (0.25 if _jump != 0.0 else 0.0)
	var off := posmod(floori(_roll_phase + _v_bounce + _jump), _PERIOD)
	var v_lift := maxf(vs, enc_lift)  # how far the field blanking is raised
	_mat.vroll_black.set_shader_parameter("s", v_lift)
	_mat.vroll_black.set_shader_parameter("off", off)
	_mat.vroll_black.set_shader_parameter("ease", (minf(1.0, dt * 10.0) if _roll_seen else 1.0) if rolling else 0.0)
	_roll_seen = _roll_seen or rolling
	_mat.vroll.set_shader_parameter("s", v_lift)
	_mat.vroll.set_shader_parameter("on", rolling)
	_mat.vroll.set_shader_parameter("off", off)
	_mat.vroll.set_shader_parameter("seed", _seed)
	_mat.scope.set_shader_parameter("v_on", rolling)
	_mat.scope.set_shader_parameter("v_off", off)
	_mat.scope.set_shader_parameter("v_lift", v_lift)
	_mat.scope.set_shader_parameter("v_seed", _seed)


	# Snow and interference are part of the signal (rf_noise.gdshaderinc): the H-sync stage puts them on every line,
	# blanking and sync included, the V-roll stage on the field blanking, and the waveform monitor shows them.
	# Interference sparks fall anywhere in the field, its blanking too. Past full strength the snow hides the
	# picture entirely, as at the ends of the fine tuning.
	var si := s.intf
	var sn := lerpf(lerpf(snow, 1.25, smoothstep(0.8, 1.0, lo)), 1.25, gone)
	var nb := 0
	if playing:
		nb = 1 + floori(_rng.randf() * 5.0 * si) if si > 0.0 and _rng.randf() < 0.6 * si else 0
		var sizes := PackedFloat32Array()
		for k in nb:
			_bars[k] = Vector4(floorf(_rng.randf() * (_PERIOD - 2)), floorf(_rng.randf() * _LINE_PERIOD),
					8.0 + _rng.randf() * 60.0, 2.0 if _rng.randf() < 0.4 else 1.0)
			sizes.append(_bars[k].z / 68.0 * _bars[k].w / 2.0)
		if nb > 0:
			sparked.emit(sizes)
	for stage in ["hsync", "vroll", "scope"]:
		_mat[stage].set_shader_parameter("intf", si)
		_mat[stage].set_shader_parameter("intf_t", _t)
		_mat[stage].set_shader_parameter("noise_seed", _seed)
		_mat[stage].set_shader_parameter("snow", sn)
		if playing:
			_mat[stage].set_shader_parameter("bar_count", nb)
			_mat[stage].set_shader_parameter("bars", _bars)
	_mat.agc.set_shader_parameter("contrast", lerpf(1.0 + 1.6 * lost + 1.0 * grow, 2.6, gone))

	# Colour killer: it holds colour or B/W for a few frames, then flips; above 35% this never stops.
	var ss := _add(s.sat, smoothstep(0.05, 0.5, lo))
	var ks := 1.0
	# The colour signal itself, the burst with it, as the waveform monitor sees it: weakened by the colour loss,
	# swollen when tuned high; the colour killer's chatter and its cut-off are the set's own doing and stay out.
	var signal_chroma := 1.0
	if ss > 0.0:
		ks = 1.0 - ss * 1.05 + 0.12 * ss * sin(_t * 4.1) * sin(_t * 1.3)
		signal_chroma = clampf(ks, 0.0, 1.0)
		if ss > 0.35:
			var p := minf(1.0, (ss - 0.35) / 0.3)
			if playing and _rng.randf() < (0.25 if _killer_on else 0.1) * p:
				_killer_on = not _killer_on
			if _killer_on:
				ks = maxf(ks, 0.8)
		else:
			_killer_on = false
		ks = clampf(ks, 0.0, 1.0)
	# Tuned high the colour swells, up to 4x by a tune of 0.72 (hp 0.7325). Between 0.72 and 0.76 (hp 0.792) the
	# burst comes and goes: the colour killer chatters between the colour and B/W, B/W winning towards 0.76, and
	# beyond that the colour is gone.
	if hp > 0.792:
		ks = 0.0
	elif hp > 0.0:
		ks *= 1.0 + 3.0 * smoothstep(0.0, 0.7325, hp)
		if hp > 0.7325:
			var f := (hp - 0.7325) / (0.792 - 0.7325)
			if playing and _rng.randf() < ((0.3 * (1.0 - f) + 0.05) if _burst_lost else (0.1 + 0.3 * f)):
				_burst_lost = not _burst_lost
			if _burst_lost:
				ks = 0.0
		else:
			_burst_lost = false
	_mat.saturation.set_shader_parameter("k", ks)
	_mat.scope.set_shader_parameter("chroma_gain", signal_chroma * (1.0 + 3.0 * smoothstep(0.0, 0.7325, hp)))


## Two causes of the same fault, each 0-1, combined so that neither alone exceeds 1.
# V-hold slip: how far the field jumps off its sync, so the whole field blanking bar shows 3-58 lines from the top or
# the bottom of the screen.
func _jump_out() -> float:
	var lines := _rng.randf_range(25.0, 80.0)
	return lines if _rng.randf() < 0.5 else _PERIOD - lines


func _add(a: float, b: float) -> float:
	return a + b - a * b


func _strength(stage: String, value: float) -> void:
	_mat[stage].set_shader_parameter("s", value)
	_mat[stage].set_shader_parameter("on", value > 0.0)
