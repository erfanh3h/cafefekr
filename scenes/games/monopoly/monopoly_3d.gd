extends BaseGameBoard

# Monopoly3D - Roopoly (روپولی) 3D Tabletop & Gamer-Friendly Large-Font HUD
# - Ludo-inspired walnut & brass 3D cabinet, 32 perimeter tiles, 3D houses/hotels, dual Yatzy dice, and royal clearcoat pawns.
# - Complete 2-4 player Monopoly rules: Buy/Auction, Houses/Hotels, Mortgage/Unmortgage, Jail options, Debt resolution, and Player Trade.
# - Gamer-friendly high-contrast typography (24px-38px UI, 34px-54px 3D).

const CardTabletopFX = preload("res://scenes/games/shared/card_tabletop_fx.gd")
const MonopolyData = preload("res://scenes/games/monopoly/components/monopoly_data.gd")
const MonopolyBoard3DScript = preload("res://scenes/games/monopoly/components/monopoly_board_3d.gd")
const FontHekayat: Font = preload("res://assets/fonts/hekayat.ttf")

# --- Camera Framing (Mandatory on BaseGameBoard scenes) ---
var camera_distance: float = 2.68
var camera_pitch: float = -1.12

# --- Authoritative Monopoly State ---
var total_players: int = 2
var phase: String = "roll" # roll | buy_or_auction | auction | debt | manage | trade | finished
var state_seq: int = 0
var round_number: int = 1
var last_dice: Array = [0, 0]
var players_state: Array = []
var tiles_state: Array = []
var pending_tile_id: int = -1
var auction_state: Dictionary = {}
var debt_state: Dictionary = {}
var pending_trade: Dictionary = {}
var trades_this_turn: int = 0
var bonus_doubles: bool = false
var buildable_tiles: Array = []
var sellable_tiles: Array = []
var mortgageable_tiles: Array = []
var unmortgageable_tiles: Array = []
var rank1_player: int = 0
var rank2_player: int = 0

var _match_started: bool = false
var _last_timer_seq: int = -1
var _last_event_seq: int = -1
var _zoom_preset_idx: int = 0
var _is_animating_turn: bool = false
var _last_feed_text: String = "در انتظار شروع بازی..."

# Pointer tap tracking (never interferes with camera orbit/zoom)
var _pointer_down_pos: Vector2 = Vector2.ZERO
var _pointer_down_time: float = 0.0
var _is_pointer_down: bool = false

# Trade Builder Draft State
var _trade_target_id: int = 0
var _trade_offer_cash: int = 0
var _trade_request_cash: int = 0
var _trade_offer_tiles: Array[int] = []
var _trade_request_tiles: Array[int] = []

# --- 3D Board Component ---
var board_3d: Node3D

# --- 2D HUD & Modals ---
var hud_layer: CanvasLayer
var hud_root: Control
var status_pill: Panel
var status_label: Label
var zoom_btn: Button
var phase_badge_panel: PanelContainer
var phase_badge_style: StyleBoxFlat
var phase_badge_lbl: Label
var portfolio_btn: Button
var trade_btn: Button

var bottom_dock: Control
var dock_panel: Panel
var dock_panel_style: StyleBoxFlat
var my_cash_lbl: Label
var my_props_lbl: Label
var _my_deed_dots_hb: HBoxContainer
var _last_my_cash: int = -1
var _card_progress_bar: ColorRect
var my_jail_lbl: Label
var guide_banner_panel: Panel
var guide_banner_style: StyleBoxFlat
var dock_info_lbl: Label
var actions_vbox: VBoxContainer

var portfolio_backdrop: ColorRect
var _portfolio_panel: PanelContainer
var portfolio_list_vbox: VBoxContainer
var portfolio_title_lbl: Label

var inspector_backdrop: ColorRect
var _inspector_panel: PanelContainer
var inspector_card_vbox: VBoxContainer

var trade_builder_backdrop: ColorRect
var _trade_builder_panel: PanelContainer
var trade_builder_vbox: VBoxContainer

var trade_incoming_backdrop: ColorRect
var _trade_incoming_panel: PanelContainer
var trade_incoming_vbox: VBoxContainer

var card_popup_panel: PanelContainer
var card_popup_title: Label
var card_popup_desc: Label
var _card_popup_seq: int = 0

var hint_banner_panel: PanelContainer
var hint_banner_style: StyleBoxFlat
var hint_banner_lbl: Label
var _hint_banner_seq: int = 0
var _is_mobile_gpu: bool = false
var _hud_vis_accum: float = 0.0
var _cached_hud: Node = null
var _cached_start_ov: Control = null
var _cached_result_dlg: Control = null


func _init() -> void:
	camera_distance = 2.42
	camera_pitch = -1.12


func _ready() -> void:
	game_type = GameTypes.MONOPOLY
	_is_mobile_gpu = GameManager.is_mobile or OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	_setup_board_3d()
	_build_hud()
	super._ready()
	_connect_monopoly_signals()
	var vp: Viewport = get_viewport()
	if vp and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	_refresh_all_visuals()
	_update_hud_visibility()
	call_deferred("_enforce_camera_framing")
	call_deferred("_enforce_hud_geometry")


func _on_viewport_resized() -> void:
	_enforce_hud_geometry()
	_enforce_camera_framing()


func _enforce_camera_framing() -> void:
	var table: Node = get_tree().get_first_node_in_group("cafe_table")
	if is_instance_valid(table):
		# Dynamically fit the full 3D Monopoly board width cleanly on narrow phones (e.g. 9:20 M32)
		var vp_sz: Vector2 = get_viewport().get_visible_rect().size if get_viewport() else Vector2(720, 1280)
		var aspect: float = vp_sz.x / maxf(1.0, vp_sz.y)
		var dyn_dist: float = clampf(camera_distance * (0.5625 / maxf(0.40, aspect)), 2.38, 2.95)
		table.target_distance = dyn_dist
		table.target_pitch = camera_pitch
		table.target_yaw = 0.0
		var p_cnt: int = _get_total_players()
		if table.has_method("set_player_chair_count"):
			table.set_player_chair_count(p_cnt)
		elif table.has_method("set_player_seats_count"):
			table.set_player_seats_count(p_cnt)


func _process(delta: float) -> void:
	if not visible or not is_inside_tree():
		return

	_hud_vis_accum += delta
	if _hud_vis_accum >= 0.15:
		_hud_vis_accum = 0.0
		_update_hud_visibility()


func _setup_board_3d() -> void:
	board_3d = MonopolyBoard3DScript.new()
	board_3d.name = "MonopolyBoard3D"
	board_3d.players_count = _get_total_players()
	add_child(board_3d)
	board_3d.tile_clicked.connect(_on_3d_tile_clicked)
	board_3d.dice_sanctuary_clicked.connect(_on_3d_dice_sanctuary_clicked)


func _connect_monopoly_signals() -> void:
	if NetworkManager.has_signal("monopoly_event_received"):
		if not NetworkManager.monopoly_event_received.is_connected(_on_monopoly_event_received):
			NetworkManager.monopoly_event_received.connect(_on_monopoly_event_received)
	if not NetworkManager.win_happened_received.is_connected(_on_win_happened):
		NetworkManager.win_happened_received.connect(_on_win_happened)
	if not NetworkManager.reconnect_data_received.is_connected(_on_internal_reconnect_data):
		NetworkManager.reconnect_data_received.connect(_on_internal_reconnect_data)


func _disconnect_monopoly_signals() -> void:
	if NetworkManager.has_signal("monopoly_event_received"):
		if NetworkManager.monopoly_event_received.is_connected(_on_monopoly_event_received):
			NetworkManager.monopoly_event_received.disconnect(_on_monopoly_event_received)
	if NetworkManager.win_happened_received.is_connected(_on_win_happened):
		NetworkManager.win_happened_received.disconnect(_on_win_happened)
	if NetworkManager.reconnect_data_received.is_connected(_on_internal_reconnect_data):
		NetworkManager.reconnect_data_received.disconnect(_on_internal_reconnect_data)


func _exit_tree() -> void:
	_disconnect_monopoly_signals()
	super._exit_tree()


# ==============================================================================
# 1. STYLING & LARGE-FONT UI HELPERS
# ==============================================================================

func _make_glass_style(bg: Color, border: Color, radius: int = 18, border_w: int = 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	if not _is_mobile_gpu:
		s.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
		s.shadow_size = 6
		s.shadow_offset = Vector2(0, 2)
	return s


func _style_btn(btn: Button, bg: Color, border: Color, text_col: Color = Color.WHITE, f_size: int = 26, disabled: bool = false) -> void:
	btn.add_theme_font_override("font", FontHekayat)
	ResponsiveUI.apply_scaled_font(btn, f_size, 16, 36)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col.lightened(0.12))
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color(0.62, 0.62, 0.66, 0.78))
	btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.90))
	btn.add_theme_constant_override("outline_size", 3)
	btn.add_theme_stylebox_override("normal", _make_glass_style(bg, border, 16, 2))
	btn.add_theme_stylebox_override("hover", _make_glass_style(bg.lightened(0.10), border.lightened(0.16), 16, 2))
	btn.add_theme_stylebox_override("pressed", _make_glass_style(bg.darkened(0.10), border, 16, 2))
	btn.add_theme_stylebox_override("disabled", _make_glass_style(Color(0.14, 0.13, 0.16, 0.74), Color(0.36, 0.34, 0.38, 0.50), 16, 1))
	btn.disabled = disabled
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
	_attach_button_juice(btn)

func _attach_button_juice(btn: Button) -> void:
	if not is_instance_valid(btn) or btn.has_meta("mono_juice"):
		return
	btn.set_meta("mono_juice", true)
	btn.button_down.connect(func() -> void:
		if not is_instance_valid(btn) or btn.disabled:
			return
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = btn.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", Vector2(0.965, 0.965), 0.06)
	)
	btn.button_up.connect(func() -> void:
		if not is_instance_valid(btn):
			return
		var tw: Tween = btn.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.14)
	)


func _make_lbl(txt: String, f_size: int = 26, col: Color = Color(0.98, 0.96, 0.90), align: int = HORIZONTAL_ALIGNMENT_RIGHT, outline: int = 3, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", FontHekayat)
	ResponsiveUI.apply_scaled_font(l, f_size, 17, 40)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.90))
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return l


func _make_gamer_action_btn(title_txt: String, sub_txt: String, bg: Color, border: Color, min_h: int = 94, is_primary: bool = false, disabled: bool = false) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.custom_minimum_size = Vector2(0, min_h)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bw: int = 3 if is_primary else 2
	var eff_border: Color = Color(1.0, 0.92, 0.42, 0.98) if (is_primary and not disabled) else border
	btn.add_theme_stylebox_override("normal", _make_glass_style(bg, eff_border, 18, bw))
	btn.add_theme_stylebox_override("hover", _make_glass_style(bg.lightened(0.10), eff_border.lightened(0.18), 18, bw))
	btn.add_theme_stylebox_override("pressed", _make_glass_style(bg.darkened(0.10), eff_border, 18, bw))
	btn.add_theme_stylebox_override("disabled", _make_glass_style(Color(0.14, 0.13, 0.16, 0.78), Color(0.36, 0.34, 0.38, 0.50), 18, 1))
	btn.disabled = disabled
	btn.clip_contents = true
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
	_attach_button_juice(btn)

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	btn.add_child(m)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(vb)

	var t_col: Color = Color(0.62, 0.62, 0.66, 0.80) if disabled else Color.WHITE
	var s_col: Color = Color(0.54, 0.54, 0.58, 0.75) if disabled else Color(1.0, 0.94, 0.74, 0.96)
	var t_lbl := _make_lbl(title_txt, 29 if is_primary else 26, t_col, HORIZONTAL_ALIGNMENT_CENTER, 3, false)
	t_lbl.clip_text = true
	t_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t_lbl)

	if not sub_txt.is_empty():
		var s_lbl := _make_lbl(sub_txt, 22, s_col, HORIZONTAL_ALIGNMENT_CENTER, 2, false)
		s_lbl.clip_text = true
		s_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(s_lbl)

	return btn


# ==============================================================================
# 2. HUD & MODALS CONSTRUCTION
# ==============================================================================

func _enforce_hud_geometry() -> void:
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size if get_viewport() else Vector2(720, 1280)
	var vp_w: float = maxf(320.0, vp_sz.x)
	var vp_h: float = maxf(560.0, vp_sz.y)
	if is_instance_valid(hud_root):
		hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if is_instance_valid(status_pill):
		var top_y: float = 166.0 if _get_total_players() <= 2 else 224.0
		var tree: SceneTree = get_tree()
		if tree:
			var hud: Node = tree.get_first_node_in_group("base_game_hud")
			if not is_instance_valid(hud):
				hud = tree.root.find_child("BaseGameHUD", true, false)
			if is_instance_valid(hud):
				var rail: Control = hud.get_node_or_null("SubHeaderRail") as Control
				if is_instance_valid(rail) and rail.size.y > 10.0:
					top_y = clampf(rail.global_position.y + rail.size.y + 8.0, 152.0, 310.0)
				else:
					var header: Node = hud.current_top_header if ("current_top_header" in hud and is_instance_valid(hud.current_top_header)) else hud.get_node_or_null("TopHeader")
					if is_instance_valid(header):
						var vbox_main: Control = header.get_node_or_null("Margin/VBoxMain") as Control
						if is_instance_valid(vbox_main) and vbox_main.size.y > 40.0:
							top_y = clampf(vbox_main.global_position.y + vbox_main.size.y + 50.0, 152.0, 310.0)
		status_pill.set_anchors_preset(Control.PRESET_TOP_WIDE)
		status_pill.offset_left = 12.0
		status_pill.offset_right = -12.0
		status_pill.offset_top = top_y
		status_pill.offset_bottom = top_y + 46.0
		status_pill.clip_contents = true
	if is_instance_valid(bottom_dock):
		var bottom_pad: float = float(HudTheme.get_safe_insets(get_viewport()).get("bottom", 14))
		bottom_dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		bottom_dock.offset_left = 10.0
		bottom_dock.offset_right = -10.0
		bottom_dock.offset_top = -bottom_pad - 224.0
		bottom_dock.offset_bottom = -bottom_pad
		bottom_dock.clip_contents = true
	if is_instance_valid(dock_panel):
		dock_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dock_panel.clip_contents = true
	var modal_w: float = minf(640.0, vp_w - 28.0)
	var modal_tall_h: float = minf(900.0, vp_h - 190.0)
	if is_instance_valid(_portfolio_panel):
		_portfolio_panel.custom_minimum_size = Vector2(modal_w, modal_tall_h)
	if is_instance_valid(_inspector_panel):
		_inspector_panel.custom_minimum_size = Vector2(modal_w, 0.0)
	if is_instance_valid(_trade_builder_panel):
		_trade_builder_panel.custom_minimum_size = Vector2(modal_w, modal_tall_h)
	if is_instance_valid(_trade_incoming_panel):
		_trade_incoming_panel.custom_minimum_size = Vector2(modal_w, 0.0)
	if is_instance_valid(card_popup_panel):
		card_popup_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
		card_popup_panel.offset_left = 20.0
		card_popup_panel.offset_right = -20.0
	if is_instance_valid(hint_banner_panel):
		hint_banner_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
		hint_banner_panel.offset_left = 20.0
		hint_banner_panel.offset_right = -20.0


