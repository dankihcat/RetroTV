class_name AnalogTV
extends Node
## The analog TV signal chain: a 360×270 picture goes through ghosting, sharpness, chroma delay, sync separation
## and vertical deflection, then overload, interference, snow and colour killing. Feed it with input_texture or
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
var source_viewport: SubViewport:
	get:
		return _vp.source

var _vp := {}
var _mat := {}
var _rng := RandomNumberGenerator.new()
var _bars := PackedVector4Array()
var _acc := 0.0
var _t := 0.0
var _roll_phase := 0.0
var _killer_on := false
var _roll_seen := false
var _seed := 0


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
	for stage in ["ghost", "sharpness", "chroma"]:
		vp = _wrap(vp, stage)
	vp = _wrap(vp, "sync_smooth", Vector2i(WIDTH + 83, HEIGHT))
	vp = _wrap(vp, "sync_state", Vector2i(HEIGHT, 2))
	vp = _wrap(vp, "hsync")
	vp = _wrap(vp, "vroll_black", Vector2i(1, 1))
	_vp.vroll_black.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	for stage in ["vroll", "inversion", "interference", "snow", "saturation"]:
		vp = _wrap(vp, stage)
	add_child(vp)

	# Inputs: each stage reads the one before; the H-sync passes all read the chroma stage's picture.
	_src("ghost", "source")
	_src("sharpness", "ghost")
	_src("chroma", "sharpness")
	_src("sync_smooth", "chroma")
	_src("sync_state", "chroma")
	_mat.sync_state.set_shader_parameter("smooth_lum", _vp.sync_smooth.get_texture())
	_src("hsync", "chroma")
	_mat.hsync.set_shader_parameter("state", _vp.sync_state.get_texture())
	_src("vroll_black", "hsync")
	_src("vroll", "hsync")
	_mat.vroll.set_shader_parameter("black", _vp.vroll_black.get_texture())
	_src("inversion", "vroll")
	_src("interference", "inversion")
	_src("snow", "interference")
	_src("saturation", "snow")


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


## The chain's result, 360×270; it updates every frame by itself.
func get_output_texture() -> ViewportTexture:
	return _vp.saturation.get_texture()


## The undisturbed picture, as it enters the chain.
func get_source_texture() -> ViewportTexture:
	return _vp.source.get_texture()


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
	if playing:
		_seed += 1

	_strength("ghost", s.ghost)
	_mat.sharpness.set_shader_parameter("k", s.sharp)
	_strength("chroma", s.chroma)

	var hs := minf(1.0, s.hsync + 0.4 * s.snow + 0.1 * s.intf)
	_strength("sync_smooth", hs)
	_strength("sync_state", hs)
	_mat.sync_state.set_shader_parameter("jn", s.snow)
	_mat.sync_state.set_shader_parameter("seed", _seed)
	_strength("hsync", hs)

	var vr := s.vroll
	if vr > 0.0:
		_roll_phase = fmod(_roll_phase + dt * (80.0 * vr + 1720.0 * vr * vr * vr * vr), _PERIOD)
	var off := floori(_roll_phase)
	_mat.vroll_black.set_shader_parameter("s", vr)
	_mat.vroll_black.set_shader_parameter("off", off)
	_mat.vroll_black.set_shader_parameter("ease", (minf(1.0, dt * 10.0) if _roll_seen else 1.0) if vr > 0.0 else 0.0)
	_roll_seen = _roll_seen or vr > 0.0
	_strength("vroll", vr)
	_mat.vroll.set_shader_parameter("off", off)
	_mat.vroll.set_shader_parameter("seed", _seed)

	_strength("inversion", s.inv)

	var si := s.intf
	_strength("interference", si)
	_mat.interference.set_shader_parameter("t", _t)
	_mat.interference.set_shader_parameter("seed", _seed)
	if playing:
		var nb := 1 + floori(_rng.randf() * 5.0 * si) if si > 0.0 and _rng.randf() < 0.6 * si else 0
		for k in nb:
			_bars[k] = Vector4(floorf(_rng.randf() * (HEIGHT - 2)), floorf(_rng.randf() * WIDTH),
					8.0 + _rng.randf() * 60.0, 2.0 if _rng.randf() < 0.4 else 1.0)
		_mat.interference.set_shader_parameter("bar_count", nb)
		_mat.interference.set_shader_parameter("bars", _bars)

	_strength("snow", s.snow)
	_mat.snow.set_shader_parameter("seed", _seed)

	# Colour killer: it holds colour or B/W for a few frames, then flips; above 35% this never stops.
	var ss := s.sat
	var ks := 1.0
	if ss > 0.0:
		ks = 1.0 - ss * 1.05 + 0.12 * ss * sin(_t * 4.1) * sin(_t * 1.3)
		if ss > 0.35:
			var p := minf(1.0, (ss - 0.35) / 0.3)
			if playing and _rng.randf() < (0.25 if _killer_on else 0.1) * p:
				_killer_on = not _killer_on
			if _killer_on:
				ks = maxf(ks, 0.8)
		else:
			_killer_on = false
		ks = clampf(ks, 0.0, 1.0)
	_mat.saturation.set_shader_parameter("k", ks)


func _strength(stage: String, value: float) -> void:
	_mat[stage].set_shader_parameter("s", value)
	_mat[stage].set_shader_parameter("on", value > 0.0)
