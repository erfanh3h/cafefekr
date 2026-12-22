class_name CardTabletopFX
extends RefCounted

# CardTabletopFX - Lightweight shared tabletop card physics, haptics, flip, zoom & VFX helpers
# Pure Godot Control/Tween APIs (zero shaders, zero allocations per frame, mobile 60 FPS safe).

const FontHekayat: Font = preload("res://assets/fonts/hekayat.ttf")

static func haptic(ms: int = 18) -> void:
	if not (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		return
	if Engine.is_editor_hint():
		return
	var am: Node = _get_audio_manager()
	if am != null and ("is_haptics_enabled" in am) and not bool(am.is_haptics_enabled):
		return
	Input.vibrate_handheld(clampi(ms, 8, 80))

static func sfx(sound_name: String) -> void:
	var am: Node = _get_audio_manager()
	if am != null and am.has_method("play_sfx"):
		am.play_sfx(sound_name)

static func _get_audio_manager() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("AudioManager")
	return null

static func pop_bounce(node: Control, from_scale: float = 0.92, dur: float = 0.16) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	node.pivot_offset = node.size * 0.5
	node.scale = Vector2(from_scale, from_scale)
	var tw: Tween = node.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2.ONE, dur)

static func deal_in(node: Control, delay: float = 0.0, offset_y: float = 26.0, rot_deg: float = -4.0, dur: float = 0.22) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var target_pos: Vector2 = node.position
	var target_rot: float = node.rotation_degrees
	node.position = target_pos + Vector2(0.0, offset_y)
	node.rotation_degrees = target_rot + rot_deg
	node.modulate.a = 0.0
	var tw: Tween = node.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if delay > 0.0:
		tw.chain().tween_interval(delay)
		var tw2: Tween = node.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw2.tween_property(node, "position", target_pos, dur).set_delay(delay)
		tw2.tween_property(node, "rotation_degrees", target_rot, dur).set_delay(delay)
		tw2.tween_property(node, "modulate:a", 1.0, dur * 0.72).set_delay(delay)
		tw.kill()
		return
	tw.tween_property(node, "position", target_pos, dur)
	tw.tween_property(node, "rotation_degrees", target_rot, dur)
	tw.tween_property(node, "modulate:a", 1.0, dur * 0.72)

static func flip_reveal(node: Control, on_mid: Callable = Callable(), dur: float = 0.28) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		if on_mid.is_valid():
			on_mid.call()
		return
	node.pivot_offset = (node.custom_minimum_size if node.size.x < 10.0 else node.size) * 0.5
	node.scale = Vector2(1.0, 1.0)
	var half: float = maxf(0.06, dur * 0.45)
	var tw: Tween = node.create_tween()
	tw.tween_property(node, "scale:x", 0.03, half).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if on_mid.is_valid():
			on_mid.call()
		sfx("card_flip")
	)
	tw.tween_property(node, "scale:x", 1.0, half + 0.04).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func show_zoom_preview(host: Control, title_txt: String, sub_txt: String, art_tex: Texture2D, accent_col: Color) -> void:
	if not is_instance_valid(host):
		return
	var existing: Node = host.get_node_or_null("_CardZoomOverlay")
	if existing != null:
		existing.queue_free()

	haptic(16)
	sfx("card_flip")

	var backdrop := ColorRect.new()
	backdrop.name = "_CardZoomOverlay"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.02, 0.03, 0.80)
	backdrop.z_index = 200
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			backdrop.queue_free()
		elif ev is InputEventScreenTouch and ev.pressed:
			backdrop.queue_free()
	)
	host.add_child(backdrop)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(360, 500)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.09, 0.06, 0.99)
	sb.border_color = Color(0.98, 0.82, 0.34)
	sb.set_border_width_all(4)
	sb.border_width_bottom = 9
	sb.set_corner_radius_all(22)
	card.add_theme_stylebox_override("panel", sb)
	card.clip_contents = true
	cc.add_child(card)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_right", 14)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 18)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(m)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(vb)

	var art_box := PanelContainer.new()
	art_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_box.clip_contents = true
	art_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ab_sb := StyleBoxFlat.new()
	ab_sb.bg_color = accent_col.darkened(0.45)
	ab_sb.border_color = accent_col.lightened(0.28)
	ab_sb.set_border_width_all(2)
	ab_sb.set_corner_radius_all(14)
	art_box.add_theme_stylebox_override("panel", ab_sb)
	vb.add_child(art_box)

	if art_tex != null:
		var tr := TextureRect.new()
		tr.texture = art_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_box.add_child(tr)

	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pl_sb := StyleBoxFlat.new()
	pl_sb.bg_color = accent_col.darkened(0.55)
	pl_sb.border_color = Color(0.96, 0.78, 0.34, 0.88)
	pl_sb.set_border_width_all(2)
	pl_sb.set_corner_radius_all(12)
	pl_sb.content_margin_left = 12
	pl_sb.content_margin_right = 12
	pl_sb.content_margin_top = 8
	pl_sb.content_margin_bottom = 8
	plate.add_theme_stylebox_override("panel", pl_sb)
	vb.add_child(plate)

	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 4)
	pvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(pvb)

	var tl := Label.new()
	tl.text = title_txt
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_override("font", FontHekayat)
	tl.add_theme_font_size_override("font_size", 32)
	tl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.80))
	tl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	tl.add_theme_constant_override("outline_size", 3)
	pvb.add_child(tl)

	var sl := Label.new()
	sl.text = sub_txt
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.add_theme_font_override("font", FontHekayat)
	sl.add_theme_font_size_override("font_size", 22)
	sl.add_theme_color_override("font_color", Color(0.96, 0.93, 0.86))
	pvb.add_child(sl)

	var tip := Label.new()
	tip.text = "برای بستن هرجا لمس کنید"
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_override("font", FontHekayat)
	tip.add_theme_font_size_override("font_size", 16)
	tip.add_theme_color_override("font_color", Color(0.88, 0.82, 0.66, 0.72))
	vb.add_child(tip)

	card.pivot_offset = card.custom_minimum_size * 0.5
	card.scale = Vector2(0.76, 0.76)
	var tw: Tween = card.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", Vector2.ONE, 0.22)

static func spawn_cash_delta(host: Control, delta: int, origin: Vector2) -> void:
	if not is_instance_valid(host) or delta == 0:
		return
	var is_gain: bool = delta > 0
	var lbl := Label.new()
	var fa_abs: String = _to_fa_digits(str(absi(delta)))
	lbl.text = ("💵 +$%s" if is_gain else "💸 -$%s") % fa_abs
	lbl.add_theme_font_override("font", FontHekayat)
	lbl.add_theme_font_size_override("font_size", 32)
	lbl.add_theme_color_override("font_color", Color(0.40, 1.0, 0.58) if is_gain else Color(1.0, 0.42, 0.38))
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.96))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.position = origin
	lbl.z_index = 180
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(lbl)

	if is_gain:
		sfx("coin_clink")
		haptic(18)
	else:
		haptic(24)

	var tw: Tween = lbl.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "position:y", origin.y - 78.0, 0.95)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.42).set_delay(0.55)
	tw.chain().tween_callback(lbl.queue_free)

static func _to_fa_digits(s: String) -> String:
	var out: String = s
	var eng: Array[String] = ["0","1","2","3","4","5","6","7","8","9"]
	var per: Array[String] = ["۰","۱","۲","۳","۴","۵","۶","۷","۸","۹"]
	for i in range(10):
		out = out.replace(eng[i], per[i])
	return out