func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 5
	hud_layer.name = "MonopolyHUDLayer"
	add_child(hud_layer)

	hud_root = Control.new()
	hud_root.name = "MonopolyHUDRoot"
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud_root)

	# 1. Slim 46px Top Phase & Live Event Bar (Dynamically placed below BaseTopHeader!)
	status_pill = Panel.new()
	status_pill.set_anchors_preset(Control.PRESET_TOP_WIDE)
	status_pill.offset_left = 14
	status_pill.offset_right = -14
	status_pill.offset_top = 264
	status_pill.offset_bottom = 310
	status_pill.add_theme_stylebox_override(
		"panel",
		_make_glass_style(Color(0.07, 0.05, 0.04, 0.90), Color(0.92, 0.74, 0.32, 0.80), 18, 2)
	)
	hud_root.add_child(status_pill)

	var pm := MarginContainer.new()
	pm.set_anchors_preset(Control.PRESET_FULL_RECT)
	pm.add_theme_constant_override("margin_left", 10)
	pm.add_theme_constant_override("margin_right", 12)
	pm.add_theme_constant_override("margin_top", 4)
	pm.add_theme_constant_override("margin_bottom", 4)
	status_pill.add_child(pm)

	var phb := HBoxContainer.new()
	phb.alignment = BoxContainer.ALIGNMENT_CENTER
	phb.add_theme_constant_override("separation", 8)
	pm.add_child(phb)

	phase_badge_panel = PanelContainer.new()
	phase_badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	phase_badge_style = _make_glass_style(Color(0.14, 0.36, 0.22, 0.96), Color(0.50, 0.96, 0.62, 0.92), 12, 2)
	phase_badge_style.content_margin_left = 10
	phase_badge_style.content_margin_right = 10
	phase_badge_style.content_margin_top = 2
	phase_badge_style.content_margin_bottom = 2
	phase_badge_panel.add_theme_stylebox_override("panel", phase_badge_style)
	phb.add_child(phase_badge_panel)

	phase_badge_lbl = _make_lbl("🎯 آماده شروع", 17, Color(1.0, 0.98, 0.90), HORIZONTAL_ALIGNMENT_CENTER, 2, false)
	phase_badge_panel.add_child(phase_badge_lbl)

	status_label = _make_lbl(_last_feed_text, 18, Color(1.0, 0.96, 0.84), HORIZONTAL_ALIGNMENT_RIGHT, 2, false)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.clip_text = true
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	phb.add_child(status_label)

	# 2. Bottom Floating Gamer Command Dock (Anchored cleanly in cleared bottom HUD space)
	var init_bottom_pad: float = float(HudTheme.get_safe_insets(get_viewport()).get("bottom", 14))
	bottom_dock = Control.new()
	bottom_dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_dock.offset_left = 12
	bottom_dock.offset_right = -12
	bottom_dock.offset_top = -init_bottom_pad - 224.0
	bottom_dock.offset_bottom = -init_bottom_pad
	bottom_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_dock.visible = not GameManager.is_spectating
	hud_root.add_child(bottom_dock)

	dock_panel = Panel.new()
	dock_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	dock_panel_style = _make_glass_style(Color(0.07, 0.06, 0.08, 0.96), Color(0.92, 0.74, 0.30, 0.92), 24, 3)
	dock_panel.add_theme_stylebox_override("panel", dock_panel_style)
	bottom_dock.add_child(dock_panel)

	var dm := MarginContainer.new()
	dm.set_anchors_preset(Control.PRESET_FULL_RECT)
	dm.add_theme_constant_override("margin_left", 14)
	dm.add_theme_constant_override("margin_right", 14)
	dm.add_theme_constant_override("margin_top", 10)
	dm.add_theme_constant_override("margin_bottom", 10)
	dock_panel.add_child(dm)

	var inner_vb := VBoxContainer.new()
	inner_vb.add_theme_constant_override("separation", 8)
	dm.add_child(inner_vb)

	# Row 1 (Height 52px): Responsive Quick Property & Trade Buttons + Sleek Horizontal Stats Strip (Zero Overflow!)
	var stats_hb := HBoxContainer.new()
	stats_hb.custom_minimum_size = Vector2(0, 52)
	stats_hb.add_theme_constant_override("separation", 8)
	inner_vb.add_child(stats_hb)

	portfolio_btn = Button.new()
	portfolio_btn.text = "🏘️ املاک من"
	portfolio_btn.custom_minimum_size = Vector2(0, 50)
	portfolio_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portfolio_btn.size_flags_stretch_ratio = 1.15
	portfolio_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_btn(portfolio_btn, Color(0.15, 0.34, 0.52, 0.96), Color(0.52, 0.82, 1.0, 0.90), Color(0.96, 0.99, 1.0), 24)
	portfolio_btn.pressed.connect(_open_portfolio_modal)
	stats_hb.add_child(portfolio_btn)

	trade_btn = Button.new()
	trade_btn.text = "🤝 معامله"
	trade_btn.custom_minimum_size = Vector2(0, 50)
	trade_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trade_btn.size_flags_stretch_ratio = 0.88
	trade_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_btn(trade_btn, Color(0.42, 0.25, 0.08, 0.96), Color(0.98, 0.76, 0.28, 0.90), Color(1.0, 0.96, 0.86), 24)
	trade_btn.pressed.connect(_open_trade_builder_modal)
	stats_hb.add_child(trade_btn)

	var stat_box := Panel.new()
	stat_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_box.size_flags_stretch_ratio = 2.15
	stat_box.custom_minimum_size = Vector2(0, 52)
	stat_box.clip_contents = true
	stat_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stat_box.add_theme_stylebox_override("panel", _make_glass_style(Color(0.12, 0.10, 0.14, 0.94), Color(0.75, 0.62, 0.28, 0.72), 14, 1))
	stats_hb.add_child(stat_box)

	var sb_m := MarginContainer.new()
	sb_m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sb_m.add_theme_constant_override("margin_left", 8)
	sb_m.add_theme_constant_override("margin_right", 8)
	sb_m.add_theme_constant_override("margin_top", 3)
	sb_m.add_theme_constant_override("margin_bottom", 3)
	stat_box.add_child(sb_m)

	var sb_vb := VBoxContainer.new()
	sb_vb.add_theme_constant_override("separation", 1)
	sb_m.add_child(sb_vb)

	var sb_hb := HBoxContainer.new()
	sb_hb.add_theme_constant_override("separation", 6)
	sb_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sb_vb.add_child(sb_hb)

	my_jail_lbl = _make_lbl("🎫 ۰", 18, Color(0.72, 0.90, 1.0), HORIZONTAL_ALIGNMENT_LEFT, 2, false)
	my_jail_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	my_jail_lbl.size_flags_stretch_ratio = 0.8
	my_jail_lbl.clip_text = true
	my_jail_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sb_hb.add_child(my_jail_lbl)

	my_props_lbl = _make_lbl("🏠 ۰ ملک", 19, Color(1.0, 0.90, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 2, false)
	my_props_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	my_props_lbl.size_flags_stretch_ratio = 1.0
	my_props_lbl.clip_text = true
	my_props_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sb_hb.add_child(my_props_lbl)

	my_cash_lbl = _make_lbl("💵 $۱۵۰۰", 22, Color(0.45, 0.98, 0.56), HORIZONTAL_ALIGNMENT_RIGHT, 3, false)
	my_cash_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	my_cash_lbl.size_flags_stretch_ratio = 1.25
	my_cash_lbl.clip_text = true
	my_cash_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sb_hb.add_child(my_cash_lbl)

	# Bottom row: colored deed dots strip showing owned streets at a glance!
	_my_deed_dots_hb = HBoxContainer.new()
	_my_deed_dots_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_my_deed_dots_hb.add_theme_constant_override("separation", 3)
	_my_deed_dots_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	_my_deed_dots_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sb_vb.add_child(_my_deed_dots_hb)

	# Row 2 (Height 44px): Highlighted Step-by-Step Guidance Callout Strip
	guide_banner_panel = Panel.new()
	guide_banner_panel.custom_minimum_size = Vector2(0, 44)
	guide_banner_style = _make_glass_style(Color(0.12, 0.24, 0.16, 0.94), Color(0.46, 0.94, 0.58, 0.88), 12, 2)
	guide_banner_panel.add_theme_stylebox_override("panel", guide_banner_style)
	inner_vb.add_child(guide_banner_panel)

	dock_info_lbl = _make_lbl("برای مشاهده سند هر خانه، روی آن در صفحه ضربه بزنید.", 23, Color(0.99, 0.97, 0.90), HORIZONTAL_ALIGNMENT_CENTER, 3, false)
	dock_info_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	dock_info_lbl.offset_left = 10
	dock_info_lbl.offset_right = -10
	dock_info_lbl.clip_text = true
	dock_info_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	guide_banner_panel.add_child(dock_info_lbl)

	# Row 3 (Remaining ~136px): Large Gamer Action Cards
	actions_vbox = VBoxContainer.new()
	actions_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	actions_vbox.add_theme_constant_override("separation", 6)
	inner_vb.add_child(actions_vbox)

	# 3. Centered Modals & Upper-Mid Contextual Hints
	_build_portfolio_modal()
	_build_inspector_modal()
	_build_trade_builder_modal()
	_build_trade_incoming_modal()
	_build_card_popup()
	_build_hint_banner()
	_enforce_hud_geometry()


func _build_portfolio_modal() -> void:
	portfolio_backdrop = ColorRect.new()
	portfolio_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	portfolio_backdrop.color = Color(0.02, 0.02, 0.03, 0.78)
	portfolio_backdrop.visible = false
	portfolio_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			portfolio_backdrop.visible = false
	)
	hud_root.add_child(portfolio_backdrop)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	portfolio_backdrop.add_child(cc)

	var panel := PanelContainer.new()
	_portfolio_panel = panel
	panel.custom_minimum_size = Vector2(640, 860)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.09, 0.07, 0.06, 0.98), Color(0.94, 0.76, 0.34, 0.92), 26, 3))
	cc.add_child(panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 20)
	m.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(m)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	m.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var btn_x := Button.new()
	btn_x.text = "✕ بستن"
	btn_x.custom_minimum_size = Vector2(110, 52)
	_style_btn(btn_x, Color(0.45, 0.14, 0.16, 0.96), Color(0.95, 0.45, 0.45, 0.9), Color.WHITE, 22)
	btn_x.pressed.connect(func(): portfolio_backdrop.visible = false)
	hdr.add_child(btn_x)

	portfolio_title_lbl = _make_lbl("🏘️ مدیریت املاک و ساخت‌وساز", 28, Color(1.0, 0.88, 0.42), HORIZONTAL_ALIGNMENT_RIGHT, 3)
	portfolio_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(portfolio_title_lbl)

	var sub := _make_lbl("ساخت خانه فقط پس از مالکیت هر ۲ ملک هم‌رنگ و به‌صورت متعادل مجاز است.", 20, Color(0.88, 0.91, 0.94), HORIZONTAL_ALIGNMENT_RIGHT, 2)
	vb.add_child(sub)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)

	portfolio_list_vbox = VBoxContainer.new()
	portfolio_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portfolio_list_vbox.add_theme_constant_override("separation", 12)
	sc.add_child(portfolio_list_vbox)


func _build_inspector_modal() -> void:
	inspector_backdrop = ColorRect.new()
	inspector_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	inspector_backdrop.color = Color(0.02, 0.02, 0.03, 0.72)
	inspector_backdrop.visible = false
	inspector_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			inspector_backdrop.visible = false
	)
	hud_root.add_child(inspector_backdrop)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	inspector_backdrop.add_child(cc)

	var panel := PanelContainer.new()
	_inspector_panel = panel
	panel.custom_minimum_size = Vector2(640, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.09, 0.08, 0.07, 0.98), Color(0.95, 0.80, 0.36, 0.94), 24, 3))
	cc.add_child(panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 18)
	m.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(m)

	inspector_card_vbox = VBoxContainer.new()
	inspector_card_vbox.add_theme_constant_override("separation", 12)
	m.add_child(inspector_card_vbox)


