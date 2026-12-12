# Renders the decoder's two messages, in VCR OSD Mono, to images/osd_wait.png and images/osd_insert_card.png
# (360x270, transparent). Run from the project folder: godot --path . --script res://addons/analog_tv/fonts/render_osd.gd
extends SceneTree

const TEXTS := {"osd_wait": "PLEASE WAIT", "osd_insert_card": "PLEASE\nINSERT  CARD"}

func _initialize() -> void:
	var font: FontFile = load("res://addons/analog_tv/fonts/vcr_osd_mono.ttf")
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	var vps := {}
	for name in TEXTS:
		var vp := SubViewport.new()
		vp.size = Vector2i(360, 270)
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var label := Label.new()
		label.text = TEXTS[name]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.position = Vector2(0, 186)
		label.size = Vector2(360, 48)
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_color", Color8(235, 235, 235))
		label.add_theme_color_override("font_outline_color", Color8(16, 16, 16))
		label.add_theme_constant_override("outline_size", 3)
		vp.add_child(label)
		root.add_child(vp)
		vps[name] = vp
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	for name in vps:
		vps[name].get_texture().get_image().save_png("res://addons/analog_tv/images/%s.png" % name)
	quit()
