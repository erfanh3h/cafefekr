class_name CoupCardWidget
extends Control

# CoupCardWidget - Royal Court Influence Card Component
# Supports two responsive layouts:
# - Compact Horizontal Shelf Mode (card_size.y <= 130): sleek bottom-dock card for 720px portrait
# - Tall Portrait Card Mode (card_size.y > 130): Spotlight Sacrifice & Ambassador Exchange modal

signal card_clicked(card_index: int, card_data: Dictionary, widget: Control)

const CardTabletopFX = preload("res://scenes/games/shared/card_tabletop_fx.gd")
const FontHekayat: Font = preload("res://assets/fonts/hekayat.ttf")

const ROLE_META: Dictionary = {
	"duke": {
		"name_fa": "دوک",
		"icon": "👑",
		"color": Color(0.46, 0.17, 0.70),
		"accent": Color(0.88, 0.66, 1.00),
		"ability": "مالیات +۳🪙 • دفاع: کمک",
		"ability_tall": "مالیات +۳🪙\nدفاع: کمک خارجی",
	},
	"assassin": {
		"name_fa": "آدم‌کش",
		"icon": "🗡️",
		"color": Color(0.56, 0.10, 0.18),
		"accent": Color(1.00, 0.54, 0.58),
		"ability": "ترور -۳🪙 • حذف کارت",
		"ability_tall": "ترور (-۳🪙)\nحذف کارت حریف",
	},
	"captain": {
		"name_fa": "کاپیتان",
		"icon": "⚓",
		"color": Color(0.10, 0.34, 0.72),
		"accent": Color(0.54, 0.86, 1.00),
		"ability": "سرقت +۲🪙 • دفاع: سرقت",
		"ability_tall": "سرقت +۲🪙\nدفاع: سرقت",
	},
	"ambassador": {
		"name_fa": "سفیر",
		"icon": "📜",
		"color": Color(0.11, 0.46, 0.27),
		"accent": Color(0.52, 0.96, 0.68),
		"ability": "مبادله کارت • دفاع: سرقت",
		"ability_tall": "مبادله کارت\nدفاع: سرقت",
	},
	"contessa": {
		"name_fa": "کنتس",
		"icon": "🛡️",
		"color": Color(0.66, 0.33, 0.08),
		"accent": Color(1.00, 0.80, 0.40),
		"ability": "دفاع در برابر آدم‌کش",
		"ability_tall": "دفاع در برابر\nحمله آدم‌کش",
	},
}

const ROLE_ART_PATHS: Dictionary = {
	"duke": "res://assets/images/cards/coup_duke.png",
	"assassin": "res://assets/images/cards/coup_assassin.png",
	"captain": "res://assets/images/cards/coup_captain.png",
	"ambassador": "res://assets/images/cards/coup_ambassador.png",
	"contessa": "res://assets/images/cards/coup_contessa.png",
}

static var _art_cache: Dictionary = {}

static func _get_role_art(role_key: String) -> Texture2D:
	if _art_cache.has(role_key):
		return _art_cache[role_key]
	var p: String = String(ROLE_ART_PATHS.get(role_key, ""))
	if not p.is_empty() and ResourceLoader.exists(p):
		var tex := load(p) as Texture2D
		if tex != null:
			_art_cache[role_key] = tex
			return tex
	return null

var card_index: int = 0
var card_data: Dictionary = {}
var role_id: String = "duke"
var is_revealed: bool = false
var is_selectable: bool = false
var is_selected: bool = false

var _btn: Button
var _card_style: StyleBoxFlat
var _sel_badge: PanelContainer

func setup_card(
	p_index: int,
	p_data: Dictionary,
	p_selectable: bool = false,
	p_selected: bool = false,
	card_size: Vector2 = Vector2(150, 210)
) -> void:
	card_index = p_index
	card_data = p_data.duplicate(true)
	role_id = String(p_data.get("role", "duke")).to_lower()
	is_revealed = bool(p_data.get("revealed", false))
	is_selectable = p_selectable and (not is_revealed)
	is_selected = p_selected

	custom_minimum_size = card_size
	size = card_size
	_build_ui(card_size)