func _build_trade_builder_modal() -> void:
	trade_builder_backdrop = ColorRect.new()
	trade_builder_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	trade_builder_backdrop.color = Color(0.02, 0.02, 0.03, 0.78)
	trade_builder_backdrop.visible = false
	trade_builder_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			trade_builder_backdrop.visible = false
	)
	hud_root.add_child(trade_builder_backdrop)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	trade_builder_backdrop.add_child(cc)

	var panel := PanelContainer.new()
	_trade_builder_panel = panel
	panel.custom_minimum_size = Vector2(640, 860)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.08, 0.07, 0.09, 0.98), Color(0.96, 0.74, 0.28, 0.94), 26, 3))
	cc.add_child(panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 18)
	m.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(m)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_child(sc)

	trade_builder_vbox = VBoxContainer.new()
	trade_builder_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trade_builder_vbox.add_theme_constant_override("separation", 14)
	sc.add_child(trade_builder_vbox)


func _build_trade_incoming_modal() -> void:
	trade_incoming_backdrop = ColorRect.new()
	trade_incoming_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	trade_incoming_backdrop.color = Color(0.02, 0.02, 0.03, 0.80)
	trade_incoming_backdrop.visible = false
	hud_root.add_child(trade_incoming_backdrop)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	trade_incoming_backdrop.add_child(cc)

	var panel := PanelContainer.new()
	_trade_incoming_panel = panel
	panel.custom_minimum_size = Vector2(640, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.10, 0.08, 0.06, 0.98), Color(0.98, 0.80, 0.30, 0.96), 26, 3))
	cc.add_child(panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 18)
	m.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(m)

	trade_incoming_vbox = VBoxContainer.new()
	trade_incoming_vbox.add_theme_constant_override("separation", 14)
	m.add_child(trade_incoming_vbox)


