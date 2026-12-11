class_name AnalogTVDisplay
extends SubViewportContainer
## Shows a whole game or UI through the analog TV chain. Use it as a SubViewportContainer: put a SubViewport under
## it with your scene inside, and make it fill the window for a full-screen effect. The chain's 360×270 picture is
## stretched back over the same rectangle, so mouse and touch input still land where they appear.

var tv := AnalogTV.new()  # before the exports: their setters use it
var _screen := TextureRect.new()

## The fault strengths, as on AnalogTV.
@export var settings: AnalogTVSettings = AnalogTVSettings.new():
	set(value):
		settings = value
		tv.settings = value
## Paused: the picture, the noise and the rolling stop.
@export var playing := true:
	set(value):
		playing = value
		tv.playing = value


func _init() -> void:
	stretch = true
	tv.settings = settings
	tv.playing = playing
	tv.keep_aspect = false
	add_child(tv, false, INTERNAL_MODE_FRONT)
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.texture = tv.get_output_texture()
	add_child(_screen, false, INTERNAL_MODE_BACK)


func _ready() -> void:
	for child in get_children():
		if child is SubViewport:
			tv.input_texture = child.get_texture()
			return
	push_warning("AnalogTVDisplay: add a SubViewport child holding the scene to show.")