func _build_ui(card_size: Vector2) -> void:
	for ch: Node in get_children():
		ch.queue_free()

	var meta: Dictionary = ROLE_META.get(role_id, ROLE_META["duke"])
	var base_col: Color = meta["color"]
	var accent_col: Color = meta["accent"]
	if is_revealed:
		base_col = Color(0.15, 0.12, 0.12, 0.92)
		accent_col = Color(0.75, 0.34, 0.34, 0.85)

	var is_compact_horizontal: bool = (card_size.y <= 130.0)
	if is_compact_horizontal:
		custom_minimum_size = Vector2(120.0, card_size.y)
	# Physically tilt revealed/lost cards slightly crooked like tossed face-up on the felt
	if is_revealed:
		pivot_offset = card_size * 0.5
		rotation_degrees = -4.0 if (card_index % 2 == 0) else 3.5
	else:
		rotation_degrees = 0.0

	_btn = Button.new()
	_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_selectable else Control.CURSOR_ARROW

	var is_mobile: bool = GameManager.is_mobile or OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	_card_style = StyleBoxFlat.new()
	_card_style.bg_color = base_col.darkened(0.18)
	_card_style.set_corner_radius_all(15 if is_compact_horizontal else 18)
	_card_style.set_border_width_all(3 if (is_selected or is_selectable) else 2)
	_card_style.border_width_bottom = 6 if not is_compact_horizontal else 5
	if is_selected:
		_card_style.border_color = Color(0.32, 0.98, 0.58)
		if not is_mobile:
			_card_style.shadow_color = Color(0.28, 0.96, 0.55, 0.65)
			_card_style.shadow_size = 10
	elif is_selectable:
		_card_style.border_color = Color(1.0, 0.86, 0.28)
		if not is_mobile:
			_card_style.shadow_color = Color(1.0, 0.82, 0.22, 0.55)
			_card_style.shadow_size = 9
	elif is_revealed:
		_card_style.border_color = Color(0.68, 0.28, 0.28, 0.80)
		if not is_mobile:
			_card_style.shadow_color = Color(0, 0, 0, 0.40)
			_card_style.shadow_size = 4
	else:
		_card_style.border_color = Color(0.95, 0.78, 0.34, 0.94)
		if not is_mobile:
			_card_style.shadow_color = Color(0, 0, 0, 0.48)
			_card_style.shadow_size = 7
	if not is_mobile:
		_card_style.shadow_offset = Vector2(0, 3)

	var hover_style: StyleBoxFlat = _card_style.duplicate()
	if is_selectable:
		hover_style.bg_color = base_col.lightened(0.06)
	_btn.add_theme_stylebox_override("normal", _card_style)
	_btn.add_theme_stylebox_override("hover", hover_style)
	_btn.add_theme_stylebox_override("pressed", _card_style)
	_btn.pressed.connect(func() -> void:
		if is_selectable:
			CardTabletopFX.haptic(18)
			CardTabletopFX.sfx("card_snap")
			CardTabletopFX.pop_bounce(_btn, 0.94, 0.14)
			card_clicked.emit(card_index, card_data, self)
		elif not is_revealed:
			CardTabletopFX.pop_bounce(_btn, 0.97, 0.10)
			CardTabletopFX.show_zoom_preview(
				_find_zoom_host(),
				String(ROLE_META.get(role_id, ROLE_META["duke"])["name_fa"]),
				String(ROLE_META.get(role_id, ROLE_META["duke"])["ability_tall"]),
				_get_role_art(role_id),
				ROLE_META.get(role_id, ROLE_META["duke"])["color"]
			)
	)
	add_child(_btn)

	# Ornate inner gold-foil hairline frame (gives real collector card layered border!)
	var inner_frame := Panel.new()
	inner_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner_frame.offset_left = 4
	inner_frame.offset_right = -4
	inner_frame.offset_top = 4
	inner_frame.offset_bottom = -7 if not is_compact_horizontal else -6
	inner_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var if_st := StyleBoxFlat.new()
	if_st.bg_color = Color(0, 0, 0, 0)
	if_st.border_color = Color(1.0, 0.86, 0.46, 0.42 if not is_revealed else 0.22)
	if_st.set_border_width_all(1)
	if_st.set_corner_radius_all(11 if is_compact_horizontal else 14)
	inner_frame.add_theme_stylebox_override("panel", if_st)
	_btn.add_child(inner_frame)

	if is_compact_horizontal:
		_build_compact_horizontal_body(meta, base_col, accent_col)
		# Slim role-accent strip along the top edge for instant color scanning
		var top_strip := Panel.new()
		top_strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
		top_strip.offset_left = 12
		top_strip.offset_right = -12
		top_strip.offset_top = 4
		top_strip.offset_bottom = 7
		top_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ts_sb := StyleBoxFlat.new()
		ts_sb.bg_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.88 if not is_revealed else 0.45)
		ts_sb.set_corner_radius_all(2)
		top_strip.add_theme_stylebox_override("panel", ts_sb)
		_btn.add_child(top_strip)
	else:
		_build_tall_portrait_body(card_size, meta, base_col, accent_col)