func _build_card_popup() -> void:
	# Centered vertical collector card reveal for Chance / Community Chest!
	card_popup_panel = PanelContainer.new()
	card_popup_panel.set_anchors_preset(Control.PRESET_CENTER)
	card_popup_panel.custom_minimum_size = Vector2(336, 440)
	card_popup_panel.offset_left = -168
	card_popup_panel.offset_right = 168
	card_popup_panel.offset_top = -230
	card_popup_panel.offset_bottom = 210
	card_popup_panel.visible = false
	var cp_sb := _make_glass_style(Color(0.14, 0.09, 0.05, 0.99), Color(0.98, 0.80, 0.30, 0.98), 22, 3)
	cp_sb.border_width_bottom = 7
	card_popup_panel.add_theme_stylebox_override("panel", cp_sb)
	card_popup_panel.clip_contents = true
	card_popup_panel.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			card_popup_panel.visible = false
	)
	hud_root.add_child(card_popup_panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_right", 14)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 18)
	card_popup_panel.add_child(m)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	m.add_child(vb)

	# Clean un-dimmed 3:4 illustrated card portrait window
	var art_frame := PanelContainer.new()
	art_frame.custom_minimum_size = Vector2(0, 260)
	art_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_frame.clip_contents = true
	var af_st := StyleBoxFlat.new()
	af_st.bg_color = Color(0.18, 0.11, 0.05)
	af_st.border_color = Color(1.0, 0.84, 0.34)
	af_st.set_border_width_all(2)
	af_st.set_corner_radius_all(14)
	art_frame.add_theme_stylebox_override("panel", af_st)
	vb.add_child(art_frame)

	var art_rect := TextureRect.new()
	art_rect.name = "CardArtRect"
	art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_frame.add_child(art_rect)

	# Signature CafeFekr main-menu style espresso-and-gold bottom label plaque
	var plate := PanelContainer.new()
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pl_st := StyleBoxFlat.new()
	pl_st.bg_color = Color(0.09, 0.048, 0.022, 0.96)
	pl_st.border_color = Color(0.94, 0.76, 0.30, 0.96)
	pl_st.set_border_width_all(2)
	pl_st.set_corner_radius_all(12)
	pl_st.content_margin_left = 12
	pl_st.content_margin_right = 12
	pl_st.content_margin_top = 8
	pl_st.content_margin_bottom = 10
	plate.add_theme_stylebox_override("panel", pl_st)
	vb.add_child(plate)

	var pl_vb := VBoxContainer.new()
	pl_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	pl_vb.add_theme_constant_override("separation", 4)
	plate.add_child(pl_vb)

	card_popup_title = _make_lbl("🎲 کارت شانس", 26, Color(1.0, 0.90, 0.42), HORIZONTAL_ALIGNMENT_CENTER, 3)
	pl_vb.add_child(card_popup_title)

	card_popup_desc = _make_lbl("", 21, Color(0.98, 0.95, 0.88), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
	card_popup_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pl_vb.add_child(card_popup_desc)

	# Subtle reading progress bar
	var prog_bg := ColorRect.new()
	prog_bg.custom_minimum_size = Vector2(0, 4)
	prog_bg.color = Color(0.28, 0.20, 0.12, 0.55)
	prog_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(prog_bg)
	_card_progress_bar = ColorRect.new()
	_card_progress_bar.color = Color(0.98, 0.80, 0.28)
	_card_progress_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prog_bg.add_child(_card_progress_bar)


func _build_hint_banner() -> void:
	hint_banner_panel = PanelContainer.new()
	hint_banner_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint_banner_panel.offset_left = 20
	hint_banner_panel.offset_right = -20
	hint_banner_panel.offset_top = 414
	hint_banner_panel.offset_bottom = 414
	hint_banner_panel.grow_vertical = Control.GROW_DIRECTION_END
	hint_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_banner_panel.visible = false
	hint_banner_style = _make_glass_style(Color(0.08, 0.06, 0.05, 0.96), Color(1.0, 0.80, 0.28, 0.95), 22, 3)
	hint_banner_style.content_margin_left = 20
	hint_banner_style.content_margin_right = 20
	hint_banner_style.content_margin_top = 12
	hint_banner_style.content_margin_bottom = 12
	hint_banner_panel.add_theme_stylebox_override("panel", hint_banner_style)
	hud_root.add_child(hint_banner_panel)

	hint_banner_lbl = _make_lbl("", 22, Color(1.0, 0.96, 0.86), HORIZONTAL_ALIGNMENT_CENTER, 3, true)
	hint_banner_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_banner_lbl.custom_minimum_size = Vector2(0, 0)
	hint_banner_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_banner_panel.add_child(hint_banner_lbl)


# ==============================================================================
# 3. STATE HELPERS
# ==============================================================================

func _get_total_players() -> int:
	if total_players >= 2:
		return clampi(total_players, 2, 4)
	return clampi(max(2, GameManager.match_players.size()), 2, 4)


func _get_player_dict(pid: int) -> Dictionary:
	for pv in players_state:
		if typeof(pv) == TYPE_DICTIONARY and int(pv.get("gamer_id", 0)) == pid:
			return pv
	return {}


func _get_player_name(pid: int) -> String:
	var p := GameManager.get_player_data_by_gamer_id(pid)
	var nm := str(p.get("name", p.get("username", "")))
	if not nm.is_empty():
		return nm
	return "بازیکن %s" % MonopolyData.fa_num(pid)


func _get_tile_state(tid: int) -> Dictionary:
	if tid >= 0 and tid < tiles_state.size() and typeof(tiles_state[tid]) == TYPE_DICTIONARY:
		return tiles_state[tid]
	return {"id": tid, "owner": 0, "houses": 0, "mortgaged": false}


func _is_my_turn_acting() -> bool:
	var my_id: int = GameManager.my_player_index
	if my_id <= 0 or not GameManager.is_game_active:
		return false
	if phase == "finished":
		return false
	if phase == "auction":
		return int(auction_state.get("current_bidder", 0)) == my_id
	if phase == "debt":
		return int(debt_state.get("player_id", 0)) == my_id
	if phase == "trade":
		return int(pending_trade.get("to_player", 0)) == my_id
	return current_turn == my_id


func _owns_full_group_local(pid: int, grp: String) -> bool:
	if grp.is_empty() or not MonopolyData.STREET_GROUPS.has(grp):
		return false
	for tid in MonopolyData.STREET_GROUPS[grp]:
		if int(_get_tile_state(int(tid)).get("owner", 0)) != pid:
			return false
	return true


func _group_has_houses_local(grp: String) -> bool:
	if grp.is_empty() or not MonopolyData.STREET_GROUPS.has(grp):
		return false
	for tid in MonopolyData.STREET_GROUPS[grp]:
		if int(_get_tile_state(int(tid)).get("houses", 0)) > 0:
			return true
	return false


func _is_tradeable_local(pid: int, tid: int) -> bool:
	var ts := _get_tile_state(tid)
	if int(ts.get("owner", 0)) != pid:
		return false
	var meta := MonopolyData.get_tile(tid)
	if str(meta.get("type", "")) == "street" and _group_has_houses_local(str(meta.get("group", ""))):
		return false
	return true


# ==============================================================================
# 4. VISUAL & DOCK RENDERING
# ==============================================================================

func _refresh_all_visuals() -> void:
	_update_header_players()
	if is_instance_valid(board_3d):
		var can_roll_now: bool = (
			GameManager.is_game_active
			and phase == "roll"
			and current_turn == GameManager.my_player_index
			and not _is_animating_turn
		)
		board_3d.sync_board_visuals(players_state, tiles_state, current_turn, can_roll_now, last_dice)
	_refresh_hud_dock()
	_refresh_incoming_trade_modal()
	if portfolio_backdrop.visible:
		_populate_portfolio_list()


func _update_header_players() -> void:
	var tree := get_tree()
	if not tree:
		return
	var hud := tree.get_first_node_in_group("base_game_hud")
	if not is_instance_valid(hud):
		hud = tree.root.find_child("BaseGameHUD", true, false)
	if is_instance_valid(hud):
		var header: Node = hud.current_top_header if ("current_top_header" in hud and is_instance_valid(hud.current_top_header)) else hud.get_node_or_null("TopHeader")
		if is_instance_valid(header) and header.has_method("update_monopoly_players"):
			header.update_monopoly_players(players_state, rank1_player, rank2_player)


func _set_step_guidance(badge_txt: String, guide_txt: String, is_my_action: bool, is_urgent: bool = false) -> void:
	if is_instance_valid(phase_badge_lbl):
		phase_badge_lbl.text = badge_txt
	if is_instance_valid(phase_badge_style):
		if is_urgent:
			phase_badge_style.bg_color = Color(0.58, 0.14, 0.14, 0.96)
			phase_badge_style.border_color = Color(1.0, 0.56, 0.44, 0.96)
		elif is_my_action:
			phase_badge_style.bg_color = Color(0.12, 0.46, 0.24, 0.96)
			phase_badge_style.border_color = Color(0.50, 0.98, 0.62, 0.96)
		else:
			phase_badge_style.bg_color = Color(0.18, 0.20, 0.26, 0.94)
			phase_badge_style.border_color = Color(0.58, 0.64, 0.76, 0.80)
	if is_instance_valid(dock_info_lbl):
		dock_info_lbl.text = guide_txt
	if is_instance_valid(guide_banner_style):
		if is_urgent:
			guide_banner_style.bg_color = Color(0.36, 0.10, 0.10, 0.95)
			guide_banner_style.border_color = Color(1.0, 0.52, 0.42, 0.95)
		elif is_my_action:
			guide_banner_style.bg_color = Color(0.10, 0.28, 0.16, 0.95)
			guide_banner_style.border_color = Color(0.48, 0.96, 0.58, 0.95)
		else:
			guide_banner_style.bg_color = Color(0.12, 0.13, 0.18, 0.92)
			guide_banner_style.border_color = Color(0.46, 0.50, 0.62, 0.72)
	if is_instance_valid(dock_panel_style):
		dock_panel_style.border_color = Color(0.46, 0.98, 0.58, 0.96) if is_my_action else Color(0.86, 0.70, 0.30, 0.82)


func _refresh_hud_dock() -> void:
	_enforce_hud_geometry()
	if not is_instance_valid(actions_vbox):
		return
	for ch in actions_vbox.get_children():
		ch.queue_free()

	if is_instance_valid(status_label):
		status_label.text = _last_feed_text

	var my_id: int = GameManager.my_player_index
	var me := _get_player_dict(my_id)
	var my_cash: int = int(me.get("cash", 1500))
	var my_owned: int = int(me.get("owned_count", 0))
	var my_jcards: int = int(me.get("jail_cards", 0))
	var in_jail: bool = bool(me.get("in_jail", false))
	var am_bankrupt: bool = bool(me.get("bankrupt", false))
	var my_turn_now: bool = (current_turn == my_id)

	if is_instance_valid(my_cash_lbl):
		my_cash_lbl.text = "💵 $%s" % MonopolyData.fa_num(my_cash)
		my_cash_lbl.add_theme_color_override("font_color", Color(1.0, 0.36, 0.36) if my_cash < 100 else Color(0.42, 0.98, 0.56))
		if _last_my_cash >= 0 and my_cash != _last_my_cash and is_instance_valid(hud_root):
			var delta_c: int = my_cash - _last_my_cash
			var origin_p: Vector2 = my_cash_lbl.global_position if my_cash_lbl.is_inside_tree() else Vector2(460, 960)
			CardTabletopFX.spawn_cash_delta(hud_root, delta_c, origin_p + Vector2(-40, -18))
		_last_my_cash = my_cash
	if is_instance_valid(_my_deed_dots_hb):
		for ch in _my_deed_dots_hb.get_children():
			ch.queue_free()
		var seen_cnt: int = 0
		for t_idx in range(tiles_state.size()):
			if seen_cnt >= 10:
				break
			var t_st_var: Variant = tiles_state[t_idx]
			if typeof(t_st_var) != TYPE_DICTIONARY:
				continue
			var t_st: Dictionary = t_st_var as Dictionary
			if int(t_st.get("owner", 0)) == my_id:
				var tid_real: int = int(t_st.get("tile_id", t_idx))
				var tm := MonopolyData.get_tile(tid_real)
				var gc: Color = MonopolyData.GROUP_COLORS.get(str(tm.get("group", "")), Color(0.86, 0.72, 0.34))
				var dot := Panel.new()
				dot.custom_minimum_size = Vector2(12, 6)
				dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var d_sb := StyleBoxFlat.new()
				d_sb.bg_color = gc
				d_sb.border_color = Color(1, 1, 1, 0.72)
				d_sb.set_border_width_all(1)
				d_sb.set_corner_radius_all(3)
				dot.add_theme_stylebox_override("panel", d_sb)
				_my_deed_dots_hb.add_child(dot)
				seen_cnt += 1
		if seen_cnt == 0:
			var empty_lbl := Label.new()
			empty_lbl.text = "هنوز ملکی ندارید"
			empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			empty_lbl.add_theme_font_override("font", FontHekayat)
			empty_lbl.add_theme_font_size_override("font_size", 14)
			empty_lbl.add_theme_color_override("font_color", Color(0.72, 0.68, 0.58))
			empty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_my_deed_dots_hb.add_child(empty_lbl)
	if is_instance_valid(my_props_lbl):
		my_props_lbl.text = "🏠 %s ملک" % MonopolyData.fa_num(my_owned)
	if is_instance_valid(my_jail_lbl):
		my_jail_lbl.text = "🎫 %s" % MonopolyData.fa_num(my_jcards)

	if is_instance_valid(portfolio_btn):
		var b_cnt: int = buildable_tiles.size() if my_turn_now else 0
		portfolio_btn.text = "🏗️ ساخت (%s)" % MonopolyData.fa_num(b_cnt) if b_cnt > 0 else "🏘️ املاک من"

	if is_instance_valid(trade_btn):
		var can_open_trade: bool = GameManager.is_game_active and my_turn_now and phase in ["roll", "manage"] and trades_this_turn < 2 and not am_bankrupt
		trade_btn.disabled = not can_open_trade

	if not GameManager.is_game_active:
		_set_step_guidance("⏳ آماده‌سازی", "⏳ در حال آماده‌سازی تخته روپولی...", false)
		return

	if am_bankrupt:
		_set_step_guidance("💀 حذف شده", "💀 شما ورشکسته شده‌اید — در حال تماشای ادامه رقابت", false, true)
		return

	if _is_animating_turn:
		_set_step_guidance("🎲 حرکت مهره", "🎲 مهره در حال حرکت روی صفحه است، لطفاً صبر کنید...", my_turn_now)
		return

	# --- Phase 1: ROLL ---
	if phase == "roll":
		if my_turn_now:
			if in_jail:
				_set_step_guidance(
					"🔒 در زندان",
					"👇 در زندان هستید (تلاش %s از ۳) — یکی از دکمه‌های زیر را برای خروج بزنید:" % MonopolyData.fa_num(int(me.get("jail_turns", 0)) + 1),
					true,
					true
				)
				var hb := HBoxContainer.new()
				hb.add_theme_constant_override("separation", 10)
				actions_vbox.add_child(hb)

				var btn_rj := _make_gamer_action_btn("👈 🎲 تاس جفت", "تلاش رایگان خروج از زندان", Color(0.14, 0.46, 0.74, 0.98), Color(0.50, 0.86, 1.0, 0.95), 98, true)
				btn_rj.pressed.connect(func(): _send_monopoly_action("roll_jail"))
				hb.add_child(btn_rj)

				var btn_bail := _make_gamer_action_btn("💰 پرداخت وثیقه ۵۰$", "آزادی فوری + حرکت", Color(0.68, 0.42, 0.08, 0.96), Color(1.0, 0.82, 0.30, 0.92), 98, false, my_cash < 50)
				btn_bail.pressed.connect(func(): _send_monopoly_action("pay_bail"))
				hb.add_child(btn_bail)

				if my_jcards > 0:
					var btn_jc := _make_gamer_action_btn("🎫 کارت آزادی", "خروج رایگان با کارت", Color(0.14, 0.56, 0.28, 0.96), Color(0.52, 0.96, 0.62, 0.92), 98, false)
					btn_jc.pressed.connect(func(): _send_monopoly_action("use_jail_card"))
					hb.add_child(btn_jc)
			else:
				var roll_guide: String = "🔥 جفت آوردید! جایزه دارید — دوباره دکمه سبز «🎲 پرتاب تاس» را بزنید:" if bonus_doubles else "👇 گام ۱ نوبت شما: دکمه بزرگ سبز «🎲 پرتاب تاس» را بزنید:"
				_set_step_guidance("🎯 گام ۱: پرتاب تاس", roll_guide, true)
				var hb := HBoxContainer.new()
				hb.add_theme_constant_override("separation", 12)
				actions_vbox.add_child(hb)

				var roll_title: String = "👈 🎲 پرتاب مجدد تاس (جفت!)" if bonus_doubles else "👈 🎲 پرتاب تاس"
				var btn_roll := _make_gamer_action_btn(roll_title, "برای شروع حرکت مهره اینجا بزنید", Color(0.12, 0.58, 0.28, 0.98), Color(0.46, 0.98, 0.58, 0.96), 100, true)
				btn_roll.size_flags_stretch_ratio = 1.28
				btn_roll.pressed.connect(_on_roll_pressed)
				hb.add_child(btn_roll)

				if not buildable_tiles.is_empty():
					var btn_bld := _make_gamer_action_btn("🏗️ ساخت‌وساز (%s)" % MonopolyData.fa_num(buildable_tiles.size()), "ارتقای خانه و هتل", Color(0.18, 0.36, 0.60, 0.96), Color(0.55, 0.82, 1.0, 0.90), 100, false)
					btn_bld.custom_minimum_size = Vector2(0, 100)
					btn_bld.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					btn_bld.size_flags_stretch_ratio = 0.72
					btn_bld.pressed.connect(_open_portfolio_modal)
					hb.add_child(btn_bld)
		else:
			_set_step_guidance("⏳ نوبت حریف", "⏳ نوبت %s است — منتظر پرتاب تاس حریف باشید..." % _get_player_name(current_turn), false)
			var wait_btn := _make_gamer_action_btn("⏳ در انتظار پرتاب تاس %s..." % _get_player_name(current_turn), "می‌توانید روی خانه‌های صفحه بزنید تا سندشان را ببینید", Color(0.16, 0.18, 0.24, 0.88), Color(0.42, 0.46, 0.56, 0.65), 94, false, true)
			actions_vbox.add_child(wait_btn)
		return

	# --- Phase 2: BUY OR AUCTION ---
	if phase == "buy_or_auction":
		var meta := MonopolyData.get_tile(pending_tile_id)
		var t_name := str(meta.get("name", "ملک"))
		var price := int(meta.get("price", 0))
		if my_turn_now:
			var rents: Array = meta.get("rents", [])
			var base_r: int = int(rents[0]) if not rents.is_empty() else 0
			var rent_info: String = ("اجاره پایه $%s" % MonopolyData.fa_num(base_r)) if base_r > 0 else "املاک ویژه"
			_set_step_guidance(
				"🏠 گام ۲: تصمیم خرید",
				"👇 روی زمین آزاد «%s» ($%s) فرود آمدید! یکی از ۲ دکمه زیر را انتخاب کنید:" % [t_name, MonopolyData.fa_num(price)],
				true
			)

			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 12)
			actions_vbox.add_child(hb)

			var can_buy: bool = (my_cash >= price)
			var buy_sub: String = "تملک سند (%s)" % rent_info if can_buy else "موجودی کافی نیست ($%s لازم است)" % MonopolyData.fa_num(price)
			var btn_buy := _make_gamer_action_btn("👈 ✅ خرید ملک ($%s)" % MonopolyData.fa_num(price), buy_sub, Color(0.12, 0.58, 0.28, 0.98), Color(0.46, 0.98, 0.58, 0.96), 100, can_buy, not can_buy)
			btn_buy.pressed.connect(func(): _send_monopoly_action("buy_property"))
			hb.add_child(btn_buy)

			var btn_auc := _make_gamer_action_btn("🔨 ارسال به مزایده", "نمی‌خرم؛ مزایده بین بازیکنان", Color(0.68, 0.36, 0.08, 0.96), Color(1.0, 0.76, 0.28, 0.92), 100, not can_buy)
			btn_auc.pressed.connect(func(): _send_monopoly_action("decline_buy"))
			hb.add_child(btn_auc)
		else:
			_set_step_guidance("⏳ تصمیم خرید حریف", "⏳ %s در حال تصمیم برای خرید «%s» ($%s) است..." % [_get_player_name(current_turn), t_name, MonopolyData.fa_num(price)], false)
			var wait_btn := _make_gamer_action_btn("⏳ %s در حال بررسی خرید «%s»..." % [_get_player_name(current_turn), t_name], "اگر نخرد، مزایده بین همه شروع می‌شود!", Color(0.16, 0.18, 0.24, 0.88), Color(0.42, 0.46, 0.56, 0.65), 94, false, true)
			actions_vbox.add_child(wait_btn)
		return

	# --- Phase 3: AUCTION ---
	if phase == "auction" and not auction_state.is_empty():
		var a_tile := str(auction_state.get("tile_name", "ملک"))
		var cur_bid := int(auction_state.get("current_bid", 0))
		var leader_id := int(auction_state.get("highest_bidder", 0))
		var cur_bidder := int(auction_state.get("current_bidder", 0))
		var leader_txt := _get_player_name(leader_id) if leader_id > 0 else "بدون پیشنهاد"
		var min_next := 10 if cur_bid == 0 else cur_bid + 10

		if cur_bidder == my_id:
			_set_step_guidance(
				"🔨 نوبت شما در مزایده",
				"👇 مزایده «%s» (بالاترین: $%s از %s) — مبلغ پیشنهاد یا انصراف را بزنید:" % [a_tile, MonopolyData.fa_num(cur_bid), leader_txt],
				true
			)
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			actions_vbox.add_child(hb)

			var btn_b10 := _make_gamer_action_btn("👈 💰 پیشنهاد $%s" % MonopolyData.fa_num(min_next), "گام +۱۰ دلار", Color(0.14, 0.58, 0.28, 0.98), Color(0.46, 0.98, 0.58, 0.95), 98, true, my_cash < min_next or leader_id == my_id)
			btn_b10.pressed.connect(func(): _send_monopoly_auction("bid", min_next))
			hb.add_child(btn_b10)

			var big_bid := min_next + 20
			var btn_b30 := _make_gamer_action_btn("🔥 پیشنهاد $%s" % MonopolyData.fa_num(big_bid), "گام +۳۰ دلار", Color(0.62, 0.42, 0.08, 0.96), Color(1.0, 0.84, 0.30, 0.92), 98, false, my_cash < big_bid or leader_id == my_id)
			btn_b30.pressed.connect(func(): _send_monopoly_auction("bid", big_bid))
			hb.add_child(btn_b30)

			var btn_pass := _make_gamer_action_btn("❌ انصراف", "خروج از این مزایده", Color(0.56, 0.14, 0.16, 0.96), Color(0.96, 0.44, 0.44, 0.92), 98, false)
			btn_pass.pressed.connect(func(): _send_monopoly_auction("pass", 0))
			hb.add_child(btn_pass)
		else:
			_set_step_guidance(
				"🔨 مزایده زنده",
				"🔨 مزایده «%s» | بالاترین: $%s (%s) — نوبت پیشنهاد %s" % [a_tile, MonopolyData.fa_num(cur_bid), leader_txt, _get_player_name(cur_bidder)],
				false
			)
			var wait_btn := _make_gamer_action_btn("⏳ نوبت پیشنهاد %s در مزایده..." % _get_player_name(cur_bidder), "بالاترین پیشنهاد فعلی: $%s" % MonopolyData.fa_num(cur_bid), Color(0.16, 0.18, 0.24, 0.88), Color(0.42, 0.46, 0.56, 0.65), 94, false, true)
			actions_vbox.add_child(wait_btn)
		return

	# --- Phase 4: DEBT ---
	if phase == "debt" and not debt_state.is_empty():
		var d_pid := int(debt_state.get("player_id", 0))
		var d_amt := int(debt_state.get("amount", 0))
		var d_reason := str(debt_state.get("reason", "بدهی"))
		if d_pid == my_id:
			var can_pay_debt: bool = (my_cash >= d_amt)
			var debt_guide: String = "👇 موجودی کافی است! دکمه سبز «💳 پرداخت بدهی» را بزنید:" if can_pay_debt else "⚠️ بدهی $%s (%s)! ابتدا دکمه نارنجی «فروش / رهن» را بزنید تا پول نقد تهیه شود:" % [MonopolyData.fa_num(d_amt), d_reason]
			_set_step_guidance("⚠️ تسویه بدهی فوری", debt_guide, true, true)
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			actions_vbox.add_child(hb)

			var btn_pay := _make_gamer_action_btn("👈 💳 پرداخت بدهی ($%s)" % MonopolyData.fa_num(d_amt), "تسویه کامل بدهی", Color(0.14, 0.58, 0.28, 0.98), Color(0.46, 0.98, 0.58, 0.95), 98, can_pay_debt, not can_pay_debt)
			btn_pay.pressed.connect(func(): _send_monopoly_action("pay_debt"))
			hb.add_child(btn_pay)

			var btn_raise := _make_gamer_action_btn("👈 🏚️ فروش / رهن املاک" if not can_pay_debt else "🏚️ فروش / رهن", "تامین پول نقد از املاک", Color(0.68, 0.40, 0.08, 0.98), Color(1.0, 0.80, 0.28, 0.95), 98, not can_pay_debt)
			btn_raise.pressed.connect(_open_portfolio_modal)
			hb.add_child(btn_raise)

			var btn_bk := _make_gamer_action_btn("🏳️ ورشکستگی", "تسلیم و خروج", Color(0.56, 0.14, 0.16, 0.96), Color(0.96, 0.44, 0.44, 0.92), 98, false)
			btn_bk.custom_minimum_size = Vector2(0, 98)
			btn_bk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn_bk.size_flags_stretch_ratio = 0.82
			btn_bk.pressed.connect(func(): _send_monopoly_action("declare_bankruptcy"))
			hb.add_child(btn_bk)
		else:
			_set_step_guidance("⚠️ بدهی حریف", "⚠️ %s در حال تامین نقدینگی برای پرداخت بدهی $%s است..." % [_get_player_name(d_pid), MonopolyData.fa_num(d_amt)], false)
			var wait_btn := _make_gamer_action_btn("⏳ منتظر تسویه بدهی %s ($%s)..." % [_get_player_name(d_pid), MonopolyData.fa_num(d_amt)], "حریف در حال فروش خانه یا رهن املاک است", Color(0.16, 0.18, 0.24, 0.88), Color(0.42, 0.46, 0.56, 0.65), 94, false, true)
			actions_vbox.add_child(wait_btn)
		return

	# --- Phase 5: TRADE ---
	if phase == "trade" and not pending_trade.is_empty():
		var f_pid := int(pending_trade.get("from_player", 0))
		var t_pid := int(pending_trade.get("to_player", 0))
		_set_step_guidance("🤝 بررسی معامله", "🤝 %s پیشنهاد معامله برای %s فرستاده است..." % [_get_player_name(f_pid), _get_player_name(t_pid)], t_pid == my_id)
		return

	# --- Phase 6: MANAGE (End of Turn / Optional Build & Trade) ---
	if phase == "manage":
		if my_turn_now:
			_set_step_guidance(
				"✅ گام پایانی نوبت شما",
				"👇 حرکت شما انجام شد! برای رفتن به نفر بعد، دکمه بزرگ سبز «⏭️ پایان نوبت» را بزنید:",
				true
			)
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 12)
			actions_vbox.add_child(hb)

			var btn_end := _make_gamer_action_btn("👈 ⏭️ پایان نوبت", "اتمام نوبت من و رفتن به بازیکن بعدی", Color(0.12, 0.58, 0.28, 0.98), Color(0.46, 0.98, 0.58, 0.96), 100, true)
			btn_end.size_flags_stretch_ratio = 1.18
			btn_end.pressed.connect(func(): _send_monopoly_action("end_turn"))
			hb.add_child(btn_end)

			var bld_cnt: int = buildable_tiles.size()
			var mgr_title: String = "🏗️ ساخت‌وساز (%s)" % MonopolyData.fa_num(bld_cnt) if bld_cnt > 0 else "🏘️ مدیریت املاک"
			var mgr_sub: String = "خرید خانه / هتل یا رهن" if bld_cnt > 0 else "رهن، فک رهن و مشاهده سندها"
			var btn_mgr := _make_gamer_action_btn(mgr_title, mgr_sub, Color(0.18, 0.36, 0.60, 0.96), Color(0.55, 0.82, 1.0, 0.90), 100, false)
			btn_mgr.custom_minimum_size = Vector2(0, 100)
			btn_mgr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn_mgr.size_flags_stretch_ratio = 0.82
			btn_mgr.pressed.connect(_open_portfolio_modal)
			hb.add_child(btn_mgr)
		else:
			_set_step_guidance("⏳ پایان نوبت حریف", "⏳ %s در حال مدیریت املاک و پایان نوبت است..." % _get_player_name(current_turn), false)
			var wait_btn := _make_gamer_action_btn("⏳ منتظر پایان نوبت %s..." % _get_player_name(current_turn), "به‌زودی نوبت بازیکن بعدی آغاز می‌شود", Color(0.16, 0.18, 0.24, 0.88), Color(0.42, 0.46, 0.56, 0.65), 94, false, true)
			actions_vbox.add_child(wait_btn)
		return


# ==============================================================================
# 5. MODALS: PORTFOLIO / INSPECTOR / TRADE / CARD POPUP
# ==============================================================================

func _open_portfolio_modal() -> void:
	_populate_portfolio_list()
	portfolio_backdrop.visible = true


func _populate_portfolio_list() -> void:
	for ch in portfolio_list_vbox.get_children():
		ch.queue_free()

	var my_id: int = GameManager.my_player_index
	var me := _get_player_dict(my_id)
	var my_cash: int = int(me.get("cash", 0))
	var my_turn_now: bool = (current_turn == my_id and phase in ["roll", "manage"])
	var my_debt_now: bool = (phase == "debt" and int(debt_state.get("player_id", 0)) == my_id)

	if is_instance_valid(portfolio_title_lbl):
		portfolio_title_lbl.text = "🏘️ املاک من (نقد: $%s)" % MonopolyData.fa_num(my_cash)

	var owned_ids: Array[int] = []
	for tid in range(32):
		if int(_get_tile_state(tid).get("owner", 0)) == my_id:
			owned_ids.append(tid)

	if owned_ids.is_empty():
		var empty_lbl := _make_lbl("هنوز هیچ ملکی نخریده‌اید! با فرود روی خانه‌های آزاد یا شرکت در مزایده، املاک تهران را بخرید.", 22, Color(0.86, 0.84, 0.80), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
		empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_lbl.custom_minimum_size = Vector2(0, 0)
		portfolio_list_vbox.add_child(empty_lbl)
		return

	for tid in owned_ids:
		var meta := MonopolyData.get_tile(tid)
		var ts := _get_tile_state(tid)
		var houses := int(ts.get("houses", 0))
		var mortgaged := bool(ts.get("mortgaged", false))
		var grp := str(meta.get("group", ""))
		var grp_col: Color = MonopolyData.GROUP_COLORS.get(grp, Color(0.4, 0.4, 0.45))

		var row_card := PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", _make_glass_style(Color(0.14, 0.11, 0.10, 0.96), grp_col.lightened(0.25), 18, 2))
		portfolio_list_vbox.add_child(row_card)

		var rm := MarginContainer.new()
		rm.add_theme_constant_override("margin_left", 16)
		rm.add_theme_constant_override("margin_right", 16)
		rm.add_theme_constant_override("margin_top", 12)
		rm.add_theme_constant_override("margin_bottom", 12)
		row_card.add_child(rm)

		var rvb := VBoxContainer.new()
		rvb.add_theme_constant_override("separation", 8)
		rm.add_child(rvb)

		var top_hb := HBoxContainer.new()
		top_hb.add_theme_constant_override("separation", 10)
		rvb.add_child(top_hb)

		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(22, 42)
		swatch.color = grp_col
		top_hb.add_child(swatch)

		var house_txt: String = ""
		if mortgaged:
			house_txt = "🔒 در رهن"
		elif houses >= 5:
			house_txt = "🏨 هتل"
		elif houses > 0:
			house_txt = "🏠 ×%s خانه" % MonopolyData.fa_num(houses)
		elif _owns_full_group_local(my_id, grp):
			house_txt = "✨ ست کامل (اجاره ۲×)"
		else:
			house_txt = "گروه %s" % MonopolyData.GROUP_NAMES_FA.get(grp, "")

		var status_l := _make_lbl(house_txt, 27, Color(1.0, 0.72, 0.42) if mortgaged else Color(0.75, 0.96, 0.78), HORIZONTAL_ALIGNMENT_LEFT, 2)
		top_hb.add_child(status_l)

		var name_l := _make_lbl(str(meta.get("name", "")), 33, Color(1.0, 0.96, 0.88), HORIZONTAL_ALIGNMENT_RIGHT, 3)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_hb.add_child(name_l)

		var btns_hb := HBoxContainer.new()
		btns_hb.add_theme_constant_override("separation", 8)
		rvb.add_child(btns_hb)

		var h_cost: int = int(meta.get("house_cost", 0))
		var m_val: int = int(meta.get("price", 0)) / 2
		var u_cost: int = int(round(float(m_val) * 1.1))

		if my_turn_now and buildable_tiles.has(tid):
			var b_lbl: String = "🏨 +هتل (-$%s)" % MonopolyData.fa_num(h_cost) if houses == 4 else "🏠 +خانه (-$%s)" % MonopolyData.fa_num(h_cost)
			var btn_b := Button.new()
			btn_b.text = b_lbl
			btn_b.custom_minimum_size = Vector2(0, 62)
			btn_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_style_btn(btn_b, Color(0.12, 0.54, 0.26, 0.96), Color(0.46, 0.96, 0.56, 0.9), Color.WHITE, 26)
			var t_cap: int = tid
			btn_b.pressed.connect(func(): _send_monopoly_action("build_house", {"tile_id": t_cap}))
			btns_hb.add_child(btn_b)

		if (my_turn_now or my_debt_now) and sellable_tiles.has(tid):
			var btn_s := Button.new()
			btn_s.text = "🏚️ فروش خانه (+$%s)" % MonopolyData.fa_num(h_cost / 2)
			btn_s.custom_minimum_size = Vector2(0, 62)
			btn_s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_style_btn(btn_s, Color(0.58, 0.34, 0.10, 0.96), Color(1.0, 0.72, 0.28, 0.9), Color.WHITE, 26)
			var t_cap2: int = tid
			btn_s.pressed.connect(func(): _send_monopoly_action("sell_house", {"tile_id": t_cap2}))
			btns_hb.add_child(btn_s)

		if (my_turn_now or my_debt_now) and mortgageable_tiles.has(tid):
			var btn_m := Button.new()
			btn_m.text = "🏦 رهن (+$%s)" % MonopolyData.fa_num(m_val)
			btn_m.custom_minimum_size = Vector2(0, 62)
			btn_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_style_btn(btn_m, Color(0.48, 0.20, 0.16, 0.96), Color(0.95, 0.54, 0.44, 0.9), Color.WHITE, 26)
			var t_cap3: int = tid
			btn_m.pressed.connect(func(): _send_monopoly_action("mortgage", {"tile_id": t_cap3}))
			btns_hb.add_child(btn_m)

		if my_turn_now and unmortgageable_tiles.has(tid):
			var btn_u := Button.new()
			btn_u.text = "🔓 فک رهن (-$%s)" % MonopolyData.fa_num(u_cost)
			btn_u.custom_minimum_size = Vector2(0, 62)
			btn_u.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_style_btn(btn_u, Color(0.16, 0.38, 0.62, 0.96), Color(0.52, 0.82, 1.0, 0.9), Color.WHITE, 26)
			var t_cap4: int = tid
			btn_u.pressed.connect(func(): _send_monopoly_action("unmortgage", {"tile_id": t_cap4}))
			btns_hb.add_child(btn_u)


func _on_3d_tile_clicked(tid: int) -> void:
	AudioManager.sfx_tap()
	for ch in inspector_card_vbox.get_children():
		ch.queue_free()

	var meta := MonopolyData.get_tile(tid)
	var ts := _get_tile_state(tid)
	var t_type := str(meta.get("type", ""))
	var grp := str(meta.get("group", ""))
	var grp_col: Color = MonopolyData.GROUP_COLORS.get(grp, Color(0.58, 0.44, 0.18))

	# Classic warm ivory parchment Title Deed card!
	if is_instance_valid(_inspector_panel):
		var deed_sb := StyleBoxFlat.new()
		deed_sb.bg_color = Color(0.97, 0.93, 0.84, 0.99)
		deed_sb.border_color = Color(0.84, 0.64, 0.24)
		deed_sb.set_border_width_all(4)
		deed_sb.border_width_bottom = 8
		deed_sb.set_corner_radius_all(20)
		_inspector_panel.add_theme_stylebox_override("panel", deed_sb)
		_inspector_panel.custom_minimum_size = Vector2(540, 0)

	var inner_rule := PanelContainer.new()
	var ir_sb := StyleBoxFlat.new()
	ir_sb.bg_color = Color(0.98, 0.95, 0.88, 1.0)
	ir_sb.border_color = Color(0.18, 0.14, 0.10, 0.80)
	ir_sb.set_border_width_all(2)
	ir_sb.set_corner_radius_all(12)
	ir_sb.content_margin_left = 14
	ir_sb.content_margin_right = 14
	ir_sb.content_margin_top = 14
	ir_sb.content_margin_bottom = 14
	inner_rule.add_theme_stylebox_override("panel", ir_sb)
	inspector_card_vbox.add_child(inner_rule)

	var dvb := VBoxContainer.new()
	dvb.add_theme_constant_override("separation", 10)
	inner_rule.add_child(dvb)

	var banner := PanelContainer.new()
	var ban_sb := StyleBoxFlat.new()
	ban_sb.bg_color = grp_col
	ban_sb.border_color = Color(0.14, 0.10, 0.06)
	ban_sb.set_border_width_all(2)
	ban_sb.set_corner_radius_all(10)
	ban_sb.content_margin_top = 8
	ban_sb.content_margin_bottom = 10
	banner.add_theme_stylebox_override("panel", ban_sb)
	dvb.add_child(banner)

	var ban_vb := VBoxContainer.new()
	ban_vb.add_theme_constant_override("separation", 2)
	banner.add_child(ban_vb)

	var deed_tag: String = "سند مالکیت" if t_type in ["street", "railroad", "utility"] else "خانه ویژه صفحه"
	ban_vb.add_child(_make_lbl(deed_tag, 20, Color(1.0, 0.96, 0.82, 0.92), HORIZONTAL_ALIGNMENT_CENTER, 2))
	ban_vb.add_child(_make_lbl(str(meta.get("name", "")), 38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 3))

	var owner_id := int(ts.get("owner", 0))
	var owner_str: String = "آزاد (قابل خرید)" if owner_id == 0 else ("مالک: %s" % _get_player_name(owner_id))
	if t_type in ["chance", "chest", "tax", "go", "jail", "parking", "goto_jail"]:
		owner_str = "رویداد ویژه صفحه"
	if bool(ts.get("mortgaged", false)):
		owner_str += " (🔒 در رهن)"
	dvb.add_child(_make_lbl(owner_str, 26, Color(0.45, 0.24, 0.06), HORIZONTAL_ALIGNMENT_CENTER, 0))

	if t_type in ["chance", "chest"]:
		var cp_art := PanelContainer.new()
		cp_art.custom_minimum_size = Vector2(210, 268)
		cp_art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cp_art.clip_contents = true
		var cpa_sb := StyleBoxFlat.new()
		cpa_sb.border_color = Color(0.84, 0.64, 0.24)
		cpa_sb.set_border_width_all(3)
		cpa_sb.set_corner_radius_all(12)
		cp_art.add_theme_stylebox_override("panel", cpa_sb)
		var cp_tex_r := TextureRect.new()
		var cp_p: String = "res://assets/images/cards/monopoly_chance.png" if t_type == "chance" else "res://assets/images/cards/monopoly_chest.png"
		if ResourceLoader.exists(cp_p):
			cp_tex_r.texture = load(cp_p) as Texture2D
		cp_tex_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cp_tex_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		cp_tex_r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cp_art.add_child(cp_tex_r)
		dvb.add_child(cp_art)

	if t_type in ["street", "railroad", "utility"]:
		var price := int(meta.get("price", 0))
		var price_strip := PanelContainer.new()
		var pr_sb := StyleBoxFlat.new()
		pr_sb.bg_color = Color(0.90, 0.85, 0.72)
		pr_sb.set_corner_radius_all(8)
		pr_sb.content_margin_top = 6
		pr_sb.content_margin_bottom = 6
		price_strip.add_theme_stylebox_override("panel", pr_sb)
		price_strip.add_child(_make_lbl("💰 قیمت: $%s   •   🏦 رهن: $%s" % [MonopolyData.fa_num(price), MonopolyData.fa_num(price / 2)], 26, Color(0.14, 0.12, 0.08), HORIZONTAL_ALIGNMENT_CENTER, 0))
		dvb.add_child(price_strip)

	if t_type == "street":
		var rents: Array = meta.get("rents", [])
		if rents.size() >= 6:
			var rows: Array = [
				["اجاره پایه", "$%s" % MonopolyData.fa_num(rents[0])],
				["با مجموعه کامل (۲×)", "$%s" % MonopolyData.fa_num(int(rents[0]) * 2)],
				["با ۱ خانه 🏠", "$%s" % MonopolyData.fa_num(rents[1])],
				["با ۲ خانه 🏠🏠", "$%s" % MonopolyData.fa_num(rents[2])],
				["با ۳ خانه", "$%s" % MonopolyData.fa_num(rents[3])],
				["با ۴ خانه", "$%s" % MonopolyData.fa_num(rents[4])],
				["با هتل 🏨", "$%s" % MonopolyData.fa_num(rents[5])],
				["هزینه ساخت هر خانه", "$%s" % MonopolyData.fa_num(meta.get("house_cost", 0))],
			]
			for ri in range(rows.size()):
				var row_box := PanelContainer.new()
				var r_sb := StyleBoxFlat.new()
				r_sb.bg_color = Color(0.92, 0.88, 0.78, 0.90) if (ri % 2 == 0) else Color(0, 0, 0, 0)
				r_sb.set_corner_radius_all(6)
				r_sb.content_margin_left = 12
				r_sb.content_margin_right = 12
				r_sb.content_margin_top = 3
				r_sb.content_margin_bottom = 3
				row_box.add_theme_stylebox_override("panel", r_sb)
				var rhb := HBoxContainer.new()
				row_box.add_child(rhb)
				var val_l := _make_lbl(str(rows[ri][1]), 25, Color(0.14, 0.34, 0.14) if ri == 6 else Color(0.16, 0.12, 0.08), HORIZONTAL_ALIGNMENT_LEFT, 0)
				val_l.custom_minimum_size = Vector2(110, 0)
				rhb.add_child(val_l)
				var key_l := _make_lbl(str(rows[ri][0]), 25, Color(0.20, 0.16, 0.12), HORIZONTAL_ALIGNMENT_RIGHT, 0)
				key_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				rhb.add_child(key_l)
				dvb.add_child(row_box)
	elif t_type == "railroad":
		dvb.add_child(_make_lbl("۱ ایستگاه: ۲۵$  |  ۲ ایستگاه: ۵۰$\n۳ ایستگاه: ۱۰۰$  |  ۴ ایستگاه: ۲۰۰$", 27, Color(0.18, 0.14, 0.10), HORIZONTAL_ALIGNMENT_CENTER, 0, true))
	elif t_type == "utility":
		dvb.add_child(_make_lbl("۱ شرکت: ۴× مجموع تاس\nهر ۲ شرکت: ۱۰× مجموع تاس", 27, Color(0.18, 0.14, 0.10), HORIZONTAL_ALIGNMENT_CENTER, 0, true))
	elif t_type == "tax":
		dvb.add_child(_make_lbl("مبلغ مالیات: $%s پرداخت به بانک" % MonopolyData.fa_num(meta.get("tax_amount", 0)), 28, Color(0.62, 0.12, 0.12), HORIZONTAL_ALIGNMENT_CENTER, 0, true))
	elif t_type == "chance":
		dvb.add_child(_make_lbl("با فرود روی این خانه یک کارت «شانس» می‌کشید!", 26, Color(0.22, 0.16, 0.08), HORIZONTAL_ALIGNMENT_CENTER, 0, true))
	elif t_type == "chest":
		dvb.add_child(_make_lbl("با فرود روی این خانه یک کارت «صندوق شانس» دریافت می‌کنید!", 26, Color(0.10, 0.28, 0.34), HORIZONTAL_ALIGNMENT_CENTER, 0, true))
	elif tid == 0:
		dvb.add_child(_make_lbl("هر بار عبور یا فرود روی خانه شروع ۲۰۰$ جایزه دریافت می‌کنید!", 27, Color(0.12, 0.42, 0.18), HORIZONTAL_ALIGNMENT_CENTER, 0, true))
	elif tid == 8:
		dvb.add_child(_make_lbl("ملاقات آزاد است؛ اگر زندانی شوید با تاس جفت، وثیقه ۵۰$ یا کارت آزادی خارج می‌شوید.", 26, Color(0.20, 0.16, 0.12), HORIZONTAL_ALIGNMENT_CENTER, 0, true))
	elif tid == 16:
		dvb.add_child(_make_lbl("استراحتگاه امن؛ بدون پرداخت یا دریافت هزینه!", 26, Color(0.12, 0.42, 0.18), HORIZONTAL_ALIGNMENT_CENTER, 0, true))
	elif tid == 24:
		dvb.add_child(_make_lbl("مستقیماً به زندان منتقل می‌شوید و جایزه ۲۰۰$ عبور از شروع را نمی‌گیرید.", 26, Color(0.62, 0.14, 0.12), HORIZONTAL_ALIGNMENT_CENTER, 0, true))

	var btn_close := Button.new()
	btn_close.text = "✕ بستن"
	btn_close.custom_minimum_size = Vector2(0, 68)
	_style_btn(btn_close, Color(0.22, 0.16, 0.10, 0.96), Color(0.85, 0.68, 0.28, 0.96), Color(1.0, 0.96, 0.86), 28)
	btn_close.pressed.connect(func(): inspector_backdrop.visible = false)
	inspector_card_vbox.add_child(btn_close)

	inspector_backdrop.visible = true
	if is_instance_valid(_inspector_panel):
		_inspector_panel.pivot_offset = _inspector_panel.size * 0.5
		_inspector_panel.scale = Vector2(0.08, 0.94)
		var dtw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		dtw.tween_property(_inspector_panel, "scale", Vector2.ONE, 0.22)


func _open_trade_builder_modal() -> void:
	var my_id: int = GameManager.my_player_index
	_trade_offer_cash = 0
	_trade_request_cash = 0
	_trade_offer_tiles.clear()
	_trade_request_tiles.clear()
	_trade_target_id = 0
	for pv in players_state:
		if typeof(pv) == TYPE_DICTIONARY:
			var gid := int(pv.get("gamer_id", 0))
			if gid != my_id and not bool(pv.get("bankrupt", false)) and bool(pv.get("alive", true)):
				_trade_target_id = gid
				break
	if _trade_target_id <= 0:
		_show_monopoly_hint("⚠️ حریف فعالی برای معامله وجود ندارد!", Color(1.0, 0.68, 0.32))
		return
	_rebuild_trade_builder_ui()
	trade_builder_backdrop.visible = true


func _rebuild_trade_builder_ui() -> void:
	for ch in trade_builder_vbox.get_children():
		ch.queue_free()

	var my_id: int = GameManager.my_player_index
	var me := _get_player_dict(my_id)
	var target_d := _get_player_dict(_trade_target_id)
	var my_cash: int = int(me.get("cash", 0))
	var their_cash: int = int(target_d.get("cash", 0))

	var hdr := HBoxContainer.new()
	trade_builder_vbox.add_child(hdr)
	var btn_x := Button.new()
	btn_x.text = "✕ بستن"
	btn_x.custom_minimum_size = Vector2(140, 62)
	_style_btn(btn_x, Color(0.45, 0.14, 0.16, 0.96), Color(0.95, 0.45, 0.45, 0.9), Color.WHITE, 25)
	btn_x.pressed.connect(func(): trade_builder_backdrop.visible = false)
	hdr.add_child(btn_x)
	var t_lbl := _make_lbl("🤝 پیشنهاد معامله به حریف", 34, Color(1.0, 0.88, 0.42), HORIZONTAL_ALIGNMENT_RIGHT, 3)
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t_lbl)

	# Opponent selector
	var opp_hb := HBoxContainer.new()
	opp_hb.add_theme_constant_override("separation", 8)
	trade_builder_vbox.add_child(opp_hb)
	for pv in players_state:
		if typeof(pv) != TYPE_DICTIONARY:
			continue
		var gid := int(pv.get("gamer_id", 0))
		if gid == my_id or bool(pv.get("bankrupt", false)) or not bool(pv.get("alive", true)):
			continue
		var btn_op := Button.new()
		btn_op.text = "%s ($%s)" % [_get_player_name(gid), MonopolyData.fa_num(int(pv.get("cash", 0)))]
		btn_op.custom_minimum_size = Vector2(0, 60)
		btn_op.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_sel: bool = (gid == _trade_target_id)
		_style_btn(
			btn_op,
			Color(0.18, 0.46, 0.28, 0.96) if is_sel else Color(0.18, 0.16, 0.20, 0.92),
			Color(0.50, 0.95, 0.60, 0.95) if is_sel else Color(0.55, 0.55, 0.62, 0.70),
			Color.WHITE,
			24
		)
		var g_cap: int = gid
		btn_op.pressed.connect(func():
			_trade_target_id = g_cap
			_trade_request_tiles.clear()
			_trade_request_cash = 0
			_rebuild_trade_builder_ui()
		)
		opp_hb.add_child(btn_op)

	# My Offer Section
	trade_builder_vbox.add_child(_make_lbl("📤 چیزی که شما می‌دهید (نقد: $%s):" % MonopolyData.fa_num(_trade_offer_cash), 27, Color(0.98, 0.84, 0.48), HORIZONTAL_ALIGNMENT_RIGHT, 2))
	var oc_hb := HBoxContainer.new()
	oc_hb.add_theme_constant_override("separation", 8)
	trade_builder_vbox.add_child(oc_hb)
	for delta in [-100, -50, 50, 100]:
		var btn_c := Button.new()
		btn_c.text = "%s%s$" % ["+" if delta > 0 else "", MonopolyData.fa_num(delta)]
		btn_c.custom_minimum_size = Vector2(0, 58)
		btn_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(btn_c, Color(0.24, 0.22, 0.18, 0.96), Color(0.90, 0.76, 0.36, 0.85), Color.WHITE, 26)
		var d_cap: int = int(delta)
		btn_c.pressed.connect(func():
			_trade_offer_cash = clampi(_trade_offer_cash + d_cap, 0, my_cash)
			_rebuild_trade_builder_ui()
		)
		oc_hb.add_child(btn_c)

	var my_prop_flow := HFlowContainer.new()
	my_prop_flow.add_theme_constant_override("h_separation", 8)
	my_prop_flow.add_theme_constant_override("v_separation", 8)
	trade_builder_vbox.add_child(my_prop_flow)
	for tid in range(32):
		if _is_tradeable_local(my_id, tid):
			var chosen := _trade_offer_tiles.has(tid)
			var b := Button.new()
			b.text = ("%s " % ("✓" if chosen else "")) + str(MonopolyData.get_tile(tid).get("name", ""))
			b.custom_minimum_size = Vector2(180, 56)
			_style_btn(b, Color(0.16, 0.50, 0.26, 0.96) if chosen else Color(0.18, 0.16, 0.16, 0.94), Color(0.55, 0.96, 0.62) if chosen else Color(0.65, 0.58, 0.45), Color.WHITE, 26)
			var t_cap: int = int(tid)
			b.pressed.connect(func():
				if _trade_offer_tiles.has(t_cap):
					_trade_offer_tiles.erase(t_cap)
				else:
					_trade_offer_tiles.append(t_cap)
				_rebuild_trade_builder_ui()
			)
			my_prop_flow.add_child(b)

	# Their Request Section
	trade_builder_vbox.add_child(_make_lbl("📥 چیزی که از %s می‌خواهید (نقد: $%s):" % [_get_player_name(_trade_target_id), MonopolyData.fa_num(_trade_request_cash)], 27, Color(0.65, 0.90, 1.0), HORIZONTAL_ALIGNMENT_RIGHT, 2))
	var rc_hb := HBoxContainer.new()
	rc_hb.add_theme_constant_override("separation", 8)
	trade_builder_vbox.add_child(rc_hb)
	for delta in [-100, -50, 50, 100]:
		var btn_c2 := Button.new()
		btn_c2.text = "%s%s$" % ["+" if delta > 0 else "", MonopolyData.fa_num(delta)]
		btn_c2.custom_minimum_size = Vector2(0, 58)
		btn_c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(btn_c2, Color(0.18, 0.24, 0.30, 0.96), Color(0.52, 0.80, 0.96, 0.85), Color.WHITE, 26)
		var d_cap2: int = int(delta)
		btn_c2.pressed.connect(func():
			_trade_request_cash = clampi(_trade_request_cash + d_cap2, 0, their_cash)
			_rebuild_trade_builder_ui()
		)
		rc_hb.add_child(btn_c2)

	var th_prop_flow := HFlowContainer.new()
	th_prop_flow.add_theme_constant_override("h_separation", 8)
	th_prop_flow.add_theme_constant_override("v_separation", 8)
	trade_builder_vbox.add_child(th_prop_flow)
	for tid in range(32):
		if _is_tradeable_local(_trade_target_id, tid):
			var chosen2 := _trade_request_tiles.has(tid)
			var b2 := Button.new()
			b2.text = ("%s " % ("✓" if chosen2 else "")) + str(MonopolyData.get_tile(tid).get("name", ""))
			b2.custom_minimum_size = Vector2(180, 56)
			_style_btn(b2, Color(0.16, 0.42, 0.62, 0.96) if chosen2 else Color(0.18, 0.16, 0.16, 0.94), Color(0.52, 0.86, 1.0) if chosen2 else Color(0.65, 0.58, 0.45), Color.WHITE, 26)
			var t_cap2: int = int(tid)
			b2.pressed.connect(func():
				if _trade_request_tiles.has(t_cap2):
					_trade_request_tiles.erase(t_cap2)
				else:
					_trade_request_tiles.append(t_cap2)
				_rebuild_trade_builder_ui()
			)
			th_prop_flow.add_child(b2)

	var has_offer: bool = (_trade_offer_cash > 0 or not _trade_offer_tiles.is_empty())
	var has_req: bool = (_trade_request_cash > 0 or not _trade_request_tiles.is_empty())
	var btn_send := Button.new()
	btn_send.text = "📨 ارسال پیشنهاد معامله"
	btn_send.custom_minimum_size = Vector2(0, 78)
	_style_btn(btn_send, Color(0.14, 0.58, 0.28, 0.98), Color(0.46, 0.98, 0.58, 0.95), Color.WHITE, 28, not (has_offer and has_req))
	btn_send.pressed.connect(func():
		trade_builder_backdrop.visible = false
		AudioManager.sfx_tap()
		send_move(Commands.Monopoly_Trade, {
			"action": "propose",
			"target_id": _trade_target_id,
			"offer_cash": _trade_offer_cash,
			"offer_tiles": _trade_offer_tiles,
			"request_cash": _trade_request_cash,
			"request_tiles": _trade_request_tiles,
		})
	)
	trade_builder_vbox.add_child(btn_send)