func _build_compact_horizontal_body(meta: Dictionary, base_col: Color, accent_col: Color) -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_top", 9)
	margin.add_theme_constant_override("margin_bottom", 6)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hbox)

	# Left/Expanding Text Info (RTL right-aligned)
	var text_vb: VBoxContainer = VBoxContainer.new()
	text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	text_vb.add_theme_constant_override("separation", 2)
	text_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(text_vb)

	var name_lbl: Label = Label.new()
	name_lbl.text = String(meta["name_fa"]) + (" (سوخت)" if is_revealed else "")
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_lbl.clip_text = true
	name_lbl.add_theme_font_override("font", FontHekayat)
	name_lbl.add_theme_font_size_override("font_size", 25)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88) if not is_revealed else Color(0.86, 0.66, 0.66))
	name_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.88))
	name_lbl.add_theme_constant_override("outline_size", 3)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vb.add_child(name_lbl)

	var ab_lbl: Label = Label.new()
	ab_lbl.text = "🔥 از دست رفت" if is_revealed else String(meta["ability"])
	ab_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ab_lbl.clip_text = true
	ab_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ab_lbl.add_theme_font_override("font", FontHekayat)
	ResponsiveUI.apply_scaled_font(ab_lbl, 20, 16, 24)
	ab_lbl.add_theme_color_override("font_color", Color(1.0, 0.62, 0.62) if is_revealed else Color(0.96, 0.94, 0.86, 0.94))
	ab_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.84))
	ab_lbl.add_theme_constant_override("outline_size", 2)
	ab_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vb.add_child(ab_lbl)

	# Right Real Illustrated Character Portrait Frame
	var art_frame: PanelContainer = PanelContainer.new()
	art_frame.custom_minimum_size = Vector2(54, 62)
	art_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art_frame.clip_contents = true
	art_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var af_st: StyleBoxFlat = StyleBoxFlat.new()
	af_st.bg_color = base_col.darkened(0.45)
	af_st.border_color = Color(0.95, 0.78, 0.34) if not is_revealed else accent_col
	af_st.set_border_width_all(2)
	af_st.set_corner_radius_all(10)
	art_frame.add_theme_stylebox_override("panel", af_st)
	hbox.add_child(art_frame)

	var role_tex := _get_role_art(role_id)
	if role_tex != null:
		var c_layers := Control.new()
		c_layers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_frame.add_child(c_layers)
		var art_rect := TextureRect.new()
		art_rect.texture = role_tex
		art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art_rect.modulate = Color(0.45, 0.25, 0.25, 0.75) if is_revealed else Color.WHITE
		art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c_layers.add_child(art_rect)
		# Main-menu style bottom espresso-and-gold mini label plaque directly on the portrait
		var mini_plaque := PanelContainer.new()
		mini_plaque.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		mini_plaque.offset_left = 2
		mini_plaque.offset_right = -2
		mini_plaque.offset_top = -18
		mini_plaque.offset_bottom = -2
		mini_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mp_st := StyleBoxFlat.new()
		mp_st.bg_color = Color(0.08, 0.04, 0.02, 0.90)
		mp_st.border_color = Color(0.92, 0.74, 0.30, 0.92) if not is_revealed else accent_col
		mp_st.set_border_width_all(1)
		mp_st.set_corner_radius_all(5)
		mini_plaque.add_theme_stylebox_override("panel", mp_st)
		var mp_lbl := Label.new()
		mp_lbl.text = String(meta["name_fa"])
		mp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mp_lbl.add_theme_font_override("font", FontHekayat)
		mp_lbl.add_theme_font_size_override("font_size", 12)
		mp_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
		mp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mini_plaque.add_child(mp_lbl)
		c_layers.add_child(mini_plaque)
		if is_revealed:
			var burn_lbl := Label.new()
			burn_lbl.text = "✖"
			burn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			burn_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			burn_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			burn_lbl.add_theme_font_size_override("font_size", 28)
			burn_lbl.add_theme_color_override("font_color", Color(1.0, 0.28, 0.28, 0.95))
			burn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c_layers.add_child(burn_lbl)
	else:
		var icon_lbl: Label = Label.new()
		icon_lbl.text = "💀" if is_revealed else String(meta["icon"])
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 26)
		icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_frame.add_child(icon_lbl)