func _refresh_incoming_trade_modal() -> void:
	var my_id: int = GameManager.my_player_index
	if phase != "trade" or pending_trade.is_empty() or int(pending_trade.get("to_player", 0)) != my_id:
		trade_incoming_backdrop.visible = false
		return

	for ch in trade_incoming_vbox.get_children():
		ch.queue_free()

	var f_pid := int(pending_trade.get("from_player", 0))
	var o_cash := int(pending_trade.get("offer_cash", 0))
	var r_cash := int(pending_trade.get("request_cash", 0))
	var o_tiles: Array = pending_trade.get("offer_tiles", [])
	var r_tiles: Array = pending_trade.get("request_tiles", [])

	trade_incoming_vbox.add_child(_make_lbl("🤝 پیشنهاد معامله از %s" % _get_player_name(f_pid), 38, Color(1.0, 0.88, 0.38), HORIZONTAL_ALIGNMENT_CENTER, 3))

	var give_names: Array[String] = []
	if r_cash > 0:
		give_names.append("$%s نقد" % MonopolyData.fa_num(r_cash))
	for tid in r_tiles:
		give_names.append(str(MonopolyData.get_tile(int(tid)).get("name", "")))

	var get_names: Array[String] = []
	if o_cash > 0:
		get_names.append("$%s نقد" % MonopolyData.fa_num(o_cash))
	for tid in o_tiles:
		get_names.append(str(MonopolyData.get_tile(int(tid)).get("name", "")))

	trade_incoming_vbox.add_child(_make_lbl("📥 دریافت می‌کنید: " + (" + ".join(get_names) if not get_names.is_empty() else "هیچ"), 27, Color(0.55, 0.98, 0.62), HORIZONTAL_ALIGNMENT_CENTER, 2))
	trade_incoming_vbox.add_child(_make_lbl("📤 پرداخت می‌کنید: " + (" + ".join(give_names) if not give_names.is_empty() else "هیچ"), 27, Color(1.0, 0.70, 0.60), HORIZONTAL_ALIGNMENT_CENTER, 2))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	trade_incoming_vbox.add_child(hb)

	var btn_acc := Button.new()
	btn_acc.text = "✅ قبول معامله"
	btn_acc.custom_minimum_size = Vector2(0, 82)
	btn_acc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(btn_acc, Color(0.14, 0.58, 0.28, 0.98), Color(0.46, 0.98, 0.58, 0.95), Color.WHITE, 28)
	btn_acc.pressed.connect(func():
		trade_incoming_backdrop.visible = false
		send_move(Commands.Monopoly_Trade, {"action": "accept"})
	)
	hb.add_child(btn_acc)

	var btn_rej := Button.new()
	btn_rej.text = "❌ رد معامله"
	btn_rej.custom_minimum_size = Vector2(0, 82)
	btn_rej.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(btn_rej, Color(0.56, 0.14, 0.16, 0.96), Color(0.96, 0.44, 0.44, 0.92), Color.WHITE, 28)
	btn_rej.pressed.connect(func():
		trade_incoming_backdrop.visible = false
		send_move(Commands.Monopoly_Trade, {"action": "reject"})
	)
	hb.add_child(btn_rej)

	trade_incoming_backdrop.visible = true


func _show_chance_chest_card(card: Dictionary, deck: String) -> void:
	_card_popup_seq += 1
	var my_seq: int = _card_popup_seq
	var icon_prefix: String = "🎲 کارت شانس: " if deck == "chance" else "📦 صندوق شانس: "
	card_popup_title.text = icon_prefix + str(card.get("title", ""))
	card_popup_desc.text = str(card.get("desc", ""))
	var art_node: TextureRect = card_popup_panel.find_child("CardArtRect", true, false) as TextureRect
	var next_tex: Texture2D = null
	var back_tex: Texture2D = null
	var art_path: String = "res://assets/images/cards/monopoly_chance.png" if deck == "chance" else "res://assets/images/cards/monopoly_chest.png"
	var back_path: String = "res://assets/images/cards/back_monopoly_chance.png" if deck == "chance" else "res://assets/images/cards/back_monopoly_chest.png"
	if ResourceLoader.exists(art_path):
		next_tex = load(art_path) as Texture2D
	if ResourceLoader.exists(back_path):
		back_tex = load(back_path) as Texture2D
	card_popup_panel.visible = true
	if is_instance_valid(art_node):
		art_node.texture = back_tex
	CardTabletopFX.haptic(18)
	CardTabletopFX.flip_reveal(card_popup_panel, func() -> void:
		if is_instance_valid(art_node):
			art_node.texture = next_tex
	, 0.34)
	var read_sec: float = 5.5
	if is_instance_valid(_card_progress_bar):
		_card_progress_bar.anchor_right = 1.0
		var ptw := create_tween()
		ptw.tween_property(_card_progress_bar, "anchor_right", 0.0, read_sec)
	await get_tree().create_timer(read_sec).timeout
	if _card_popup_seq == my_seq and is_instance_valid(card_popup_panel):
		card_popup_panel.visible = false


# ==============================================================================
# 6. USER ACTIONS & 3D TAP INPUT
# ==============================================================================

func _show_monopoly_hint(message: String, accent: Color = Color(1.0, 0.80, 0.28), duration: float = 2.4) -> void:
	if not is_instance_valid(hint_banner_panel) or not is_instance_valid(hint_banner_lbl):
		return
	_hint_banner_seq += 1
	var my_seq: int = _hint_banner_seq
	hint_banner_lbl.text = message
	if hint_banner_style:
		hint_banner_style.border_color = accent
	hint_banner_panel.visible = true
	await get_tree().create_timer(duration).timeout
	if _hint_banner_seq == my_seq and is_instance_valid(hint_banner_panel):
		hint_banner_panel.visible = false


func _on_zoom_cycle_pressed() -> void:
	AudioManager.sfx_tap()
	_zoom_preset_idx = (_zoom_preset_idx + 1) % 3
	match _zoom_preset_idx:
		0:
			camera_distance = 2.26
			camera_pitch = -1.12
		1:
			camera_distance = 1.90
			camera_pitch = -0.96
		2:
			camera_distance = 2.62
			camera_pitch = -1.24
	_enforce_camera_framing()


func _on_3d_dice_sanctuary_clicked() -> void:
	if phase == "roll" and current_turn == GameManager.my_player_index and not _is_animating_turn:
		var me := _get_player_dict(GameManager.my_player_index)
		if bool(me.get("in_jail", false)):
			_send_monopoly_action("roll_jail")
		else:
			_on_roll_pressed()


func _on_roll_pressed() -> void:
	if is_board_locked or not GameManager.is_game_active or _is_animating_turn:
		return
	if current_turn != GameManager.my_player_index or phase != "roll":
		_show_monopoly_hint("⏳ اکنون نوبت پرتاب تاس شما نیست!", Color(1.0, 0.56, 0.42))
		AudioManager.sfx_invalid()
		return
	AudioManager.play_sound("dice")
	send_move(Commands.Monopoly_Roll, {})


func _send_monopoly_action(act: String, extra: Dictionary = {}) -> void:
	if is_board_locked or not GameManager.is_game_active:
		return
	AudioManager.sfx_tap()
	var data := {"action": act}
	for k in extra.keys():
		data[k] = extra[k]
	send_move(Commands.Monopoly_Action, data)


func _send_monopoly_auction(decision: String, amount: int) -> void:
	if not GameManager.is_game_active:
		return
	AudioManager.sfx_tap()
	send_move(Commands.Monopoly_Auction, {"decision": decision, "amount": amount})


func _is_point_over_hud(pos: Vector2) -> bool:
	var vp_h: float = get_viewport().get_visible_rect().size.y
	if pos.y < 406.0 or pos.y > vp_h - 168.0:
		return true
	if is_instance_valid(status_pill) and status_pill.visible and status_pill.get_global_rect().has_point(pos):
		return true
	if is_instance_valid(dock_panel) and dock_panel.visible and dock_panel.get_global_rect().has_point(pos):
		return true
	return false


func _input(event: InputEvent) -> void:
	if not visible or not is_inside_tree() or _is_hud_overlay_blocking():
		return
	if portfolio_backdrop.visible or inspector_backdrop.visible or trade_builder_backdrop.visible or trade_incoming_backdrop.visible:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if _is_point_over_hud(mb.position):
				_is_pointer_down = false
				return
			_is_pointer_down = true
			_pointer_down_pos = mb.position
			_pointer_down_time = Time.get_ticks_msec() / 1000.0
		elif _is_pointer_down:
			_is_pointer_down = false
			var dt := (Time.get_ticks_msec() / 1000.0) - _pointer_down_time
			if dt <= 0.35 and mb.position.distance_to(_pointer_down_pos) <= 18.0:
				if is_instance_valid(board_3d):
					board_3d.handle_board_tap(mb.position)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _is_point_over_hud(st.position):
				_is_pointer_down = false
				return
			_is_pointer_down = true
			_pointer_down_pos = st.position
			_pointer_down_time = Time.get_ticks_msec() / 1000.0
		elif _is_pointer_down:
			_is_pointer_down = false
			var dt2 := (Time.get_ticks_msec() / 1000.0) - _pointer_down_time
			if dt2 <= 0.35 and st.position.distance_to(_pointer_down_pos) <= 22.0:
				if is_instance_valid(board_3d):
					board_3d.handle_board_tap(st.position)


# ==============================================================================
# 7. NETWORK SYNC & EVENT ANIMATIONS
# ==============================================================================

func _apply_monopoly_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	if data.has("players_count"):
		total_players = clampi(int(data["players_count"]), 2, 4)
	elif data.has("players") and typeof(data["players"]) == TYPE_ARRAY and data["players"].size() >= 2:
		total_players = clampi(data["players"].size(), 2, 4)

	if data.has("phase"):
		phase = str(data["phase"])
	if data.has("state_seq"):
		state_seq = int(data["state_seq"])
	if data.has("round_number"):
		round_number = int(data["round_number"])
	if data.has("current_turn"):
		current_turn = int(data["current_turn"])
		GameManager.current_turn = current_turn
	if data.has("last_dice") and typeof(data["last_dice"]) == TYPE_ARRAY:
		last_dice = (data["last_dice"] as Array).duplicate()
	if data.has("players") and typeof(data["players"]) == TYPE_ARRAY:
		players_state = (data["players"] as Array).duplicate(true)
	if data.has("tiles") and typeof(data["tiles"]) == TYPE_ARRAY:
		tiles_state = (data["tiles"] as Array).duplicate(true)
	if data.has("pending_tile_id"):
		pending_tile_id = int(data.get("pending_tile_id", -1))
	auction_state = (data["auction"] as Dictionary).duplicate(true) if typeof(data.get("auction")) == TYPE_DICTIONARY else {}
	debt_state = (data["debt"] as Dictionary).duplicate(true) if typeof(data.get("debt")) == TYPE_DICTIONARY else {}
	pending_trade = (data["pending_trade"] as Dictionary).duplicate(true) if typeof(data.get("pending_trade")) == TYPE_DICTIONARY else {}
	trades_this_turn = int(data.get("trades_this_turn", 0))
	bonus_doubles = bool(data.get("bonus_doubles", false))
	buildable_tiles = (data["buildable_tiles"] as Array).duplicate() if typeof(data.get("buildable_tiles")) == TYPE_ARRAY else []
	sellable_tiles = (data["sellable_tiles"] as Array).duplicate() if typeof(data.get("sellable_tiles")) == TYPE_ARRAY else []
	mortgageable_tiles = (data["mortgageable_tiles"] as Array).duplicate() if typeof(data.get("mortgageable_tiles")) == TYPE_ARRAY else []
	unmortgageable_tiles = (data["unmortgageable_tiles"] as Array).duplicate() if typeof(data.get("unmortgageable_tiles")) == TYPE_ARRAY else []

	if data.has("rank1") and data["rank1"] != null:
		rank1_player = int(data["rank1"])
		GameManager.ludo_rank1 = rank1_player
	if data.has("rank2") and data["rank2"] != null:
		rank2_player = int(data["rank2"])
		GameManager.ludo_rank2 = rank2_player

	is_my_turn = _is_my_turn_acting()
	var t_lim: float = float(data.get("time_limit", -1.0)) if data.has("time_limit") and data["time_limit"] != null else -1.0
	_sync_phase_timer(t_lim)