func _build_tall_portrait_body(card_size: Vector2, meta: Dictionary, base_col: Color, accent_col: Color) -> void:
	var is_large: bool = card_size.x >= 162.0
	var is_medium: bool = card_size.x >= 136.0

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 7)
	margin.add_theme_constant_override("margin_right", 7)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn.add_child(margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 5)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)

	# Full-Card Ornate Portrait Art Window (real tabletop card look!)
	var role_tex := _get_role_art(role_id)
	var art_h: float = card_size.y * (0.48 if (is_selected or is_selectable) else 0.54)
	var art_box := PanelContainer.new()
	art_box.custom_minimum_size = Vector2(0, art_h)
	art_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_box.clip_contents = true
	art_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art_st := StyleBoxFlat.new()
	art_st.bg_color = base_col.darkened(0.45)
	art_st.border_color = Color(0.96, 0.80, 0.36) if not is_revealed else accent_col
	art_st.set_border_width_all(2)
	art_st.set_corner_radius_all(12)
	art_box.add_theme_stylebox_override("panel", art_st)
	vbox.add_child(art_box)

	if role_tex != null:
		var art_layers := Control.new()
		art_layers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_box.add_child(art_layers)
		var art_rect := TextureRect.new()
		art_rect.texture = role_tex
		art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art_rect.modulate = Color(0.42, 0.24, 0.24, 0.72) if is_revealed else Color.WHITE
		art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_layers.add_child(art_rect)
		if not is_revealed:
			var sheen := ColorRect.new()
			sheen.color = Color(1.0, 0.96, 0.84, 0.09)
			sheen.set_anchors_preset(Control.PRESET_TOP_WIDE)
			sheen.offset_bottom = 26
			sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
			art_layers.add_child(sheen)
		if is_revealed:
			var seal_box := PanelContainer.new()
			seal_box.custom_minimum_size = Vector2(68, 34)
			seal_box.pivot_offset = Vector2(34, 17)
			seal_box.rotation_degrees = -14.0
			seal_box.anchor_left = 0.5
			seal_box.anchor_top = 0.5
			seal_box.anchor_right = 0.5
			seal_box.anchor_bottom = 0.5
			seal_box.offset_left = -34
			seal_box.offset_right = 34
			seal_box.offset_top = -17
			seal_box.offset_bottom = 17
			seal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sb_seal := StyleBoxFlat.new()
			sb_seal.bg_color = Color(0.62, 0.09, 0.11, 0.94)
			sb_seal.border_color = Color(0.96, 0.72, 0.42, 0.92)
			sb_seal.set_border_width_all(2)
			sb_seal.set_corner_radius_all(12)
			seal_box.add_theme_stylebox_override("panel", sb_seal)
			var burn_lbl := Label.new()
			burn_lbl.text = "سوخت"
			burn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			burn_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			burn_lbl.add_theme_font_override("font", FontHekayat)
			burn_lbl.add_theme_font_size_override("font_size", 20)
			burn_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.80))
			burn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			seal_box.add_child(burn_lbl)
			art_layers.add_child(seal_box)
	else:
		var icon_lbl: Label = Label.new()
		icon_lbl.text = "💀" if is_revealed else String(meta["icon"])
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 32)
		icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_box.add_child(icon_lbl)

	# Signature CafeFekr main-menu style espresso-and-gold nameplate plaque
	var name_ribbon := PanelContainer.new()
	name_ribbon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nr_st := StyleBoxFlat.new()
	nr_st.bg_color = Color(0.09, 0.048, 0.022, 0.94) if not is_revealed else Color(0.24, 0.09, 0.09, 0.95)
	nr_st.border_color = Color(0.92, 0.74, 0.30, 0.94) if not is_revealed else accent_col
	nr_st.set_border_width_all(2)
	nr_st.set_corner_radius_all(10)
	nr_st.content_margin_left = 6
	nr_st.content_margin_right = 6
	nr_st.content_margin_top = 2
	nr_st.content_margin_bottom = 2
	name_ribbon.add_theme_stylebox_override("panel", nr_st)
	vbox.add_child(name_ribbon)

	var name_lbl: Label = Label.new()
	name_lbl.text = String(meta["name_fa"])
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_override("font", FontHekayat)
	name_lbl.add_theme_font_size_override("font_size", 24 if is_large else (21 if is_medium else 19))
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84) if not is_revealed else Color(0.86, 0.70, 0.70))
	name_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.90))
	name_lbl.add_theme_constant_override("outline_size", 2)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_ribbon.add_child(name_lbl)

	# Dark recessed ability box for crisp contrast
	var ability_box: PanelContainer = PanelContainer.new()
	ability_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ability_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ab_st: StyleBoxFlat = StyleBoxFlat.new()
	ab_st.bg_color = Color(0.04, 0.04, 0.06, 0.50) if not is_revealed else Color(0.28, 0.08, 0.08, 0.55)
	ab_st.set_corner_radius_all(10)
	ab_st.content_margin_left = 5
	ab_st.content_margin_right = 5
	ab_st.content_margin_top = 4
	ab_st.content_margin_bottom = 4
	ability_box.add_theme_stylebox_override("panel", ab_st)
	vbox.add_child(ability_box)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = "🔥 حذف شد" if is_revealed else String(meta["ability_tall"])
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_override("font", FontHekayat)
	ResponsiveUI.apply_scaled_font(desc_lbl, 18 if is_large else (16 if is_medium else 15), 15, 22)
	desc_lbl.add_theme_color_override("font_color", Color(1.0, 0.62, 0.62) if is_revealed else Color(0.98, 0.96, 0.90))
	desc_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	desc_lbl.add_theme_constant_override("outline_size", 2)
	desc_lbl.add_theme_constant_override("line_spacing", -2)
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_box.add_child(desc_lbl)

	# Selection / Action badge cleanly placed at bottom inside vbox
	if is_selected or is_selectable:
		_sel_badge = PanelContainer.new()
		_sel_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_sel_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb_b: StyleBoxFlat = StyleBoxFlat.new()
		sb_b.bg_color = Color(0.16, 0.72, 0.34, 0.98) if is_selected else Color(0.86, 0.22, 0.22, 0.96)
		sb_b.border_color = Color(0.98, 0.98, 0.90)
		sb_b.set_border_width_all(2)
		sb_b.set_corner_radius_all(10)
		sb_b.content_margin_left = 9
		sb_b.content_margin_right = 9
		sb_b.content_margin_top = 2
		sb_b.content_margin_bottom = 2
		_sel_badge.add_theme_stylebox_override("panel", sb_b)
		var b_lbl: Label = Label.new()
		b_lbl.text = "✓ انتخاب شد" if is_selected else "👆 انتخاب"
		b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b_lbl.add_theme_font_override("font", FontHekayat)
		ResponsiveUI.apply_scaled_font(b_lbl, 17 if is_medium else 16, 15, 20)
		b_lbl.add_theme_color_override("font_color", Color.WHITE)
		b_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		b_lbl.add_theme_constant_override("outline_size", 2)
		b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sel_badge.add_child(b_lbl)
		vbox.add_child(_sel_badge)

func _find_zoom_host() -> Control:
	var n: Node = get_parent()
	var top_ctrl: Control = self
	while n != null:
		if n is Control:
			top_ctrl = n as Control
		n = n.get_parent()
	return top_ctrl

static func get_role_art(role: String) -> Texture2D:
	return _get_role_art(role.to_lower())

static func get_role_name_fa(role: String) -> String:
	var r: String = role.to_lower()
	if ROLE_META.has(r):
		return String(ROLE_META[r]["name_fa"])
	return role

static func get_role_color(role: String) -> Color:
	var r: String = role.to_lower()
	if ROLE_META.has(r):
		return ROLE_META[r]["color"]
	return Color(0.45, 0.25, 0.65)

static func to_fa_digits(input_str: String) -> String:
	var eng: Array[String] = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
	var per: Array[String] = ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
	var res: String = input_str
	for i: int in range(10):
		res = res.replace(eng[i], per[i])
	return res