func _sync_phase_timer(time_limit_hint: float = -1.0) -> void:
	if not _match_started or not GameManager.is_game_active:
		return
	var tree := get_tree()
	if not tree:
		return
	var hud := tree.get_first_node_in_group("base_game_hud")
	if not is_instance_valid(hud):
		hud = tree.root.find_child("BaseGameHUD", true, false)
	if not is_instance_valid(hud) or not hud.has_method("start_turn_timer"):
		return
	if state_seq > 0 and state_seq == _last_timer_seq:
		return
	_last_timer_seq = state_seq
	var t_sec: float = time_limit_hint
	if t_sec <= 0.0:
		if phase in ["auction", "trade"]:
			t_sec = 14.0
		elif phase in ["buy_or_auction", "manage", "debt"]:
			t_sec = 25.0
		else:
			t_sec = 28.0
	var banner: String = _build_banner_text()
	hud.start_turn_timer(t_sec, banner)


func _build_banner_text() -> String:
	var my_id: int = GameManager.my_player_index
	match phase:
		"roll":
			if current_turn == my_id:
				return "🎲 نوبت شماست! تاس بیندازید"
			return "⏳ نوبت %s برای پرتاب تاس..." % _get_player_name(current_turn)
		"buy_or_auction":
			if current_turn == my_id:
				return "🏠 تصمیم خرید ملک یا برگزاری مزایده"
			return "⏳ %s در حال بررسی خرید ملک..." % _get_player_name(current_turn)
		"auction":
			var b_id := int(auction_state.get("current_bidder", 0))
			if b_id == my_id:
				return "🔨 نوبت پیشنهاد شما در مزایده!"
			return "🔨 مزایده — نوبت %s" % _get_player_name(b_id)
		"debt":
			var d_id := int(debt_state.get("player_id", 0))
			if d_id == my_id:
				return "⚠️ بدهی خود را تامین و پرداخت کنید"
			return "⚠️ %s در حال تسویه بدهی..." % _get_player_name(d_id)
		"trade":
			var t_id := int(pending_trade.get("to_player", 0))
			if t_id == my_id:
				return "🤝 پیشنهاد معامله جدید برای شما!"
			return "🤝 در انتظار پاسخ %s به معامله..." % _get_player_name(t_id)
		"manage":
			if current_turn == my_id:
				return "🏗️ مدیریت املاک یا پایان نوبت"
			return "⏳ %s در حال مدیریت املاک..." % _get_player_name(current_turn)
		"finished":
			return "🏆 پایان مسابقه روپولی!"
	return "روپولی"


func _describe_event(ev: Dictionary) -> String:
	var etype := str(ev.get("event", ""))
	var pid := int(ev.get("player_id", 0))
	var p_name := _get_player_name(pid)
	var t_name := str(ev.get("tile_name", ""))
	var amt := int(ev.get("amount", 0))

	match etype:
		"offer_purchase":
			return "🎲 %s به «%s» رسید ($%s)" % [p_name, t_name, MonopolyData.fa_num(amt if amt > 0 else int(ev.get("price", 0)))]
		"property_bought":
			AudioManager.play_sound("bell")
			ActionVFXManager.play_piece_drop_vfx(self, Vector3(0.0, 0.08, 0.0), Color(0.96, 0.80, 0.28))
			return "🏠 %s ملک «%s» را خرید ($%s)" % [p_name, t_name, MonopolyData.fa_num(amt)]
		"rent_paid":
			var o_id := int(ev.get("owner_id", 0))
			return "💸 %s مبلغ $%s اجاره به %s داد" % [p_name, MonopolyData.fa_num(amt), _get_player_name(o_id)]
		"tax_paid":
			return "🏛️ %s مبلغ $%s مالیات پرداخت کرد" % [p_name, MonopolyData.fa_num(amt)]
		"card_drawn":
			var c: Dictionary = ev.get("card", {})
			return "🎴 %s: %s" % [p_name, str(c.get("title", "کارت شانس"))]
		"go_to_jail", "three_doubles_jail":
			AudioManager.sfx_invalid()
			ActionVFXManager.shake_camera(0.015, 0.14)
			return "🚓 %s راهی زندان شد!" % p_name
		"bail_paid":
			return "💰 %s با پرداخت ۵۰$ از زندان آزاد شد" % p_name
		"jail_card_used":
			return "🎫 %s با کارت آزادی از زندان خارج شد" % p_name
		"jail_stay":
			return "🔒 %s تاس جفت نیاورد و در زندان ماند" % p_name
		"auction_started":
			return "🔨 مزایده برای «%s» آغاز شد!" % str(MonopolyData.get_tile(int(ev.get("tile_id", 0))).get("name", ""))
		"auction_bid":
			return "💰 پیشنهاد $%s از %s در مزایده" % [MonopolyData.fa_num(amt), p_name]
		"auction_won":
			AudioManager.play_sound("bell")
			var w_id := int(ev.get("winner_id", 0))
			return "🏆 %s ملک «%s» را با $%s برد!" % [_get_player_name(w_id), t_name, MonopolyData.fa_num(amt)]
		"auction_unsold":
			return "🔨 مزایده «%s» بدون خریدار بسته شد" % t_name
		"house_built":
			AudioManager.play_sound("bell")
			return "🏗️ %s در «%s» ساخت‌وساز کرد!" % [p_name, t_name]
		"house_sold":
			return "🏚️ %s یک خانه در «%s» فروخت" % [p_name, t_name]
		"property_mortgaged":
			return "🏦 %s ملک «%s» را رهن کرد (+$%s)" % [p_name, t_name, MonopolyData.fa_num(amt)]
		"property_unmortgaged":
			return "🔓 %s ملک «%s» را فک رهن کرد" % [p_name, t_name]
		"trade_accepted":
			AudioManager.play_sound("bell")
			return "🤝 معامله بین %s و %s انجام شد!" % [_get_player_name(int(ev.get("from_player", 0))), _get_player_name(int(ev.get("to_player", 0)))]
		"trade_rejected":
			return "❌ پیشنهاد معامله رد شد"
		"bankrupt":
			AudioManager.sfx_invalid()
			ActionVFXManager.shake_camera(0.018, 0.16)
			return "💀 %s ورشکسته شد!" % p_name
		"turn_ended":
			return "🎲 نوبت %s آغاز شد" % _get_player_name(int(ev.get("next_turn", current_turn)))
	if ev.get("passed_go", false):
		return "💵 %s از خط شروع گذشت (+۲۰۰$)" % p_name
	return "🎲 %s به «%s» رفت" % [p_name, t_name]


func _on_monopoly_event_received(cmd_id: String, payload: Dictionary) -> void:
	_match_started = true
	if cmd_id == Commands.Monopoly_Event:
		if typeof(payload.get("state")) == TYPE_DICTIONARY:
			_apply_monopoly_state(payload["state"])
		var ev_seq: int = state_seq
		if ev_seq > 0 and ev_seq == _last_event_seq:
			_refresh_all_visuals()
			return
		_last_event_seq = ev_seq

		var txt := _describe_event(payload)
		if not txt.is_empty():
			_last_feed_text = txt

		if str(payload.get("event", "")) == "card_drawn" and typeof(payload.get("card")) == TYPE_DICTIONARY:
			_show_chance_chest_card(payload["card"], str(payload.get("deck", "chance")))

		var dice_arr: Array = payload.get("dice", [])
		var path_arr: Array = payload.get("path", [])
		var pid: int = int(payload.get("player_id", 0))
		if dice_arr.size() >= 2 and int(dice_arr[0]) > 0 and not path_arr.is_empty() and is_instance_valid(board_3d):
			_is_animating_turn = true
			_refresh_hud_dock()
			var p_d := _get_player_dict(pid)
			board_3d.animate_dice_and_hop(
				pid,
				int(dice_arr[0]),
				int(dice_arr[1]),
				path_arr,
				bool(p_d.get("in_jail", false)),
				func():
					_is_animating_turn = false
					_refresh_all_visuals()
			)
			return
		_refresh_all_visuals()
	elif cmd_id == Commands.Monopoly_State:
		_apply_monopoly_state(payload)
		_refresh_all_visuals()


func _on_win_happened(payload: Dictionary) -> void:
	if payload.has("rank1") and payload["rank1"] != null:
		rank1_player = int(payload["rank1"])
		GameManager.ludo_rank1 = rank1_player
	elif payload.has("Winner") and payload["Winner"] != null:
		rank1_player = int(payload["Winner"])
		GameManager.ludo_rank1 = rank1_player
	if payload.has("rank2") and payload["rank2"] != null:
		rank2_player = int(payload["rank2"])
		GameManager.ludo_rank2 = rank2_player
	phase = "finished"
	ActionVFXManager.spawn_victory_celebration(self, Vector3(0.0, 0.08, 0.0), rank1_player if rank1_player > 0 else my_player_index)
	_update_header_players()
	_refresh_hud_dock()


func _resolve_cached_hud() -> Node:
	if is_instance_valid(_cached_hud):
		return _cached_hud
	var tree: SceneTree = get_tree()
	if not tree:
		return null
	_cached_hud = tree.get_first_node_in_group("base_game_hud")
	if not is_instance_valid(_cached_hud):
		_cached_hud = tree.root.find_child("BaseGameHUD", true, false)
	if is_instance_valid(_cached_hud):
		_cached_start_ov = _cached_hud.get_node_or_null("StartGameOverlay") as Control
		_cached_result_dlg = _cached_hud.get_node_or_null("GameResultDialog") as Control
	return _cached_hud


func _is_hud_overlay_blocking() -> bool:
	if not visible or not is_inside_tree():
		return true
	if not _match_started and not GameManager.is_game_active:
		return true
	var hud: Node = _resolve_cached_hud()
	if is_instance_valid(hud):
		if is_instance_valid(_cached_start_ov) and _cached_start_ov.visible:
			return true
		if is_instance_valid(_cached_result_dlg) and _cached_result_dlg.visible:
			return true
		for ov_name in ["RoundFinishBanner", "SurrenderDialog", "ExitDialog"]:
			var ov: Control = hud.get_node_or_null(ov_name) as Control
			if is_instance_valid(ov) and ov.visible:
				return true
	return false


func _update_hud_visibility() -> void:
	if not is_instance_valid(hud_root):
		return
	var hud: Node = _resolve_cached_hud()
	if is_instance_valid(hud) and hud_root.get_parent() != hud:
		if hud_root.get_parent():
			hud_root.get_parent().remove_child(hud_root)
		hud.add_child(hud_root)
		if is_instance_valid(_cached_start_ov):
			hud.move_child(hud_root, _cached_start_ov.get_index())
		if is_instance_valid(hud_layer):
			hud_layer.queue_free()
			hud_layer = null
		_enforce_hud_geometry()
	var should_show: bool = not _is_hud_overlay_blocking()
	if hud_root.visible != should_show:
		hud_root.visible = should_show
		if should_show:
			_enforce_hud_geometry()


# ==============================================================================
# 8. BASEGAMEBOARD VIRTUAL LIFECYCLE HOOKS
# ==============================================================================

func setup_board(game_data: Dictionary) -> void:
	var g_list = game_data.get("gamers", GameManager.match_players)
	var p_cnt: int = g_list.size() if typeof(g_list) == TYPE_ARRAY and g_list.size() >= 2 else max(2, GameManager.match_players.size())
	total_players = clampi(p_cnt, 2, 4)
	if is_instance_valid(board_3d):
		board_3d.set_players_count(total_players)
	if game_data.has("game_data") and typeof(game_data["game_data"]) == TYPE_DICTIONARY:
		_apply_monopoly_state(game_data["game_data"])
	_refresh_all_visuals()
	_update_hud_visibility()


func on_start_game() -> void:
	_match_started = true
	set_board_locked(false)
	_enforce_camera_framing()
	_refresh_all_visuals()
	_update_hud_visibility()


func on_turn_data(payload: Dictionary) -> void:
	_match_started = true
	_apply_monopoly_state(payload)
	_refresh_all_visuals()
	_update_hud_visibility()


func on_turn_changed(_turn: int, _is_me: bool) -> void:
	_refresh_all_visuals()


func on_reconnect_data(payload: Dictionary) -> void:
	_match_started = true
	var g_data = payload.get("game_data", {})
	if typeof(g_data) == TYPE_DICTIONARY:
		_apply_monopoly_state(g_data)
	_enforce_camera_framing()
	_refresh_all_visuals()
	_update_hud_visibility()


func reset_board() -> void:
	_match_started = false
	_is_animating_turn = false
	_last_timer_seq = -1
	_last_event_seq = -1
	if is_instance_valid(portfolio_backdrop):
		portfolio_backdrop.visible = false
	if is_instance_valid(inspector_backdrop):
		inspector_backdrop.visible = false
	if is_instance_valid(trade_builder_backdrop):
		trade_builder_backdrop.visible = false
	if is_instance_valid(trade_incoming_backdrop):
		trade_incoming_backdrop.visible = false
	if is_instance_valid(card_popup_panel):
		card_popup_panel.visible = false
	if is_instance_valid(hint_banner_panel):
		hint_banner_panel.visible = false
	_refresh_all_visuals()
	_update_hud_visibility()


func cleanup_board() -> void:
	if is_instance_valid(hud_root):
		hud_root.queue_free()
	if is_instance_valid(hud_layer):
		hud_layer.queue_free()
