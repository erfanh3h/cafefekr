extends BaseGameBoard

# ==============================================================================
# RISK STRIKE — CAFE FEKR 3D WAR-ROOM SCENE & GAMER-FRIENDLY MINIMAL HUD
# - True 3D tabletop gameplay on the global Cafe Fekr green felt table
# - Direct 3D interaction: Tap 3D Decks to draw, tap 3D Continents on the map to select
#   source & target (with 3D Tactical Attack Arc!), tap 3D Stations to target opponents,
#   and tap 3D Dice Arena to roll!
# - Zero button clutter: Replaces multi-row button walls with a single sleek Command Bar
#   and a compact `[-] +N [+]` reinforcement stepper during combat.
# ==============================================================================

const CardTabletopFX = preload("res://scenes/games/shared/card_tabletop_fx.gd")
const RiskMaterials = preload("res://scenes/games/risk/components/risk_materials.gd")
const Risk3DFactory = preload("res://scenes/games/risk/components/risk_3d_factory.gd")
const FontHekayat: Font = preload("res://assets/fonts/hekayat.ttf")

const TAP_MAX_DRAG_PX: float = 22.0

# --- Authoritative Risk Match State ---
var game_state: String = "Draw" # Draw | SelectAction | AttackerArmy | DefenderArmy | Attack | GameOver
var continent_deck_count: int = 42
var strategy_deck_count: int = 38
var board_tokens: Array[String] = [
	"Asia", "Europe", "NorthAmerica", "Africa", "SouthAmerica", "Australia"
]
var active_player_indexes: Array[int] = [1, 2]
var total_players: int = 2
var _active_turn: int = 1
var _match_started: bool = false

# Public state per player index (1..4):
# { "continents": Dictionary(continent -> count), "strategies_count": int, "tokens": Array[String] }
var players_state: Dictionary = {
	1: {"continents": {}, "strategies_count": 0, "tokens": []},
	2: {"continents": {}, "strategies_count": 0, "tokens": []},
	3: {"continents": {}, "strategies_count": 0, "tokens": []},
	4: {"continents": {}, "strategies_count": 0, "tokens": []},
}

# Private local player hand state
var my_continents: Dictionary = {}
var my_strategies: Array[String] = []
var my_tokens: Array[String] = []
var expand_ignore_adjacency: bool = false
var _attacked_this_turn: bool = false
var _pending_attacker_canon_bonus: int = 0

# Active Combat State
var active_attack: Dictionary = {}

# UI Selection State
var selected_hand_card_idx: int = -1
var selected_source_continent: String = ""
var selected_target_continent: String = ""
var selected_target_player: int = 0
var selected_strategy_name: String = ""
var selected_army_commit: int = 0
var _first_3d_deck_picked: String = ""
var _hand_entries: Array[Dictionary] = []

# Sequential Action Pacing Queue & Toast Tween Control
var _event_queue: Array[Dictionary] = []
var _event_pace_timer: float = 0.0
var _toast_tween: Tween = null

# --- 3D Scene References ---
var _mats: Dictionary = {}
var _board_root: Node3D
var _world_map_board_3d: Node3D
var _battle_board_3d: Node3D
var _battle_board_refs: Dictionary = {}
var _battle_board_tween: Tween
var _battle_board_active: bool = false
var _battle_last_canceled: bool = false
var _battle_dice_nodes_3d: Array[Node3D] = []
var _table_refs: Dictionary = {}
var _continent_nodes: Dictionary = {}
var _bridge_nodes: Dictionary = {}
var _station_nodes: Dictionary = {}
var _stations_built_for_local_id: int = -1
var _stations_built_for_count: int = -1
var _dice_nodes: Array[Node3D] = []
var _dice_arena_tween: Tween
var _attack_arc_root: Node3D
var _anim_clock: float = 0.0

var _rook_mesh: Mesh
var _knight_mesh: Mesh
var _king_mesh: Mesh
var _crown_mesh: Mesh

var _pointer_down_pos: Vector2 = Vector2.ZERO
var _pointer_is_down: bool = false

# --- Gamer-Friendly Minimal 2D HUD References ---
var _hud_layer: CanvasLayer
var _hud_root: Control
var _top_strip: PanelContainer
var _top_decks_lbl: Label
var _last_top_strip_y: float = -1.0

var _command_dock_panel: Panel
var _command_dock_margin: MarginContainer
var _phase_stepper_hbox: HBoxContainer
var _hand_header_row: HBoxContainer
var _hand_title_lbl: Label
var _hand_count_lbl: Label
var _hand_hint_lbl: Label
var _hand_scroll_wrap: ScrollContainer
var _hand_cards_hbox: HBoxContainer
var _selection_info_lbl: Label
var _tactical_details_lbl: Label
var _sub_choice_row: HBoxContainer
var _action_buttons_row: HBoxContainer
var _board_phase_ribbon: PanelContainer
var _board_phase_icon_lbl: Label
var _board_phase_title_lbl: Label
var _board_phase_hint_lbl: Label
var _board_phase_pips_hbox: HBoxContainer
var _board_phase_accent: Color = Color(0.42, 0.90, 0.58)

var _combat_banner_panel: PanelContainer
var _combat_banner_lbl: Label
var _combat_clash_panel: PanelContainer
var _combat_clash_hbox: HBoxContainer
var _last_clash_signature: String = ""

# --- Dedicated Second Board View: Battle Table Stage (World Map <-> Battle Table!) ---
var _battle_view_enabled: bool = true
var _battle_hold_timer: float = 0.0
var _battle_cam_active: bool = false
var _battle_view_toggle_btn: Button
var _battle_stage_root: Control
var _battle_opp_bay: PanelContainer
var _battle_opp_header_lbl: Label
var _battle_opp_dice_pill: Label
var _battle_opp_cards_hbox: HBoxContainer
var _battle_dice_frame: Panel
var _battle_dice_compare_row: HBoxContainer
var _battle_my_bay: PanelContainer
var _battle_my_header_lbl: Label
var _battle_my_dice_pill: Label
var _battle_my_cards_hbox: HBoxContainer
var _battle_last_atk_dice: Array = []
var _battle_last_def_dice: Array = []
var _battle_last_atk_canon: int = 0
var _battle_last_def_canon: int = 0
var _battle_last_snapshot: Dictionary = {}
var _prev_my_queue_count: int = -1
var _prev_opp_queue_count: int = -1

var _inspector_backdrop: ColorRect
var _inspector_panel: PanelContainer
var _inspector_title_lbl: Label
var _opponent_quick_row: HBoxContainer
var _inspector_cards_vbox: VBoxContainer
var _inspected_player_filter: int = 0
var _inspected_continent_id: String = ""

var _log_backdrop: ColorRect
var _log_panel: PanelContainer
var _log_vbox: VBoxContainer
var _battle_logs: Array[String] = []

var camera_distance: float = 2.88
var camera_pitch: float = -1.10
var _is_mobile_gpu: bool = false
var _hud_vis_accum: float = 0.0
var _cached_hud: Node = null
var _cached_start_ov: Control = null
var _cached_result_dlg: Control = null

# ==============================================================================
# 1. INITIALIZATION & SCENE CONSTRUCTION
# ==============================================================================

func _init() -> void:
	# Clean tabletop World-Map perspective showing both decks, all 6 continents, and player seats clearly
	camera_distance = 2.88
	camera_pitch = -1.10

func _ready() -> void:
	game_type = GameTypes.RISK
	_is_mobile_gpu = GameManager.is_mobile or OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
	_mats = RiskMaterials.create_palette()
	_load_3d_meshes()
	_detect_players_and_local_id()
	_build_3d_war_room()
	_build_floating_ui()
	_connect_signals()
	super._ready()

	_update_hud_visibility()
	var vp: Viewport = get_viewport()
	if vp and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	_refresh_all_3d_and_hud()
	call_deferred("_enforce_camera_framing")
	call_deferred("_enforce_hud_geometry")

func _on_viewport_resized() -> void:
	_last_top_strip_y = -1.0
	_enforce_hud_geometry()
	call_deferred("_fit_command_dock_height")

func _enforce_camera_framing() -> void:
	var table: Node = get_tree().get_first_node_in_group("cafe_table")
	if not is_instance_valid(table):
		table = get_tree().root.find_child("CafeTable", true, false)
	if is_instance_valid(table):
		if "is_top_down_view" in table and table.is_top_down_view and table.has_method("set_top_down_view"):
			table.set_top_down_view(false, 0.35)
		if "target_distance" in table:
			table.target_distance = camera_distance
		if "target_pitch" in table:
			table.target_pitch = camera_pitch
		if "target_yaw" in table:
			table.target_yaw = 0.0
		if table.has_method("set_player_chair_count"):
			table.set_player_chair_count(total_players)
		elif table.has_method("set_player_seats_count"):
			table.set_player_seats_count(total_players)

func _exit_tree() -> void:
	if NetworkManager and NetworkManager.risk_event_received.is_connected(_on_risk_event_received):
		NetworkManager.risk_event_received.disconnect(_on_risk_event_received)
	if NetworkManager and NetworkManager.user_data_received.is_connected(_sync_private_user_data):
		NetworkManager.user_data_received.disconnect(_sync_private_user_data)
	if NetworkManager and NetworkManager.player_surrendered.is_connected(on_player_surrendered):
		NetworkManager.player_surrendered.disconnect(on_player_surrendered)
	if NetworkManager and NetworkManager.reconnect_data_received.is_connected(_on_internal_reconnect_data):
		NetworkManager.reconnect_data_received.disconnect(_on_internal_reconnect_data)
	if is_instance_valid(_hud_root):
		_hud_root.queue_free()
	if is_instance_valid(_hud_layer):
		_hud_layer.queue_free()
	super._exit_tree()

func _load_3d_meshes() -> void:
	_rook_mesh = Mobile3DAssets.get_mesh_from_path("res://assets/models/chess/chess_rook.glb")
	_knight_mesh = Mobile3DAssets.get_mesh_from_path("res://assets/models/chess/chess_knight.glb")
	_king_mesh = Mobile3DAssets.get_mesh_from_path("res://assets/models/chess/chess_king.glb")
	if ResourceLoader.exists("res://assets/models/risk/crown.obj"):
		_crown_mesh = load("res://assets/models/risk/crown.obj")
	else:
		_crown_mesh = _king_mesh

func _detect_players_and_local_id() -> void:
	if GameManager.my_player_index >= 1 and GameManager.my_player_index <= 4:
		my_player_index = GameManager.my_player_index
	else:
		my_player_index = 1

	total_players = clampi(max(2, GameManager.match_players.size()), 2, 4)

	active_player_indexes.clear()
	for i: int in range(1, total_players + 1):
		active_player_indexes.append(i)

func _connect_signals() -> void:
	if NetworkManager and not NetworkManager.risk_event_received.is_connected(_on_risk_event_received):
		NetworkManager.risk_event_received.connect(_on_risk_event_received)
	if NetworkManager and not NetworkManager.user_data_received.is_connected(_sync_private_user_data):
		NetworkManager.user_data_received.connect(_sync_private_user_data)
	if NetworkManager and not NetworkManager.player_surrendered.is_connected(on_player_surrendered):
		NetworkManager.player_surrendered.connect(on_player_surrendered)
	if NetworkManager and not NetworkManager.reconnect_data_received.is_connected(_on_internal_reconnect_data):
		NetworkManager.reconnect_data_received.connect(_on_internal_reconnect_data)

func _build_3d_war_room() -> void:
	if is_instance_valid(_board_root):
		_board_root.queue_free()

	_board_root = Node3D.new()
	_board_root.name = "RiskWarRoom3D"
	add_child(_board_root)

	# --- BOARD 1: WORLD MAP 3D BOARD ---
	_world_map_board_3d = Node3D.new()
	_world_map_board_3d.name = "WorldMapBoard3D"
	_board_root.add_child(_world_map_board_3d)

	# 1. Inlaid Map Frame, 3D Dice Arena & 3D Draw Decks on the Cafe Fekr Green Felt
	_table_refs = Risk3DFactory.build_tabletop_and_board_frame(_world_map_board_3d, _mats, FontHekayat)

	# 2. Sea-Lane Adjacency Connectors
	_bridge_nodes = Risk3DFactory.build_sea_lane_bridges(_world_map_board_3d, _mats)

	# 3. Six Sculpted 3D Continent Medallions
	var continents_group: Node3D = Node3D.new()
	continents_group.name = "Continents3D"
	_world_map_board_3d.add_child(continents_group)
	_continent_nodes.clear()
	for c_id: String in Risk3DFactory.CONTINENT_META.keys():
		_continent_nodes[c_id] = Risk3DFactory.build_continent_node(
			continents_group,
			c_id,
			_mats,
			FontHekayat,
			_rook_mesh,
			_knight_mesh,
			_king_mesh
		)

	# 4. 3D Tactical Attack Arc Container (Shows 3D arched arrow from source to target continent)
	_attack_arc_root = Node3D.new()
	_attack_arc_root.name = "TacticalAttackArc3D"
	_world_map_board_3d.add_child(_attack_arc_root)

	# 5. 3D Commander Bastion Stations Around the Table
	_rebuild_player_stations_3d()

	# --- BOARD 2: DEDICATED 3D BATTLE DUEL BOARD (Battleship-style dual 3D board swap!) ---
	_battle_board_refs = Risk3DFactory.build_battle_arena_board_3d(_board_root, _mats, FontHekayat)
	_battle_board_3d = _battle_board_refs.get("root", null)
	if is_instance_valid(_battle_board_3d):
		_battle_board_3d.position = Vector3(3.1, -0.04, -0.055)
		_battle_board_3d.scale = Vector3(0.56, 0.56, 0.56)
		_battle_board_3d.visible = false
	_battle_board_active = false

	Risk3DFactory.disable_shadows_recursive(_board_root)

func _animate_dual_board_transition(show_battle_board: bool) -> void:
	if _battle_board_active == show_battle_board:
		return
	if not is_instance_valid(_world_map_board_3d) or not is_instance_valid(_battle_board_3d):
		return
	_battle_board_active = show_battle_board
	if _battle_board_tween and _battle_board_tween.is_valid():
		_battle_board_tween.kill()

	var duel_target_pos := Vector3(0.0, 0.0, -0.055)
	var table: Node = get_tree().get_first_node_in_group("cafe_table")
	if not is_instance_valid(table):
		table = get_tree().root.find_child("CafeTable", true, false)
	if is_instance_valid(table):
		if "target_distance" in table:
			table.target_distance = 2.40 if show_battle_board else camera_distance
		if "target_pitch" in table:
			table.target_pitch = -1.20 if show_battle_board else camera_pitch

	if show_battle_board:
		_battle_board_3d.visible = true
		_world_map_board_3d.visible = true
		_battle_board_3d.position = Vector3(2.9, 0.08, -0.055)
		_battle_board_3d.rotation_degrees = Vector3(0.0, 0.0, -4.5)
		_battle_board_3d.scale = Vector3(0.62, 0.62, 0.62)
		CardTabletopFX.sfx("card_snap")
		_battle_board_tween = create_tween().set_parallel(true)
		_battle_board_tween.tween_property(_world_map_board_3d, "position", Vector3(-2.9, -0.06, 0.0), 0.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_battle_board_tween.tween_property(_world_map_board_3d, "scale", Vector3(0.56, 0.56, 0.56), 0.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_battle_board_tween.tween_property(_world_map_board_3d, "rotation_degrees", Vector3(0.0, 0.0, 4.0), 0.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_battle_board_tween.tween_property(_battle_board_3d, "position", duel_target_pos, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_battle_board_tween.tween_property(_battle_board_3d, "scale", Vector3.ONE, 0.62).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_battle_board_tween.tween_property(_battle_board_3d, "rotation_degrees", Vector3.ZERO, 0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_battle_board_tween.chain().tween_callback(func() -> void:
			if _battle_board_active and is_instance_valid(_world_map_board_3d):
				_world_map_board_3d.visible = false
				_world_map_board_3d.rotation_degrees = Vector3.ZERO
		)
	else:
		_world_map_board_3d.visible = true
		_battle_board_3d.visible = true
		_world_map_board_3d.rotation_degrees = Vector3(0.0, 0.0, 4.0)
		CardTabletopFX.sfx("card_snap")
		_battle_board_tween = create_tween().set_parallel(true)
		_battle_board_tween.tween_property(_world_map_board_3d, "position", Vector3.ZERO, 0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_battle_board_tween.tween_property(_world_map_board_3d, "scale", Vector3.ONE, 0.58).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_battle_board_tween.tween_property(_world_map_board_3d, "rotation_degrees", Vector3.ZERO, 0.54).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_battle_board_tween.tween_property(_battle_board_3d, "position", Vector3(3.1, -0.04, -0.055), 0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_battle_board_tween.tween_property(_battle_board_3d, "scale", Vector3(0.56, 0.56, 0.56), 0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_battle_board_tween.tween_property(_battle_board_3d, "rotation_degrees", Vector3(0.0, 0.0, -4.5), 0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_battle_board_tween.chain().tween_callback(func() -> void:
			if not _battle_board_active and is_instance_valid(_battle_board_3d):
				_battle_board_3d.visible = false
				_battle_board_3d.rotation_degrees = Vector3.ZERO
		)

func _ensure_player_stations_orientation() -> void:
	var local_id: int = clampi(my_player_index, 1, 4)
	if local_id != _stations_built_for_local_id or total_players != _stations_built_for_count or _station_nodes.is_empty():
		if is_instance_valid(_board_root):
			_rebuild_player_stations_3d()

func _rebuild_player_stations_3d() -> void:
	if not is_instance_valid(_world_map_board_3d):
		return
	var old_st: Node = _world_map_board_3d.get_node_or_null("PlayerStations3D")
	if is_instance_valid(old_st):
		old_st.queue_free()

	var st_group: Node3D = Node3D.new()
	st_group.name = "PlayerStations3D"
	_world_map_board_3d.add_child(st_group)
	_station_nodes.clear()

	var local_id: int = clampi(my_player_index, 1, 4)
	_stations_built_for_local_id = local_id
	_stations_built_for_count = total_players
	var opps: Array[int] = []
	for p: int in range(1, total_players + 1):
		if p != local_id:
			opps.append(p)

	var y_felt: float = 0.061
	# Local Commander Bastion centered cleanly below the 1.22x0.84 world map plinth (ALWAYS my side!)
	_station_nodes[local_id] = Risk3DFactory.build_player_station(
		st_group,
		local_id,
		Vector3(0.0, y_felt, 0.51),
		0.0,
		true,
		_mats,
		FontHekayat,
		_king_mesh
	)

	var opp_slots: Array[Dictionary] = []
	if opps.size() == 1:
		opp_slots = [
			{"pos": Vector3(0.0, y_felt, -0.535), "rot": 0.0},
		]
	elif opps.size() == 2:
		opp_slots = [
			{"pos": Vector3(-0.72, y_felt, -0.08), "rot": 0.0},
			{"pos": Vector3(0.72, y_felt, -0.08), "rot": 0.0},
		]
	else:
		opp_slots = [
			{"pos": Vector3(-0.72, y_felt, -0.08), "rot": 0.0},
			{"pos": Vector3(0.0, y_felt, -0.535), "rot": 0.0},
			{"pos": Vector3(0.72, y_felt, -0.08), "rot": 0.0},
		]

	for i: int in range(opps.size()):
		var p_idx: int = opps[i]
		var slot: Dictionary = opp_slots[min(i, opp_slots.size() - 1)]
		_station_nodes[p_idx] = Risk3DFactory.build_player_station(
			st_group,
			p_idx,
			slot["pos"],
			slot["rot"],
			false,
			_mats,
			FontHekayat,
			_king_mesh
		)

	Risk3DFactory.disable_shadows_recursive(st_group)

	var table: Node = get_tree().get_first_node_in_group("cafe_table")
	if is_instance_valid(table):
		if table.has_method("set_player_chair_count"):
			table.set_player_chair_count(total_players)
		elif table.has_method("set_player_seats_count"):
			table.set_player_seats_count(total_players)

func _rebuild_3d_attack_arc() -> void:
	if not is_instance_valid(_attack_arc_root):
		return
	for ch: Node in _attack_arc_root.get_children():
		ch.queue_free()

	var src_c: String = str(active_attack.get("source_continent", selected_source_continent))
	var tgt_c: String = str(active_attack.get("target_continent", selected_target_continent))
	if src_c == "" or tgt_c == "" or src_c == tgt_c:
		return
	if not Risk3DFactory.CONTINENT_META.has(src_c) or not Risk3DFactory.CONTINENT_META.has(tgt_c):
		return

	var p0: Vector3 = Risk3DFactory.CONTINENT_META[src_c]["pos"] + Vector3(0.0, 0.035, 0.0)
	var p2: Vector3 = Risk3DFactory.CONTINENT_META[tgt_c]["pos"] + Vector3(0.0, 0.035, 0.0)
	var p1: Vector3 = (p0 + p2) * 0.5 + Vector3(0.0, 0.12, 0.0)

	var seg_count: int = 12
	var prev_pt: Vector3 = p0
	for s: int in range(1, seg_count + 1):
		var t: float = float(s) / float(seg_count)
		var omt: float = 1.0 - t
		var pt: Vector3 = (omt * omt) * p0 + (2.0 * omt * t) * p1 + (t * t) * p2
		var seg_vec: Vector3 = pt - prev_pt
		var seg_len: float = seg_vec.length()
		if seg_len > 0.002:
			var seg_mi: MeshInstance3D = MeshInstance3D.new()
			var bm: BoxMesh = BoxMesh.new()
			bm.size = Vector3(0.012, 0.006, seg_len * 0.92)
			bm.material = _mats["glow_crimson"]
			seg_mi.mesh = bm
			var mid: Vector3 = (prev_pt + pt) * 0.5
			seg_mi.position = mid
			seg_mi.look_at_from_position(mid, pt, Vector3.UP)
			seg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_attack_arc_root.add_child(seg_mi)
		prev_pt = pt

	# Target Impact Beacon Ring above Target Continent
	var beacon_mi: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.004
	cyl.bottom_radius = 0.022
	cyl.height = 0.036
	cyl.radial_segments = 12
	cyl.material = _mats["glow_crimson"]
	beacon_mi.mesh = cyl
	beacon_mi.position = p2 + Vector3(0.0, 0.02, 0.0)
	beacon_mi.rotation_degrees.x = 180.0
	beacon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_attack_arc_root.add_child(beacon_mi)

# ==============================================================================
# 2. GAMER-FRIENDLY MINIMAL FLOATING HUD
# ==============================================================================

func _make_panel_style(
	bg: Color,
	border: Color,
	radius: int = 16,
	border_w: int = 2,
	pad_x: int = 12,
	pad_y: int = 8
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	if not _is_mobile_gpu:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.40)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 2)
	return sb

func _make_styled_button(
	text_str: String,
	bg_col: Color,
	border_col: Color,
	font_sz: int = 19,
	radius: int = 12,
	is_highlighted: bool = false
) -> Button:
	var btn: Button = Button.new()
	btn.text = text_str
	btn.flat = false
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if FontHekayat:
		btn.add_theme_font_override("font", FontHekayat)
	btn.add_theme_font_size_override("font_size", font_sz)

	var base_fg: Color = Color(1.0, 0.98, 0.92) if is_highlighted else Color(0.96, 0.92, 0.84)
	btn.add_theme_color_override("font_color", base_fg)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 0.96))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.94, 0.72))
	btn.add_theme_color_override("font_focus_color", base_fg)
	btn.add_theme_color_override("font_hover_pressed_color", Color(1.0, 0.96, 0.78))
	btn.add_theme_color_override("font_disabled_color", Color(0.70, 0.66, 0.60, 0.82))
	btn.add_theme_constant_override("outline_size", 2)
	btn.add_theme_color_override("font_outline_color", Color(0.05, 0.025, 0.01, 0.78))

	var bw: int = 2
	var normal_sb: StyleBoxFlat = _make_panel_style(bg_col, border_col, radius, bw, 10, 6)
	normal_sb.border_width_bottom = 3
	var hover_sb: StyleBoxFlat = _make_panel_style(bg_col.lightened(0.11), border_col.lightened(0.18), radius, bw, 10, 6)
	hover_sb.border_width_bottom = 3
	var pressed_sb: StyleBoxFlat = _make_panel_style(bg_col.darkened(0.12), border_col, radius, bw, 10, 7)
	pressed_sb.border_width_bottom = 2
	var disabled_sb: StyleBoxFlat = _make_panel_style(Color(0.14, 0.12, 0.10, 0.78), Color(0.38, 0.34, 0.30, 0.52), radius, 1, 10, 6)

	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", pressed_sb)
	btn.add_theme_stylebox_override("disabled", disabled_sb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return btn

func _attach_button_juice(btn: Button) -> void:
	if not is_instance_valid(btn):
		return
	btn.button_down.connect(func() -> void:
		if btn.disabled:
			return
		if btn.has_meta("risk_juice_tw"):
			var prev: Variant = btn.get_meta("risk_juice_tw")
			if prev is Tween and (prev as Tween).is_valid():
				(prev as Tween).kill()
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = btn.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", Vector2(0.965, 0.965), 0.06)
		btn.set_meta("risk_juice_tw", tw)
	)
	btn.button_up.connect(func() -> void:
		if not is_instance_valid(btn):
			return
		if btn.has_meta("risk_juice_tw"):
			var prev: Variant = btn.get_meta("risk_juice_tw")
			if prev is Tween and (prev as Tween).is_valid():
				(prev as Tween).kill()
		var tw: Tween = btn.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.14)
		btn.set_meta("risk_juice_tw", tw)
	)

func _make_button_icon_badge(icon_txt: String, accent_col: Color, is_highlighted: bool, size_px: int = 34) -> PanelContainer:
	var badge: PanelContainer = PanelContainer.new()
	badge.custom_minimum_size = Vector2(size_px, size_px)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	var tint: float = 0.34 if is_highlighted else 0.20
	sb.bg_color = Color(accent_col.r * tint, accent_col.g * tint, accent_col.b * tint, 0.96)
	sb.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.88)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(999)
	sb.shadow_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.40 if is_highlighted else 0.18)
	sb.shadow_size = 6 if not _is_mobile_gpu else 0
	badge.add_theme_stylebox_override("panel", sb)
	var l: Label = Label.new()
	l.text = icon_txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FontHekayat)
	l.add_theme_font_size_override("font_size", 17 if size_px <= 30 else 19)
	l.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(l)
	return badge

func _make_game_button(
	title_txt: String,
	bg_col: Color,
	border_col: Color,
	font_sz: int = 20,
	radius: int = 14,
	is_highlighted: bool = false,
	icon_txt: String = "",
	sub_txt: String = "",
	min_size: Vector2 = Vector2(0, 48),
	icon_first: bool = false
) -> Button:
	var btn: Button = Button.new()
	btn.text = ""
	btn.flat = false
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.custom_minimum_size = min_size

	var base_fg: Color = Color(1.0, 0.98, 0.92) if is_highlighted else Color(0.97, 0.93, 0.84)
	var normal_sb: StyleBoxFlat = _make_panel_style(bg_col, border_col, radius, 2, 10, 6)
	normal_sb.border_width_top = 2
	normal_sb.border_width_bottom = 5
	normal_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	normal_sb.shadow_size = 8 if not _is_mobile_gpu else 0
	normal_sb.shadow_offset = Vector2(0, 3)
	var hover_sb: StyleBoxFlat = _make_panel_style(bg_col.lightened(0.12), border_col.lightened(0.22), radius, 2, 10, 6)
	hover_sb.border_width_top = 2
	hover_sb.border_width_bottom = 5
	hover_sb.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.38)
	hover_sb.shadow_size = 12 if not _is_mobile_gpu else 0
	hover_sb.shadow_offset = Vector2(0, 3)
	var pressed_sb: StyleBoxFlat = _make_panel_style(bg_col.darkened(0.14), border_col, radius, 2, 10, 8)
	pressed_sb.border_width_top = 2
	pressed_sb.border_width_bottom = 2
	var disabled_sb: StyleBoxFlat = _make_panel_style(Color(0.14, 0.12, 0.10, 0.78), Color(0.38, 0.34, 0.30, 0.52), radius, 1, 10, 6)
	disabled_sb.border_width_bottom = 2
	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", pressed_sb)
	btn.add_theme_stylebox_override("disabled", disabled_sb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	# Glossy top sheen for a tactile game-button feel
	var sheen: TextureRect = TextureRect.new()
	sheen.set_anchors_preset(Control.PRESET_TOP_WIDE)
	sheen.offset_left = 3
	sheen.offset_right = -3
	sheen.offset_top = 2
	sheen.offset_bottom = 24
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sgrad: Gradient = Gradient.new()
	sgrad.set_color(0, Color(1, 1, 1, 0.17))
	sgrad.set_color(1, Color(1, 1, 1, 0.0))
	var stex: GradientTexture2D = GradientTexture2D.new()
	stex.gradient = sgrad
	stex.fill_from = Vector2(0, 0)
	stex.fill_to = Vector2(0, 1)
	stex.width = 8
	stex.height = 32
	sheen.texture = stex
	sheen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheen.stretch_mode = TextureRect.STRETCH_SCALE
	btn.add_child(sheen)

	var content: HBoxContainer = HBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 8
	content.offset_right = -8
	content.offset_top = 3
	content.offset_bottom = -4
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 6)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(content)

	var icon_node: Control = null
	if not icon_txt.is_empty():
		icon_node = _make_button_icon_badge(icon_txt, border_col, is_highlighted, 30 if sub_txt.is_empty() else 32)
		if icon_first:
			content.add_child(icon_node)

	var text_vb: VBoxContainer = VBoxContainer.new()
	text_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	text_vb.add_theme_constant_override("separation", -2)
	text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sub_txt.is_empty():
		text_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(text_vb)

	var t_lbl: Label = Label.new()
	t_lbl.text = title_txt
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t_lbl.clip_text = true
	t_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t_lbl.add_theme_font_override("font", FontHekayat)
	t_lbl.add_theme_font_size_override("font_size", font_sz)
	t_lbl.add_theme_color_override("font_color", base_fg)
	t_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.85))
	t_lbl.add_theme_constant_override("outline_size", 2)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_vb.add_child(t_lbl)

	if not sub_txt.is_empty():
		var s_lbl: Label = Label.new()
		s_lbl.text = sub_txt
		s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s_lbl.clip_text = true
		s_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		s_lbl.add_theme_font_override("font", FontHekayat)
		s_lbl.add_theme_font_size_override("font_size", 16)
		s_lbl.add_theme_color_override("font_color", Color(0.96, 0.90, 0.76, 0.88))
		s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_vb.add_child(s_lbl)

	if icon_node != null and not icon_first:
		content.add_child(icon_node)

	_attach_button_juice(btn)
	return btn

func _enforce_hud_geometry() -> void:
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size if get_viewport() else Vector2(720, 1280)
	var vp_w: float = maxf(320.0, vp_sz.x)
	var vp_h: float = maxf(560.0, vp_sz.y)
	if is_instance_valid(_hud_root):
		_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if is_instance_valid(_top_strip):
		var half_w: float = minf(240.0, (vp_w - 20.0) * 0.5)
		_top_strip.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_top_strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_top_strip.offset_left = -half_w
		_top_strip.offset_right = half_w
		_sync_top_strip_position()
	if is_instance_valid(_board_phase_ribbon):
		var rb_half: float = minf(300.0, (vp_w - 24.0) * 0.5)
		_board_phase_ribbon.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_board_phase_ribbon.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_board_phase_ribbon.offset_left = -rb_half
		_board_phase_ribbon.offset_right = rb_half
	if is_instance_valid(_command_dock_panel):
		var bottom_pad: float = float(HudTheme.get_safe_insets(get_viewport()).get("bottom", 14))
		_command_dock_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_command_dock_panel.offset_left = 10.0
		_command_dock_panel.offset_right = -10.0
		_command_dock_panel.offset_bottom = -bottom_pad
		_fit_command_dock_height()
	if is_instance_valid(_inspector_panel):
		_inspector_panel.custom_minimum_size = Vector2(minf(650.0, vp_w - 28.0), minf(700.0, vp_h - 220.0))
	if is_instance_valid(_log_panel):
		var log_w = minf(650.0, vp_w - 28.0)
		var top_y: float = 140.0
		if is_instance_valid(_top_strip):
			top_y = _top_strip.offset_bottom + 6.0
		var max_h: float = clampf(vp_h - top_y - 180.0, 280.0, 520.0)
		_log_panel.offset_left = -log_w * 0.5
		_log_panel.offset_right = log_w * 0.5
		_log_panel.offset_top = top_y
		_log_panel.offset_bottom = top_y + max_h

func _build_floating_ui() -> void:
	if is_instance_valid(_hud_layer):
		_hud_layer.queue_free()

	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 15
	_hud_layer.name = "RiskHUDLayer"
	add_child(_hud_layer)

	_hud_root = Control.new()
	_hud_root.name = "RiskHUDRoot"
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_hud_root)

	# --- 1. Slim Dynamic Top Tactical Bar (Symmetrically centered with GROW_DIRECTION_BOTH) ---
	_top_strip = PanelContainer.new()
	_top_strip.name = "TopStatusStrip"
	_top_strip.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_top_strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_top_strip.offset_left = -225
	_top_strip.offset_right = 225
	_top_strip.offset_top = 264
	_top_strip.offset_bottom = 304
	_top_strip.mouse_filter = Control.MOUSE_FILTER_PASS
	_top_strip.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.09, 0.06, 0.035, 0.92), Color(0.88, 0.70, 0.30, 0.82), 20, 1, 10, 3)
	)
	_hud_root.add_child(_top_strip)

	var top_hbox: HBoxContainer = HBoxContainer.new()
	top_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	top_hbox.add_theme_constant_override("separation", 7)
	_top_strip.add_child(top_hbox)

	var btn_log: Button = _make_styled_button("📜 گزارش", Color(0.20, 0.13, 0.07, 0.96), Color(0.80, 0.62, 0.28), 17, 12)
	btn_log.custom_minimum_size = Vector2(96, 36)
	btn_log.pressed.connect(_toggle_battle_log_panel)
	top_hbox.add_child(btn_log)

	var btn_inspect: Button = _make_styled_button("👥 بازیکنان", Color(0.20, 0.13, 0.07, 0.96), Color(0.80, 0.62, 0.28), 17, 12)
	btn_inspect.custom_minimum_size = Vector2(114, 36)
	btn_inspect.pressed.connect(func() -> void: _toggle_opponent_inspector(0))
	top_hbox.add_child(btn_inspect)

	_battle_view_toggle_btn = _make_styled_button("🗺️ نقشه", Color(0.34, 0.21, 0.08, 0.98), Color(0.98, 0.82, 0.34), 17, 12, true)
	_battle_view_toggle_btn.custom_minimum_size = Vector2(104, 36)
	_battle_view_toggle_btn.visible = false
	_battle_view_toggle_btn.pressed.connect(func() -> void:
		AudioManager.sfx_tap()
		_battle_view_enabled = not _battle_view_enabled
		_refresh_live_combat_clash_panel(game_state in ["AttackerArmy", "DefenderArmy", "Attack"] or _battle_hold_timer > 0.0)
	)
	top_hbox.add_child(_battle_view_toggle_btn)

	_top_decks_lbl = Label.new()
	_top_decks_lbl.text = "👑 ۰/۲   🗺️ ۴۲   ⚡ ۳۸"
	_top_decks_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_decks_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_top_decks_lbl.clip_text = true
	_top_decks_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_top_decks_lbl.add_theme_font_override("font", FontHekayat)
	ResponsiveUI.apply_scaled_font(_top_decks_lbl, 19, 17, 23)
	_top_decks_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.68))
	var decks_sb: StyleBoxFlat = StyleBoxFlat.new()
	decks_sb.bg_color = Color(0.05, 0.035, 0.02, 0.72)
	decks_sb.border_color = Color(0.88, 0.70, 0.30, 0.38)
	decks_sb.set_border_width_all(1)
	decks_sb.set_corner_radius_all(10)
	decks_sb.content_margin_left = 8
	decks_sb.content_margin_right = 8
	decks_sb.content_margin_top = 2
	decks_sb.content_margin_bottom = 2
	_top_decks_lbl.add_theme_stylebox_override("normal", decks_sb)
	top_hbox.add_child(_top_decks_lbl)

	# --- 1B. Board Phase Ribbon (Draw / Action phase guidance floating above the 3D board) ---
	_board_phase_ribbon = PanelContainer.new()
	_board_phase_ribbon.name = "BoardPhaseRibbon"
	_board_phase_ribbon.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_board_phase_ribbon.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_board_phase_ribbon.offset_left = -300
	_board_phase_ribbon.offset_right = 300
	_board_phase_ribbon.offset_top = 212
	_board_phase_ribbon.offset_bottom = 266
	_board_phase_ribbon.visible = false
	_board_phase_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_phase_ribbon.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.07, 0.05, 0.03, 0.92), Color(0.42, 0.90, 0.58, 0.88), 16, 2, 10, 5)
	)
	_hud_root.add_child(_board_phase_ribbon)

	var ribbon_hbox: HBoxContainer = HBoxContainer.new()
	ribbon_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	ribbon_hbox.add_theme_constant_override("separation", 8)
	ribbon_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_phase_ribbon.add_child(ribbon_hbox)

	var ribbon_icon_badge: PanelContainer = PanelContainer.new()
	ribbon_icon_badge.custom_minimum_size = Vector2(34, 34)
	ribbon_icon_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ribbon_icon_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rib_icon_sb: StyleBoxFlat = StyleBoxFlat.new()
	rib_icon_sb.bg_color = Color(0.10, 0.28, 0.16, 0.96)
	rib_icon_sb.border_color = Color(0.42, 0.90, 0.58, 0.88)
	rib_icon_sb.set_border_width_all(1)
	rib_icon_sb.set_corner_radius_all(999)
	ribbon_icon_badge.add_theme_stylebox_override("panel", rib_icon_sb)
	ribbon_hbox.add_child(ribbon_icon_badge)

	_board_phase_icon_lbl = Label.new()
	_board_phase_icon_lbl.text = "🎴"
	_board_phase_icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_board_phase_icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_board_phase_icon_lbl.add_theme_font_override("font", FontHekayat)
	_board_phase_icon_lbl.add_theme_font_size_override("font_size", 20)
	_board_phase_icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon_icon_badge.add_child(_board_phase_icon_lbl)

	var ribbon_text_vb: VBoxContainer = VBoxContainer.new()
	ribbon_text_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	ribbon_text_vb.add_theme_constant_override("separation", -2)
	ribbon_text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ribbon_text_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon_hbox.add_child(ribbon_text_vb)

	_board_phase_title_lbl = Label.new()
	_board_phase_title_lbl.text = "فاز ۱ — کشیدن کارت"
	_board_phase_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_board_phase_title_lbl.add_theme_font_override("font", FontHekayat)
	_board_phase_title_lbl.add_theme_font_size_override("font_size", 21)
	_board_phase_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.76))
	_board_phase_title_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.90))
	_board_phase_title_lbl.add_theme_constant_override("outline_size", 3)
	_board_phase_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon_text_vb.add_child(_board_phase_title_lbl)

	_board_phase_hint_lbl = Label.new()
	_board_phase_hint_lbl.text = ""
	_board_phase_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_board_phase_hint_lbl.clip_text = true
	_board_phase_hint_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_board_phase_hint_lbl.add_theme_font_override("font", FontHekayat)
	_board_phase_hint_lbl.add_theme_font_size_override("font_size", 17)
	_board_phase_hint_lbl.add_theme_color_override("font_color", Color(0.90, 0.86, 0.74, 0.92))
	_board_phase_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon_text_vb.add_child(_board_phase_hint_lbl)

	_board_phase_pips_hbox = HBoxContainer.new()
	_board_phase_pips_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_board_phase_pips_hbox.add_theme_constant_override("separation", 4)
	_board_phase_pips_hbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_board_phase_pips_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon_hbox.add_child(_board_phase_pips_hbox)

	# --- 2. Strictly Bounded Bottom-Anchored Command Dock (Panel + clip_contents NEVER overflows right!) ---
	var init_bottom_pad: float = float(HudTheme.get_safe_insets(get_viewport()).get("bottom", 14))
	_command_dock_panel = Panel.new()
	_command_dock_panel.name = "SleekCommandDock"
	_command_dock_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_command_dock_panel.offset_left = 10
	_command_dock_panel.offset_right = -10
	_command_dock_panel.offset_top = -init_bottom_pad - 158.0
	_command_dock_panel.offset_bottom = -init_bottom_pad
	_command_dock_panel.clip_contents = true
	_command_dock_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_command_dock_panel.visible = not GameManager.is_spectating
	_command_dock_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.075, 0.05, 0.032, 0.96), Color(0.90, 0.72, 0.30, 0.90), 22, 2, 0, 0)
	)
	_hud_root.add_child(_command_dock_panel)

	# Warm carved-walnut gradient backdrop + gilded top trim for a game-table command dock
	var dock_bg: TextureRect = TextureRect.new()
	dock_bg.name = "DockGradient"
	dock_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dock_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dgrad: Gradient = Gradient.new()
	dgrad.set_color(0, Color(0.17, 0.105, 0.058, 0.98))
	dgrad.set_color(1, Color(0.055, 0.038, 0.024, 0.98))
	dgrad.add_point(0.38, Color(0.10, 0.065, 0.038, 0.98))
	var dtex: GradientTexture2D = GradientTexture2D.new()
	dtex.gradient = dgrad
	dtex.fill_from = Vector2(0, 0)
	dtex.fill_to = Vector2(0, 1)
	dtex.width = 16
	dtex.height = 128
	dock_bg.texture = dtex
	dock_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dock_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_command_dock_panel.add_child(dock_bg)

	var dock_top_trim: ColorRect = ColorRect.new()
	dock_top_trim.name = "DockTopTrim"
	dock_top_trim.set_anchors_preset(Control.PRESET_TOP_WIDE)
	dock_top_trim.offset_left = 22
	dock_top_trim.offset_right = -22
	dock_top_trim.offset_top = 3
	dock_top_trim.offset_bottom = 5
	dock_top_trim.color = Color(0.98, 0.82, 0.36, 0.55)
	dock_top_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_command_dock_panel.add_child(dock_top_trim)

	_command_dock_margin = MarginContainer.new()
	_command_dock_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_command_dock_margin.add_theme_constant_override("margin_left", 8)
	_command_dock_margin.add_theme_constant_override("margin_right", 8)
	_command_dock_margin.add_theme_constant_override("margin_top", 6)
	_command_dock_margin.add_theme_constant_override("margin_bottom", 6)
	_command_dock_panel.add_child(_command_dock_margin)

	var dock_vbox: VBoxContainer = VBoxContainer.new()
	dock_vbox.add_theme_constant_override("separation", 4)
	_command_dock_margin.add_child(dock_vbox)

	# Row 1: Tactical Action Helper & Guidance Banner
	var header_strip: PanelContainer = PanelContainer.new()
	header_strip.name = "GuidanceBanner"
	var header_sb: StyleBoxFlat = _make_panel_style(Color(0.14, 0.095, 0.055, 0.97), Color(1.0, 0.86, 0.42, 0.90), 13, 2, 6, 3)
	header_sb.border_width_top = 2
	header_sb.border_width_bottom = 3
	header_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	header_sb.shadow_size = 6 if not _is_mobile_gpu else 0
	header_sb.shadow_offset = Vector2(0, 2)
	header_strip.add_theme_stylebox_override("panel", header_sb)
	dock_vbox.add_child(header_strip)

	var header_sheen: TextureRect = TextureRect.new()
	header_sheen.set_anchors_preset(Control.PRESET_TOP_WIDE)
	header_sheen.offset_left = 6
	header_sheen.offset_right = -6
	header_sheen.offset_top = 2
	header_sheen.offset_bottom = 20
	header_sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hgrad: Gradient = Gradient.new()
	hgrad.set_color(0, Color(1.0, 0.86, 0.48, 0.12))
	hgrad.set_color(1, Color(1.0, 0.86, 0.48, 0.0))
	var htex: GradientTexture2D = GradientTexture2D.new()
	htex.gradient = hgrad
	htex.fill_from = Vector2(0, 0)
	htex.fill_to = Vector2(0, 1)
	htex.width = 8
	htex.height = 32
	header_sheen.texture = htex
	header_sheen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	header_sheen.stretch_mode = TextureRect.STRETCH_SCALE
	header_strip.add_child(header_sheen)

	var header_vbox: VBoxContainer = VBoxContainer.new()
	header_vbox.add_theme_constant_override("separation", 1)
	header_strip.add_child(header_vbox)

	var top_status_row: HBoxContainer = HBoxContainer.new()
	top_status_row.add_theme_constant_override("separation", 6)
	top_status_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_vbox.add_child(top_status_row)

	_phase_stepper_hbox = HBoxContainer.new()
	_phase_stepper_hbox.add_theme_constant_override("separation", 3)
	top_status_row.add_child(_phase_stepper_hbox)

	_selection_info_lbl = Label.new()
	_selection_info_lbl.text = "برای شروع نوبت کارت بکشید"
	_selection_info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selection_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_selection_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_selection_info_lbl.add_theme_font_override("font", FontHekayat)
	_selection_info_lbl.add_theme_font_size_override("font_size", 21)
	_selection_info_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.72))
	_selection_info_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.95))
	_selection_info_lbl.add_theme_constant_override("outline_size", 3)
	header_vbox.add_child(_selection_info_lbl)

	_tactical_details_lbl = Label.new()
	_tactical_details_lbl.text = ""
	_tactical_details_lbl.visible = false
	_tactical_details_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tactical_details_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tactical_details_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tactical_details_lbl.add_theme_font_override("font", FontHekayat)
	ResponsiveUI.apply_scaled_font(_tactical_details_lbl, 18, 16, 21)
	_tactical_details_lbl.add_theme_color_override("font_color", Color(0.92, 0.89, 0.80))
	header_vbox.add_child(_tactical_details_lbl)

	# Row 1B: Compact Hand Tray Header (makes the card strip feel like a commander's hand tray)
	_hand_header_row = HBoxContainer.new()
	_hand_header_row.name = "HandTrayHeader"
	_hand_header_row.add_theme_constant_override("separation", 4)
	_hand_header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_vbox.add_child(_hand_header_row)

	_hand_title_lbl = Label.new()
	_hand_title_lbl.text = "🃏 کارت‌های شما"
	_hand_title_lbl.add_theme_font_override("font", FontHekayat)
	_hand_title_lbl.add_theme_font_size_override("font_size", 17)
	_hand_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52))
	_hand_title_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.90))
	_hand_title_lbl.add_theme_constant_override("outline_size", 2)
	_hand_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_header_row.add_child(_hand_title_lbl)

	_hand_count_lbl = Label.new()
	_hand_count_lbl.text = "۰"
	_hand_count_lbl.add_theme_font_override("font", FontHekayat)
	_hand_count_lbl.add_theme_font_size_override("font_size", 16)
	_hand_count_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82))
	var hc_sb: StyleBoxFlat = StyleBoxFlat.new()
	hc_sb.bg_color = Color(0.34, 0.22, 0.07, 0.96)
	hc_sb.border_color = Color(0.98, 0.82, 0.36, 0.85)
	hc_sb.set_border_width_all(1)
	hc_sb.set_corner_radius_all(8)
	hc_sb.content_margin_left = 6
	hc_sb.content_margin_right = 6
	hc_sb.content_margin_top = 0
	hc_sb.content_margin_bottom = 0
	_hand_count_lbl.add_theme_stylebox_override("normal", hc_sb)
	_hand_count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_header_row.add_child(_hand_count_lbl)

	var hand_spacer: Control = Control.new()
	hand_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_header_row.add_child(hand_spacer)

	_hand_hint_lbl = Label.new()
	_hand_hint_lbl.text = "برای بازی روی کارت بزنید"
	_hand_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hand_hint_lbl.add_theme_font_override("font", FontHekayat)
	_hand_hint_lbl.add_theme_font_size_override("font_size", 16)
	_hand_hint_lbl.add_theme_color_override("font_color", Color(0.86, 0.80, 0.66, 0.88))
	_hand_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_header_row.add_child(_hand_hint_lbl)

	# Row 2: Compact Collectible Card Hand Strip (readable in BOTH normal and combat phases!)
	_hand_scroll_wrap = ScrollContainer.new()
	_hand_scroll_wrap.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_hand_scroll_wrap.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_hand_scroll_wrap.custom_minimum_size = Vector2(0, 140)
	_hand_scroll_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
	dock_vbox.add_child(_hand_scroll_wrap)

	_hand_cards_hbox = HBoxContainer.new()
	_hand_cards_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_cards_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_hand_cards_hbox.add_theme_constant_override("separation", 8)
	_hand_cards_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_hand_scroll_wrap.add_child(_hand_cards_hbox)

	# Row 3 (Optional): Secondary Target / Defender / Reinforcement Stepper Row
	var sub_scroll: ScrollContainer = ScrollContainer.new()
	sub_scroll.name = "SubChoiceScroll"
	sub_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sub_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sub_scroll.custom_minimum_size = Vector2(0, 46)
	sub_scroll.visible = false
	dock_vbox.add_child(sub_scroll)

	_sub_choice_row = HBoxContainer.new()
	_sub_choice_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub_choice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_sub_choice_row.add_theme_constant_override("separation", 6)
	sub_scroll.add_child(_sub_choice_row)

	# Row 4: Non-Scrolling Full-Width Primary Action Controls Row (Always 100% visible!)
	_action_buttons_row = HBoxContainer.new()
	_action_buttons_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_buttons_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_action_buttons_row.add_theme_constant_override("separation", 6)
	dock_vbox.add_child(_action_buttons_row)

	# --- 2B. Live Attack vs Defense Clash Tray (Shows exact cards, army shields, Canon & dice live!) ---
	_combat_clash_panel = PanelContainer.new()
	_combat_clash_panel.name = "LiveCombatClashPanel"
	_combat_clash_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_combat_clash_panel.offset_left = 14
	_combat_clash_panel.offset_right = -14
	_combat_clash_panel.offset_top = 216
	_combat_clash_panel.offset_bottom = 326
	_combat_clash_panel.visible = false
	_combat_clash_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_clash_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.06, 0.04, 0.03, 0.94), Color(0.96, 0.78, 0.30, 0.95), 18, 2, 10, 8)
	)
	_hud_root.add_child(_combat_clash_panel)

	_combat_clash_hbox = HBoxContainer.new()
	_combat_clash_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_combat_clash_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_combat_clash_hbox.add_theme_constant_override("separation", 8)
	_combat_clash_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_clash_panel.add_child(_combat_clash_hbox)

	# --- 2C. Dedicated Second Board View: Battle Table Stage (Opponent Top Bay / Open 3D Dice Pit / My Bottom Bay) ---
	_build_battle_table_stage()

	# --- 3. Floating Combat Outcome Toast (Auto-positioned below TopStrip, Auto-Hides) ---
	_combat_banner_panel = PanelContainer.new()
	_combat_banner_panel.name = "CombatOutcomeToast"
	_combat_banner_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_combat_banner_panel.offset_left = 22
	_combat_banner_panel.offset_right = -22
	_combat_banner_panel.offset_top = 312
	_combat_banner_panel.offset_bottom = 396
	_combat_banner_panel.visible = false
	_combat_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_banner_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.14, 0.05, 0.05, 0.96), Color(0.98, 0.78, 0.28, 0.96), 16, 2, 14, 8)
	)
	_hud_root.add_child(_combat_banner_panel)

	_combat_banner_lbl = Label.new()
	_combat_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combat_banner_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_combat_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_combat_banner_lbl.add_theme_font_override("font", FontHekayat)
	_combat_banner_lbl.add_theme_font_size_override("font_size", 21)
	_combat_banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
	_combat_banner_panel.add_child(_combat_banner_lbl)

	# --- 4. Modal Overlays with Dimmed Backdrops: Player Cards Inspector & Battle Log ---
	_build_inspector_and_log_modals()

func _build_inspector_and_log_modals() -> void:
	# Inspector Modal with Dimmed Backdrop & Tap-Outside-to-Close
	_inspector_backdrop = ColorRect.new()
	_inspector_backdrop.name = "InspectorBackdrop"
	_inspector_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_inspector_backdrop.color = Color(0.02, 0.02, 0.03, 0.78)
	_inspector_backdrop.visible = false
	_inspector_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_inspector_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			AudioManager.sfx_tap()
			_inspector_backdrop.visible = false
	)
	_hud_root.add_child(_inspector_backdrop)

	var ins_center: CenterContainer = CenterContainer.new()
	ins_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	ins_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspector_backdrop.add_child(ins_center)

	_inspector_panel = PanelContainer.new()
	_inspector_panel.name = "OpponentInspectorOverlay"
	_inspector_panel.custom_minimum_size = Vector2(656, 720)
	_inspector_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_inspector_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.08, 0.055, 0.038, 0.98), Color(0.92, 0.74, 0.30, 0.96), 20, 2, 14, 12)
	)
	ins_center.add_child(_inspector_panel)

	var ins_vbox: VBoxContainer = VBoxContainer.new()
	ins_vbox.add_theme_constant_override("separation", 8)
	_inspector_panel.add_child(ins_vbox)

	var ins_top: HBoxContainer = HBoxContainer.new()
	ins_vbox.add_child(ins_top)

	var btn_close_ins: Button = _make_styled_button("✖ بستن", Color(0.38, 0.12, 0.12), Color(0.90, 0.44, 0.38), 17, 10)
	btn_close_ins.custom_minimum_size = Vector2(92, 38)
	btn_close_ins.pressed.connect(func() -> void: _inspector_backdrop.visible = false)
	ins_top.add_child(btn_close_ins)

	_inspector_title_lbl = Label.new()
	_inspector_title_lbl.text = "👁️ وضعیت کارت‌ها و دارایی‌های بازیکنان"
	_inspector_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_inspector_title_lbl.add_theme_font_override("font", FontHekayat)
	_inspector_title_lbl.add_theme_font_size_override("font_size", 21)
	_inspector_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.88, 0.56))
	ins_top.add_child(_inspector_title_lbl)

	var filter_scroll: ScrollContainer = ScrollContainer.new()
	filter_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	filter_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	filter_scroll.custom_minimum_size = Vector2(0, 44)
	ins_vbox.add_child(filter_scroll)

	_opponent_quick_row = HBoxContainer.new()
	_opponent_quick_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opponent_quick_row.alignment = BoxContainer.ALIGNMENT_END
	_opponent_quick_row.add_theme_constant_override("separation", 8)
	filter_scroll.add_child(_opponent_quick_row)

	var ins_scroll: ScrollContainer = ScrollContainer.new()
	ins_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ins_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ins_vbox.add_child(ins_scroll)

	_inspector_cards_vbox = VBoxContainer.new()
	_inspector_cards_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_cards_vbox.add_theme_constant_override("separation", 10)
	ins_scroll.add_child(_inspector_cards_vbox)

	# Battle Log Modal with Dimmed Backdrop & Tap-Outside-to-Close
	_log_backdrop = ColorRect.new()
	_log_backdrop.name = "BattleLogBackdrop"
	_log_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_log_backdrop.color = Color(0.02, 0.02, 0.03, 0.78)
	_log_backdrop.visible = false
	_log_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_log_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			AudioManager.sfx_tap()
			_log_backdrop.visible = false
	)
	_hud_root.add_child(_log_backdrop)

	_log_panel = PanelContainer.new()
	_log_panel.name = "BattleLogOverlay"
	_log_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_log_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_log_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_log_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.08, 0.055, 0.038, 0.98), Color(0.90, 0.72, 0.28, 0.96), 18, 2, 14, 12)
	)
	_log_backdrop.add_child(_log_panel)

	var log_outer: VBoxContainer = VBoxContainer.new()
	log_outer.add_theme_constant_override("separation", 8)
	_log_panel.add_child(log_outer)

	var log_top: HBoxContainer = HBoxContainer.new()
	log_outer.add_child(log_top)

	var btn_close_log: Button = _make_styled_button("✖ بستن", Color(0.38, 0.12, 0.12), Color(0.90, 0.44, 0.38), 17, 10)
	btn_close_log.custom_minimum_size = Vector2(92, 38)
	btn_close_log.pressed.connect(func() -> void: _log_backdrop.visible = false)
	log_top.add_child(btn_close_log)

	var log_title: Label = Label.new()
	log_title.text = "📜 گزارش وقایع نبرد"
	log_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	log_title.add_theme_font_override("font", FontHekayat)
	log_title.add_theme_font_size_override("font_size", 21)
	log_title.add_theme_color_override("font_color", Color(0.98, 0.88, 0.56))
	log_top.add_child(log_title)

	var log_scroll: ScrollContainer = ScrollContainer.new()
	log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_outer.add_child(log_scroll)

	_log_vbox = VBoxContainer.new()
	_log_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_vbox.add_theme_constant_override("separation", 8)
	log_scroll.add_child(_log_vbox)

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

func _update_hud_visibility() -> void:
	if not is_instance_valid(_hud_root):
		return
	var lobby_open: bool = false
	var base_hud: Node = _resolve_cached_hud()
	if is_instance_valid(base_hud):
		if _hud_root.get_parent() != base_hud:
			if _hud_root.get_parent():
				_hud_root.get_parent().remove_child(_hud_root)
			base_hud.add_child(_hud_root)
			if is_instance_valid(_cached_start_ov):
				base_hud.move_child(_hud_root, _cached_start_ov.get_index())
			if is_instance_valid(_hud_layer):
				_hud_layer.queue_free()
				_hud_layer = null
			_enforce_hud_geometry()
		if is_instance_valid(_cached_start_ov) and _cached_start_ov.visible:
			lobby_open = true
		if is_instance_valid(_cached_result_dlg) and _cached_result_dlg.visible:
			lobby_open = true
	var should_show: bool = (GameManager.is_game_active or _match_started) and not lobby_open
	if _hud_root.visible != should_show:
		_hud_root.visible = should_show
		if should_show:
			_enforce_hud_geometry()

func _is_hud_overlay_blocking() -> bool:
	if not is_instance_valid(_hud_root) or not _hud_root.visible:
		return true
	if is_instance_valid(_inspector_backdrop) and _inspector_backdrop.visible:
		return true
	if is_instance_valid(_log_backdrop) and _log_backdrop.visible:
		return true
	return false

const RISK_CARD_SHORT_FA: Dictionary = {
	"Army": "ارتش",
	"Backup": "پشتیبانی",
	"Expand": "پیشروی",
	"Bomb": "بمباران",
	"Destroy": "تخریب",
	"Spy": "جاسوس",
	"Canon": "توپخانه",
	"Cancel": "لغو تهاجم",
	"NorthAmerica": "آمریکا شمالی",
	"SouthAmerica": "آمریکا جنوبی",
}

func _build_hand_card_widget(
	entry: Dictionary,
	card_idx: int,
	is_selected: bool,
	compact_combat: bool = false,
	is_playable_now: bool = true
) -> Control:
	var kind: String = str(entry.get("kind", "continent"))
	var cid: String = str(entry.get("id", ""))
	var count: int = _to_int(entry.get("count", 1), 1)

	var card_w: float = 94.0 if compact_combat else 100.0
	var card_h: float = 128.0 if compact_combat else 134.0
	var panel_w: float = 90.0 if compact_combat else 96.0
	var panel_h: float = 122.0 if compact_combat else 128.0

	var wrapper: Control = Control.new()
	wrapper.custom_minimum_size = Vector2(card_w, card_h)
	wrapper.mouse_filter = Control.MOUSE_FILTER_PASS

	var card_panel: PanelContainer = PanelContainer.new()
	card_panel.custom_minimum_size = Vector2(panel_w, panel_h)
	card_panel.position = Vector2(2, 0 if (is_selected or (compact_combat and is_playable_now)) else 5)
	card_panel.mouse_filter = Control.MOUSE_FILTER_PASS

	var accent_col: Color = Color(0.24, 0.56, 0.36)
	var title_txt: String = cid
	var sub_txt: String = ""
	var icon_txt: String = "🗺️"

	if kind == "continent":
		accent_col = RiskMaterials.CONTINENT_COLORS.get(cid, Color(0.24, 0.56, 0.36))
		title_txt = String(RISK_CARD_SHORT_FA.get(cid, _continent_fa(cid)))
		var dom_req: int = int(Risk3DFactory.CONTINENT_META.get(cid, {}).get("domination", 4))
		var has_dom: bool = my_tokens.has(cid)
		icon_txt = "👑" if has_dom else "قاره"
		if _is_my_turn() and game_state == "SelectAction" and cid == selected_source_continent:
			sub_txt = "🚩 مبدا"
		elif has_dom:
			sub_txt = "👑 سلطه"
		else:
			sub_txt = "%s/%s 👑" % [Risk3DFactory.fa_digits(count), Risk3DFactory.fa_digits(dom_req)]
	else:
		var sm: Dictionary = Risk3DFactory.STRATEGY_META.get(cid, {})
		accent_col = sm.get("color", Color(0.76, 0.24, 0.24))
		title_txt = String(RISK_CARD_SHORT_FA.get(cid, str(sm.get("fa", cid))))
		var timing_badge: String = str(sm.get("timing_fa", "فاز عملیات"))
		icon_txt = timing_badge
		if not is_playable_now:
			sub_txt = "🔒 " + timing_badge
		elif compact_combat:
			sub_txt = "✓ قابل بازی"
		else:
			sub_txt = str(sm.get("short", timing_badge))

	var highlight_combat: bool = (compact_combat and is_playable_now)
	var card_bg: Color = Color(0.18, 0.13, 0.08, 0.99) if (is_selected or highlight_combat) else Color(0.11, 0.085, 0.06, 0.98)
	var border_col: Color = Color(1.0, 0.88, 0.32) if (is_selected or highlight_combat) else Color(0.92, 0.75, 0.36, 0.92)
	var border_w: int = 3 if (is_selected or highlight_combat) else 2

	var card_sb := _make_panel_style(card_bg, border_col, 12, border_w, 0, 0)
	card_sb.border_width_bottom = 5
	card_panel.add_theme_stylebox_override("panel", card_sb)
	card_panel.clip_contents = true
	if not is_playable_now:
		card_panel.modulate = Color(0.78, 0.78, 0.82, 0.52 if compact_combat else 0.62)
	wrapper.add_child(card_panel)

	var card_layers: Control = Control.new()
	card_layers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_panel.add_child(card_layers)

	# Upper clean un-dimmed painting window (real collector playing card!)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 3
	vbox.offset_right = -3
	vbox.offset_top = 3
	vbox.offset_bottom = -5
	vbox.add_theme_constant_override("separation", 2)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_layers.add_child(vbox)

	var art_window := PanelContainer.new()
	art_window.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_window.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_window.clip_contents = true
	art_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var aw_sb := StyleBoxFlat.new()
	aw_sb.bg_color = accent_col.darkened(0.45)
	aw_sb.border_color = accent_col.lightened(0.28)
	aw_sb.set_border_width_all(1)
	aw_sb.set_corner_radius_all(8)
	art_window.add_theme_stylebox_override("panel", aw_sb)
	vbox.add_child(art_window)

	var art_window_layers := Control.new()
	art_window_layers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_window_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_window.add_child(art_window_layers)

	var art_path: String = ""
	if kind == "strategy":
		art_path = "res://assets/images/cards/risk_%s.png" % cid.to_lower()
	elif kind == "continent":
		art_path = "res://assets/images/cards/risk_continent_%s.png" % cid.to_lower()
	if not art_path.is_empty() and ResourceLoader.exists(art_path):
		var art_tex := load(art_path) as Texture2D
		if art_tex != null:
			var art_bg := TextureRect.new()
			art_bg.texture = art_tex
			art_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			art_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			art_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			art_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			art_window_layers.add_child(art_bg)

	# Floating corner count badge (wax-seal pill) + tiny type tag
	var top_overlay := HBoxContainer.new()
	top_overlay.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_overlay.offset_left = 3
	top_overlay.offset_right = -3
	top_overlay.offset_top = 3
	top_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_window_layers.add_child(top_overlay)

	var count_pill := PanelContainer.new()
	count_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cp_sb := StyleBoxFlat.new()
	cp_sb.bg_color = accent_col.darkened(0.18)
	cp_sb.border_color = Color(1.0, 0.88, 0.42, 0.95)
	cp_sb.set_border_width_all(1)
	cp_sb.set_corner_radius_all(8)
	cp_sb.content_margin_left = 5
	cp_sb.content_margin_right = 5
	cp_sb.content_margin_top = 0
	cp_sb.content_margin_bottom = 0
	count_pill.add_theme_stylebox_override("panel", cp_sb)
	top_overlay.add_child(count_pill)

	var badge_lbl: Label = Label.new()
	badge_lbl.text = "×" + Risk3DFactory.fa_digits(count)
	badge_lbl.add_theme_font_override("font", FontHekayat)
	badge_lbl.add_theme_font_size_override("font_size", 16 if compact_combat else 18)
	badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.48) if count > 1 else Color(1.0, 0.98, 0.92))
	badge_lbl.add_theme_constant_override("outline_size", 2)
	badge_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.025, 0.01, 0.90))
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count_pill.add_child(badge_lbl)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_overlay.add_child(sp)

	if not compact_combat:
		var cat_pill := PanelContainer.new()
		cat_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cat_sb := StyleBoxFlat.new()
		cat_sb.bg_color = Color(0.06, 0.04, 0.03, 0.72)
		cat_sb.set_corner_radius_all(6)
		cat_sb.content_margin_left = 4
		cat_sb.content_margin_right = 4
		cat_pill.add_theme_stylebox_override("panel", cat_sb)
		top_overlay.add_child(cat_pill)
		var ic_lbl: Label = Label.new()
		ic_lbl.text = "قاره" if kind == "continent" else icon_txt
		ic_lbl.add_theme_font_override("font", FontHekayat)
		ic_lbl.add_theme_font_size_override("font_size", 15)
		ic_lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.78))
		ic_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cat_pill.add_child(ic_lbl)

	# Signature CafeFekr main-menu style bottom espresso-and-gold plaque (e.g. آسیا, جاسوس)
	var name_plate := PanelContainer.new()
	name_plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var np_sb := StyleBoxFlat.new()
	np_sb.bg_color = Color(0.09, 0.048, 0.022, 0.94)
	np_sb.border_color = Color(0.96, 0.80, 0.32, 0.96) if (is_selected or highlight_combat) else Color(0.92, 0.74, 0.30, 0.90)
	np_sb.set_border_width_all(2)
	np_sb.set_corner_radius_all(9)
	np_sb.content_margin_left = 4
	np_sb.content_margin_right = 4
	np_sb.content_margin_top = 2
	np_sb.content_margin_bottom = 3
	name_plate.add_theme_stylebox_override("panel", np_sb)
	vbox.add_child(name_plate)

	var np_vb := VBoxContainer.new()
	np_vb.add_theme_constant_override("separation", -3)
	np_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_plate.add_child(np_vb)

	var title_lbl: Label = Label.new()
	title_lbl.text = title_txt
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.clip_text = true
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.add_theme_font_override("font", FontHekayat)
	ResponsiveUI.apply_scaled_font(title_lbl, 18 if compact_combat else 20, 16, 22)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.48) if (is_selected or highlight_combat) else Color(1.0, 0.96, 0.84))
	title_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.96))
	title_lbl.add_theme_constant_override("outline_size", 3)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	np_vb.add_child(title_lbl)

	var sub_lbl: Label = Label.new()
	sub_lbl.text = sub_txt
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.clip_text = true
	sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_lbl.add_theme_font_override("font", FontHekayat)
	ResponsiveUI.apply_scaled_font(sub_lbl, 15 if compact_combat else 16, 14, 18)
	sub_lbl.add_theme_color_override("font_color", Color(0.55, 0.98, 0.68) if highlight_combat else (Color(1.0, 0.90, 0.42) if is_selected else Color(0.92, 0.82, 0.62)))
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	np_vb.add_child(sub_lbl)

	# Delicate inner antique-gold foil hairline border
	var inner_rim := Panel.new()
	inner_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner_rim.offset_left = 2
	inner_rim.offset_right = -2
	inner_rim.offset_top = 2
	inner_rim.offset_bottom = -4
	inner_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ir_sb := StyleBoxFlat.new()
	ir_sb.bg_color = Color(0, 0, 0, 0)
	ir_sb.border_color = Color(1.0, 0.88, 0.48, 0.30)
	ir_sb.set_border_width_all(1)
	ir_sb.set_corner_radius_all(10)
	inner_rim.add_theme_stylebox_override("panel", ir_sb)
	card_layers.add_child(inner_rim)

	var hit_btn: Button = Button.new()
	hit_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit_btn.flat = true
	hit_btn.focus_mode = Control.FOCUS_NONE
	hit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_sb: StyleBoxEmpty = StyleBoxEmpty.new()
	hit_btn.add_theme_stylebox_override("normal", empty_sb)
	hit_btn.add_theme_stylebox_override("hover", empty_sb)
	hit_btn.add_theme_stylebox_override("pressed", empty_sb)
	hit_btn.add_theme_stylebox_override("focus", empty_sb)
	hit_btn.add_theme_stylebox_override("disabled", empty_sb)
	var idx_copy: int = card_idx
	var zoom_title: String = title_txt
	var zoom_sub: String = sub_txt
	var zoom_col: Color = accent_col
	var zoom_art_path: String = art_path
	var lp_state := {"fired": false, "timer": null}
	hit_btn.button_down.connect(func() -> void:
		lp_state["fired"] = false
		var t: SceneTreeTimer = get_tree().create_timer(0.42)
		lp_state["timer"] = t
		t.timeout.connect(func() -> void:
			if is_instance_valid(hit_btn) and hit_btn.is_pressed():
				lp_state["fired"] = true
				var ztex: Texture2D = load(zoom_art_path) as Texture2D if (not zoom_art_path.is_empty() and ResourceLoader.exists(zoom_art_path)) else null
				CardTabletopFX.show_zoom_preview(_hud_root, zoom_title, zoom_sub, ztex, zoom_col)
		)
	)
	hit_btn.pressed.connect(func() -> void:
		if bool(lp_state["fired"]):
			lp_state["fired"] = false
			return
		CardTabletopFX.sfx("card_snap")
		CardTabletopFX.haptic(16)
		CardTabletopFX.pop_bounce(card_panel, 0.94, 0.14)
		_on_hand_card_selected(idx_copy)
	)
	wrapper.add_child(hit_btn)

	return wrapper

# ==============================================================================
# 3. BASE_GAME_BOARD HOOKS & NETWORK SYNCHRONIZATION
# ==============================================================================

func setup_board(game_data: Dictionary) -> void:
	if game_data.has("gamers") and typeof(game_data["gamers"]) == TYPE_ARRAY:
		GameManager.set_match_gamers(game_data["gamers"] as Array)
	_detect_players_and_local_id()
	_ensure_player_stations_orientation()
	var inner_data: Variant = game_data.get("game_data", game_data)
	if typeof(inner_data) == TYPE_DICTIONARY:
		_sync_full_game_data(inner_data as Dictionary)
	_ensure_player_stations_orientation()
	_update_hud_visibility()
	_refresh_all_3d_and_hud()

func on_player_surrendered(gamer_id: int) -> void:
	if players_state.has(gamer_id):
		players_state[gamer_id] = {"continents": {}, "strategies_count": 0, "tokens": []}
	_refresh_all_3d_and_hud()

func on_start_game() -> void:
	_match_started = true
	CardTabletopFX.sfx("card_shuffle")
	if game_state == "StartGame":
		game_state = "Draw"
	_update_hud_visibility()
	_refresh_all_3d_and_hud()

func on_turn_changed(turn: int, is_me: bool) -> void:
	_active_turn = turn
	is_my_turn = is_me
	if GameManager.is_game_active and turn > 0:
		_match_started = true
	_update_hud_visibility()
	_refresh_all_3d_and_hud()

func on_reconnect_data(payload: Dictionary) -> void:
	_match_started = true
	_event_queue.clear()
	_event_pace_timer = 0.0
	_detect_players_and_local_id()
	var g_data: Variant = payload.get("game_data", payload)
	if typeof(g_data) == TYPE_DICTIONARY:
		_sync_full_game_data(g_data as Dictionary)
	var u_data: Variant = payload.get("user_data", {})
	if typeof(u_data) == TYPE_DICTIONARY and not (u_data as Dictionary).is_empty():
		_sync_private_user_data(u_data as Dictionary)
	_update_hud_visibility()
	_refresh_all_3d_and_hud()

func on_roll_result(payload: Dictionary) -> void:
	_enqueue_risk_event(Commands.Attack, payload)

func _on_risk_event_received(cmd_id: String, payload: Dictionary) -> void:
	if GameManager.my_player_index > 0:
		my_player_index = GameManager.my_player_index
		_ensure_player_stations_orientation()
	if cmd_id != Commands.User_Data and cmd_id != Commands.Game_Data:
		_match_started = true
	_enqueue_risk_event(cmd_id, payload)

func _enqueue_risk_event(cmd_id: String, payload: Dictionary) -> void:
	var copy_payload: Dictionary = payload.duplicate(true)
	if _event_queue.is_empty() and _event_pace_timer <= 0.0:
		_event_pace_timer = _process_risk_event_now(cmd_id, copy_payload)
	else:
		_event_queue.append({"cmd": cmd_id, "payload": copy_payload})

func _process_risk_event_now(cmd_id: String, payload: Dictionary) -> float:
	match cmd_id:
		Commands.User_Data:
			_sync_private_user_data(payload)
			_refresh_all_3d_and_hud()
			return 0.0

		Commands.Draw_Card:
			_active_turn = _to_int(payload.get("turn", _active_turn))
			game_state = str(payload.get("game_state", "Draw"))
			if payload.has("continents"):
				continent_deck_count = _to_int(payload.get("continents", continent_deck_count))
			if payload.has("strategies"):
				strategy_deck_count = _to_int(payload.get("strategies", strategy_deck_count))
			expand_ignore_adjacency = false
			_attacked_this_turn = false
			_pending_attacker_canon_bonus = 0
			active_attack.clear()
			selected_source_continent = ""
			selected_target_continent = ""
			selected_hand_card_idx = -1
			selected_strategy_name = ""
			_first_3d_deck_picked = ""
			_restart_hud_turn_timer()
			if _active_turn == my_player_index:
				AudioManager.sfx_bell()
				_show_combat_toast("🎴 نوبت شماست! ۲ کارت از دسته‌ها بکشید", 3.0)
			else:
				_show_combat_toast("🔄 نوبت %s آغاز شد" % _get_player_name(_active_turn), 2.4)
			_append_battle_log("🔄 آغاز نوبت %s (فاز کشیدن کارت)" % _get_player_name(_active_turn))
			_update_hud_visibility()
			_refresh_all_3d_and_hud()
			return 1.20

		Commands.Draw_Result:
			var gid: int = _to_int(payload.get("gamer_id", _active_turn))
			var dtype: int = _to_int(payload.get("draw_type", 1))
			# Snapshot previous continents so we can infer drawn public continents even on older payloads
			var prev_conts: Dictionary = (players_state.get(gid, {}).get("continents", {}) as Dictionary).duplicate(true)
			if payload.has("players_data") and typeof(payload["players_data"]) == TYPE_ARRAY:
				_parse_players_data_array(payload["players_data"] as Array)
			elif payload.has("new_data") and typeof(payload["new_data"]) == TYPE_DICTIONARY:
				_apply_single_player_public_data(gid, payload["new_data"] as Dictionary)
			if payload.has("tokens") and typeof(payload["tokens"]) == TYPE_ARRAY:
				_parse_board_tokens(payload["tokens"] as Array)
			if payload.has("continents"):
				continent_deck_count = _to_int(payload.get("continents", continent_deck_count))
			elif dtype == 1:
				continent_deck_count = max(0, continent_deck_count - 2)
			elif dtype == 3:
				continent_deck_count = max(0, continent_deck_count - 1)
			if payload.has("strategies"):
				strategy_deck_count = _to_int(payload.get("strategies", strategy_deck_count))
			elif dtype == 2:
				strategy_deck_count = max(0, strategy_deck_count - 2)
			elif dtype in [3, 4]:
				strategy_deck_count = max(0, strategy_deck_count - 1)
			game_state = str(payload.get("game_state", "SelectAction"))
			AudioManager.sfx_add_piece()
			_animate_deck_draw_pulse(dtype)
			_restart_hud_turn_timer()
			var draw_desc: String = "۲ کارت قاره" if dtype == 1 else ("۲ کارت استراتژی" if dtype == 2 else "۱ قاره و ۱ استراتژی")
			if gid != my_player_index:
				var pub_conts: Array = []
				if payload.has("drawn_continents") and typeof(payload["drawn_continents"]) == TYPE_ARRAY:
					pub_conts = (payload["drawn_continents"] as Array).duplicate()
				else:
					var new_conts: Dictionary = players_state.get(gid, {}).get("continents", {}) as Dictionary
					for ck: Variant in new_conts.keys():
						var diff_c: int = _to_int(new_conts[ck]) - _to_int(prev_conts.get(ck, 0))
						for _di: int in range(maxi(0, diff_c)):
							pub_conts.append(str(ck))
				_animate_opponent_draw_cards(gid, dtype, pub_conts)
				_show_combat_toast("🃏 %s %s کشید" % [_get_player_name(gid), draw_desc], 3.0)
			_append_battle_log("🃏 %s (%s) از دسته کارت کشید." % [_get_player_name(gid), draw_desc])
			_refresh_all_3d_and_hud()
			_announce_token_events_and_victory(payload)
			return 2.45 if gid != my_player_index else 0.55

		Commands.Draw_Result_Private:
			var dtype_priv: int = _to_int(payload.get("draw_type", 3))
			var drawn_priv: Array = []
			if payload.has("data") and typeof(payload["data"]) == TYPE_ARRAY:
				drawn_priv = (payload["data"] as Array).duplicate()
			if payload.has("new_user_data") and typeof(payload["new_user_data"]) == TYPE_DICTIONARY:
				_sync_private_user_data(payload["new_user_data"] as Dictionary)
			if payload.has("continents"):
				continent_deck_count = _to_int(payload.get("continents", continent_deck_count))
			if payload.has("strategies"):
				strategy_deck_count = _to_int(payload.get("strategies", strategy_deck_count))
			_refresh_all_3d_and_hud()
			if not drawn_priv.is_empty():
				_animate_local_draw_reveal(drawn_priv, dtype_priv)
				return 3.25
			return 0.0

		Commands.Declare_Attack:
			var atk_id: int = _to_int(payload.get("gamer_id", _active_turn))
			var def_id: int = _to_int(payload.get("target_index", 0))
			var src_c: String = str(payload.get("source_continent", ""))
			var tgt_c: String = str(payload.get("target_continent", ""))
			if payload.has("continents"):
				continent_deck_count = _to_int(payload.get("continents", continent_deck_count))
			if payload.has("strategies"):
				strategy_deck_count = _to_int(payload.get("strategies", strategy_deck_count))
			_attacked_this_turn = true
			_battle_view_enabled = true
			_battle_hold_timer = 0.0
			_battle_last_atk_dice.clear()
			_battle_last_def_dice.clear()
			_battle_last_snapshot.clear()
			_battle_last_canceled = false
			_prev_my_queue_count = -1
			_prev_opp_queue_count = -1
			game_state = str(payload.get("game_state", "AttackerArmy"))
			if payload.has("active_attack") and typeof(payload["active_attack"]) == TYPE_DICTIONARY:
				active_attack = (payload["active_attack"] as Dictionary).duplicate(true)
			else:
				active_attack = {
					"attacker_id": atk_id,
					"defender_id": def_id,
					"source_continent": src_c,
					"target_continent": tgt_c,
					"attacker_army": 0,
					"defender_army": 0,
					"attacker_canon_bonus": _to_int(payload.get("attacker_canon_bonus", _pending_attacker_canon_bonus)),
					"defender_canon_bonus": 0,
					"battle_started": false,
				}
			_pending_attacker_canon_bonus = 0
			selected_army_commit = 0
			_restart_hud_turn_timer()
			_show_combat_toast("⚔️ اعلان حمله: %s از «%s» به «%s» (%s) یورش برد!" % [
				_get_player_name(atk_id),
				_continent_fa(src_c),
				_continent_fa(tgt_c),
				_get_player_name(def_id)
			], 3.8)
			_append_battle_log("⚔️ %s از %s به %s (%s) حمله کرد." % [
				_get_player_name(atk_id), _continent_fa(src_c), _continent_fa(tgt_c), _get_player_name(def_id)
			])
			_refresh_all_3d_and_hud()
			return 1.85

		Commands.AttackerArmy:
			var atk_id: int = _to_int(payload.get("gamer_id", active_attack.get("attacker_id", _active_turn)))
			var def_id: int = _to_int(payload.get("target_index", active_attack.get("defender_id", 0)))
			var committed: int = _to_int(payload.get("count", 0))
			if payload.has("players_data") and typeof(payload["players_data"]) == TYPE_ARRAY:
				_parse_players_data_array(payload["players_data"] as Array)
			if payload.has("continents"):
				continent_deck_count = _to_int(payload.get("continents", continent_deck_count))
			if payload.has("strategies"):
				strategy_deck_count = _to_int(payload.get("strategies", strategy_deck_count))
			if payload.has("active_attack") and typeof(payload["active_attack"]) == TYPE_DICTIONARY:
				active_attack = (payload["active_attack"] as Dictionary).duplicate(true)
			else:
				active_attack["attacker_id"] = atk_id
				active_attack["defender_id"] = def_id
				active_attack["attacker_army"] = committed
			game_state = str(payload.get("game_state", "DefenderArmy"))
			selected_army_commit = 0
			_restart_hud_turn_timer()
			if def_id == my_player_index:
				AudioManager.sfx_bell()
			var army_msg: String = ("🗡️ مهاجم +%s ارتش کمکی وارد کرد" % Risk3DFactory.fa_digits(committed)) if committed > 0 else "🗡️ مهاجم بدون ارتش کمکی حمله را آماده کرد"
			_show_combat_toast("%s — نوبت دفاع %s!" % [army_msg, _get_player_name(def_id)], 3.8)
			if committed > 0:
				_animate_tactic_card_play(atk_id, "Army", "مهاجم +%s ارتش کمکی!" % Risk3DFactory.fa_digits(committed))
			_refresh_all_3d_and_hud()
			return 2.20 if committed > 0 else 1.45

		Commands.QuestArmy:
			var sup_id: int = _to_int(payload.get("supporter_id", payload.get("gamer_id", 0)))
			var q_side: String = str(payload.get("type", "Attacker"))
			var q_cnt: int = _to_int(payload.get("count", 1))
			if payload.has("players_data") and typeof(payload["players_data"]) == TYPE_ARRAY:
				_parse_players_data_array(payload["players_data"] as Array)
			if payload.has("active_attack") and typeof(payload["active_attack"]) == TYPE_DICTIONARY:
				active_attack = (payload["active_attack"] as Dictionary).duplicate(true)
			else:
				if payload.has("attacker_army"):
					active_attack["attacker_army"] = _to_int(payload["attacker_army"])
				if payload.has("defender_army"):
					active_attack["defender_army"] = _to_int(payload["defender_army"])
			var side_fa: String = "مدافع" if q_side.to_lower() == "defender" else "مهاجم"
			var sup_msg: String = "🤝 %s +%s ارتش کمکی به جبهه %s اضافه کرد!" % [_get_player_name(sup_id), Risk3DFactory.fa_digits(q_cnt), side_fa]
			AudioManager.sfx_add_piece()
			_show_combat_toast(sup_msg, 3.6)
			_append_battle_log(sup_msg)
			_animate_tactic_card_play(sup_id, "Army", sup_msg)
			_refresh_all_3d_and_hud()
			return 2.15

		Commands.Attack, Commands.Cancel_Attack:
			return _handle_combat_resolution_payload(payload)

		Commands.Strategy_Result:
			return _handle_strategy_result_payload(payload)

		Commands.Pass_Turn:
			var gid: int = _to_int(payload.get("gamer_id", payload.get("gamer_index", _active_turn)))
			if payload.has("players_data") and typeof(payload["players_data"]) == TYPE_ARRAY:
				_parse_players_data_array(payload["players_data"] as Array)
			elif payload.has("new_data") and typeof(payload["new_data"]) == TYPE_DICTIONARY:
				_apply_single_player_public_data(gid, payload["new_data"] as Dictionary)
			if payload.has("tokens") and typeof(payload["tokens"]) == TYPE_ARRAY:
				_parse_board_tokens(payload["tokens"] as Array)
			if payload.has("continents"):
				continent_deck_count = _to_int(payload.get("continents", continent_deck_count))
			if payload.has("strategies"):
				strategy_deck_count = _to_int(payload.get("strategies", strategy_deck_count))
			active_attack.clear()
			var got_bonus: bool = bool(payload.get("drew_bonus_strategy", not _attacked_this_turn))
			if got_bonus and gid != my_player_index:
				_animate_opponent_draw_cards(gid, 4, [])
			var pass_txt: String = "⏭️ %s نوبت را پایان داد (+۱ استراتژی رایگان)" % _get_player_name(gid) if got_bonus else "⏭️ %s نوبت خود را پایان داد" % _get_player_name(gid)
			_show_combat_toast(pass_txt, 2.8)
			_append_battle_log(pass_txt)
			_refresh_all_3d_and_hud()
			return 1.85 if got_bonus else 1.30

	return 0.0

func _sync_full_game_data(g_data: Dictionary) -> void:
	if g_data.has("current_turn"):
		_active_turn = _to_int(g_data.get("current_turn", 1))
	if g_data.has("active_player_indexes") and typeof(g_data["active_player_indexes"]) == TYPE_ARRAY:
		active_player_indexes.clear()
		for idx: Variant in (g_data["active_player_indexes"] as Array):
			active_player_indexes.append(_to_int(idx))
		if active_player_indexes.size() >= 2:
			var max_idx: int = 2
			for idx: int in active_player_indexes:
				max_idx = max(max_idx, idx)
			if max_idx != total_players:
				total_players = clampi(max_idx, 2, 4)
				_rebuild_player_stations_3d()
	if g_data.has("continents"):
		continent_deck_count = _to_int(g_data.get("continents", continent_deck_count))
	if g_data.has("strategies"):
		strategy_deck_count = _to_int(g_data.get("strategies", strategy_deck_count))
	if g_data.has("tokens") and typeof(g_data["tokens"]) == TYPE_ARRAY:
		_parse_board_tokens(g_data["tokens"] as Array)
	if g_data.has("game_state"):
		game_state = str(g_data.get("game_state", game_state))
	if g_data.has("attacked_this_turn"):
		_attacked_this_turn = bool(g_data.get("attacked_this_turn", false))
	if g_data.has("ignore_adjacency"):
		expand_ignore_adjacency = bool(g_data.get("ignore_adjacency", false))
	if g_data.has("pending_attacker_canon_bonus"):
		_pending_attacker_canon_bonus = _to_int(g_data.get("pending_attacker_canon_bonus", 0))
	if g_data.has("players_data") and typeof(g_data["players_data"]) == TYPE_ARRAY:
		_parse_players_data_array(g_data["players_data"] as Array)
	if g_data.has("active_attack"):
		if typeof(g_data["active_attack"]) == TYPE_DICTIONARY:
			active_attack = (g_data["active_attack"] as Dictionary).duplicate(true)
		else:
			active_attack.clear()

func _parse_board_tokens(raw_tokens: Array) -> void:
	board_tokens.clear()
	for t: Variant in raw_tokens:
		board_tokens.append(str(t))

func _parse_players_data_array(p_list: Array) -> void:
	for item: Variant in p_list:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item as Dictionary
		var p_idx: int = _to_int(d.get("index", 0))
		if p_idx >= 1 and p_idx <= 4:
			_apply_single_player_public_data(p_idx, d)

func _apply_single_player_public_data(p_idx: int, item: Dictionary) -> void:
	var c_dict: Dictionary = {}
	var raw_c: Variant = item.get("continents", {})
	if typeof(raw_c) == TYPE_DICTIONARY:
		var rc_d: Dictionary = raw_c as Dictionary
		for k: Variant in rc_d.keys():
			var cnt: int = _to_int(rc_d[k])
			if cnt > 0:
				c_dict[str(k)] = cnt

	var t_arr: Array = []
	var raw_t: Variant = item.get("tokens", [])
	if typeof(raw_t) == TYPE_ARRAY:
		for t: Variant in (raw_t as Array):
			t_arr.append(str(t))

	var s_cnt: int = _to_int(item.get("strategies_count", 0))
	if item.has("strategies") and typeof(item["strategies"]) == TYPE_ARRAY:
		s_cnt = (item["strategies"] as Array).size()

	players_state[p_idx] = {
		"continents": c_dict,
		"strategies_count": s_cnt,
		"tokens": t_arr,
	}
	if p_idx == my_player_index:
		my_continents = c_dict.duplicate(true)
		my_tokens.assign(t_arr)
		_rebuild_hand_entries()

func _sync_private_user_data(u_data: Dictionary) -> void:
	var old_id: int = my_player_index
	if u_data.has("index"):
		var idx: int = _to_int(u_data.get("index", my_player_index))
		if idx >= 1 and idx <= 4:
			my_player_index = idx
			GameManager.my_player_index = idx
	if my_player_index != old_id:
		_rebuild_player_stations_3d()

	if u_data.has("continents") and typeof(u_data["continents"]) == TYPE_DICTIONARY:
		my_continents.clear()
		var uc_d: Dictionary = u_data["continents"] as Dictionary
		for k: Variant in uc_d.keys():
			var cnt: int = _to_int(uc_d[k])
			if cnt > 0:
				my_continents[str(k)] = cnt

	if u_data.has("strategies"):
		my_strategies.clear()
		var raw_s: Variant = u_data["strategies"]
		if typeof(raw_s) == TYPE_ARRAY:
			for s_name: Variant in (raw_s as Array):
				my_strategies.append(str(s_name))
		elif typeof(raw_s) == TYPE_DICTIONARY:
			var rs_d: Dictionary = raw_s as Dictionary
			for s_name: Variant in rs_d.keys():
				var c: int = _to_int(rs_d[s_name])
				for _i: int in range(c):
					my_strategies.append(str(s_name))

	if u_data.has("tokens") and typeof(u_data["tokens"]) == TYPE_ARRAY:
		my_tokens.clear()
		for t: Variant in (u_data["tokens"] as Array):
			my_tokens.append(str(t))

	var my_id: int = clampi(my_player_index, 1, 4)
	players_state[my_id] = {
		"continents": my_continents.duplicate(true),
		"strategies_count": my_strategies.size(),
		"tokens": my_tokens.duplicate(),
	}
	_rebuild_hand_entries()

func _rebuild_hand_entries() -> void:
	_hand_entries.clear()
	var c_keys: Array = my_continents.keys()
	c_keys.sort()
	for c_id: Variant in c_keys:
		var cnt: int = _to_int(my_continents[c_id])
		if cnt > 0:
			_hand_entries.append({"kind": "continent", "id": str(c_id), "count": cnt})

	var strat_counts: Dictionary = {}
	for s_name: String in my_strategies:
		strat_counts[s_name] = _to_int(strat_counts.get(s_name, 0)) + 1
	var s_keys: Array = strat_counts.keys()
	s_keys.sort()
	for sn: Variant in s_keys:
		_hand_entries.append({"kind": "strategy", "id": str(sn), "count": _to_int(strat_counts[sn])})

func _handle_combat_resolution_payload(data: Dictionary) -> float:
	if data.has("players_data") and typeof(data["players_data"]) == TYPE_ARRAY:
		_parse_players_data_array(data["players_data"] as Array)
	if data.has("tokens") and typeof(data["tokens"]) == TYPE_ARRAY:
		_parse_board_tokens(data["tokens"] as Array)
	if data.has("game_state"):
		game_state = str(data.get("game_state", "SelectAction"))
	else:
		game_state = "SelectAction"

	var canceled: bool = bool(data.get("canceled", false))
	var stopped: bool = bool(data.get("stopped", false))
	var atk_id: int = _to_int(data.get("attacker_id", active_attack.get("attacker_id", _active_turn)))
	var def_id: int = _to_int(data.get("defender_id", active_attack.get("defender_id", 0)))
	# Rulebook invariant: once an attack is declared (even if canceled by Cancel card), attacker CANNOT draw a bonus card at end of turn!
	if data.has("attacked_this_turn"):
		_attacked_this_turn = bool(data.get("attacked_this_turn", true))
	elif atk_id == my_player_index:
		_attacked_this_turn = true
	if canceled:
		_battle_last_canceled = true
	var src_c: String = str(data.get("source_continent", active_attack.get("source_continent", "")))
	var tgt_c: String = str(data.get("target_continent", active_attack.get("target_continent", "")))
	var battle_continues: bool = bool(data.get("battle_continues", false)) and (game_state == "Attack")

	var atk_loss: int = _to_int(data.get("attacker_losses", 0))
	var def_loss: int = _to_int(data.get("defender_losses", 0))
	var atk_c_loss: int = _to_int(data.get("attacker_continent_losses", atk_loss))
	var def_c_loss: int = _to_int(data.get("defender_continent_losses", def_loss))
	var captured_cards: int = _to_int(data.get("captured_cards", def_c_loss))
	var returned_c_count: int = _to_int(data.get("returned_continents_count", atk_c_loss))
	var atk_active_after: int = _to_int(data.get("attacker_active_cards", -1))
	var def_active_after: int = _to_int(data.get("defender_active_cards", -1))
	if atk_active_after < 0:
		atk_active_after = _to_int(players_state.get(atk_id, {}).get("continents", {}).get(src_c, 0))
	if def_active_after < 0:
		def_active_after = _to_int(players_state.get(def_id, {}).get("continents", {}).get(tgt_c, 0))

	if data.has("continents"):
		continent_deck_count = _to_int(data.get("continents", continent_deck_count))
	elif returned_c_count > 0:
		continent_deck_count += returned_c_count
	if data.has("strategies"):
		strategy_deck_count = _to_int(data.get("strategies", strategy_deck_count))

	if battle_continues:
		active_attack = {
			"attacker_id": atk_id,
			"defender_id": def_id,
			"source_continent": src_c,
			"target_continent": tgt_c,
			"attacker_army": _to_int(data.get("attacker_army", 0)),
			"defender_army": _to_int(data.get("defender_army", 0)),
			"attacker_active_cards": atk_active_after,
			"defender_active_cards": def_active_after,
			"attacker_canon_bonus": 0,
			"defender_canon_bonus": 0,
			"battle_started": true,
		}
	else:
		active_attack.clear()

	selected_source_continent = ""
	selected_target_continent = ""
	selected_army_commit = 0
	_restart_hud_turn_timer()

	if stopped:
		_show_combat_toast("⏹️ %s ادامه نبرد در «%s» را متوقف کرد." % [_get_player_name(atk_id), _continent_fa(tgt_c)], 3.6)
		_append_battle_log("⏹️ %s ادامه حمله به %s را متوقف کرد." % [_get_player_name(atk_id), _continent_fa(tgt_c)])
		_refresh_all_3d_and_hud()
		return 1.65

	if canceled:
		_battle_last_snapshot = {
			"attacker_id": atk_id,
			"defender_id": def_id,
			"source_continent": src_c,
			"target_continent": tgt_c,
			"attacker_army": 0,
			"defender_army": 0,
			"attacker_canon_bonus": 0,
			"defender_canon_bonus": 0,
		}
		_battle_hold_timer = 3.8
		_show_combat_toast("🛡️ مدافع (%s) با کارت «لغو تهاجم» حمله را متوقف کرد!" % _get_player_name(def_id), 4.0)
		_append_battle_log("🛡️ %s حمله به %s را با کارت Cancel لغو کرد." % [_get_player_name(def_id), _continent_fa(tgt_c)])
		_refresh_all_3d_and_hud()
		return 2.35

	var atk_dice: Array = (data.get("attacker_dice", []) as Array) if typeof(data.get("attacker_dice", [])) == TYPE_ARRAY else []
	var def_dice: Array = (data.get("defender_dice", []) as Array) if typeof(data.get("defender_dice", [])) == TYPE_ARRAY else []
	var conquered: bool = bool(data.get("conquered", false))
	var atk_canon_used: int = _to_int(data.get("attacker_canon_used", 0))
	var def_canon_used: int = _to_int(data.get("defender_canon_used", 0))

	if not atk_dice.is_empty() or not def_dice.is_empty():
		_battle_last_atk_dice = atk_dice.duplicate()
		_battle_last_def_dice = def_dice.duplicate()
		_battle_last_atk_canon = atk_canon_used
		_battle_last_def_canon = def_canon_used
		_battle_last_snapshot = {
			"attacker_id": atk_id,
			"defender_id": def_id,
			"source_continent": src_c,
			"target_continent": tgt_c,
			"attacker_army": _to_int(data.get("attacker_army", 0)),
			"defender_army": _to_int(data.get("defender_army", 0)),
			"attacker_active_cards": atk_active_after,
			"defender_active_cards": def_active_after,
			"attacker_canon_bonus": atk_canon_used,
			"defender_canon_bonus": def_canon_used,
		}
		_battle_hold_timer = 4.6
		_battle_view_enabled = true
		_spawn_and_roll_3d_dice(atk_dice, def_dice)
	else:
		_battle_hold_timer = 0.0

	if atk_c_loss > 0:
		_animate_3d_battle_loss_card(src_c, atk_id, atk_c_loss)
		_pulse_station_change(def_id, true, 0, "🛡️ دفاع موفق!")
		_pulse_battle_bay(def_id, true)
	if captured_cards > 0:
		_animate_3d_battle_capture_card(tgt_c, atk_id, def_id, captured_cards)
	if (_to_int(data.get("attacker_army_losses", 0)) > 0 or _to_int(data.get("defender_army_losses", 0)) > 0) and not canceled and not stopped:
		ActionVFXManager.shake_camera(0.012, 0.14)

	var atk_str: String = _format_dice_list(atk_dice) + (" 🎯" if atk_canon_used > 0 else "")
	var def_str: String = _format_dice_list(def_dice) + (" 🎯" if def_canon_used > 0 else "")
	var msg: String = "🎲 نبرد در «%s» — مهاجم: %s | مدافع: %s\nتلفات مهاجم: %s | تلفات مدافع: %s" % [
		_continent_fa(tgt_c),
		atk_str,
		def_str,
		Risk3DFactory.fa_digits(atk_loss),
		Risk3DFactory.fa_digits(def_loss),
	]
	if captured_cards > 0:
		msg += "  (🎁 %s کارت «%s» غنیمت گرفته شد!)" % [Risk3DFactory.fa_digits(captured_cards), _continent_fa(tgt_c)]
	if returned_c_count > 0:
		msg += "  (♻️ %s قاره برگشت)" % Risk3DFactory.fa_digits(returned_c_count)
	if conquered:
		msg += "  🏆 قاره پاکسازی شد!"
	_show_combat_toast(msg, 5.2)
	_append_battle_log("🎲 نبرد %s -> %s: مهاجم %s، مدافع %s (تلفات %s/%s%s)" % [
		_continent_fa(src_c), _continent_fa(tgt_c), atk_str, def_str,
		Risk3DFactory.fa_digits(atk_loss), Risk3DFactory.fa_digits(def_loss),
		(" • غنیمت %s کارت" % Risk3DFactory.fa_digits(captured_cards)) if captured_cards > 0 else "",
	])
	_refresh_all_3d_and_hud()
	_announce_token_events_and_victory(data)
	return 3.05

func _handle_strategy_result_payload(data: Dictionary) -> float:
	var gid: int = _to_int(data.get("gamer_id", _active_turn))
	var strat: String = str(data.get("strategy", ""))
	var tgt_id: int = _to_int(data.get("target_index", 0))
	if data.has("players_data") and typeof(data["players_data"]) == TYPE_ARRAY:
		_parse_players_data_array(data["players_data"] as Array)
	if data.has("tokens") and typeof(data["tokens"]) == TYPE_ARRAY:
		_parse_board_tokens(data["tokens"] as Array)
	if data.has("continents"):
		continent_deck_count = _to_int(data.get("continents", continent_deck_count))
	elif data.has("drawn_continents") and typeof(data["drawn_continents"]) == TYPE_ARRAY:
		continent_deck_count = max(0, continent_deck_count - (data["drawn_continents"] as Array).size())
	elif strat == "Destroy":
		continent_deck_count += 1
	if data.has("strategies"):
		strategy_deck_count = _to_int(data.get("strategies", strategy_deck_count))
	if data.has("game_state"):
		game_state = str(data["game_state"])
	if data.has("attacked_this_turn"):
		_attacked_this_turn = bool(data["attacked_this_turn"])
	if data.has("pending_attacker_canon_bonus"):
		_pending_attacker_canon_bonus = _to_int(data.get("pending_attacker_canon_bonus", _pending_attacker_canon_bonus))
	if data.has("active_attack"):
		if typeof(data["active_attack"]) == TYPE_DICTIONARY:
			active_attack = (data["active_attack"] as Dictionary).duplicate(true)
		elif data["active_attack"] == null:
			active_attack.clear()
	else:
		if data.has("attacker_canon_bonus") and not active_attack.is_empty():
			active_attack["attacker_canon_bonus"] = _to_int(data.get("attacker_canon_bonus", 0))
		if data.has("defender_canon_bonus") and not active_attack.is_empty():
			active_attack["defender_canon_bonus"] = _to_int(data.get("defender_canon_bonus", 0))
		if data.has("attacker_army") and not active_attack.is_empty():
			active_attack["attacker_army"] = _to_int(data.get("attacker_army", 0))
		if data.has("defender_army") and not active_attack.is_empty():
			active_attack["defender_army"] = _to_int(data.get("defender_army", 0))

	if strat == "Expand" and gid == my_player_index:
		expand_ignore_adjacency = true

	# Strict rulebook privacy: NEVER reveal opponent's secret Strategy card on Spy!
	if data.has("drawn_continents") and typeof(data["drawn_continents"]) == TYPE_ARRAY:
		var drawn_c: Array = data["drawn_continents"] as Array
		if not drawn_c.is_empty():
			if gid == my_player_index:
				_animate_local_draw_reveal(drawn_c, 1)
			else:
				_animate_opponent_draw_cards(gid, 1, drawn_c)
	elif strat == "Spy":
		if gid == my_player_index:
			var stolen_arr: Array = []
			if data.has("stolen_strategy") and str(data["stolen_strategy"]) != "":
				stolen_arr.append(str(data["stolen_strategy"]))
			elif data.has("stolen_continent") and str(data["stolen_continent"]) != "":
				stolen_arr.append(str(data["stolen_continent"]))
			if not stolen_arr.is_empty():
				_animate_local_draw_reveal(stolen_arr, 2)
		elif data.has("stolen_continent") and str(data["stolen_continent"]) != "":
			_animate_opponent_draw_cards(gid, 1, [str(data["stolen_continent"])])
		else:
			_animate_opponent_draw_cards(gid, 4, [])

	if data.has("returned_continents") and typeof(data["returned_continents"]) == TYPE_ARRAY:
		for rc: Variant in (data["returned_continents"] as Array):
			_animate_returned_continent_cards_to_table(str(rc), 1)
	elif strat == "Destroy" and data.has("target_continent"):
		_animate_returned_continent_cards_to_table(str(data.get("target_continent", "")), 1)

	var actor_name: String = _get_player_name(gid)
	var strat_fa: String = str(Risk3DFactory.STRATEGY_META.get(strat, {}).get("fa", strat))
	var toast_msg: String = "⚡ %s کارت «%s» را بازی کرد!" % [actor_name, strat_fa]
	if strat == "Canon":
		var role_txt: String = "مدافع" if str(data.get("canon_role", "")) == "defender" else "مهاجم"
		toast_msg = "🎯 %s (%s) کارت «توپخانه سنگین» (+۱ به بالاترین تاس) را فعال کرد!" % [actor_name, role_txt]
	elif strat == "Cancel":
		toast_msg = "🛡️ %s با کارت «لغو تهاجم» حمله را متوقف کرد!" % actor_name
	elif strat == "Army":
		if data.has("army_added"):
			toast_msg = "⚔️ %s کارت «ارتش کمکی» را وارد نبرد کرد!" % actor_name
		else:
			toast_msg = "⚔️ %s با «ارتش کمکی» ۱ کارت قاره کشید!" % actor_name
	elif strat == "Backup":
		toast_msg = "📦 %s با «پشتیبانی لجستیک» ۲ کارت قاره کشید!" % actor_name
	elif strat == "Expand":
		toast_msg = "🧭 %s «پیشروی سریع» بازی کرد (۱ قاره + حمله آزاد به همه قاره‌ها)!" % actor_name
	elif strat == "Destroy" and tgt_id > 0:
		var tc_fa: String = _continent_fa(str(data.get("target_continent", "")))
		toast_msg = "💥 %s یک کارت از «%s» بازیکن %s را نابود کرد!" % [actor_name, tc_fa, _get_player_name(tgt_id)]
	elif strat == "Bomb" and tgt_id > 0:
		toast_msg = "💣 %s با «بمباران تاکتیکی» به دست %s ضربه زد!" % [actor_name, _get_player_name(tgt_id)]
	elif strat == "Spy" and tgt_id > 0:
		toast_msg = "🕵️ %s با «جاسوس نفوذی» یک کارت از %s سرقت کرد!" % [actor_name, _get_player_name(tgt_id)]

	AudioManager.sfx_add_piece()
	_restart_hud_turn_timer()
	_show_combat_toast(toast_msg, 4.0)
	_append_battle_log(toast_msg)
	if strat != "" and strat != "Spy":
		_animate_tactic_card_play(gid, strat, toast_msg)

	selected_hand_card_idx = -1
	selected_strategy_name = ""
	selected_target_player = 0
	selected_target_continent = ""
	_refresh_all_3d_and_hud()
	_announce_token_events_and_victory(data)
	return 2.35

func _announce_token_events_and_victory(data: Dictionary) -> void:
	var tok_msgs: Array[String] = []
	if data.has("token_events") and typeof(data["token_events"]) == TYPE_ARRAY:
		for ev: Variant in (data["token_events"] as Array):
			if typeof(ev) != TYPE_DICTIONARY:
				continue
			var ev_d: Dictionary = ev as Dictionary
			var ev_type: String = str(ev_d.get("type", ev_d.get("event", "")))
			var c_id: String = str(ev_d.get("continent", ""))
			var c_fa: String = _continent_fa(c_id)
			var dom_req: int = int(Risk3DFactory.CONTINENT_META.get(c_id, {}).get("domination", 4))
			var winner_p: int = _to_int(ev_d.get("winner", ev_d.get("gamer_id", 0)))
			if winner_p > 0 and ev_type in ["claimed_by_threshold", "stolen_by_threshold", "claimed_by_conquest", "stolen_by_conquest", "token_claimed", "token_stolen"]:
				var p_tok_cnt: int = (players_state.get(winner_p, {}).get("tokens", []) as Array).size()
				var line: String = "👑 %s با رسیدن به حد نصاب «%s» (%s کارت)، نشان سلطه این قاره را تصاحب کرد! (%s/۲)" % [
					_get_player_name(winner_p),
					c_fa,
					Risk3DFactory.fa_digits(dom_req),
					Risk3DFactory.fa_digits(p_tok_cnt),
				]
				tok_msgs.append(line)
				_append_battle_log(line)

	var is_fin: bool = bool(data.get("is_game_finished", false))
	var win_id: int = _to_int(data.get("winner", 0))
	if is_fin and win_id > 0:
		ActionVFXManager.spawn_victory_celebration(_board_root if is_instance_valid(_board_root) else self, Vector3(0.0, 0.08, 0.0), win_id)
		ActionVFXManager.shake_camera(0.018, 0.16)
		var win_toks: Array = players_state.get(win_id, {}).get("tokens", [])
		var tok_names: Array[String] = []
		for t: Variant in win_toks:
			tok_names.append(_continent_fa(str(t)))
		var toks_joined: String = " و ".join(tok_names) if not tok_names.is_empty() else "۲ قاره"
		var win_msg: String = "🏆 پایان بازی! %s با کسب ۲ نشان سلطه (%s) پیروز میدان شد!" % [
			_get_player_name(win_id),
			toks_joined,
		]
		_append_battle_log(win_msg)
		if is_instance_valid(_selection_info_lbl):
			_selection_info_lbl.text = win_msg
		_show_combat_toast(win_msg, 5.5)
	elif not tok_msgs.is_empty():
		_show_combat_toast("\n".join(tok_msgs), 4.6)

func _restart_hud_turn_timer() -> void:
	var hud: Node = get_tree().root.find_child("BaseGameHUD", true, false)
	if is_instance_valid(hud) and hud.has_method("start_turn_timer"):
		hud.start_turn_timer(30.0)

# ==============================================================================
# 4. 3D VISUAL REFRESH (CONTINENTS, STATIONS, DECKS, BRIDGES, ATTACK ARC)
# ==============================================================================

func _refresh_all_3d_and_hud() -> void:
	_ensure_player_stations_orientation()
	_rebuild_hand_entries()
	_refresh_3d_decks()
	_refresh_3d_continents_and_bridges()
	_rebuild_3d_attack_arc()
	_refresh_3d_player_stations()
	_refresh_top_header()
	_refresh_floating_hud()

func _refresh_3d_decks() -> void:
	var is_draw_phase: bool = (_is_my_turn() and game_state == "Draw")
	if _table_refs.has("continent_deck"):
		var cd: Dictionary = _table_refs["continent_deck"]
		cd["count_lbl"].text = Risk3DFactory.fa_digits(continent_deck_count)
		cd["glow"].visible = is_draw_phase
		if cd.has("title_lbl") and is_instance_valid(cd["title_lbl"]):
			var cd_title: String = "قاره"
			var cd_col := Color(0.98, 0.92, 0.72)
			if is_draw_phase:
				if _first_3d_deck_picked == "continent":
					cd_title = "✓ ۱/۲"
					cd_col = Color(0.48, 0.98, 0.64)
				elif _first_3d_deck_picked == "strategy":
					cd_title = "قاره (۲؟)"
					cd_col = Color(1.0, 0.90, 0.42)
				else:
					cd_title = "لمس: قاره"
					cd_col = Color(1.0, 0.90, 0.42)
			(cd["title_lbl"] as Label3D).text = cd_title
			(cd["title_lbl"] as Label3D).modulate = cd_col
		var vis_layers: int = clampi(int(ceil(float(continent_deck_count) / 5.0)), 1, 8)
		var cd_layers: Array = cd["layers"]
		for i: int in range(cd_layers.size()):
			cd_layers[i].visible = (i < vis_layers and continent_deck_count > 0)
		_apply_deck_phase_visual(cd, "continent", is_draw_phase, continent_deck_count)

	if _table_refs.has("strategy_deck"):
		var sd: Dictionary = _table_refs["strategy_deck"]
		sd["count_lbl"].text = Risk3DFactory.fa_digits(strategy_deck_count)
		sd["glow"].visible = is_draw_phase
		if sd.has("title_lbl") and is_instance_valid(sd["title_lbl"]):
			var sd_title: String = "استراتژی"
			var sd_col := Color(0.98, 0.92, 0.72)
			if is_draw_phase:
				if _first_3d_deck_picked == "strategy":
					sd_title = "✓ ۱/۲"
					sd_col = Color(0.48, 0.98, 0.64)
				elif _first_3d_deck_picked == "continent":
					sd_title = "استراتژی (۲؟)"
					sd_col = Color(1.0, 0.90, 0.42)
				else:
					sd_title = "لمس: استراتژی"
					sd_col = Color(1.0, 0.90, 0.42)
			(sd["title_lbl"] as Label3D).text = sd_title
			(sd["title_lbl"] as Label3D).modulate = sd_col
		var vis_layers: int = clampi(int(ceil(float(strategy_deck_count) / 5.0)), 1, 8)
		var sd_layers: Array = sd["layers"]
		for i: int in range(sd_layers.size()):
			sd_layers[i].visible = (i < vis_layers and strategy_deck_count > 0)
		_apply_deck_phase_visual(sd, "strategy", is_draw_phase, strategy_deck_count)

func _apply_deck_phase_visual(deck_ref: Dictionary, deck_type: String, is_draw_phase: bool, deck_count: int) -> void:
	var can_draw: bool = is_draw_phase and deck_count > 0
	var is_picked: bool = (_first_3d_deck_picked == deck_type)
	if deck_ref.has("glow") and is_instance_valid(deck_ref["glow"]):
		(deck_ref["glow"] as MeshInstance3D).visible = can_draw and not is_picked
	if deck_ref.has("halo") and is_instance_valid(deck_ref["halo"]):
		var halo: MeshInstance3D = deck_ref["halo"]
		halo.visible = can_draw
		halo.material_override = _mats["glow_emerald"] if is_picked else _mats["glow_gold"]
	if deck_ref.has("beacon") and is_instance_valid(deck_ref["beacon"]):
		var beacon: Node3D = deck_ref["beacon"]
		beacon.visible = can_draw and not is_picked
		if deck_ref.has("beacon_cone") and is_instance_valid(deck_ref["beacon_cone"]):
			(deck_ref["beacon_cone"] as MeshInstance3D).material_override = _mats["glow_emerald"] if is_picked else _mats["glow_gold"]

func _get_continent_owner_player(c_id: String) -> int:
	for p_idx: int in range(1, total_players + 1):
		var p_toks: Array = players_state.get(p_idx, {}).get("tokens", [])
		if p_toks.has(c_id):
			return p_idx
	var best_p: int = 0
	var best_cnt: int = 0
	var tied: bool = false
	for p_idx: int in range(1, total_players + 1):
		var cnt: int = _to_int(players_state.get(p_idx, {}).get("continents", {}).get(c_id, 0))
		if cnt > best_cnt:
			best_cnt = cnt
			best_p = p_idx
			tied = false
		elif cnt > 0 and cnt == best_cnt:
			tied = true
	return best_p if (best_cnt > 0 and not tied) else 0

func _refresh_3d_continents_and_bridges() -> void:
	var focus_source: String = selected_source_continent if selected_source_continent != "" else _inspected_continent_id
	var valid_targets: Array[String] = _get_valid_attack_target_continents(selected_source_continent)
	var is_my_select_action: bool = (_is_my_turn() and game_state == "SelectAction")
	var can_still_attack: bool = (is_my_select_action and not _attacked_this_turn)
	var is_my_destroy: bool = (is_my_select_action and selected_strategy_name == "Destroy")
	var in_active_combat: bool = (not active_attack.is_empty()) and (game_state in ["AttackerArmy", "DefenderArmy", "Attack"])

	for c_id: String in _continent_nodes.keys():
		var c_ref: Dictionary = _continent_nodes[c_id]
		c_ref["token_node"].visible = board_tokens.has(c_id)

		var owner_p: int = _get_continent_owner_player(c_id)
		var bezel_mat: StandardMaterial3D = RiskMaterials.get_ownership_bezel_material(owner_p, _mats)
		if c_ref.has("ownership_bezel") and is_instance_valid(c_ref["ownership_bezel"]):
			(c_ref["ownership_bezel"] as MeshInstance3D).material_override = bezel_mat
		if c_ref.has("plaque_trim") and is_instance_valid(c_ref["plaque_trim"]):
			(c_ref["plaque_trim"] as MeshInstance3D).material_override = bezel_mat
		if c_ref.has("citadel") and is_instance_valid(c_ref["citadel"]):
			(c_ref["citadel"] as MeshInstance3D).material_override = bezel_mat if owner_p > 0 else _mats["parchment"]

		var garrisons: Dictionary = c_ref["garrisons"]
		var present_players: Array[int] = []
		var max_enemy_cnt: int = 0
		for p_idx: int in [1, 2, 3, 4]:
			var g_ref: Dictionary = garrisons[p_idx]
			var p_conts: Dictionary = players_state.get(p_idx, {}).get("continents", {})
			var cnt: int = _to_int(p_conts.get(c_id, 0))
			if p_idx != my_player_index and p_idx <= total_players:
				max_enemy_cnt = maxi(max_enemy_cnt, cnt)
			if cnt > 0 and p_idx <= total_players:
				g_ref["node"].visible = true
				g_ref["label"].text = Risk3DFactory.fa_digits(cnt)
				var vis_discs: int = clampi(cnt, 1, 3)
				if g_ref.has("stack_discs"):
					var discs: Array = g_ref["stack_discs"]
					for d_i: int in range(discs.size()):
						discs[d_i].visible = (d_i < vis_discs)
				g_ref["label"].position.y = 0.011 + float(vis_discs) * 0.006
				present_players.append(p_idx)
			else:
				g_ref["node"].visible = false

		if not present_players.is_empty():
			Risk3DFactory.layout_continent_garrisons(c_ref, present_players)

		# Live X/N Domination Progress directly on every continent's nameplate!
		var name_lbl_c: Label3D = c_ref.get("name_lbl", null)
		var dom_req: int = int(Risk3DFactory.CONTINENT_META.get(c_id, {}).get("domination", 4))
		var my_cnt_here: int = _to_int(my_continents.get(c_id, 0))
		var coin_available: bool = board_tokens.has(c_id)
		if is_instance_valid(name_lbl_c):
			var c_fa: String = str(Risk3DFactory.CONTINENT_META.get(c_id, {}).get("fa", c_id))
			if not coin_available:
				name_lbl_c.text = "%s\n✅ تصرف شد" % c_fa
				name_lbl_c.modulate = Color(0.76, 0.96, 0.78)
			else:
				name_lbl_c.text = "%s\n%s/%s 👑" % [c_fa, Risk3DFactory.fa_digits(my_cnt_here), Risk3DFactory.fa_digits(dom_req)]
				name_lbl_c.modulate = Color(1.0, 0.92, 0.45) if my_cnt_here >= dom_req - 1 and my_cnt_here > 0 else Color(1.0, 0.96, 0.86)

		var aura: MeshInstance3D = c_ref["aura"]
		var plateau: MeshInstance3D = c_ref["plateau"]
		var status_lbl: Label3D = c_ref.get("status_lbl", null)
		var is_atk_src: bool = (active_attack.get("source_continent", "") == c_id)
		var is_atk_tgt: bool = (active_attack.get("target_continent", "") == c_id)
		var visual_state: String = "normal" # "highlighted" | "normal" | "dimmed"
		var tag_txt: String = ""
		var tag_col: Color = Color(1.0, 0.94, 0.72)

		var my_cnt: int = _to_int(my_continents.get(c_id, 0))
		var can_attack_from_here: bool = (can_still_attack and my_cnt > 0 and not _get_valid_attack_target_continents(c_id).is_empty())

		if in_active_combat:
			if is_atk_src and is_atk_tgt:
				aura.visible = true
				aura.material_override = _mats["glow_crimson"]
				visual_state = "highlighted"
				tag_txt = "⚔️ نبرد فعال"
				tag_col = Color(1.0, 0.86, 0.36)
			elif is_atk_src:
				aura.visible = true
				aura.material_override = _mats["glow_gold"]
				visual_state = "highlighted"
				tag_txt = "⚔️ مبدا"
				tag_col = Color(1.0, 0.90, 0.36)
			elif is_atk_tgt:
				aura.visible = true
				aura.material_override = _mats["glow_crimson"]
				visual_state = "highlighted"
				tag_txt = "🎯 هدف"
				tag_col = Color(1.0, 0.56, 0.46)
			else:
				aura.visible = false
				visual_state = "dimmed"
		elif is_my_destroy:
			var opp_has_c: bool = (selected_target_player > 0 and _to_int(players_state.get(selected_target_player, {}).get("continents", {}).get(c_id, 0)) > 0)
			if c_id == selected_target_continent:
				aura.visible = true
				aura.material_override = _mats["glow_crimson"]
				visual_state = "highlighted"
				tag_txt = "💥 تخریب"
				tag_col = Color(1.0, 0.52, 0.46)
			elif opp_has_c:
				aura.visible = true
				aura.material_override = _mats["glow_emerald"]
				visual_state = "highlighted"
			else:
				aura.visible = false
				visual_state = "dimmed"
		elif can_still_attack and selected_source_continent != "":
			if c_id == selected_source_continent and c_id != selected_target_continent:
				aura.visible = true
				aura.material_override = _mats["glow_gold"]
				visual_state = "highlighted"
				tag_txt = "🚩 مبدا"
				tag_col = Color(1.0, 0.90, 0.36)
			elif c_id == selected_target_continent:
				aura.visible = true
				aura.material_override = _mats["glow_crimson"]
				visual_state = "highlighted"
				tag_txt = "🎯 هدف"
				tag_col = Color(1.0, 0.56, 0.46)
			elif valid_targets.has(c_id):
				aura.visible = true
				aura.material_override = _mats["glow_crimson"]
				visual_state = "highlighted"
			else:
				aura.visible = false
				visual_state = "dimmed"
		elif can_still_attack and selected_strategy_name == "":
			if can_attack_from_here:
				aura.visible = true
				aura.material_override = _mats.get("glow_source_pulse", _mats["glow_emerald"])
				visual_state = "highlighted"
			else:
				aura.visible = false
				visual_state = "dimmed"
		elif c_id == _inspected_continent_id:
			aura.visible = true
			aura.material_override = _mats["glow_gold"]
			visual_state = "highlighted"
		else:
			aura.visible = false
			visual_state = "normal"

		if tag_txt == "" and coin_available:
			if my_cnt_here == dom_req - 1 and my_cnt_here > 0:
				tag_txt = "🔥 ۱ تا تاج!"
				tag_col = Color(1.0, 0.90, 0.30)
			elif max_enemy_cnt == dom_req - 1 and max_enemy_cnt > 0:
				tag_txt = "⚠️ خطر تاج حریف"
				tag_col = Color(1.0, 0.48, 0.36)

		if is_instance_valid(status_lbl):
			status_lbl.visible = (tag_txt != "")
			if tag_txt != "":
				status_lbl.text = tag_txt
				status_lbl.modulate = tag_col

		# Floating tactical beacon above valid sources / targets (clear board-level phase guidance)
		var beacon_mode: String = ""
		if in_active_combat:
			if is_atk_src:
				beacon_mode = "source"
			elif is_atk_tgt:
				beacon_mode = "target"
		elif is_my_destroy:
			if c_id == selected_target_continent:
				beacon_mode = "selected_target"
			elif selected_target_player > 0 and _to_int(players_state.get(selected_target_player, {}).get("continents", {}).get(c_id, 0)) > 0:
				beacon_mode = "target"
		elif can_still_attack and selected_source_continent != "":
			if c_id == selected_source_continent:
				beacon_mode = "selected_source"
			elif c_id == selected_target_continent:
				beacon_mode = "selected_target"
			elif valid_targets.has(c_id):
				beacon_mode = "target"
		elif can_still_attack and selected_strategy_name == "":
			if can_attack_from_here:
				beacon_mode = "source"
		c_ref["beacon_mode"] = beacon_mode
		var beacon: Node3D = c_ref.get("beacon", null) as Node3D
		if is_instance_valid(beacon):
			beacon.visible = (beacon_mode != "")
			if beacon_mode != "":
				var is_target_beacon: bool = beacon_mode in ["target", "selected_target"]
				var b_mat: Material = _mats["glow_crimson"] if is_target_beacon else _mats["glow_gold"]
				var b_scale: float = 1.18 if beacon_mode.begins_with("selected") else 1.0
				beacon.scale = Vector3(b_scale, b_scale, b_scale)
				if c_ref.has("beacon_cone") and is_instance_valid(c_ref["beacon_cone"]):
					(c_ref["beacon_cone"] as MeshInstance3D).material_override = b_mat
				if c_ref.has("beacon_ring") and is_instance_valid(c_ref["beacon_ring"]):
					(c_ref["beacon_ring"] as MeshInstance3D).material_override = _mats["glow_crimson"] if is_target_beacon else _mats["gold"]

		plateau.material_override = RiskMaterials.get_continent_material_state(c_id, visual_state)

	for pair_key: String in _bridge_nodes.keys():
		var b_node: Node = _bridge_nodes[pair_key]
		var bridge_mat: Material = _mats["bridge_idle"]
		if in_active_combat:
			var sc: String = str(active_attack.get("source_continent", ""))
			var tc: String = str(active_attack.get("target_continent", ""))
			if pair_key == (sc + "_" + tc) or pair_key == (tc + "_" + sc):
				bridge_mat = _mats["bridge_attack"]
		elif can_still_attack and selected_source_continent != "":
			if selected_target_continent != "" and (
				pair_key == (selected_source_continent + "_" + selected_target_continent)
				or pair_key == (selected_target_continent + "_" + selected_source_continent)
			):
				bridge_mat = _mats["bridge_attack"]
			elif pair_key.begins_with(selected_source_continent + "_") or pair_key.ends_with("_" + selected_source_continent):
				var parts: PackedStringArray = pair_key.split("_")
				var other_c: String = parts[1] if (parts.size() >= 2 and parts[0] == selected_source_continent) else (parts[0] if parts.size() >= 2 else "")
				if valid_targets.has(other_c):
					bridge_mat = _mats["bridge_active"]
		elif focus_source != "" and not can_still_attack:
			if pair_key.begins_with(focus_source + "_") or pair_key.ends_with("_" + focus_source):
				bridge_mat = _mats["bridge_active"]
		Risk3DFactory.set_bridge_material(b_node, bridge_mat)

func _refresh_3d_player_stations() -> void:
	var needs_opp_target: bool = (selected_strategy_name in ["Bomb", "Destroy", "Spy"])

	for p_idx: int in _station_nodes.keys():
		var st_ref: Dictionary = _station_nodes[p_idx]
		var p_data: Dictionary = players_state.get(p_idx, {"continents": {}, "strategies_count": 0, "tokens": []})
		var is_turn: bool = (_active_turn == p_idx)
		st_ref["active_glow"].visible = is_turn
		st_ref["commander_mi"].material_override = st_ref["f_mat_active"] if is_turn else st_ref["f_mat_idle"]
		st_ref["target_glow"].visible = (needs_opp_target and p_idx != my_player_index) or (selected_target_player == p_idx)

		Risk3DFactory.populate_station_assets_3d(st_ref, p_data, _mats, FontHekayat, _crown_mesh)

func _refresh_top_header() -> void:
	var hud: Node = get_tree().get_first_node_in_group("base_game_hud")
	if not is_instance_valid(hud):
		hud = get_tree().root.find_child("BaseGameHUD", true, false)
	if not is_instance_valid(hud):
		return
	var header: Node = hud.current_top_header if ("current_top_header" in hud and is_instance_valid(hud.current_top_header)) else hud.get_node_or_null("TopHeader")
	if not is_instance_valid(header):
		return

	var t_counts: Array[int] = [0, 0, 0, 0]
	var c_counts: Array[int] = [0, 0, 0, 0]
	var s_counts: Array[int] = [0, 0, 0, 0]
	for idx: int in [1, 2, 3, 4]:
		var st: Dictionary = players_state.get(idx, {})
		t_counts[idx - 1] = (st.get("tokens", []) as Array).size()
		c_counts[idx - 1] = _sum_dict_values(st.get("continents", {}) as Dictionary)
		s_counts[idx - 1] = _to_int(st.get("strategies_count", 0))

	if header.has_method("update_risk_player_stats"):
		header.update_risk_player_stats(t_counts, c_counts, s_counts, GameManager.ludo_rank1, GameManager.ludo_rank2)
	elif header.has_method("update_risk_stats"):
		header.update_risk_stats(t_counts, c_counts, s_counts)

# ==============================================================================
# 5. GAMER-FRIENDLY MINIMAL HUD & CONTEXTUAL SINGLE-BAR ACTIONS
# ==============================================================================

func _sync_top_strip_position() -> void:
	if not is_instance_valid(_top_strip):
		return
	var target_y: float = 166.0 if total_players <= 2 else 224.0
	var tree: SceneTree = get_tree()
	if tree:
		var hud: Node = tree.get_first_node_in_group("base_game_hud")
		if not is_instance_valid(hud):
			hud = tree.root.find_child("BaseGameHUD", true, false)
		if is_instance_valid(hud):
			var rail: Control = hud.get_node_or_null("SubHeaderRail") as Control
			if is_instance_valid(rail) and rail.size.y > 10.0:
				target_y = clampf(rail.global_position.y + rail.size.y + 8.0, 152.0, 310.0)
			else:
				var header: Node = hud.current_top_header if ("current_top_header" in hud and is_instance_valid(hud.current_top_header)) else hud.get_node_or_null("TopHeader")
				if is_instance_valid(header):
					var vbox_main: Control = header.get_node_or_null("Margin/VBoxMain") as Control
					if is_instance_valid(vbox_main) and vbox_main.size.y > 40.0:
						target_y = clampf(vbox_main.global_position.y + vbox_main.size.y + 50.0, 152.0, 310.0)
	if absf(target_y - _last_top_strip_y) > 1.0:
		_last_top_strip_y = target_y
		_top_strip.offset_top = target_y
		_top_strip.offset_bottom = target_y + 40.0
		if is_instance_valid(_board_phase_ribbon):
			_board_phase_ribbon.offset_top = target_y + 46.0
			_board_phase_ribbon.offset_bottom = target_y + 102.0
		if is_instance_valid(_combat_clash_panel):
			_combat_clash_panel.offset_top = target_y + 46.0
			_combat_clash_panel.offset_bottom = target_y + 154.0
		if is_instance_valid(_combat_banner_panel):
			var clash_extra: float = 114.0 if (is_instance_valid(_combat_clash_panel) and _combat_clash_panel.visible) else 0.0
			_combat_banner_panel.offset_top = target_y + 46.0 + clash_extra
			_combat_banner_panel.offset_bottom = target_y + 130.0 + clash_extra
			_combat_banner_panel.offset_bottom = target_y + 124.0

func _set_tactical_detail(txt: String) -> void:
	if not is_instance_valid(_tactical_details_lbl):
		return
	_tactical_details_lbl.text = txt
	_tactical_details_lbl.visible = not txt.strip_edges().is_empty()

func _refresh_phase_stepper() -> void:
	if not is_instance_valid(_phase_stepper_hbox):
		return
	for ch: Node in _phase_stepper_hbox.get_children():
		ch.queue_free()

	var is_combat: bool = game_state in ["AttackerArmy", "DefenderArmy", "Attack"]
	var active_step: int = 0
	if game_state == "Draw":
		active_step = 0
	elif game_state == "SelectAction":
		active_step = 1
	elif is_combat:
		active_step = 2
	var my_active: bool = _is_my_turn() or is_combat
	var accent: Color = Color(0.42, 0.92, 0.58) if my_active else Color(0.42, 0.72, 1.0)
	var steps: Array[String] = ["کشیدن کارت", "عملیات", "نبرد"]
	for i: int in range(steps.size()):
		var is_cur: bool = (i == active_step)
		var is_done: bool = (i < active_step)
		if i > 0:
			var conn: ColorRect = ColorRect.new()
			conn.custom_minimum_size = Vector2(12, 2)
			conn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			conn.color = Color(accent.r, accent.g, accent.b, 0.75) if (is_done or is_cur) else Color(0.46, 0.38, 0.26, 0.55)
			_phase_stepper_hbox.add_child(conn)
		var step_hbox: HBoxContainer = HBoxContainer.new()
		step_hbox.add_theme_constant_override("separation", 5)
		step_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		_phase_stepper_hbox.add_child(step_hbox)

		var med: PanelContainer = PanelContainer.new()
		med.custom_minimum_size = Vector2(24, 24)
		med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var med_sb: StyleBoxFlat = StyleBoxFlat.new()
		med_sb.set_corner_radius_all(999)
		med_sb.set_border_width_all(2)
		if is_cur:
			med_sb.bg_color = Color(accent.r * 0.32, accent.g * 0.32, accent.b * 0.32, 0.98)
			med_sb.border_color = accent.lightened(0.18)
			med_sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.55)
			med_sb.shadow_size = 8 if not _is_mobile_gpu else 0
		elif is_done:
			med_sb.bg_color = Color(0.14, 0.42, 0.24, 0.96)
			med_sb.border_color = Color(0.45, 0.94, 0.62, 0.90)
		else:
			med_sb.bg_color = Color(0.10, 0.08, 0.06, 0.88)
			med_sb.border_color = Color(0.46, 0.38, 0.26, 0.65)
		med.add_theme_stylebox_override("panel", med_sb)
		var med_lbl: Label = Label.new()
		med_lbl.text = "✓" if is_done else Risk3DFactory.fa_digits(i + 1)
		med_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		med_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		med_lbl.add_theme_font_override("font", FontHekayat)
		med_lbl.add_theme_font_size_override("font_size", 15)
		med_lbl.add_theme_color_override("font_color", Color(1.0, 0.98, 0.90) if (is_cur or is_done) else Color(0.70, 0.64, 0.54))
		med.add_child(med_lbl)
		step_hbox.add_child(med)

		var l: Label = Label.new()
		l.text = steps[i]
		l.add_theme_font_override("font", FontHekayat)
		l.add_theme_font_size_override("font_size", 16)
		if is_cur:
			l.add_theme_color_override("font_color", accent.lightened(0.35))
		elif is_done:
			l.add_theme_color_override("font_color", Color(0.72, 0.96, 0.78))
		else:
			l.add_theme_color_override("font_color", Color(0.70, 0.64, 0.54))
		l.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.85))
		l.add_theme_constant_override("outline_size", 2)
		step_hbox.add_child(l)

func _refresh_board_phase_ribbon() -> void:
	if not is_instance_valid(_board_phase_ribbon):
		return
	var in_combat: bool = game_state in ["AttackerArmy", "DefenderArmy", "Attack"]
	var show_ribbon: bool = (not in_combat) and (not _battle_board_active) and (game_state in ["Draw", "SelectAction"])
	if not show_ribbon:
		_board_phase_ribbon.visible = false
		return
	_board_phase_ribbon.visible = true
	var my_turn: bool = _is_my_turn()
	var accent: Color = Color(0.42, 0.90, 0.58)
	var icon_txt: String = "🎴"
	var title_txt: String = ""
	var hint_txt: String = ""
	var active_step: int = 0
	if game_state == "Draw":
		active_step = 0
		accent = Color(0.42, 0.90, 0.58) if my_turn else Color(0.42, 0.72, 1.0)
		icon_txt = "🎴" if my_turn else "⏳"
		if my_turn:
			title_txt = "فاز ۱ — کشیدن کارت"
			if _first_3d_deck_picked == "":
				hint_txt = "روی دسته‌های روی میز بزنید یا یکی از گزینه‌های زیر را انتخاب کنید"
			else:
				hint_txt = "کارت دوم را انتخاب کنید — ۱ از ۲ کارت کشیده شد"
		else:
			title_txt = "نوبت %s — کشیدن کارت" % _get_player_name(_active_turn)
			hint_txt = "در انتظار کشیدن کارت توسط حریف..."
	else:
		active_step = 1
		accent = Color(0.98, 0.66, 0.32) if my_turn else Color(0.42, 0.72, 1.0)
		icon_txt = "⚔️" if my_turn else "⏳"
		if my_turn:
			title_txt = "فاز ۲ — عملیات"
			if selected_strategy_name != "":
				hint_txt = "کارت استراتژی انتخاب شد — هدف را مشخص کنید"
			elif selected_source_continent != "" and selected_target_continent == "":
				hint_txt = "هدف قرمز حمله را از روی نقشه یا نوار زیر انتخاب کنید"
			elif selected_source_continent != "" and selected_target_continent != "":
				hint_txt = "همه‌چیز آماده است — دکمه شروع حمله را بزنید"
			elif _attacked_this_turn:
				hint_txt = "حمله انجام شد — کارت استراتژی بازی کنید یا نوبت را پایان دهید"
			else:
				hint_txt = "قاره سبز را برای حمله انتخاب کنید یا کارت استراتژی بازی کنید"
		else:
			title_txt = "نوبت %s — عملیات" % _get_player_name(_active_turn)
			hint_txt = "در انتظار اقدام حریف..."
	_board_phase_accent = accent
	_board_phase_icon_lbl.text = icon_txt
	_board_phase_title_lbl.text = title_txt
	_board_phase_hint_lbl.text = hint_txt
	var rib_sb: StyleBoxFlat = _make_panel_style(Color(0.07, 0.05, 0.03, 0.92), Color(accent.r, accent.g, accent.b, 0.88), 16, 2, 10, 5)
	rib_sb.border_width_top = 2
	rib_sb.border_width_bottom = 3
	rib_sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.22)
	rib_sb.shadow_size = 8 if not _is_mobile_gpu else 0
	_board_phase_ribbon.add_theme_stylebox_override("panel", rib_sb)
	var badge: PanelContainer = _board_phase_icon_lbl.get_parent() as PanelContainer
	if is_instance_valid(badge):
		var bsb: StyleBoxFlat = StyleBoxFlat.new()
		bsb.bg_color = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.96)
		bsb.border_color = Color(accent.r, accent.g, accent.b, 0.88)
		bsb.set_border_width_all(1)
		bsb.set_corner_radius_all(999)
		bsb.shadow_color = Color(accent.r, accent.g, accent.b, 0.35)
		bsb.shadow_size = 6 if not _is_mobile_gpu else 0
		badge.add_theme_stylebox_override("panel", bsb)
	for ch: Node in _board_phase_pips_hbox.get_children():
		ch.queue_free()
	for i: int in range(3):
		var pip: Panel = Panel.new()
		pip.custom_minimum_size = Vector2(9, 9)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var psb: StyleBoxFlat = StyleBoxFlat.new()
		psb.set_corner_radius_all(999)
		if i == active_step:
			psb.bg_color = accent
			psb.border_color = accent.lightened(0.35)
			psb.shadow_color = Color(accent.r, accent.g, accent.b, 0.65)
			psb.shadow_size = 5 if not _is_mobile_gpu else 0
		elif i < active_step:
			psb.bg_color = Color(0.36, 0.86, 0.52, 0.95)
			psb.border_color = Color(0.60, 0.98, 0.72, 0.90)
		else:
			psb.bg_color = Color(0.16, 0.13, 0.10, 0.90)
			psb.border_color = Color(0.46, 0.38, 0.26, 0.65)
		psb.set_border_width_all(1)
		pip.add_theme_stylebox_override("panel", psb)
		_board_phase_pips_hbox.add_child(pip)

func _fit_command_dock_height() -> void:
	if not is_instance_valid(_command_dock_panel):
		return
	var bottom_pad: float = float(HudTheme.get_safe_insets(get_viewport()).get("bottom", 14))
	var content_h: float = _command_dock_margin.get_combined_minimum_size().y if is_instance_valid(_command_dock_margin) else 160.0
	var target_h: float = clampf(content_h + 10.0, 102.0, 480.0)
	_command_dock_panel.offset_left = 10.0
	_command_dock_panel.offset_right = -10.0
	_command_dock_panel.offset_bottom = -bottom_pad
	_command_dock_panel.offset_top = -bottom_pad - target_h

func _get_strategy_timing_hint(strat_name: String) -> String:
	var sm: Dictionary = Risk3DFactory.STRATEGY_META.get(strat_name, {})
	var s_fa: String = str(sm.get("fa", strat_name))
	match strat_name:
		"Army":
			return "⏳ «%s» فقط در مرحله آماده‌سازی نبرد (قبل از پرتاب تاس) قابل بازی است!" % s_fa
		"Canon":
			return "⏳ «%s» فقط هنگام نبرد (مهاجم یا مدافع) قابل بازی است!" % s_fa
		"Cancel":
			return "🛡️ «%s» فقط هنگام دفاع در برابر حمله حریف قابل بازی است!" % s_fa
		"Backup":
			if continent_deck_count <= 0:
				return "⚠️ دسته کارت قاره خالی است — نمی‌توانید «%s» را بازی کنید." % s_fa
			return "⚡ «%s» فقط در فاز عملیات نوبت خودتان (پس از کشیدن کارت) قابل بازی است." % s_fa
		_:
			return "⚡ «%s» فقط در فاز عملیات نوبت خودتان (پس از کشیدن کارت) قابل بازی است." % s_fa

func _is_strategy_playable_now(strat_name: String) -> bool:
	var def_id: int = _to_int(active_attack.get("defender_id", 0))
	var atk_id: int = _to_int(active_attack.get("attacker_id", _active_turn))
	if game_state == "DefenderArmy":
		if def_id == my_player_index:
			return strat_name in ["Cancel", "Canon", "Army"]
		if total_players > 2 and atk_id != my_player_index:
			return strat_name == "Army"
		return false
	if game_state == "AttackerArmy":
		if atk_id == my_player_index:
			return strat_name in ["Canon", "Army"]
		if total_players > 2 and def_id != my_player_index:
			return strat_name == "Army"
		return false
	if game_state == "Attack":
		if def_id == my_player_index:
			return strat_name in ["Cancel", "Canon"]
		if atk_id == my_player_index:
			return strat_name == "Canon"
		return false
	if _is_my_turn() and game_state == "SelectAction":
		# Official rulebook timing: Cancel (defense), Canon (combat), Army (combat setup) are locked outside combat!
		if strat_name in ["Cancel", "Canon", "Army"]:
			return false
		if strat_name == "Backup" and continent_deck_count <= 0:
			return false
		return strat_name in ["Backup", "Expand", "Spy", "Bomb", "Destroy"]
	return false

func _has_any_valid_attack() -> bool:
	if _attacked_this_turn:
		return false
	for ck: Variant in my_continents.keys():
		var c_id: String = str(ck)
		if _to_int(my_continents[ck]) > 0 and not _get_valid_attack_target_continents(c_id).is_empty():
			return true
	return false

func _refresh_floating_hud() -> void:
	_update_hud_visibility()
	if not is_instance_valid(_hud_root):
		return

	_sync_top_strip_position()
	_refresh_phase_stepper()
	_refresh_board_phase_ribbon()

	if is_instance_valid(_selection_info_lbl):
		var gcol: Color = Color(1.0, 0.95, 0.72)
		if game_state == "Draw":
			gcol = Color(1.0, 0.93, 0.62)
		elif game_state == "SelectAction":
			gcol = Color(1.0, 0.96, 0.80)
		elif game_state in ["AttackerArmy", "DefenderArmy", "Attack"]:
			gcol = Color(1.0, 0.86, 0.72)
		_selection_info_lbl.add_theme_color_override("font_color", gcol)

	# 1. Update Slim Top Tactical Bar
	var my_tok_cnt: int = my_tokens.size()
	if is_instance_valid(_top_decks_lbl):
		var expand_tag: String = "  •  ⚡ حمله آزاد" if expand_ignore_adjacency else ""
		_top_decks_lbl.text = "👑 %s/۲   🗺️ %s   ⚡ %s%s" % [
			Risk3DFactory.fa_digits(my_tok_cnt),
			Risk3DFactory.fa_digits(continent_deck_count),
			Risk3DFactory.fa_digits(strategy_deck_count),
			expand_tag,
		]

	var def_id: int = _to_int(active_attack.get("defender_id", 0))
	var atk_id: int = _to_int(active_attack.get("attacker_id", _active_turn))

	# 2. Populate Card Hand Strip — ALWAYS show Strategy Cards during Defense & Combat!
	var in_combat: bool = game_state in ["AttackerArmy", "DefenderArmy", "Attack"]
	var is_my_combat_participant: bool = in_combat and (atk_id == my_player_index or def_id == my_player_index)
	var show_combat_strats: bool = is_my_combat_participant and not my_strategies.is_empty()

	if is_instance_valid(_hand_scroll_wrap):
		_hand_scroll_wrap.visible = (not in_combat) or show_combat_strats
		_hand_scroll_wrap.custom_minimum_size = Vector2(0, 132 if show_combat_strats else 138)
	if is_instance_valid(_hand_header_row):
		_hand_header_row.visible = (not in_combat) or show_combat_strats
	if is_instance_valid(_hand_title_lbl):
		_hand_title_lbl.text = "⚡ کارت‌های استراتژی نبرد" if in_combat else "🃏 کارت‌های شما"
	if is_instance_valid(_hand_count_lbl):
		if in_combat:
			var playable_cnt: int = 0
			for s_name: String in my_strategies:
				if _is_strategy_playable_now(s_name):
					playable_cnt += 1
			_hand_count_lbl.text = "%s قابل بازی" % Risk3DFactory.fa_digits(playable_cnt)
		else:
			var total_cards: int = 0
			for entry: Dictionary in _hand_entries:
				total_cards += _to_int(entry.get("count", 1), 1)
			_hand_count_lbl.text = Risk3DFactory.fa_digits(total_cards)
	if is_instance_valid(_hand_hint_lbl):
		if in_combat:
			_hand_hint_lbl.text = "کارت روشن همین حالا قابل بازی است"
		elif game_state == "Draw":
			_hand_hint_lbl.text = "فقط از دسته‌ها کارت بکشید"
		else:
			_hand_hint_lbl.text = "برای بازی روی کارت بزنید"
	_refresh_live_combat_clash_panel(in_combat)

	if is_instance_valid(_hand_cards_hbox):
		for ch: Node in _hand_cards_hbox.get_children():
			_hand_cards_hbox.remove_child(ch)
			ch.queue_free()

		if show_combat_strats:
			# Show playable combat strategy cards FIRST, then other held strategy cards dimmed
			var playable_idxs: Array[int] = []
			var locked_idxs: Array[int] = []
			for i: int in range(_hand_entries.size()):
				var entry: Dictionary = _hand_entries[i]
				if str(entry["kind"]) != "strategy":
					continue
				if _is_strategy_playable_now(str(entry["id"])):
					playable_idxs.append(i)
				else:
					locked_idxs.append(i)
			for idx_p: int in playable_idxs:
				var w_p: Control = _build_hand_card_widget(_hand_entries[idx_p], idx_p, false, true, true)
				_hand_cards_hbox.add_child(w_p)
			if not playable_idxs.is_empty() and not locked_idxs.is_empty():
				var vsep_c: VSeparator = VSeparator.new()
				vsep_c.modulate = Color(0.95, 0.78, 0.34, 0.45)
				_hand_cards_hbox.add_child(vsep_c)
			for idx_l: int in locked_idxs:
				var w_l: Control = _build_hand_card_widget(_hand_entries[idx_l], idx_l, false, true, false)
				_hand_cards_hbox.add_child(w_l)
		elif not in_combat:
			var added_continent: bool = false
			var added_divider: bool = false
			for i: int in range(_hand_entries.size()):
				var entry: Dictionary = _hand_entries[i]
				var c_kind: String = str(entry["kind"])
				var c_id: String = str(entry["id"])
				if c_kind == "continent":
					added_continent = true
				elif c_kind == "strategy" and added_continent and not added_divider:
					added_divider = true
					var vsep: VSeparator = VSeparator.new()
					vsep.modulate = Color(0.95, 0.78, 0.34, 0.65)
					_hand_cards_hbox.add_child(vsep)
				var is_sel: bool = (i == selected_hand_card_idx) or (c_kind == "continent" and c_id == selected_source_continent) or (c_kind == "strategy" and c_id == selected_strategy_name)
				var is_card_playable: bool = (game_state == "SelectAction") and (true if c_kind == "continent" else _is_strategy_playable_now(c_id))
				var card_widget: Control = _build_hand_card_widget(entry, i, is_sel, false, is_card_playable)
				_hand_cards_hbox.add_child(card_widget)

			if _hand_entries.is_empty():
				var empty_lbl: Label = Label.new()
				empty_lbl.text = "کارتی در دست نیست — از دسته‌های روی میز کارت بکشید"
				empty_lbl.add_theme_font_override("font", FontHekayat)
				empty_lbl.add_theme_font_size_override("font_size", 21)
				empty_lbl.add_theme_color_override("font_color", Color(0.75, 0.70, 0.62))
				empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				_hand_cards_hbox.add_child(empty_lbl)

	# 3. Clear Action Row & Secondary Choice Chips Row
	for ch: Node in _action_buttons_row.get_children():
		_action_buttons_row.remove_child(ch)
		ch.queue_free()
	if is_instance_valid(_sub_choice_row):
		for ch: Node in _sub_choice_row.get_children():
			_sub_choice_row.remove_child(ch)
			ch.queue_free()
		var sub_p: Control = _sub_choice_row.get_parent() as Control
		if is_instance_valid(sub_p):
			sub_p.visible = false
	if is_instance_valid(_opponent_quick_row):
		for ch: Node in _opponent_quick_row.get_children():
			ch.queue_free()

	_populate_inspector_filter_chips()
	if is_instance_valid(_inspector_backdrop) and _inspector_backdrop.visible:
		_rebuild_inspector_cards_view(_inspected_player_filter)

	# 4A. ONGOING MULTI-ROUND BATTLE PHASE (`Attack`)
	if game_state == "Attack":
		var src_c: String = str(active_attack.get("source_continent", ""))
		var tgt_c: String = str(active_attack.get("target_continent", ""))
		var src_fa: String = _continent_fa(src_c)
		var tgt_fa: String = _continent_fa(tgt_c)
		var atk_forces: int = _to_int(players_state.get(atk_id, {}).get("continents", {}).get(src_c, 0))
		var def_forces: int = _to_int(players_state.get(def_id, {}).get("continents", {}).get(tgt_c, 0))
		if active_attack.has("attacker_active_cards"):
			atk_forces = _to_int(active_attack.get("attacker_active_cards", atk_forces))
		if active_attack.has("defender_active_cards"):
			def_forces = _to_int(active_attack.get("defender_active_cards", def_forces))
		var atk_army_rem: int = _to_int(active_attack.get("attacker_army", 0))
		var def_army_rem: int = _to_int(active_attack.get("defender_army", 0))
		var atk_canon: int = _to_int(active_attack.get("attacker_canon_bonus", 0))
		var def_canon: int = _to_int(active_attack.get("defender_canon_bonus", 0))
		var atk_dice_n: int = clampi(atk_forces + atk_army_rem, 1, 3)
		var def_dice_n: int = clampi(def_forces + def_army_rem, 1, 2)
		var atk_bonus_tag: String = (" | توپخانه +%s" % Risk3DFactory.fa_digits(atk_canon)) if atk_canon > 0 else ""
		var def_bonus_tag: String = (" | توپخانه +%s" % Risk3DFactory.fa_digits(def_canon)) if def_canon > 0 else ""

		if atk_id == my_player_index:
			_selection_info_lbl.text = "حمله: %s (%s تاس%s)  در برابر  %s (%s • %s تاس%s)" % [
				src_fa, Risk3DFactory.fa_digits(atk_dice_n), atk_bonus_tag,
				tgt_fa, _get_player_name(def_id), Risk3DFactory.fa_digits(def_dice_n), def_bonus_tag
			]
			var detail_parts: Array[String] = []
			if atk_army_rem > 0:
				detail_parts.append("سپر ارتش شما: +%s" % Risk3DFactory.fa_digits(atk_army_rem))
			if def_army_rem > 0:
				detail_parts.append("سپر ارتش مدافع: +%s" % Risk3DFactory.fa_digits(def_army_rem))
			_set_tactical_detail("  |  ".join(detail_parts))

			var btn_roll_again: Button = _make_game_button(
				"پرتاب مجدد (%s تاس)" % Risk3DFactory.fa_digits(atk_dice_n),
				Color(0.54, 0.15, 0.14, 0.98),
				Color(0.98, 0.56, 0.36),
				22, 14, true, "🎲", "", Vector2(0, 48)
			)
			btn_roll_again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn_roll_again.pressed.connect(func() -> void:
				AudioManager.sfx_button()
				send_move(Commands.Attack, {})
			)
			_action_buttons_row.add_child(btn_roll_again)

			if _count_my_strategy("Canon") > 0 and atk_canon == 0:
				var btn_atk_canon: Button = _make_game_button(
					"توپخانه (+۱)",
					Color(0.42, 0.29, 0.08, 0.98),
					Color(0.96, 0.82, 0.28),
					20, 14, true, "💥", "", Vector2(120, 48)
				)
				btn_atk_canon.pressed.connect(func() -> void:
					AudioManager.sfx_button()
					send_move(Commands.Use_Strategy, {"strategy": "Canon"})
				)
				_action_buttons_row.add_child(btn_atk_canon)

			var btn_stop_atk: Button = _make_game_button(
				"توقف حمله",
				Color(0.24, 0.17, 0.12, 0.96),
				Color(0.80, 0.64, 0.36),
				20, 14, false, "🛑", "", Vector2(110, 48)
			)
			btn_stop_atk.pressed.connect(func() -> void:
				AudioManager.sfx_button()
				send_move(Commands.Cancel_Attack, {"stop": true})
			)
			_action_buttons_row.add_child(btn_stop_atk)
		elif def_id == my_player_index:
			_selection_info_lbl.text = "دفاع در %s (%s تاس%s)  در برابر  %s (%s تاس%s)" % [
				tgt_fa, Risk3DFactory.fa_digits(def_dice_n), def_bonus_tag,
				_get_player_name(atk_id), Risk3DFactory.fa_digits(atk_dice_n), atk_bonus_tag
			]
			var can_def_react: bool = (_count_my_strategy("Cancel") > 0 or _count_my_strategy("Canon") > 0)
			_set_tactical_detail("می‌توانید همین حالا کارت‌های «لغو تهاجم» یا «توپخانه» را بازی کنید." if can_def_react else "در انتظار تصمیم مهاجم برای پرتاب بعدی یا توقف حمله...")
			if _count_my_strategy("Cancel") > 0:
				var btn_def_cancel: Button = _make_game_button(
					"لغو حمله",
					Color(0.14, 0.38, 0.46, 0.98),
					Color(0.42, 0.90, 0.96),
					21, 14, true, "🛡️", "", Vector2(0, 46)
				)
				btn_def_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn_def_cancel.pressed.connect(func() -> void:
					AudioManager.sfx_button()
					send_move(Commands.Cancel_Attack, {})
				)
				_action_buttons_row.add_child(btn_def_cancel)
			if _count_my_strategy("Canon") > 0 and def_canon == 0:
				var btn_def_canon_atk: Button = _make_game_button(
					"توپخانه (+۱)",
					Color(0.42, 0.29, 0.08, 0.98),
					Color(0.96, 0.82, 0.28),
					20, 14, true, "💥", "", Vector2(0, 46)
				)
				btn_def_canon_atk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn_def_canon_atk.pressed.connect(func() -> void:
					AudioManager.sfx_button()
					send_move(Commands.Use_Strategy, {"strategy": "Canon"})
				)
				_action_buttons_row.add_child(btn_def_canon_atk)
		else:
			_selection_info_lbl.text = "نبرد %s و %s در «%s»" % [_get_player_name(atk_id), _get_player_name(def_id), tgt_fa]
			_set_tactical_detail("")
		call_deferred("_fit_command_dock_height")
		return

	# 4B. DEFENDER PHASE (`DefenderArmy`) — Full Defensive Strategic Cards + Rulebook Max 2 Dice + Casualty Shields!
	if game_state == "DefenderArmy":
		var src_c: String = str(active_attack.get("source_continent", ""))
		var tgt_c: String = str(active_attack.get("target_continent", ""))
		var tgt_fa: String = _continent_fa(tgt_c)
		var atk_extra: int = _to_int(active_attack.get("attacker_army", 0))
		var atk_forces: int = _to_int(players_state.get(atk_id, {}).get("continents", {}).get(src_c, 1))
		if active_attack.has("attacker_active_cards"):
			atk_forces = _to_int(active_attack.get("attacker_active_cards", atk_forces))
		var atk_canon: int = _to_int(active_attack.get("attacker_canon_bonus", 0))
		var def_canon: int = _to_int(active_attack.get("defender_canon_bonus", 0))
		var def_already: int = _to_int(active_attack.get("defender_army", 0))
		var atk_total_dice: int = clampi(atk_forces + atk_extra, 1, 3)
		var atk_c_tag: String = (" | توپخانه +%s" % Risk3DFactory.fa_digits(atk_canon)) if atk_canon > 0 else ""
		var def_c_tag: String = (" | توپخانه +%s" % Risk3DFactory.fa_digits(def_canon)) if def_canon > 0 else ""

		if def_id == my_player_index:
			var my_army_cards: int = _count_my_strategy("Army")
			var has_cancel: bool = (_count_my_strategy("Cancel") > 0)
			var has_canon: bool = (_count_my_strategy("Canon") > 0)
			var my_def_forces: int = _to_int(my_continents.get(tgt_c, 1))
			if active_attack.has("defender_active_cards"):
				my_def_forces = _to_int(active_attack.get("defender_active_cards", my_def_forces))
			var allowed_def_army: int = min(my_army_cards, 5)
			selected_army_commit = clampi(selected_army_commit, 0, allowed_def_army)
			var total_def_army: int = def_already + selected_army_commit
			var total_def_dice: int = clampi(my_def_forces + total_def_army, 1, 2)

			_selection_info_lbl.text = "دفاع در %s (%s تاس%s)  در برابر  %s (%s تاس%s)" % [
				tgt_fa, Risk3DFactory.fa_digits(total_def_dice), def_c_tag,
				_get_player_name(atk_id), Risk3DFactory.fa_digits(atk_total_dice), atk_c_tag
			]
			var def_notes: Array[String] = ["سقف تاس دفاع: ۲ (تساوی به نفع مدافع)"]
			if total_def_army > 0:
				def_notes.append("سپر ارتش: +%s" % Risk3DFactory.fa_digits(total_def_army))
			elif allowed_def_army > 0 or has_canon or has_cancel:
				def_notes.append("کارت‌های روشن بالا را برای دفاع تاکتیکی لمس کنید")
			_set_tactical_detail("  •  ".join(def_notes))

			# Put army stepper cleanly in the dedicated tactical sub-row when tactics coexist so buttons NEVER clip!
			if allowed_def_army > 0:
				_show_sub_choice_row()
				_add_compact_army_stepper(allowed_def_army, "ارتش دفاعی", _sub_choice_row)

			var btn_defend: Button = _make_game_button(
				"دفاع (%s تاس)" % Risk3DFactory.fa_digits(total_def_dice),
				Color(0.14, 0.44, 0.24, 0.98),
				Color(0.45, 0.94, 0.60),
				22, 14, true, "🛡️", "", Vector2(0, 48)
			)
			btn_defend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn_defend.pressed.connect(func() -> void:
				AudioManager.sfx_button()
				send_move(Commands.DefenderArmy, {"count": selected_army_commit})
			)
			_action_buttons_row.add_child(btn_defend)

			if has_canon and def_canon == 0:
				var btn_def_canon: Button = _make_game_button(
					"توپخانه (+۱)",
					Color(0.42, 0.29, 0.08, 0.98),
					Color(0.96, 0.82, 0.28),
					20, 14, true, "💥", "", Vector2(120, 48)
				)
				btn_def_canon.pressed.connect(func() -> void:
					AudioManager.sfx_button()
					send_move(Commands.Use_Strategy, {"strategy": "Canon"})
				)
				_action_buttons_row.add_child(btn_def_canon)

			if has_cancel:
				var btn_cancel_atk: Button = _make_game_button(
					"لغو حمله",
					Color(0.14, 0.36, 0.46, 0.98),
					Color(0.42, 0.90, 0.96),
					20, 14, true, "🚫", "", Vector2(112, 48)
				)
				btn_cancel_atk.pressed.connect(func() -> void:
					AudioManager.sfx_button()
					send_move(Commands.DefenderArmy, {"count": 0, "cancel": true})
				)
				_action_buttons_row.add_child(btn_cancel_atk)
		else:
			_selection_info_lbl.text = "در انتظار دفاع %s در «%s» (مهاجم: %s تاس%s)" % [
				_get_player_name(def_id), tgt_fa, Risk3DFactory.fa_digits(atk_total_dice), atk_c_tag
			]
			if total_players > 2 and my_player_index != atk_id and _count_my_strategy("Army") > 0:
				_set_tactical_detail("قانون ۳-۴ نفره: می‌توانید با کارت «ارتش» به مهاجم یا مدافع کمک کنید!")
				var btn_sup_atk: Button = _make_game_button("+۱ ارتش به مهاجم", Color(0.50, 0.16, 0.14, 0.98), Color(0.98, 0.56, 0.36), 19, 14, true, "⚔️", "", Vector2(0, 46))
				btn_sup_atk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn_sup_atk.pressed.connect(func() -> void:
					AudioManager.sfx_button()
					send_move(Commands.QuestArmy, {"type": "Attacker", "count": 1})
				)
				_action_buttons_row.add_child(btn_sup_atk)
				var btn_sup_def: Button = _make_game_button("+۱ ارتش به مدافع", Color(0.14, 0.40, 0.54, 0.98), Color(0.46, 0.86, 1.0), 19, 14, true, "🛡️", "", Vector2(0, 46))
				btn_sup_def.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn_sup_def.pressed.connect(func() -> void:
					AudioManager.sfx_button()
					send_move(Commands.QuestArmy, {"type": "Defender", "count": 1})
				)
				_action_buttons_row.add_child(btn_sup_def)
			else:
				_set_tactical_detail("")
		call_deferred("_fit_command_dock_height")
		return

	# 5. ATTACKER REINFORCEMENT PHASE (`AttackerArmy`) — Rulebook Max 3 Dice + Casualty Shields + Canon
	if game_state == "AttackerArmy":
		var src_c: String = str(active_attack.get("source_continent", ""))
		var tgt_c: String = str(active_attack.get("target_continent", ""))
		var src_fa: String = _continent_fa(src_c)
		var tgt_fa: String = _continent_fa(tgt_c)
		var def_forces: int = _to_int(players_state.get(def_id, {}).get("continents", {}).get(tgt_c, 1))
		if active_attack.has("defender_active_cards"):
			def_forces = _to_int(active_attack.get("defender_active_cards", def_forces))
		var def_base_dice: int = clampi(def_forces, 1, 2)
		var atk_canon: int = _to_int(active_attack.get("attacker_canon_bonus", 0))
		var atk_already: int = _to_int(active_attack.get("attacker_army", 0))
		var atk_c_tag: String = (" | توپخانه +%s" % Risk3DFactory.fa_digits(atk_canon)) if atk_canon > 0 else ""

		if atk_id == my_player_index:
			var my_army_cards: int = _count_my_strategy("Army")
			var my_src_forces: int = _to_int(my_continents.get(src_c, 1))
			if active_attack.has("attacker_active_cards"):
				my_src_forces = _to_int(active_attack.get("attacker_active_cards", my_src_forces))
			var allowed_atk_army: int = min(my_army_cards, 5)
			selected_army_commit = clampi(selected_army_commit, 0, allowed_atk_army)
			var total_atk_army: int = atk_already + selected_army_commit
			var total_atk_dice: int = clampi(my_src_forces + total_atk_army, 1, 3)

			_selection_info_lbl.text = "حمله: %s (%s تاس%s)  در برابر  %s (%s • %s تاس)" % [
				src_fa, Risk3DFactory.fa_digits(total_atk_dice), atk_c_tag,
				tgt_fa, _get_player_name(def_id), Risk3DFactory.fa_digits(def_base_dice)
			]
			var atk_notes: Array[String] = ["سقف تاس حمله: ۳"]
			if total_atk_army > 0:
				atk_notes.append("سپر ارتش: +%s" % Risk3DFactory.fa_digits(total_atk_army))
			elif allowed_atk_army > 0:
				atk_notes.append("ارتش کمکی = رسیدن به ۳ تاس و سپر تلفات")
			_set_tactical_detail("  •  ".join(atk_notes))

			if allowed_atk_army > 0:
				_show_sub_choice_row()
				_add_compact_army_stepper(allowed_atk_army, "ارتش تهاجمی", _sub_choice_row)

			var btn_commit: Button = _make_game_button(
				"شروع نبرد (%s تاس)" % Risk3DFactory.fa_digits(total_atk_dice),
				Color(0.54, 0.15, 0.14, 0.98),
				Color(0.98, 0.56, 0.36),
				22, 14, true, "⚔️", "", Vector2(0, 48)
			)
			btn_commit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn_commit.pressed.connect(func() -> void:
				AudioManager.sfx_button()
				send_move(Commands.AttackerArmy, {"count": selected_army_commit})
			)
			_action_buttons_row.add_child(btn_commit)

			if _count_my_strategy("Canon") > 0 and atk_canon == 0:
				var btn_canon: Button = _make_game_button(
					"توپخانه (+۱)",
					Color(0.42, 0.29, 0.08, 0.98),
					Color(0.96, 0.82, 0.28),
					20, 14, true, "💥", "", Vector2(124, 48)
				)
				btn_canon.pressed.connect(func() -> void:
					AudioManager.sfx_button()
					send_move(Commands.Use_Strategy, {"strategy": "Canon"})
				)
				_action_buttons_row.add_child(btn_canon)
		else:
			_selection_info_lbl.text = "%s در حال تقویت حمله: %s به %s" % [_get_player_name(atk_id), src_fa, tgt_fa]
			if total_players > 2 and my_player_index != def_id and _count_my_strategy("Army") > 0:
				_set_tactical_detail("قانون ۳-۴ نفره: می‌توانید با کارت «ارتش» به مهاجم یا مدافع کمک کنید!")
				var btn_sup_atk2: Button = _make_game_button("+۱ ارتش به مهاجم", Color(0.50, 0.16, 0.14, 0.98), Color(0.98, 0.56, 0.36), 19, 14, true, "⚔️", "", Vector2(0, 46))
				btn_sup_atk2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn_sup_atk2.pressed.connect(func() -> void:
					AudioManager.sfx_button()
					send_move(Commands.QuestArmy, {"type": "Attacker", "count": 1})
				)
				_action_buttons_row.add_child(btn_sup_atk2)
				var btn_sup_def2: Button = _make_game_button("+۱ ارتش به مدافع", Color(0.14, 0.40, 0.54, 0.98), Color(0.46, 0.86, 1.0), 19, 14, true, "🛡️", "", Vector2(0, 46))
				btn_sup_def2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn_sup_def2.pressed.connect(func() -> void:
					AudioManager.sfx_button()
					send_move(Commands.QuestArmy, {"type": "Defender", "count": 1})
				)
				_action_buttons_row.add_child(btn_sup_def2)
			else:
				_set_tactical_detail("")
		call_deferred("_fit_command_dock_height")
		return

	# 6. NOT MY TURN
	if not _is_my_turn():
		_selection_info_lbl.text = "نوبت %s  •  %s" % [_get_player_name(_active_turn), _phase_fa(game_state)]
		_set_tactical_detail(_build_continent_inspect_text(_inspected_continent_id) if _inspected_continent_id != "" else "")
		call_deferred("_fit_command_dock_height")
		return

	# 7. MY TURN - DRAW PHASE (`Draw`) — Senior Card-Choice UX with live deck counts & 2-pick tracker!
	if game_state == "Draw":
		if not _first_3d_deck_picked.is_empty():
			var first_fa: String = "🗺️ قاره" if _first_3d_deck_picked == "continent" else "⚡ استراتژی"
			_selection_info_lbl.text = "🎴 فاز ۱ · انتخاب ۱: %s ✓  |  کارت دوم را انتخاب کنید" % first_fa
			_set_tactical_detail("روی یکی از دسته‌های روی میز یا دکمه دلخواه زیر بزنید")
			_show_sub_choice_row()
			var btn_reset_pick: Button = _make_game_button("لغو انتخاب اول", Color(0.24, 0.16, 0.12, 0.96), Color(0.84, 0.66, 0.42), 18, 12, false, "↺", "", Vector2(160, 38))
			btn_reset_pick.pressed.connect(func() -> void:
				AudioManager.sfx_tap()
				_first_3d_deck_picked = ""
				_refresh_all_3d_and_hud()
			)
			_sub_choice_row.add_child(btn_reset_pick)
		else:
			_selection_info_lbl.text = "🎴 فاز ۱: ۲ کارت بکشید تا فاز عملیات باز شود"
			_set_tactical_detail("قاره = قدرت حمله و سکه سلطه  •  استراتژی = ارتش کمکی و تاکتیک")

		var can_d1: bool = continent_deck_count >= 2
		var can_d3: bool = (continent_deck_count >= 1 and strategy_deck_count >= 1)
		var can_d2: bool = strategy_deck_count >= 2

		var b_d1: Button = _make_phase1_draw_button(
			"۲ کارت قاره",
			"توسعه و سلطه • %s باقی" % Risk3DFactory.fa_digits(continent_deck_count),
			"",
			Color(0.11, 0.34, 0.21, 0.98),
			Color(0.42, 0.90, 0.58),
			can_d1
		)
		b_d1.pressed.connect(func() -> void: _send_draw_card(1))
		_action_buttons_row.add_child(b_d1)

		var b_d3: Button = _make_phase1_draw_button(
			"۱ قاره + ۱ استراتژی",
			"ترکیب متعادل نبرد",
			"★ پیشنهادی",
			Color(0.36, 0.25, 0.08, 0.99),
			Color(0.98, 0.82, 0.34),
			can_d3
		)
		b_d3.pressed.connect(func() -> void: _send_draw_card(3))
		_action_buttons_row.add_child(b_d3)

		var b_d2: Button = _make_phase1_draw_button(
			"۲ کارت استراتژی",
			"ارتش و تاکتیک • %s باقی" % Risk3DFactory.fa_digits(strategy_deck_count),
			"",
			Color(0.42, 0.13, 0.16, 0.98),
			Color(0.94, 0.48, 0.46),
			can_d2
		)
		b_d2.pressed.connect(func() -> void: _send_draw_card(2))
		_action_buttons_row.add_child(b_d2)
		call_deferred("_fit_command_dock_height")
		return

	# 8. MY TURN - SELECT ACTION PHASE (`SelectAction`) — Guided Step-by-Step UX!
	if selected_strategy_name != "":
		_populate_strategy_action_controls()
	elif selected_source_continent != "" and not _attacked_this_turn:
		_populate_attack_action_controls()
	else:
		if _attacked_this_turn:
			_selection_info_lbl.text = "🏁 حمله این نوبت انجام شد — کارت استراتژی بازی کنید یا پایان نوبت بزنید"
			_set_tactical_detail(_build_continent_inspect_text(_inspected_continent_id) if _inspected_continent_id != "" else "")
		elif _has_any_valid_attack():
			_selection_info_lbl.text = "⚔️ قدم ۱: روی قاره سبز (مبدأ حمله) یا کارت استراتژی بزنید"
			_set_tactical_detail("بدون حمله با پایان نوبت ۱ کارت استراتژی رایگان می‌گیرید" if _inspected_continent_id == "" else _build_continent_inspect_text(_inspected_continent_id))
		else:
			_selection_info_lbl.text = "✨ کارت استراتژی بازی کنید یا پایان نوبت بزنید (+۱ استراتژی رایگان)"
			_set_tactical_detail(_build_continent_inspect_text(_inspected_continent_id) if _inspected_continent_id != "" else "")

	if selected_source_continent != "" or selected_strategy_name != "":
		var btn_clear: Button = _make_game_button("تغییر", Color(0.24, 0.16, 0.12, 0.96), Color(0.70, 0.52, 0.36), 20, 14, false, "↺", "", Vector2(92, 46))
		btn_clear.pressed.connect(func() -> void:
			AudioManager.sfx_tap()
			selected_hand_card_idx = -1
			selected_source_continent = ""
			selected_target_continent = ""
			selected_strategy_name = ""
			_refresh_all_3d_and_hud()
		)
		_action_buttons_row.add_child(btn_clear)

	var pass_label: String = "پایان نوبت" if _attacked_this_turn else "پایان نوبت (+۱ کارت)"
	var pass_sub: String = "" if _attacked_this_turn else "دریافت ۱ کارت استراتژی رایگان"
	var btn_pass: Button = _make_game_button(pass_label, Color(0.28, 0.20, 0.10, 0.96), Color(0.88, 0.70, 0.34), 21, 14, false, "🏁", pass_sub, Vector2(176, 46))
	if _action_buttons_row.get_child_count() == 0:
		btn_pass.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_pass.pressed.connect(func() -> void:
		AudioManager.sfx_button()
		send_move(Commands.Pass_Turn, {})
	)
	_action_buttons_row.add_child(btn_pass)
	call_deferred("_fit_command_dock_height")

func _add_compact_army_stepper(max_allowed: int, label_prefix: String, target_row: HBoxContainer = null) -> void:
	var row: HBoxContainer = target_row if is_instance_valid(target_row) else _action_buttons_row
	var btn_minus: Button = _make_game_button("−", Color(0.34, 0.22, 0.10, 0.98), Color(0.96, 0.80, 0.34), 24, 12, false, "", "", Vector2(46, 42))
	btn_minus.disabled = (selected_army_commit <= 0)
	btn_minus.pressed.connect(func() -> void:
		AudioManager.sfx_tap()
		selected_army_commit = max(0, selected_army_commit - 1)
		_refresh_floating_hud()
	)
	row.add_child(btn_minus)

	var count_chip: Label = Label.new()
	count_chip.text = "%s: +%s" % [label_prefix, Risk3DFactory.fa_digits(selected_army_commit)]
	count_chip.custom_minimum_size = Vector2(140, 0)
	count_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count_chip.add_theme_font_override("font", FontHekayat)
	count_chip.add_theme_font_size_override("font_size", 18)
	count_chip.add_theme_color_override("font_color", Color(1.0, 0.92, 0.44))
	count_chip.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.90))
	count_chip.add_theme_constant_override("outline_size", 3)
	var cc_sb: StyleBoxFlat = StyleBoxFlat.new()
	cc_sb.bg_color = Color(0.08, 0.055, 0.032, 0.88)
	cc_sb.border_color = Color(0.88, 0.70, 0.32, 0.55)
	cc_sb.set_border_width_all(1)
	cc_sb.set_corner_radius_all(12)
	cc_sb.content_margin_left = 8
	cc_sb.content_margin_right = 8
	cc_sb.content_margin_top = 2
	cc_sb.content_margin_bottom = 2
	count_chip.add_theme_stylebox_override("normal", cc_sb)
	row.add_child(count_chip)

	var btn_plus: Button = _make_game_button("+", Color(0.34, 0.22, 0.10, 0.98), Color(0.96, 0.80, 0.34), 24, 12, false, "", "", Vector2(46, 42))
	btn_plus.disabled = (selected_army_commit >= max_allowed)
	btn_plus.pressed.connect(func() -> void:
		AudioManager.sfx_tap()
		selected_army_commit = min(max_allowed, selected_army_commit + 1)
		_refresh_floating_hud()
	)
	row.add_child(btn_plus)

	if max_allowed >= 2:
		var btn_max: Button = _make_game_button("همه (%s)" % Risk3DFactory.fa_digits(max_allowed), Color(0.36, 0.24, 0.08, 0.96), Color(0.96, 0.80, 0.32), 18, 12, false, "", "", Vector2(92, 42))
		btn_max.disabled = (selected_army_commit >= max_allowed)
		btn_max.pressed.connect(func() -> void:
			AudioManager.sfx_tap()
			selected_army_commit = max_allowed
			_refresh_floating_hud()
		)
		row.add_child(btn_max)

func _show_sub_choice_row() -> void:
	if is_instance_valid(_sub_choice_row):
		var p: Control = _sub_choice_row.get_parent() as Control
		if is_instance_valid(p):
			p.visible = true

func _populate_attack_action_controls() -> void:
	var src_fa: String = _continent_fa(selected_source_continent)
	var my_cnt: int = _to_int(my_continents.get(selected_source_continent, 0))
	var my_base_dice: int = clampi(my_cnt, 1, 3)
	if selected_target_continent == "":
		var valid_targets: Array[String] = _get_valid_attack_target_continents(selected_source_continent)
		if valid_targets.is_empty():
			_selection_info_lbl.text = "%s (×%s) — دشمن هم‌مرزی برای حمله نیست" % [src_fa, Risk3DFactory.fa_digits(my_cnt)]
			_set_tactical_detail("قاره سبز دیگری انتخاب کنید یا کارت استراتژی بازی کنید.")
			return
		_show_sub_choice_row()
		for tc: String in valid_targets:
			var btn_t: Button = _make_game_button(
				"حمله به %s (%s)" % [_continent_fa(tc), _format_continent_enemy_compact(tc)],
				Color(0.46, 0.15, 0.14, 0.98),
				Color(0.98, 0.50, 0.38),
				18, 12, true, "🎯", "", Vector2(220, 42)
			)
			var tc_copy: String = tc
			btn_t.pressed.connect(func() -> void:
				AudioManager.sfx_tap()
				_select_target_continent_for_attack(tc_copy)
			)
			_sub_choice_row.add_child(btn_t)
		_selection_info_lbl.text = "🎯 قدم ۲: هدف قرمز حمله از «%s» (%s تاس) را انتخاب کنید:" % [src_fa, Risk3DFactory.fa_digits(my_base_dice)]
		_set_tactical_detail("")
		return

	var tgt_fa: String = _continent_fa(selected_target_continent)
	var defenders: Array[int] = _get_defenders_on_continent(selected_target_continent)
	if defenders.is_empty():
		_selection_info_lbl.text = "در «%s» نیروی دشمنی نیست" % tgt_fa
		_set_tactical_detail("")
		return

	if selected_target_player == 0 or not defenders.has(selected_target_player):
		selected_target_player = defenders[0]

	var def_cnt: int = _to_int(players_state.get(selected_target_player, {}).get("continents", {}).get(selected_target_continent, 1))
	var def_base_dice: int = clampi(def_cnt, 1, 2)
	_selection_info_lbl.text = "⚔️ حمله: %s (%s تاس)  در برابر  %s (%s • %s تاس)" % [
		src_fa, Risk3DFactory.fa_digits(my_base_dice), tgt_fa, _get_player_name(selected_target_player), Risk3DFactory.fa_digits(def_base_dice)
	]
	_set_tactical_detail("")

	# If multiple defenders occupy target continent, show direct selectable defender chips side-by-side!
	if defenders.size() > 1:
		_show_sub_choice_row()
		for d_pid: int in defenders:
			var is_sel_d: bool = (d_pid == selected_target_player)
			var d_cnt: int = _to_int(players_state.get(d_pid, {}).get("continents", {}).get(selected_target_continent, 1))
			var f_col: Color = RiskMaterials.FACTION_COLORS.get(d_pid, Color(0.95, 0.78, 0.30))
			var chip: Button = _make_game_button(
				"%s%s (×%s)" % ["● " if is_sel_d else "", _get_player_name(d_pid), Risk3DFactory.fa_digits(d_cnt)],
				f_col.darkened(0.38) if is_sel_d else Color(0.15, 0.11, 0.08, 0.94),
				Color(1.0, 0.88, 0.34) if is_sel_d else f_col.lightened(0.18),
				19, 12, is_sel_d, "👤", "", Vector2(150, 40)
			)
			var cap_d: int = d_pid
			chip.pressed.connect(func() -> void:
				AudioManager.sfx_tap()
				selected_target_player = cap_d
				_refresh_all_3d_and_hud()
			)
			_sub_choice_row.add_child(chip)

	var btn_atk: Button = _make_game_button(
		"شروع حمله به «%s»" % tgt_fa,
		Color(0.54, 0.15, 0.14, 0.98),
		Color(0.98, 0.56, 0.36),
		22, 14, true, "⚔️", "", Vector2(0, 48)
	)
	btn_atk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_atk.pressed.connect(_send_declare_attack)
	_action_buttons_row.add_child(btn_atk)

func _make_phase1_draw_button(
	title_txt: String,
	sub_txt: String,
	badge_txt: String,
	bg_col: Color,
	border_col: Color,
	is_enabled: bool
) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.flat = false
	btn.disabled = not is_enabled
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 72)

	var sb_n: StyleBoxFlat = _make_panel_style(bg_col, border_col, 14, 2, 6, 4)
	sb_n.border_width_top = 2
	sb_n.border_width_bottom = 5
	sb_n.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb_n.shadow_size = 8 if not _is_mobile_gpu else 0
	sb_n.shadow_offset = Vector2(0, 3)
	var sb_h: StyleBoxFlat = _make_panel_style(bg_col.lightened(0.12), border_col.lightened(0.22), 14, 2, 6, 4)
	sb_h.border_width_top = 2
	sb_h.border_width_bottom = 5
	sb_h.shadow_color = Color(border_col.r, border_col.g, border_col.b, 0.42)
	sb_h.shadow_size = 12 if not _is_mobile_gpu else 0
	sb_h.shadow_offset = Vector2(0, 3)
	var sb_p: StyleBoxFlat = _make_panel_style(bg_col.darkened(0.16), border_col.lightened(0.24), 14, 2, 6, 6)
	sb_p.border_width_top = 2
	sb_p.border_width_bottom = 2
	var sb_d: StyleBoxFlat = _make_panel_style(Color(0.14, 0.13, 0.12, 0.72), Color(0.38, 0.34, 0.28, 0.55), 14, 1, 6, 4)
	sb_d.border_width_bottom = 2
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_p)
	btn.add_theme_stylebox_override("disabled", sb_d)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	# Glossy top sheen
	var sheen: TextureRect = TextureRect.new()
	sheen.set_anchors_preset(Control.PRESET_TOP_WIDE)
	sheen.offset_left = 3
	sheen.offset_right = -3
	sheen.offset_top = 2
	sheen.offset_bottom = 24
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sgrad: Gradient = Gradient.new()
	sgrad.set_color(0, Color(1, 1, 1, 0.16))
	sgrad.set_color(1, Color(1, 1, 1, 0.0))
	var stex: GradientTexture2D = GradientTexture2D.new()
	stex.gradient = sgrad
	stex.fill_from = Vector2(0, 0)
	stex.fill_to = Vector2(0, 1)
	stex.width = 8
	stex.height = 32
	sheen.texture = stex
	sheen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheen.stretch_mode = TextureRect.STRETCH_SCALE
	btn.add_child(sheen)

	# Pulsing gold ring on the recommended pack
	if not badge_txt.is_empty() and is_enabled:
		var glow_ring: Panel = Panel.new()
		glow_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glow_ring.offset_left = -2
		glow_ring.offset_top = -2
		glow_ring.offset_right = 2
		glow_ring.offset_bottom = 2
		glow_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gr_sb: StyleBoxFlat = StyleBoxFlat.new()
		gr_sb.bg_color = Color(0, 0, 0, 0)
		gr_sb.border_color = Color(1.0, 0.88, 0.42, 0.95)
		gr_sb.set_border_width_all(2)
		gr_sb.set_corner_radius_all(18)
		gr_sb.shadow_color = Color(1.0, 0.82, 0.34, 0.55)
		gr_sb.shadow_size = 10 if not _is_mobile_gpu else 0
		glow_ring.add_theme_stylebox_override("panel", gr_sb)
		btn.add_child(glow_ring)
		var gt: Tween = glow_ring.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		gt.tween_property(glow_ring, "modulate:a", 0.35, 0.9)
		gt.tween_property(glow_ring, "modulate:a", 1.0, 0.9)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 5
	vb.offset_right = -5
	vb.offset_top = 4
	vb.offset_bottom = -5
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	# Top row: pack emblem + optional recommendation badge
	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.add_theme_constant_override("separation", 4)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top_row)

	var emblem_txt: String = "🗺️"
	if title_txt.contains("استراتژی") and title_txt.contains("قاره"):
		emblem_txt = "🎴"
	elif title_txt.contains("استراتژی"):
		emblem_txt = "⚡"
	var emblem: PanelContainer = _make_button_icon_badge(emblem_txt, border_col, is_enabled, 26)
	top_row.add_child(emblem)

	if not badge_txt.is_empty():
		var b_pill: PanelContainer = PanelContainer.new()
		b_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var b_sb: StyleBoxFlat = StyleBoxFlat.new()
		b_sb.bg_color = Color(0.46, 0.30, 0.06, 0.98) if is_enabled else Color(0.18, 0.16, 0.14, 0.85)
		b_sb.border_color = Color(1.0, 0.88, 0.42, 0.95) if is_enabled else Color(0.45, 0.42, 0.38, 0.60)
		b_sb.set_border_width_all(1)
		b_sb.set_corner_radius_all(9)
		b_sb.content_margin_left = 7
		b_sb.content_margin_right = 7
		b_sb.content_margin_top = 1
		b_sb.content_margin_bottom = 1
		b_pill.add_theme_stylebox_override("panel", b_sb)
		var b_lbl: Label = Label.new()
		b_lbl.text = badge_txt
		b_lbl.add_theme_font_override("font", FontHekayat)
		b_lbl.add_theme_font_size_override("font_size", 15)
		b_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.52) if is_enabled else Color(0.60, 0.58, 0.54))
		b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b_pill.add_child(b_lbl)
		top_row.add_child(b_pill)

	var t_lbl: Label = Label.new()
	t_lbl.text = title_txt
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.clip_text = true
	t_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t_lbl.add_theme_font_override("font", FontHekayat)
	t_lbl.add_theme_font_size_override("font_size", 20)
	t_lbl.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92) if is_enabled else Color(0.62, 0.60, 0.56))
	t_lbl.add_theme_constant_override("outline_size", 2)
	t_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.85))
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t_lbl)

	var s_lbl: Label = Label.new()
	s_lbl.text = sub_txt if is_enabled else "کارت کافی نیست"
	s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s_lbl.clip_text = true
	s_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	s_lbl.add_theme_font_override("font", FontHekayat)
	s_lbl.add_theme_font_size_override("font_size", 16)
	s_lbl.add_theme_color_override("font_color", Color(0.94, 0.90, 0.80, 0.88) if is_enabled else Color(0.75, 0.44, 0.42))
	s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(s_lbl)

	_attach_button_juice(btn)
	return btn

func _populate_strategy_action_controls() -> void:
	var sm: Dictionary = Risk3DFactory.STRATEGY_META.get(selected_strategy_name, {})
	var strat_fa: String = str(sm.get("fa", selected_strategy_name))
	var desc: String = str(sm.get("desc", ""))
	_selection_info_lbl.text = "✨ استراتژی «%s»" % strat_fa
	_set_tactical_detail(desc)

	if not _is_strategy_playable_now(selected_strategy_name):
		_selection_info_lbl.text = _get_strategy_timing_hint(selected_strategy_name)
		return

	var needs_p: bool = bool(sm.get("needs_target_player", false))
	var needs_c: bool = bool(sm.get("needs_target_continent", false))

	if needs_p:
		var opps: Array[int] = _get_valid_opponent_targets_for_strategy(selected_strategy_name)
		if opps.is_empty():
			_selection_info_lbl.text = "«%s» — حریف واجد شرایطی نیست" % strat_fa
			return
		if selected_target_player == 0 or not opps.has(selected_target_player):
			selected_target_player = opps[0]

		if opps.size() > 1:
			_show_sub_choice_row()
			for o_pid: int in opps:
				var is_sel_o: bool = (o_pid == selected_target_player)
				var f_col: Color = RiskMaterials.FACTION_COLORS.get(o_pid, Color(0.95, 0.78, 0.30))
				var o_chip: Button = _make_game_button(
					"%s%s" % ["● " if is_sel_o else "", _get_player_name(o_pid)],
					f_col.darkened(0.38) if is_sel_o else Color(0.15, 0.11, 0.08, 0.94),
					Color(1.0, 0.88, 0.34) if is_sel_o else f_col.lightened(0.18),
					19, 12, is_sel_o, "👤", "", Vector2(146, 40)
				)
				var cap_o: int = o_pid
				o_chip.pressed.connect(func() -> void:
					AudioManager.sfx_tap()
					selected_target_player = cap_o
					selected_target_continent = ""
					_refresh_all_3d_and_hud()
				)
				_sub_choice_row.add_child(o_chip)

	if needs_c and selected_target_player > 0:
		var opp_conts: Dictionary = players_state.get(selected_target_player, {}).get("continents", {})
		var valid_c: Array[String] = []
		for ck: Variant in opp_conts.keys():
			if _to_int(opp_conts[ck]) > 0:
				valid_c.append(str(ck))
		valid_c.sort()
		if valid_c.is_empty():
			_selection_info_lbl.text = "%s قاره‌ای برای تخریب ندارد" % _get_player_name(selected_target_player)
			return
		if selected_target_continent == "" or not valid_c.has(selected_target_continent):
			selected_target_continent = valid_c[0]

		_selection_info_lbl.text = "💥 تخریب «%s» از %s" % [_continent_fa(selected_target_continent), _get_player_name(selected_target_player)]
		_set_tactical_detail("برای تغییر قاره هدف، روی قاره سبز روی میز بزنید.")

	var btn_play: Button = _make_game_button(
		"اجرای «%s»" % strat_fa,
		Color(0.14, 0.44, 0.24, 0.98),
		Color(0.45, 0.94, 0.60),
		22, 14, true, "✨", "", Vector2(0, 48)
	)
	btn_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_play.pressed.connect(_send_use_strategy)
	_action_buttons_row.add_child(btn_play)

# ==============================================================================
# 6. 3D RAYCAST INTERACTION (TABLE, CONTINENTS, DECKS, STATIONS, DICE ARENA)
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if _is_hud_overlay_blocking():
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pointer_down_pos = event.position
			_pointer_is_down = true
		else:
			if _pointer_is_down and event.position.distance_to(_pointer_down_pos) <= TAP_MAX_DRAG_PX:
				_perform_3d_tabletop_raycast(event.position)
			_pointer_is_down = false
	elif event is InputEventScreenTouch:
		if event.pressed:
			_pointer_down_pos = event.position
			_pointer_is_down = true
		else:
			if _pointer_is_down and event.position.distance_to(_pointer_down_pos) <= TAP_MAX_DRAG_PX:
				_perform_3d_tabletop_raycast(event.position)
			_pointer_is_down = false

func _perform_3d_tabletop_raycast(screen_pos: Vector2) -> void:
	# Viewport-independent HUD bounds check (works on 720×1280 PC AND 1080×2400 phones!)
	var vp_rect: Rect2 = get_viewport().get_visible_rect()
	if screen_pos.y >= vp_rect.size.y - 90.0:
		return
	if is_instance_valid(_command_dock_panel) and _command_dock_panel.visible:
		if _command_dock_panel.get_global_rect().has_point(screen_pos):
			return
	if is_instance_valid(_top_strip) and _top_strip.visible:
		var top_r: Rect2 = _top_strip.get_global_rect()
		if screen_pos.y <= top_r.position.y + top_r.size.y:
			return
	elif screen_pos.y <= 250.0:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if not cam:
		return
	var from: Vector3 = cam.project_ray_origin(screen_pos)
	var to: Vector3 = from + cam.project_ray_normal(screen_pos) * 12.0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit: Dictionary = space.intersect_ray(query)

	if hit.is_empty() or not hit.has("collider"):
		return

	var col: Object = hit["collider"]
	if not (col is Node) or not col.has_meta("interact_type"):
		return

	var itype: String = str(col.get_meta("interact_type"))
	AudioManager.sfx_tap()
	match itype:
		"deck":
			var dtype_str: String = str(col.get_meta("deck_type"))
			_on_3d_deck_clicked(dtype_str)
		"continent":
			var c_id: String = str(col.get_meta("continent"))
			_on_3d_continent_clicked(c_id)
		"station":
			var p_idx: int = _to_int(col.get_meta("player_index"))
			_on_3d_station_clicked(p_idx)
		"dice_arena":
			_on_3d_dice_arena_clicked()

func _on_3d_dice_arena_clicked() -> void:
	var atk_id: int = _to_int(active_attack.get("attacker_id", _active_turn))
	var def_id: int = _to_int(active_attack.get("defender_id", 0))
	if game_state == "Attack" and atk_id == my_player_index:
		AudioManager.sfx_button()
		send_move(Commands.Attack, {})
	elif game_state == "AttackerArmy" and atk_id == my_player_index:
		AudioManager.sfx_button()
		send_move(Commands.AttackerArmy, {"count": selected_army_commit})
	elif game_state == "DefenderArmy" and def_id == my_player_index:
		AudioManager.sfx_button()
		send_move(Commands.DefenderArmy, {"count": selected_army_commit})

func _on_3d_deck_clicked(deck_type: String) -> void:
	if not _is_my_turn() or game_state != "Draw":
		show_hint("🃏 کشیدن کارت فقط در ابتدای نوبت شما (فاز کشیدن کارت) مجاز است.")
		return
	var pick: String = "continent" if deck_type == "continent" else "strategy"
	if _first_3d_deck_picked.is_empty():
		_first_3d_deck_picked = pick
		_refresh_floating_hud()
	else:
		var first: String = _first_3d_deck_picked
		_first_3d_deck_picked = ""
		var draw_type: int = 3
		if first == "continent" and pick == "continent":
			draw_type = 1
		elif first == "strategy" and pick == "strategy":
			draw_type = 2
		else:
			draw_type = 3
		_send_draw_card(draw_type)

func _on_hand_card_selected(card_idx: int) -> void:
	if game_state == "Draw":
		show_hint("🎴 در فاز کشیدن کارت فقط باید از دسته‌ها کارت بکشید.")
		return
	if card_idx < 0 or card_idx >= _hand_entries.size():
		return
	var entry: Dictionary = _hand_entries[card_idx]
	var kind: String = str(entry["kind"])
	var cid: String = str(entry["id"])

	# Direct 1-tap Combat & Defense Strategic Card Execution!
	if game_state in ["DefenderArmy", "AttackerArmy", "Attack"] and kind == "strategy":
		var def_id: int = _to_int(active_attack.get("defender_id", 0))
		var atk_id: int = _to_int(active_attack.get("attacker_id", _active_turn))
		if game_state == "DefenderArmy" and def_id == my_player_index:
			if cid == "Cancel":
				AudioManager.sfx_button()
				send_move(Commands.DefenderArmy, {"count": 0, "cancel": true})
				return
			if cid == "Canon":
				AudioManager.sfx_button()
				send_move(Commands.Use_Strategy, {"strategy": "Canon"})
				return
			if cid == "Army":
				var max_a: int = min(_count_my_strategy("Army"), 5)
				selected_army_commit = min(max_a, selected_army_commit + 1)
				_refresh_floating_hud()
				return
		elif game_state == "AttackerArmy" and atk_id == my_player_index:
			if cid == "Canon":
				AudioManager.sfx_button()
				send_move(Commands.Use_Strategy, {"strategy": "Canon"})
				return
			if cid == "Army":
				var max_a2: int = min(_count_my_strategy("Army"), 5)
				selected_army_commit = min(max_a2, selected_army_commit + 1)
				_refresh_floating_hud()
				return
		elif game_state == "Attack":
			if def_id == my_player_index and cid == "Cancel":
				AudioManager.sfx_button()
				send_move(Commands.Cancel_Attack, {})
				return
			if (def_id == my_player_index or atk_id == my_player_index) and cid == "Canon":
				AudioManager.sfx_button()
				send_move(Commands.Use_Strategy, {"strategy": "Canon"})
				return
			if cid == "Army":
				show_hint("⚠️ پس از شروع پرتاب تاس، افزودن کارت ارتش کمکی جدید مجاز نیست!")
				return
		show_hint(_get_strategy_timing_hint(cid))
		return

	if not _is_my_turn() or game_state != "SelectAction":
		if kind == "continent":
			_inspect_continent_summary(cid)
			_refresh_all_3d_and_hud()
		else:
			show_hint(_get_strategy_timing_hint(cid))
		return

	if kind == "strategy" and not _is_strategy_playable_now(cid):
		show_hint(_get_strategy_timing_hint(cid))
		return

	if kind == "continent" and _attacked_this_turn:
		_inspect_continent_summary(cid)
		show_hint("✅ حمله این نوبت انجام شده است — می‌توانید کارت استراتژی بازی کنید یا پایان نوبت بزنید.")
		_refresh_all_3d_and_hud()
		return

	if selected_hand_card_idx == card_idx:
		selected_hand_card_idx = -1
		selected_source_continent = ""
		selected_target_continent = ""
		selected_strategy_name = ""
		_inspected_continent_id = ""
	else:
		selected_hand_card_idx = card_idx
		if kind == "continent":
			_select_source_continent_guided(cid)
			return
		else:
			selected_strategy_name = cid
			selected_source_continent = ""
			selected_target_continent = ""

	_refresh_all_3d_and_hud()

func _select_source_continent_guided(c_id: String) -> void:
	selected_source_continent = c_id
	selected_target_continent = ""
	selected_strategy_name = ""
	_inspected_continent_id = c_id
	var valid_targets: Array[String] = _get_valid_attack_target_continents(c_id)
	# Auto-select target if there is only 1 valid target continent for effortless 2-tap attacks!
	if valid_targets.size() == 1:
		_select_target_continent_for_attack(valid_targets[0])
		return
	_refresh_all_3d_and_hud()

func _on_3d_continent_clicked(c_id: String) -> void:
	if game_state == "Draw":
		show_hint("🎴 در فاز کشیدن کارت فقط از دسته‌ها کارت بکشید.")
		return
	_inspected_continent_id = c_id
	if _is_my_turn() and game_state == "SelectAction" and selected_strategy_name == "Destroy":
		if selected_target_player > 0:
			var opp_c: Dictionary = players_state.get(selected_target_player, {}).get("continents", {})
			if _to_int(opp_c.get(c_id, 0)) > 0:
				selected_target_continent = c_id
				_refresh_all_3d_and_hud()
				return

	if _is_my_turn() and game_state == "SelectAction" and not _attacked_this_turn:
		selected_strategy_name = ""
		selected_hand_card_idx = -1
		var valid_targets: Array[String] = _get_valid_attack_target_continents(selected_source_continent)
		if selected_source_continent != "" and valid_targets.has(c_id):
			# Second tap on selected target continent launches the attack immediately!
			if selected_target_continent == c_id and selected_target_player > 0:
				_send_declare_attack()
				return
			_select_target_continent_for_attack(c_id)
			return
		elif _to_int(my_continents.get(c_id, 0)) > 0:
			_select_source_continent_guided(c_id)
			return

	_inspect_continent_summary(c_id)
	_refresh_all_3d_and_hud()

func _select_target_continent_for_attack(c_id: String) -> void:
	selected_target_continent = c_id
	_inspected_continent_id = c_id
	var defs: Array[int] = _get_defenders_on_continent(c_id)
	if not defs.is_empty():
		selected_target_player = defs[0]
	_refresh_all_3d_and_hud()

func _on_3d_station_clicked(p_idx: int) -> void:
	if _is_my_turn() and game_state == "SelectAction" and selected_strategy_name in ["Bomb", "Destroy", "Spy"]:
		if p_idx != my_player_index:
			selected_target_player = p_idx
			_refresh_all_3d_and_hud()
			return
	_toggle_opponent_inspector(p_idx)

# ==============================================================================
# 7. COMMAND DISPATCHERS & GAME RULES HELPERS
# ==============================================================================

func _send_draw_card(draw_type: int) -> void:
	if not _is_my_turn() or game_state != "Draw":
		return
	AudioManager.sfx_button()
	_first_3d_deck_picked = ""
	send_move(Commands.Draw_Card, {"draw_type": draw_type})

func _send_declare_attack() -> void:
	if not _is_my_turn() or game_state != "SelectAction":
		return
	if selected_source_continent == "" or selected_target_continent == "" or selected_target_player <= 0:
		return
	AudioManager.sfx_button()
	send_move(Commands.Declare_Attack, {
		"source_continent": selected_source_continent,
		"target_continent": selected_target_continent,
		"target_index": selected_target_player,
	})

func _send_use_strategy() -> void:
	if not _is_my_turn() or game_state != "SelectAction" or selected_strategy_name == "":
		return
	var payload: Dictionary = {"strategy": selected_strategy_name}
	var sm: Dictionary = Risk3DFactory.STRATEGY_META.get(selected_strategy_name, {})
	if bool(sm.get("needs_target_player", false)):
		if selected_target_player <= 0:
			return
		payload["target_index"] = selected_target_player
	if bool(sm.get("needs_target_continent", false)):
		if selected_target_continent == "":
			return
		payload["target_continent"] = selected_target_continent
	AudioManager.sfx_button()
	send_move(Commands.Use_Strategy, payload)

func _get_valid_attack_target_continents(src_c: String) -> Array[String]:
	var res: Array[String] = []
	if src_c == "" or _to_int(my_continents.get(src_c, 0)) <= 0:
		return res

	var candidates: Array = []
	if expand_ignore_adjacency:
		candidates = Risk3DFactory.CONTINENT_META.keys()
	else:
		candidates = (Risk3DFactory.CONTINENT_ADJACENCY.get(src_c, []) as Array).duplicate()
		if not candidates.has(src_c):
			candidates.append(src_c)

	for tc: Variant in candidates:
		var c_str: String = str(tc)
		if not _get_defenders_on_continent(c_str).is_empty():
			res.append(c_str)
	return res

func _get_defenders_on_continent(c_id: String) -> Array[int]:
	var defs: Array[int] = []
	for p_idx: int in range(1, total_players + 1):
		if p_idx == my_player_index:
			continue
		var p_conts: Dictionary = players_state.get(p_idx, {}).get("continents", {})
		if _to_int(p_conts.get(c_id, 0)) > 0:
			defs.append(p_idx)
	return defs

func _get_valid_opponent_targets_for_strategy(strat: String) -> Array[int]:
	var opps: Array[int] = []
	for p_idx: int in range(1, total_players + 1):
		if p_idx == my_player_index:
			continue
		var st: Dictionary = players_state.get(p_idx, {})
		var c_sum: int = _sum_dict_values(st.get("continents", {}) as Dictionary)
		var s_sum: int = _to_int(st.get("strategies_count", 0))
		if strat == "Destroy":
			if c_sum > 0:
				opps.append(p_idx)
		else:
			if c_sum > 0 or s_sum > 0:
				opps.append(p_idx)
	return opps

func _count_my_strategy(strat_name: String) -> int:
	var c: int = 0
	for s: String in my_strategies:
		if s == strat_name:
			c += 1
	return c

# ==============================================================================
# 8. 3D DICE ROLLING & TABLETOP ANIMATIONS
# ==============================================================================

func _spawn_and_roll_3d_dice(atk_dice: Array, def_dice: Array) -> void:
	AudioManager.sfx_dice()

	# Roll directly inside the dedicated 3D Battle Board split-lane Dice Pit when Battle Board is active!
	var pit: Node3D = _battle_board_refs.get("dice_pit", null) if _battle_board_refs.has("dice_pit") else null
	if is_instance_valid(pit) and is_instance_valid(_battle_board_3d) and _battle_board_active:
		for d: Node3D in _battle_dice_nodes_3d:
			if is_instance_valid(d):
				d.queue_free()
		_battle_dice_nodes_3d.clear()

		var win_pairs: int = mini(atk_dice.size(), def_dice.size())
		var atk_sp: float = 0.092 if atk_dice.size() >= 3 else 0.104
		var atk_x0: float = Risk3DFactory.BATTLE_PIT_ATK_CENTER_X - float(maxi(0, atk_dice.size() - 1)) * atk_sp * 0.5
		for i: int in range(atk_dice.size()):
			var val: int = _to_int(atk_dice[i], 1)
			var is_win: bool = (i < win_pairs and val > _to_int(def_dice[i], 0))
			var die: Node3D = Risk3DFactory.build_3d_die(true, _mats, FontHekayat, val)
			pit.add_child(die)
			_battle_dice_nodes_3d.append(die)
			var end_p := Vector3(atk_x0 + float(i) * atk_sp, 0.036 + (0.005 if is_win else 0.0), 0.0)
			_animate_single_3d_die(die, end_p, val, float(i) * 0.09)
			if is_win:
				_attach_battle_die_win_ring(pit, end_p, 0.72 + float(i) * 0.09)

		var def_sp: float = 0.106
		var def_x0: float = Risk3DFactory.BATTLE_PIT_DEF_CENTER_X - float(maxi(0, def_dice.size() - 1)) * def_sp * 0.5
		for i: int in range(def_dice.size()):
			var val: int = _to_int(def_dice[i], 1)
			var is_win: bool = (i < win_pairs and val >= _to_int(atk_dice[i], 99))
			var die: Node3D = Risk3DFactory.build_3d_die(false, _mats, FontHekayat, val)
			pit.add_child(die)
			_battle_dice_nodes_3d.append(die)
			var end_p := Vector3(def_x0 + float(i) * def_sp, 0.036 + (0.005 if is_win else 0.0), 0.0)
			_animate_single_3d_die(die, end_p, val, 0.12 + float(i) * 0.09)
			if is_win:
				_attach_battle_die_win_ring(pit, end_p, 0.84 + float(i) * 0.09)
		return

	if not _table_refs.has("dice_arena"):
		return
	var arena: Node3D = _table_refs["dice_arena"]
	for d: Node3D in _dice_nodes:
		if is_instance_valid(d):
			d.queue_free()
	_dice_nodes.clear()

	arena.visible = true

	if _dice_arena_tween and _dice_arena_tween.is_valid():
		_dice_arena_tween.kill()
	_dice_arena_tween = create_tween()
	_dice_arena_tween.set_parallel(true)
	_dice_arena_tween.tween_property(
		arena,
		"position",
		Vector3(0.0, 0.125, -0.02),
		0.22
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_dice_arena_tween.tween_property(
		arena,
		"scale",
		Vector3(1.18, 1.18, 1.18),
		0.22
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var total_atk: int = atk_dice.size()
	var atk_spacing: float = 0.084
	var atk_start_x: float = -float(max(0, total_atk - 1)) * atk_spacing * 0.5
	for i: int in range(total_atk):
		var val: int = _to_int(atk_dice[i], 1)
		var die: Node3D = Risk3DFactory.build_3d_die(true, _mats, FontHekayat, val)
		arena.add_child(die)
		_dice_nodes.append(die)
		var target_pos: Vector3 = Vector3(atk_start_x + float(i) * atk_spacing, 0.046, -0.048)
		_animate_single_3d_die(die, target_pos, val, float(i) * 0.06)

	var total_def: int = def_dice.size()
	var def_spacing: float = 0.088
	var def_start_x: float = -float(max(0, total_def - 1)) * def_spacing * 0.5
	for i: int in range(total_def):
		var val: int = _to_int(def_dice[i], 1)
		var die: Node3D = Risk3DFactory.build_3d_die(false, _mats, FontHekayat, val)
		arena.add_child(die)
		_dice_nodes.append(die)
		var target_pos: Vector3 = Vector3(def_start_x + float(i) * def_spacing, 0.046, 0.048)
		_animate_single_3d_die(die, target_pos, val, 0.08 + float(i) * 0.06)

	var return_tw: Tween = create_tween()
	return_tw.tween_interval(4.6)
	return_tw.tween_property(arena, "scale", Vector3(0.10, 0.10, 0.10), 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	return_tw.tween_callback(func() -> void:
		if is_instance_valid(arena):
			arena.visible = false
			arena.scale = Vector3.ONE
			arena.position = Vector3(0.0, 0.125, 0.02)
	)

func _attach_battle_die_win_ring(pit: Node3D, die_pos: Vector3, delay_sec: float) -> void:
	if not is_instance_valid(pit):
		return
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.041
	tm.outer_radius = 0.050
	tm.rings = 24
	tm.ring_segments = 8
	ring.mesh = tm
	ring.material_override = Risk3DFactory._get_battle_mat("win_ring", _mats)
	ring.position = Vector3(die_pos.x, 0.004, die_pos.z)
	ring.scale = Vector3(0.2, 0.2, 0.2)
	ring.visible = false
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit.add_child(ring)
	_battle_dice_nodes_3d.append(ring)
	var tw := create_tween()
	tw.tween_interval(delay_sec)
	tw.tween_callback(func() -> void:
		if is_instance_valid(ring):
			ring.visible = true
	)
	tw.tween_property(ring, "scale", Vector3(1.12, 1.0, 1.12), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "scale", Vector3.ONE, 0.14)

func _animate_single_3d_die(die: Node3D, final_pos: Vector3, final_val: int, delay: float) -> void:
	var entry_x: float = -0.11 if final_pos.x < 0.0 else 0.11
	die.position = final_pos + Vector3(entry_x + randf_range(-0.025, 0.025), 0.26, randf_range(-0.04, 0.04))
	var cube_pivot: Node3D = die.get_node_or_null("CubePivot") as Node3D

	var final_rot: Vector3 = Risk3DFactory.get_die_rotation_for_value(final_val)
	if is_instance_valid(cube_pivot):
		cube_pivot.rotation_degrees = Vector3(randf_range(0, 360), randf_range(0, 360), randf_range(0, 360))
	else:
		die.rotation_degrees = Vector3(randf_range(0, 360), randf_range(0, 360), randf_range(0, 360))

	var tw: Tween = create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(die, "position", final_pos, 0.78).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if is_instance_valid(cube_pivot):
		tw.parallel().tween_property(
			cube_pivot,
			"rotation_degrees",
			final_rot + Vector3(720.0, 360.0, 0.0),
			0.74
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		tw.parallel().tween_property(
			die,
			"rotation_degrees",
			final_rot + Vector3(720.0, 360.0, 0.0),
			0.74
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _animate_deck_draw_pulse(draw_type: int) -> void:
	var targets: Array = []
	if draw_type in [1, 3] and _table_refs.has("continent_deck"):
		targets.append(_table_refs["continent_deck"]["stack"])
	if draw_type in [2, 3] and _table_refs.has("strategy_deck"):
		targets.append(_table_refs["strategy_deck"]["stack"])
	for st: Variant in targets:
		if is_instance_valid(st):
			var st_node: Node3D = st as Node3D
			var tw: Tween = create_tween()
			tw.tween_property(st_node, "scale", Vector3(1.12, 1.18, 1.12), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(st_node, "scale", Vector3.ONE, 0.16)

func _pulse_station_change(player_id: int, is_gain: bool, count: int, custom_text: String = "") -> void:
	if not _station_nodes.has(player_id):
		return
	var st: Dictionary = _station_nodes[player_id]
	var root: Node3D = st.get("root", null) as Node3D
	var glow: MeshInstance3D = (st.get("active_glow", null) if is_gain else st.get("target_glow", null)) as MeshInstance3D
	if is_instance_valid(glow):
		glow.visible = true
		var tw_g := create_tween()
		tw_g.tween_property(glow, "scale", Vector3(1.35, 1.0, 1.35), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw_g.tween_property(glow, "scale", Vector3.ONE, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw_g.tween_callback(func() -> void:
			if is_instance_valid(glow):
				glow.visible = false
		)
	if is_instance_valid(root):
		var base_s: Vector3 = root.scale
		var tw_r := create_tween()
		tw_r.tween_property(root, "scale", base_s * 1.06, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_r.tween_property(root, "scale", base_s, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var txt: String = custom_text
	if txt.is_empty() and count > 0:
		txt = ("+%s 🗺️" if is_gain else "-%s 🗺️") % Risk3DFactory.fa_digits(count)
	if not txt.is_empty() and is_instance_valid(_hud_root):
		var pt: Vector2 = _get_battle_bay_screen_pos(player_id)
		var lbl := Label.new()
		lbl.text = txt
		lbl.add_theme_font_override("font", FontHekayat)
		lbl.add_theme_font_size_override("font_size", 26)
		lbl.add_theme_color_override("font_color", Color(0.52, 0.98, 0.62) if is_gain else Color(1.0, 0.46, 0.38))
		lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.95))
		lbl.add_theme_constant_override("outline_size", 5)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.z_index = 160
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.custom_minimum_size = Vector2(180, 0)
		lbl.position = pt - Vector2(90, 34)
		_hud_root.add_child(lbl)
		var tw_l := create_tween()
		tw_l.set_parallel(true)
		tw_l.tween_property(lbl, "position:y", lbl.position.y - 54.0, 0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw_l.tween_property(lbl, "modulate:a", 0.0, 0.55).set_delay(0.35)
		tw_l.chain().tween_callback(func() -> void:
			if is_instance_valid(lbl):
				lbl.queue_free()
		)

func _pulse_battle_bay(player_id: int, is_gain: bool) -> void:
	if not _battle_board_active or not is_instance_valid(_battle_board_3d):
		return
	var bay_key: String = "my_bay" if player_id == my_player_index else "opp_bay"
	var bay_ref: Dictionary = _battle_board_refs.get(bay_key, {})
	var root: Node3D = bay_ref.get("root", null) as Node3D
	if is_instance_valid(root):
		var base_s: Vector3 = root.scale
		var tw := create_tween()
		tw.tween_property(root, "scale", base_s * 1.03, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(root, "scale", base_s, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var pill: MeshInstance3D = bay_ref.get("faction_pill", null) as MeshInstance3D
	if is_instance_valid(pill):
		var base_p: Vector3 = pill.scale
		var tw_p := create_tween()
		tw_p.tween_property(pill, "scale", base_p * 1.35, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw_p.tween_property(pill, "scale", base_p, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

func _animate_station_transfer_cards(
	continent_id: String,
	from_pt: Vector2,
	to_pt: Vector2,
	count: int,
	badge: String,
	accent: Color
) -> void:
	if count <= 0 or not is_instance_valid(_hud_root) or not is_inside_tree():
		return
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var n: int = mini(count, 4)
	var card_sz := Vector2(112, 154)
	var center_pt := Vector2(vp_sz.x * 0.5, vp_sz.y * 0.42)
	for i: int in range(n):
		var card: Control = _build_flying_card_node(continent_id, true, card_sz, badge)
		card.position = from_pt - card_sz * 0.5
		card.scale = Vector2(0.38, 0.38)
		card.modulate = Color(1.0, 1.0, 1.0, 0.0)
		card.z_index = 150
		_hud_root.add_child(card)
		var mid_pt := center_pt + Vector2((float(i) - float(n - 1) * 0.5) * 74.0, -18.0)
		var tw := create_tween()
		if i > 0:
			tw.tween_interval(float(i) * 0.14)
		tw.tween_property(card, "modulate:a", 1.0, 0.16)
		tw.parallel().tween_property(card, "position", mid_pt - card_sz * 0.5, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(card, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.85)
		tw.tween_property(card, "position", to_pt - card_sz * 0.5, 0.40).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(card, "scale", Vector2(0.26, 0.26), 0.40)
		tw.parallel().tween_property(card, "modulate:a", 0.0, 0.34).set_delay(0.10)
		tw.tween_callback(func() -> void:
			if is_instance_valid(card):
				card.queue_free()
		)

func _animate_returned_continent_cards_to_table(from_continent_id: String, count: int, owner_id: int = 0) -> void:
	if count <= 0 or not is_inside_tree():
		return
	var start_pt: Vector2
	if owner_id > 0:
		start_pt = _get_battle_bay_screen_pos(owner_id)
	else:
		var origin_3d: Vector3 = _continent_nodes[from_continent_id]["base_pos"] + Vector3(0.0, 0.04, 0.0) if _continent_nodes.has(from_continent_id) else Vector3(0.0, 0.08, 0.0)
		start_pt = _project_3d_to_hud(origin_3d, Vector2(0.5, 0.45))
	var end_pt: Vector2 = _get_deck_screen_pos(true)
	_animate_station_transfer_cards(from_continent_id, start_pt, end_pt, count, "تسلیم شد!", Color(0.96, 0.36, 0.30))
	if owner_id > 0:
		_pulse_station_change(owner_id, false, count)
		_pulse_battle_bay(owner_id, false)
	var tw := create_tween()
	tw.tween_interval(0.85)
	tw.tween_callback(func() -> void:
		_animate_deck_draw_pulse(1)
		_refresh_3d_decks()
	)

# ==============================================================================
# 8B. COLLECTIBLE CARD DRAW & CAPTURE REVEAL ANIMATIONS (LOCAL + OPPONENTS)
# ==============================================================================

func _card_display_meta(card_id: String) -> Dictionary:
	if Risk3DFactory.CONTINENT_META.has(card_id):
		return {
			"kind": "continent",
			"kind_fa": "کارت قاره",
			"title_fa": str(Risk3DFactory.CONTINENT_META[card_id].get("fa", card_id)),
			"icon": "🗺️",
			"accent": RiskMaterials.CONTINENT_COLORS.get(card_id, Color(0.18, 0.58, 0.36)),
			"art_path": "res://assets/images/cards/risk_continent_%s.png" % card_id.to_lower(),
		}
	var s_meta: Dictionary = Risk3DFactory.STRATEGY_META.get(card_id, {})
	return {
		"kind": "strategy",
		"kind_fa": "کارت استراتژی",
		"title_fa": str(s_meta.get("fa", card_id)),
		"icon": str(s_meta.get("icon", "⚡")),
		"accent": s_meta.get("color", Color(0.72, 0.22, 0.24)),
		"art_path": "res://assets/images/cards/risk_%s.png" % card_id.to_lower(),
	}

func _project_3d_to_hud(world_pos: Vector3, fallback_uv: Vector2) -> Vector2:
	var vp: Viewport = get_viewport()
	var vp_sz: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(720, 1280)
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if is_instance_valid(cam) and not cam.is_position_behind(world_pos):
			var p: Vector2 = cam.unproject_position(world_pos)
			return Vector2(clampf(p.x, 40.0, vp_sz.x - 40.0), clampf(p.y, 40.0, vp_sz.y - 40.0))
	return Vector2(vp_sz.x * fallback_uv.x, vp_sz.y * fallback_uv.y)

func _get_deck_screen_pos(is_continent: bool) -> Vector2:
	var key: String = "continent_deck" if is_continent else "strategy_deck"
	var fb: Vector2 = Vector2(0.24, 0.25) if is_continent else Vector2(0.76, 0.25)
	if _table_refs.has(key) and is_instance_valid(_table_refs[key].get("root", null)):
		return _project_3d_to_hud((_table_refs[key]["root"] as Node3D).global_position + Vector3(0.0, 0.04, 0.0), fb)
	return _project_3d_to_hud(Vector3(-0.40 if is_continent else 0.40, 0.09, -0.535), fb)

func _get_station_screen_pos(p_idx: int) -> Vector2:
	var fb: Vector2 = Vector2(0.50, 0.68) if p_idx == my_player_index else Vector2(0.50, 0.22)
	if _station_nodes.has(p_idx) and is_instance_valid(_station_nodes[p_idx].get("root", null)):
		return _project_3d_to_hud((_station_nodes[p_idx]["root"] as Node3D).global_position + Vector3(0.0, 0.03, 0.0), fb)
	return _project_3d_to_hud(Vector3(0.0, 0.08, 0.51 if p_idx == my_player_index else -0.535), fb)

func _get_battle_bay_screen_pos(player_id: int) -> Vector2:
	if _battle_board_active and is_instance_valid(_battle_board_3d):
		var bay_key: String = "my_bay" if player_id == my_player_index else "opp_bay"
		var bay_ref: Dictionary = _battle_board_refs.get(bay_key, {})
		var bay_root: Node3D = bay_ref.get("root", null) as Node3D
		if is_instance_valid(bay_root):
			var fb: Vector2 = Vector2(0.50, 0.72) if bay_key == "my_bay" else Vector2(0.50, 0.28)
			return _project_3d_to_hud(bay_root.global_position + Vector3(0.0, 0.06, 0.0), fb)
	return _get_station_screen_pos(player_id)

func _build_flying_card_node(card_id: String, face_up: bool, card_sz: Vector2, badge_override: String = "") -> Control:
	var meta: Dictionary = _card_display_meta(card_id) if not card_id.is_empty() else {
		"kind": "strategy",
		"kind_fa": "کارت مخفی",
		"title_fa": "استراتژی",
		"icon": "⚡",
		"accent": Color(0.56, 0.16, 0.18),
		"art_path": "res://assets/images/cards/back_risk.png",
	}
	var accent: Color = meta["accent"]
	var card := Panel.new()
	card.size = card_sz
	card.custom_minimum_size = card_sz
	card.pivot_offset = card_sz * 0.5
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.z_index = 145
	card.clip_contents = true

	var sb := StyleBoxFlat.new()
	sb.bg_color = (accent.darkened(0.42)) if face_up else Color(0.18, 0.09, 0.07, 0.98)
	sb.border_color = Color(0.98, 0.84, 0.36) if face_up else Color(0.84, 0.64, 0.28)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	if not _is_mobile_gpu:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(0, 4)
	card.add_theme_stylebox_override("panel", sb)

	var tex_path: String = str(meta["art_path"]) if face_up else "res://assets/images/cards/back_risk.png"
	if ResourceLoader.exists(tex_path):
		var tr := TextureRect.new()
		tr.texture = load(tex_path) as Texture2D
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 4
		tr.offset_top = 4
		tr.offset_right = -4
		tr.offset_bottom = -4
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(tr)

	if face_up:
		var badge_txt: String = badge_override if not badge_override.is_empty() else str(meta["kind_fa"])
		var top_pill := PanelContainer.new()
		top_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tp_sb := StyleBoxFlat.new()
		tp_sb.bg_color = Color(0.06, 0.04, 0.03, 0.86)
		tp_sb.border_color = accent.lightened(0.32)
		tp_sb.set_border_width_all(1)
		tp_sb.set_corner_radius_all(8)
		tp_sb.content_margin_left = 6
		tp_sb.content_margin_right = 6
		tp_sb.content_margin_top = 2
		tp_sb.content_margin_bottom = 2
		top_pill.add_theme_stylebox_override("panel", tp_sb)
		top_pill.position = Vector2(6, 6)
		var tp_lbl := Label.new()
		tp_lbl.text = badge_txt
		tp_lbl.add_theme_font_override("font", FontHekayat)
		tp_lbl.add_theme_font_size_override("font_size", 15 if card_sz.x < 100.0 else 18)
		tp_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68))
		tp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_pill.add_child(tp_lbl)
		card.add_child(top_pill)

		var foot := PanelContainer.new()
		foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f_sb := StyleBoxFlat.new()
		f_sb.bg_color = Color(0.05, 0.035, 0.025, 0.90)
		f_sb.border_color = Color(0.96, 0.80, 0.34, 0.85)
		f_sb.set_border_width_all(1)
		f_sb.set_corner_radius_all(8)
		f_sb.content_margin_left = 6
		f_sb.content_margin_right = 6
		f_sb.content_margin_top = 3
		f_sb.content_margin_bottom = 3
		foot.add_theme_stylebox_override("panel", f_sb)
		foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		foot.offset_left = 5
		foot.offset_right = -5
		foot.offset_top = -(28.0 if card_sz.x < 100.0 else 36.0)
		foot.offset_bottom = -5
		var fl := Label.new()
		fl.text = "%s %s" % [str(meta["icon"]), str(meta["title_fa"])]
		fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fl.add_theme_font_override("font", FontHekayat)
		fl.add_theme_font_size_override("font_size", 16 if card_sz.x < 100.0 else 19)
		fl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88))
		fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		foot.add_child(fl)
		card.add_child(foot)

	return card

func _animate_local_draw_reveal(drawn_cards: Array, _draw_type: int, origin_override: Vector2 = Vector2(-1, -1), badge_override: String = "") -> void:
	if drawn_cards.is_empty() or not is_instance_valid(_hud_root) or not is_inside_tree():
		return
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var n: int = mini(drawn_cards.size(), 4)
	var max_card_w: float = (vp_sz.x - 56.0 - float(n - 1) * 18.0) / float(maxi(1, n))
	var card_w: float = clampf(minf(176.0, max_card_w), 120.0, 176.0)
	var card_sz := Vector2(card_w, roundf(card_w * 1.38))
	var gap: float = 18.0
	var total_w: float = float(n) * card_sz.x + float(n - 1) * gap
	var start_x: float = (vp_sz.x - total_w) * 0.5
	var center_y: float = vp_sz.y * 0.39 - card_sz.y * 0.5
	var hand_target := Vector2(vp_sz.x * 0.5, vp_sz.y * 0.85)

	# Non-blocking warm spotlight backdrop so big revealed cards pop clearly off the map
	var spotlight := ColorRect.new()
	spotlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	spotlight.color = Color(0.03, 0.02, 0.015, 0.0)
	spotlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spotlight.z_index = 140
	_hud_root.add_child(spotlight)
	var sp_tw := create_tween()
	sp_tw.tween_property(spotlight, "color:a", 0.42, 0.28)
	sp_tw.tween_interval(2.70 + float(n - 1) * 0.20)
	sp_tw.tween_property(spotlight, "color:a", 0.0, 0.40)
	sp_tw.tween_callback(func() -> void:
		if is_instance_valid(spotlight):
			spotlight.queue_free()
	)

	for i: int in range(n):
		var cid: String = str(drawn_cards[i])
		var meta: Dictionary = _card_display_meta(cid)
		var is_cont: bool = (str(meta["kind"]) == "continent")
		var from_pt: Vector2 = origin_override if origin_override.x >= 0.0 else _get_deck_screen_pos(is_cont)
		var spot := Vector2(start_x + float(i) * (card_sz.x + gap), center_y)
		var delay_s: float = float(i) * 0.20

		var back_card: Control = _build_flying_card_node("", false, card_sz)
		back_card.position = from_pt - card_sz * 0.5
		back_card.scale = Vector2(0.32, 0.32)
		_hud_root.add_child(back_card)

		var face_card: Control = _build_flying_card_node(cid, true, card_sz, badge_override)
		face_card.position = spot
		face_card.scale = Vector2(0.02, 1.0)
		face_card.visible = false
		_hud_root.add_child(face_card)

		var tw := create_tween()
		if delay_s > 0.0:
			tw.tween_interval(delay_s)
		tw.tween_property(back_card, "position", spot, 0.44).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(back_card, "scale", Vector2.ONE, 0.44).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(back_card, "scale:x", 0.02, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_callback(func() -> void:
			if is_instance_valid(back_card):
				back_card.queue_free()
			if is_instance_valid(face_card):
				face_card.visible = true
			CardTabletopFX.sfx("card_flip")
		)
		tw.tween_property(face_card, "scale:x", 1.06, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(face_card, "scale", Vector2.ONE, 0.14)
		tw.tween_interval(2.15)
		tw.tween_property(face_card, "position", hand_target - card_sz * 0.5, 0.44).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(face_card, "scale", Vector2(0.30, 0.30), 0.44)
		tw.parallel().tween_property(face_card, "modulate:a", 0.0, 0.38).set_delay(0.10)
		tw.tween_callback(func() -> void:
			if is_instance_valid(face_card):
				face_card.queue_free()
		)

func _animate_opponent_draw_cards(gid: int, dtype: int, public_drawn_continents: Array) -> void:
	if not is_instance_valid(_hud_root) or not is_inside_tree():
		return
	var target_pt: Vector2 = _get_station_screen_pos(gid)
	var items: Array[Dictionary] = []
	for c_var: Variant in public_drawn_continents:
		items.append({"id": str(c_var), "face_up": true, "is_cont": true})
	var expected_total: int = 1 if dtype == 4 else 2
	var strat_missing: int = maxi(0, expected_total - items.size())
	if dtype == 1 and items.is_empty():
		items.append({"id": "", "face_up": false, "is_cont": true})
		items.append({"id": "", "face_up": false, "is_cont": true})
	else:
		for _si: int in range(strat_missing):
			items.append({"id": "", "face_up": false, "is_cont": false})

	var card_sz := Vector2(116, 162)
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	for i: int in range(mini(items.size(), 3)):
		var info: Dictionary = items[i]
		var from_pt: Vector2 = _get_deck_screen_pos(bool(info["is_cont"]))
		var mid_pt := Vector2(
			clampf(vp_sz.x * 0.5 + (float(i) - 0.5) * 136.0, 80.0, vp_sz.x - 80.0),
			clampf(vp_sz.y * 0.31, 140.0, vp_sz.y * 0.52)
		)
		var badge: String = _get_player_name(gid) if bool(info["face_up"]) else ""
		var card: Control = _build_flying_card_node(str(info["id"]), bool(info["face_up"]), card_sz, badge)
		card.position = from_pt - card_sz * 0.5
		card.scale = Vector2(0.42, 0.42)
		_hud_root.add_child(card)
		var tw := create_tween()
		if i > 0:
			tw.tween_interval(float(i) * 0.22)
		tw.tween_property(card, "position", mid_pt - card_sz * 0.5, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(card, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(1.45 if bool(info["face_up"]) else 1.05)
		tw.tween_property(card, "position", target_pt - card_sz * 0.5, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(card, "scale", Vector2(0.28, 0.28), 0.42)
		tw.parallel().tween_property(card, "modulate:a", 0.0, 0.34).set_delay(0.10)
		tw.tween_callback(func() -> void:
			if is_instance_valid(card):
				card.queue_free()
		)

func _animate_tactic_card_play(actor_id: int, card_id: String, caption: String) -> void:
	if card_id.is_empty() or not is_instance_valid(_hud_root) or not is_inside_tree():
		return
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var from_pt: Vector2 = _get_station_screen_pos(actor_id)
	var card_sz := Vector2(148, 204)
	var center_pt := Vector2(vp_sz.x * 0.5, vp_sz.y * 0.40)
	var target_pt: Vector2 = _combat_clash_panel.get_global_rect().get_center() if (is_instance_valid(_combat_clash_panel) and _combat_clash_panel.visible) else center_pt

	var badge: String = _get_player_name(actor_id)
	var card: Control = _build_flying_card_node(card_id, true, card_sz, badge)
	card.position = from_pt - card_sz * 0.5
	card.scale = Vector2(0.36, 0.36)
	card.z_index = 152
	_hud_root.add_child(card)

	var cap_pill := PanelContainer.new()
	cap_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_pill.z_index = 153
	var cp_sb := StyleBoxFlat.new()
	cp_sb.bg_color = Color(0.07, 0.045, 0.03, 0.94)
	cp_sb.border_color = Color(0.98, 0.84, 0.34)
	cp_sb.set_border_width_all(2)
	cp_sb.set_corner_radius_all(12)
	cp_sb.content_margin_left = 14
	cp_sb.content_margin_right = 14
	cp_sb.content_margin_top = 6
	cp_sb.content_margin_bottom = 6
	cap_pill.add_theme_stylebox_override("panel", cp_sb)
	var cap_lbl := Label.new()
	cap_lbl.text = caption
	cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap_lbl.add_theme_font_override("font", FontHekayat)
	cap_lbl.add_theme_font_size_override("font_size", 22)
	cap_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.80))
	cap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_pill.add_child(cap_lbl)
	cap_pill.position = Vector2(vp_sz.x * 0.5 - 160.0, center_pt.y + card_sz.y * 0.5 + 10.0)
	cap_pill.custom_minimum_size = Vector2(320.0, 0.0)
	cap_pill.modulate.a = 0.0
	_hud_root.add_child(cap_pill)

	CardTabletopFX.sfx("card_snap")
	var tw := create_tween()
	tw.tween_property(card, "position", center_pt - card_sz * 0.5, 0.40).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(card, "scale", Vector2(1.06, 1.06), 0.40).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(cap_pill, "modulate:a", 1.0, 0.28).set_delay(0.12)
	tw.tween_property(card, "scale", Vector2.ONE, 0.14)
	tw.tween_interval(1.65)
	tw.tween_property(card, "position", target_pt - card_sz * 0.5, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(card, "scale", Vector2(0.28, 0.28), 0.38)
	tw.parallel().tween_property(card, "modulate:a", 0.0, 0.32).set_delay(0.10)
	tw.parallel().tween_property(cap_pill, "modulate:a", 0.0, 0.26)
	tw.tween_callback(func() -> void:
		if is_instance_valid(card):
			card.queue_free()
		if is_instance_valid(cap_pill):
			cap_pill.queue_free()
	)

func _build_clash_side_card(
	player_id: int,
	role_label: String,
	continent_id: String,
	cont_count: int,
	army_count: int,
	canon_bonus: int,
	dice_count: int
) -> Control:
	var f_col: Color = RiskMaterials.FACTION_COLORS.get(player_id, Color(0.92, 0.78, 0.36))
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = f_col.darkened(0.68)
	sb.border_color = f_col.lightened(0.18)
	sb.set_border_width_all(2)
	sb.border_width_top = 4
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)

	var name_l := Label.new()
	name_l.text = "%s • %s" % [role_label, _get_player_name(player_id)]
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.add_theme_font_override("font", FontHekayat)
	name_l.add_theme_font_size_override("font_size", 19)
	name_l.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
	name_l.clip_text = true
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(name_l)

	var loc_l := Label.new()
	loc_l.text = "%s  •  🎲 %s تاس" % [_continent_fa(continent_id), Risk3DFactory.fa_digits(dice_count)]
	loc_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loc_l.add_theme_font_override("font", FontHekayat)
	loc_l.add_theme_font_size_override("font_size", 18)
	loc_l.add_theme_color_override("font_color", Color(1.0, 0.90, 0.44))
	loc_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(loc_l)

	var chips_row := HBoxContainer.new()
	chips_row.alignment = BoxContainer.ALIGNMENT_CENTER
	chips_row.add_theme_constant_override("separation", 5)
	chips_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(chips_row)

	var chip_specs: Array[Dictionary] = [
		{"txt": "🗺️ ×%s" % Risk3DFactory.fa_digits(cont_count), "bg": Color(0.14, 0.30, 0.22, 0.94), "bd": Color(0.45, 0.88, 0.60)},
	]
	if army_count > 0:
		chip_specs.append({"txt": "⚔️ +%s ارتش" % Risk3DFactory.fa_digits(army_count), "bg": Color(0.42, 0.16, 0.14, 0.96), "bd": Color(0.98, 0.56, 0.38)})
	if canon_bonus > 0:
		chip_specs.append({"txt": "🎯 +%s توپ" % Risk3DFactory.fa_digits(canon_bonus), "bg": Color(0.40, 0.28, 0.08, 0.96), "bd": Color(1.0, 0.86, 0.32)})

	for cs: Dictionary in chip_specs:
		var cp := PanelContainer.new()
		cp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var c_sb := StyleBoxFlat.new()
		c_sb.bg_color = cs["bg"]
		c_sb.border_color = cs["bd"]
		c_sb.set_border_width_all(1)
		c_sb.set_corner_radius_all(7)
		c_sb.content_margin_left = 6
		c_sb.content_margin_right = 6
		c_sb.content_margin_top = 1
		c_sb.content_margin_bottom = 1
		cp.add_theme_stylebox_override("panel", c_sb)
		var cl := Label.new()
		cl.text = str(cs["txt"])
		cl.add_theme_font_override("font", FontHekayat)
		cl.add_theme_font_size_override("font_size", 17)
		cl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90))
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cp.add_child(cl)
		chips_row.add_child(cp)

	return panel

func _build_battle_bay_panel(is_mine: bool) -> Dictionary:
	var bay := PanelContainer.new()
	bay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f_col: Color = RiskMaterials.FACTION_COLORS.get(my_player_index, Color(0.24, 0.56, 0.88)) if is_mine else Color(0.84, 0.24, 0.24)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.045, 0.032, 0.92)
	sb.border_color = f_col.lightened(0.18)
	sb.set_border_width_all(2)
	sb.border_width_top = 4 if not is_mine else 2
	sb.border_width_bottom = 4 if is_mine else 2
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	if not _is_mobile_gpu:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(0, 4)
	bay.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bay.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hdr)

	var dice_pill_panel := PanelContainer.new()
	dice_pill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dp_sb := StyleBoxFlat.new()
	dp_sb.bg_color = Color(0.32, 0.20, 0.06, 0.96)
	dp_sb.border_color = Color(1.0, 0.86, 0.34)
	dp_sb.set_border_width_all(1)
	dp_sb.set_corner_radius_all(9)
	dp_sb.content_margin_left = 8
	dp_sb.content_margin_right = 8
	dp_sb.content_margin_top = 2
	dp_sb.content_margin_bottom = 2
	dice_pill_panel.add_theme_stylebox_override("panel", dp_sb)
	hdr.add_child(dice_pill_panel)

	var dice_lbl := Label.new()
	dice_lbl.text = "🎲 ۳ تاس"
	dice_lbl.add_theme_font_override("font", FontHekayat)
	dice_lbl.add_theme_font_size_override("font_size", 19)
	dice_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.48))
	dice_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dice_pill_panel.add_child(dice_lbl)

	var title_lbl := Label.new()
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title_lbl.clip_text = true
	title_lbl.add_theme_font_override("font", FontHekayat)
	title_lbl.add_theme_font_size_override("font_size", 21)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(title_lbl)

	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.custom_minimum_size = Vector2(0, 118)
	sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sc)

	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc.add_child(row)

	return {"panel": bay, "title": title_lbl, "dice": dice_lbl, "row": row}

func _build_battle_table_stage() -> void:
	_battle_stage_root = Control.new()
	_battle_stage_root.name = "BattleTableStage"
	_battle_stage_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_battle_stage_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_stage_root.visible = false
	_battle_stage_root.z_index = 2
	_hud_root.add_child(_battle_stage_root)

	# Upper Opponent Battle Bay (always opponent, matching world map -Z!)
	var opp_info: Dictionary = _build_battle_bay_panel(false)
	_battle_opp_bay = opp_info["panel"]
	_battle_opp_header_lbl = opp_info["title"]
	_battle_opp_dice_pill = opp_info["dice"]
	_battle_opp_cards_hbox = opp_info["row"]
	_battle_opp_bay.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_battle_opp_bay.offset_left = 12
	_battle_opp_bay.offset_right = -12
	_battle_opp_bay.offset_top = 216
	_battle_opp_bay.offset_bottom = 386
	_battle_stage_root.add_child(_battle_opp_bay)

	# Center Open Brass Frame around the REAL 3D Tumbling Dice Arena (100% transparent inside!)
	_battle_dice_frame = Panel.new()
	_battle_dice_frame.name = "BattleDiceWindowFrame"
	_battle_dice_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_dice_frame.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_battle_dice_frame.offset_left = 26
	_battle_dice_frame.offset_right = -26
	_battle_dice_frame.offset_top = 398
	_battle_dice_frame.offset_bottom = 660
	var df_sb := StyleBoxFlat.new()
	df_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	df_sb.border_color = Color(0.96, 0.80, 0.34, 0.82)
	df_sb.set_border_width_all(2)
	df_sb.set_corner_radius_all(20)
	_battle_dice_frame.add_theme_stylebox_override("panel", df_sb)
	_battle_stage_root.add_child(_battle_dice_frame)

	_battle_dice_compare_row = HBoxContainer.new()
	_battle_dice_compare_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_battle_dice_compare_row.offset_left = 8
	_battle_dice_compare_row.offset_right = -8
	_battle_dice_compare_row.offset_top = -42
	_battle_dice_compare_row.offset_bottom = -6
	_battle_dice_compare_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_battle_dice_compare_row.add_theme_constant_override("separation", 8)
	_battle_dice_compare_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_dice_frame.add_child(_battle_dice_compare_row)

	# Lower Player Battle Bay (always YOU, matching world map +Z!)
	var my_info: Dictionary = _build_battle_bay_panel(true)
	_battle_my_bay = my_info["panel"]
	_battle_my_header_lbl = my_info["title"]
	_battle_my_dice_pill = my_info["dice"]
	_battle_my_cards_hbox = my_info["row"]
	_battle_my_bay.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_battle_my_bay.offset_left = 12
	_battle_my_bay.offset_right = -12
	_battle_my_bay.offset_top = 670
	_battle_my_bay.offset_bottom = 840
	_battle_stage_root.add_child(_battle_my_bay)

func _set_battle_camera_mode(active: bool) -> void:
	if _battle_cam_active == active:
		return
	_battle_cam_active = active
	var table: Node = get_tree().get_first_node_in_group("cafe_table")
	if not is_instance_valid(table):
		table = get_tree().root.find_child("CafeTable", true, false)
	if is_instance_valid(table):
		if "target_distance" in table:
			table.target_distance = 2.18 if active else camera_distance
		if "target_pitch" in table:
			table.target_pitch = -1.24 if active else camera_pitch
	if _table_refs.has("dice_arena") and is_instance_valid(_table_refs["dice_arena"]):
		var arena: Node3D = _table_refs["dice_arena"]
		if active:
			arena.visible = true
			var tw := create_tween().set_parallel(true)
			tw.tween_property(arena, "position", Vector3(0.0, 0.14, -0.02), 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(arena, "scale", Vector3(1.12, 1.12, 1.12), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		elif _battle_hold_timer <= 0.0 and _dice_nodes.is_empty():
			arena.visible = false
			arena.scale = Vector3.ONE
			arena.position = Vector3(0.0, 0.125, 0.02)

func _populate_battle_bay_cards(
	bay_panel: PanelContainer,
	header_lbl: Label,
	dice_lbl: Label,
	row: HBoxContainer,
	player_id: int,
	role_label: String,
	continent_id: String,
	cont_count: int,
	army_count: int,
	canon_bonus: int,
	dice_count: int,
	prev_army_count: int
) -> void:
	var f_col: Color = RiskMaterials.FACTION_COLORS.get(player_id, Color(0.92, 0.78, 0.36))
	if is_instance_valid(bay_panel):
		var sb := bay_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.border_color = f_col.lightened(0.22)
	if is_instance_valid(header_lbl):
		header_lbl.text = "%s • %s (%s)" % [role_label, _get_player_name(player_id), _continent_fa(continent_id)]
	if is_instance_valid(dice_lbl):
		dice_lbl.text = "🎲 %s تاس%s" % [Risk3DFactory.fa_digits(dice_count), ("  🎯+%s" % Risk3DFactory.fa_digits(canon_bonus)) if canon_bonus > 0 else ""]
	if not is_instance_valid(row):
		return
	for ch: Node in row.get_children():
		ch.queue_free()

	# 1. Stacked Continent Card (with depth shadow card when count > 1)
	var cont_wrap := Control.new()
	cont_wrap.custom_minimum_size = Vector2(88, 114)
	cont_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if cont_count > 1:
		var back_shadow := Panel.new()
		back_shadow.position = Vector2(5, 4)
		back_shadow.size = Vector2(80, 108)
		back_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bs_sb := StyleBoxFlat.new()
		bs_sb.bg_color = Color(0.14, 0.10, 0.06, 0.95)
		bs_sb.border_color = Color(0.84, 0.66, 0.30, 0.85)
		bs_sb.set_border_width_all(2)
		bs_sb.set_corner_radius_all(10)
		back_shadow.add_theme_stylebox_override("panel", bs_sb)
		cont_wrap.add_child(back_shadow)
	var c_card: Control = _build_flying_card_node(continent_id, true, Vector2(80, 108), "×%s" % Risk3DFactory.fa_digits(cont_count))
	c_card.position = Vector2(0, 0)
	c_card.z_index = 2
	cont_wrap.add_child(c_card)
	row.add_child(cont_wrap)

	# Divider between Continent stack and Army Queue
	var sep := VSeparator.new()
	sep.modulate = Color(0.96, 0.82, 0.36, 0.45)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(sep)

	# 2. Live Army Reinforcement Card Queue
	if army_count <= 0:
		var ghost := PanelContainer.new()
		ghost.custom_minimum_size = Vector2(74, 100)
		ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var g_sb := StyleBoxFlat.new()
		g_sb.bg_color = Color(0.10, 0.075, 0.055, 0.55)
		g_sb.border_color = Color(0.82, 0.68, 0.40, 0.38)
		g_sb.set_border_width_all(2)
		g_sb.set_corner_radius_all(10)
		ghost.add_theme_stylebox_override("panel", g_sb)
		var g_lbl := Label.new()
		g_lbl.text = "صف\nارتش"
		g_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		g_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		g_lbl.add_theme_font_override("font", FontHekayat)
		g_lbl.add_theme_font_size_override("font_size", 17)
		g_lbl.add_theme_color_override("font_color", Color(0.85, 0.78, 0.62, 0.55))
		g_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ghost.add_child(g_lbl)
		row.add_child(ghost)
	else:
		var card_sz: Vector2 = Vector2(68, 94)
		if army_count > 6:
			card_sz = Vector2(56, 78)
		for ai: int in range(army_count):
			var a_card: Control = _build_flying_card_node("Army", true, card_sz, "+۱" if army_count == 1 else "سپر %s" % Risk3DFactory.fa_digits(ai + 1))
			a_card.custom_minimum_size = card_sz
			a_card.z_index = 2
			row.add_child(a_card)
			if prev_army_count >= 0 and ai >= prev_army_count:
				CardTabletopFX.pop_bounce(a_card, 0.55, 0.24)

	# 3. Active Canon Tactic Card Slot (lit up when Canon is played in this battle!)
	if canon_bonus > 0:
		var t_card: Control = _build_flying_card_node("Canon", true, Vector2(68, 94), "+%s 🎯" % Risk3DFactory.fa_digits(canon_bonus))
		t_card.custom_minimum_size = Vector2(68, 94)
		t_card.z_index = 3
		row.add_child(t_card)

func _refresh_battle_dice_compare_row() -> void:
	if not is_instance_valid(_battle_dice_compare_row):
		return
	for ch: Node in _battle_dice_compare_row.get_children():
		ch.queue_free()
	if _battle_last_atk_dice.is_empty() or _battle_last_def_dice.is_empty():
		return
	var pairs: int = mini(_battle_last_atk_dice.size(), _battle_last_def_dice.size())
	for i: int in range(pairs):
		var a_v: int = _to_int(_battle_last_atk_dice[i])
		var d_v: int = _to_int(_battle_last_def_dice[i])
		var atk_won: bool = (a_v > d_v)
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color(0.14, 0.36, 0.22, 0.94) if atk_won else Color(0.42, 0.14, 0.14, 0.94)
		psb.border_color = Color(0.48, 0.96, 0.64) if atk_won else Color(0.98, 0.56, 0.44)
		psb.set_border_width_all(2)
		psb.set_corner_radius_all(10)
		psb.content_margin_left = 10
		psb.content_margin_right = 10
		psb.content_margin_top = 3
		psb.content_margin_bottom = 3
		pill.add_theme_stylebox_override("panel", psb)
		var lbl := Label.new()
		lbl.text = "%s %s %s  %s" % [
			Risk3DFactory.fa_digits(a_v),
			">" if atk_won else ("=" if a_v == d_v else "<"),
			Risk3DFactory.fa_digits(d_v),
			"مهاجم ✓" if atk_won else "مدافع ✓",
		]
		lbl.add_theme_font_override("font", FontHekayat)
		lbl.add_theme_font_size_override("font_size", 19)
		lbl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(lbl)
		_battle_dice_compare_row.add_child(pill)

func _refresh_live_combat_clash_panel(in_combat: bool) -> void:
	var has_active_battle: bool = (in_combat and not active_attack.is_empty()) or (_battle_hold_timer > 0.0 and not _battle_last_snapshot.is_empty())
	if is_instance_valid(_battle_view_toggle_btn):
		_battle_view_toggle_btn.visible = has_active_battle
		_battle_view_toggle_btn.text = "🗺️ نقشه" if _battle_view_enabled else "⚔️ میدان نبرد"

	if is_instance_valid(_battle_stage_root):
		_battle_stage_root.visible = false

	if not has_active_battle:
		if is_instance_valid(_combat_clash_panel):
			_combat_clash_panel.visible = false
		_last_clash_signature = ""
		_prev_my_queue_count = -1
		_prev_opp_queue_count = -1
		_battle_last_canceled = false
		_animate_dual_board_transition(false)
		_set_battle_camera_mode(false)
		for d: Node3D in _battle_dice_nodes_3d:
			if is_instance_valid(d):
				d.queue_free()
		_battle_dice_nodes_3d.clear()
		if _battle_board_refs.has("compare_lbl") and is_instance_valid(_battle_board_refs["compare_lbl"]):
			(_battle_board_refs["compare_lbl"] as Label3D).text = ""
		if _battle_board_refs.has("compare_bg") and is_instance_valid(_battle_board_refs["compare_bg"]):
			(_battle_board_refs["compare_bg"] as Node3D).visible = false
		for bay_k: String in ["opp_bay", "my_bay"]:
			var br: Dictionary = _battle_board_refs.get(bay_k, {})
			var tr: Node3D = br.get("tactic_root", null) as Node3D
			if is_instance_valid(tr):
				tr.set_meta("active_tactic", "")
				for ch: Node in tr.get_children():
					ch.queue_free()
			var tl: Label3D = br.get("tactic_lbl", null) as Label3D
			if is_instance_valid(tl):
				tl.visible = true
			var tb: Node3D = br.get("turn_bar", null) as Node3D
			if is_instance_valid(tb):
				tb.visible = false
		if is_instance_valid(_combat_banner_panel) and is_instance_valid(_top_strip):
			_combat_banner_panel.offset_top = _top_strip.offset_top + 46.0
		return

	var b_src: Dictionary = active_attack if (in_combat and not active_attack.is_empty()) else _battle_last_snapshot
	var atk_id: int = _to_int(b_src.get("attacker_id", _active_turn))
	var def_id: int = _to_int(b_src.get("defender_id", 0))
	var src_c: String = str(b_src.get("source_continent", ""))
	var tgt_c: String = str(b_src.get("target_continent", ""))
	var atk_c_cnt: int = _to_int(players_state.get(atk_id, {}).get("continents", {}).get(src_c, 0))
	var def_c_cnt: int = _to_int(players_state.get(def_id, {}).get("continents", {}).get(tgt_c, 0))
	if b_src.has("attacker_active_cards"):
		atk_c_cnt = _to_int(b_src.get("attacker_active_cards", atk_c_cnt))
	if b_src.has("defender_active_cards"):
		def_c_cnt = _to_int(b_src.get("defender_active_cards", def_c_cnt))
	var atk_army: int = _to_int(b_src.get("attacker_army", 0))
	var def_army: int = _to_int(b_src.get("defender_army", 0))
	var atk_canon: int = _to_int(b_src.get("attacker_canon_bonus", 0))
	var def_canon: int = _to_int(b_src.get("defender_canon_bonus", 0))

	if in_combat and game_state == "AttackerArmy" and atk_id == my_player_index:
		atk_army += selected_army_commit
	elif in_combat and game_state == "DefenderArmy" and def_id == my_player_index:
		def_army += selected_army_commit

	var atk_dice: int = clampi(atk_c_cnt + atk_army, 1, 3)
	var def_dice: int = clampi(def_c_cnt + def_army, 1, 2)

	# Switch between TRUE 3D BATTLE DUEL BOARD (Battleship-style!) and World Map peek!
	if _battle_view_enabled and is_instance_valid(_battle_board_3d):
		if is_instance_valid(_combat_clash_panel):
			_combat_clash_panel.visible = false
		_set_battle_camera_mode(false)
		_animate_dual_board_transition(true)
		if _table_refs.has("dice_arena") and is_instance_valid(_table_refs["dice_arena"]):
			_table_refs["dice_arena"].visible = false

		var i_am_atk: bool = (atk_id == my_player_index)
		var i_am_def: bool = (def_id == my_player_index)
		var opp_is_atk: bool = not i_am_atk
		var opp_pid: int = def_id if i_am_atk else atk_id
		var my_pid: int = atk_id if i_am_atk else def_id
		var opp_army_v: int = def_army if i_am_atk else atk_army
		var my_army_v: int = atk_army if i_am_atk else def_army
		var bottom_role_txt: String = "⚔️ مهاجم (شما)" if i_am_atk else ("🛡️ مدافع (شما)" if i_am_def else "🛡️ مدافع")

		var opp_acting: bool = in_combat and ((opp_is_atk and game_state in ["AttackerArmy", "Attack"]) or (not opp_is_atk and game_state == "DefenderArmy"))
		var my_acting: bool = in_combat and ((i_am_atk and game_state in ["AttackerArmy", "Attack"]) or (not i_am_atk and game_state == "DefenderArmy"))

		if _battle_board_refs.has("vs_left") and is_instance_valid(_battle_board_refs["vs_left"]):
			(_battle_board_refs["vs_left"] as Label3D).text = "⚔️ مهاجم\n%s" % _get_player_name(atk_id)
		if _battle_board_refs.has("vs_right") and is_instance_valid(_battle_board_refs["vs_right"]):
			(_battle_board_refs["vs_right"] as Label3D).text = "🛡️ مدافع\n%s" % _get_player_name(def_id)

		Risk3DFactory.populate_battle_bay_3d(
			_battle_board_refs.get("opp_bay", {}),
			opp_pid,
			"%s · %s · %s" % ["⚔️ مهاجم" if opp_is_atk else "🛡️ مدافع", _get_player_name(opp_pid), _continent_fa(src_c if opp_is_atk else tgt_c)],
			"🎲 %s%s" % [Risk3DFactory.fa_digits(atk_dice if opp_is_atk else def_dice), ("  +" + Risk3DFactory.fa_digits(atk_canon if opp_is_atk else def_canon)) if (atk_canon if opp_is_atk else def_canon) > 0 else ""],
			src_c if opp_is_atk else tgt_c,
			atk_c_cnt if opp_is_atk else def_c_cnt,
			opp_army_v,
			atk_canon if opp_is_atk else def_canon,
			_battle_last_canceled and not opp_is_atk,
			_prev_opp_queue_count,
			_mats,
			self,
			opp_is_atk,
			opp_acting
		)
		Risk3DFactory.populate_battle_bay_3d(
			_battle_board_refs.get("my_bay", {}),
			my_pid,
			"%s · %s · %s" % [bottom_role_txt, _get_player_name(my_pid), _continent_fa(src_c if i_am_atk else tgt_c)],
			"🎲 %s%s" % [Risk3DFactory.fa_digits(atk_dice if i_am_atk else def_dice), ("  +" + Risk3DFactory.fa_digits(atk_canon if i_am_atk else def_canon)) if (atk_canon if i_am_atk else def_canon) > 0 else ""],
			src_c if i_am_atk else tgt_c,
			atk_c_cnt if i_am_atk else def_c_cnt,
			my_army_v,
			atk_canon if i_am_atk else def_canon,
			_battle_last_canceled and not i_am_atk,
			_prev_my_queue_count,
			_mats,
			self,
			i_am_atk,
			my_acting
		)
		_prev_my_queue_count = my_army_v
		_prev_opp_queue_count = opp_army_v

		# Live head-to-head comparison text perched cleanly on the front brass lip of the dice pit
		if _battle_board_refs.has("compare_lbl") and is_instance_valid(_battle_board_refs["compare_lbl"]):
			var c_parts: Array[String] = []
			var pairs: int = mini(_battle_last_atk_dice.size(), _battle_last_def_dice.size())
			for i: int in range(pairs):
				var av: int = _to_int(_battle_last_atk_dice[i])
				var dv: int = _to_int(_battle_last_def_dice[i])
				if av > dv:
					c_parts.append("%s > %s مهاجم ✓" % [Risk3DFactory.fa_digits(av), Risk3DFactory.fa_digits(dv)])
				else:
					c_parts.append("%s %s %s مدافع ✓" % [Risk3DFactory.fa_digits(av), "=" if av == dv else "<", Risk3DFactory.fa_digits(dv)])
			var cmp_txt: String = "   |   ".join(c_parts)
			(_battle_board_refs["compare_lbl"] as Label3D).text = cmp_txt
			if _battle_board_refs.has("compare_bg") and is_instance_valid(_battle_board_refs["compare_bg"]):
				(_battle_board_refs["compare_bg"] as Node3D).visible = not cmp_txt.is_empty()

		if is_instance_valid(_combat_banner_panel) and is_instance_valid(_top_strip):
			_combat_banner_panel.offset_top = _top_strip.offset_top + 46.0
		return

	# World Map Peek Mode (slides back to 3D World Map with compact clash strip!)
	_animate_dual_board_transition(false)
	_set_battle_camera_mode(false)
	if not is_instance_valid(_combat_clash_panel) or not is_instance_valid(_combat_clash_hbox):
		return

	var sig: String = "%d:%d:%s:%s:%d:%d:%d:%d:%d:%d" % [atk_id, def_id, src_c, tgt_c, atk_c_cnt, def_c_cnt, atk_army, def_army, atk_canon, def_canon]
	for ch: Node in _combat_clash_hbox.get_children():
		ch.queue_free()

	_combat_clash_hbox.add_child(_build_clash_side_card(atk_id, "⚔️ مهاجم", src_c, atk_c_cnt, atk_army, atk_canon, atk_dice))
	var vs_lbl := Label.new()
	vs_lbl.text = "VS"
	vs_lbl.custom_minimum_size = Vector2(36, 0)
	vs_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vs_lbl.add_theme_font_override("font", FontHekayat)
	vs_lbl.add_theme_font_size_override("font_size", 20)
	vs_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34))
	vs_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_clash_hbox.add_child(vs_lbl)
	_combat_clash_hbox.add_child(_build_clash_side_card(def_id, "🛡️ مدافع", tgt_c, def_c_cnt, def_army, def_canon, def_dice))

	_combat_clash_panel.visible = true
	if is_instance_valid(_top_strip):
		_combat_clash_panel.offset_top = _top_strip.offset_top + 46.0
		_combat_clash_panel.offset_bottom = _top_strip.offset_top + 152.0
		if is_instance_valid(_combat_banner_panel):
			_combat_banner_panel.offset_top = _top_strip.offset_top + 160.0
	if sig != _last_clash_signature:
		_last_clash_signature = sig
		CardTabletopFX.pop_bounce(_combat_clash_panel, 0.96, 0.16)

func _pulse_bay_continent_stack(player_id: int, is_gain: bool) -> void:
	if not _battle_board_active or not is_instance_valid(_battle_board_3d):
		return
	var bay_key: String = "my_bay" if player_id == my_player_index else "opp_bay"
	var bay_ref: Dictionary = _battle_board_refs.get(bay_key, {})
	var cont_root: Node3D = bay_ref.get("cont_root", null) as Node3D
	if is_instance_valid(cont_root):
		var base_s: Vector3 = cont_root.scale
		var tw := create_tween()
		if is_gain:
			tw.tween_property(cont_root, "scale", base_s * 1.22, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(cont_root, "scale", base_s, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			tw.tween_property(cont_root, "scale", base_s * 0.86, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(cont_root, "scale", base_s, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var cc_lbl: Label3D = bay_ref.get("cont_count_lbl", null) as Label3D
	if is_instance_valid(cc_lbl):
		var base_ls: Vector3 = cc_lbl.scale
		var tw_l := create_tween()
		tw_l.tween_property(cc_lbl, "scale", base_ls * 1.45, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw_l.tween_property(cc_lbl, "scale", base_ls, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

func _spawn_3d_continent_fly_card(
	continent_id: String,
	from_pos: Vector3,
	to_pos: Vector3,
	delay_s: float,
	rim_mat: Material,
	badge_text: String,
	badge_col: Color,
	shrink_end: bool
) -> void:
	if not is_instance_valid(_battle_board_3d):
		return
	var fly_c: Node3D = Risk3DFactory.create_3d_card_node(continent_id, Risk3DFactory.BATTLE_CARD_CONT_SZ, _mats, rim_mat)
	fly_c.name = "ContinentFly3D_" + continent_id
	_battle_board_3d.add_child(fly_c)
	fly_c.position = from_pos
	fly_c.scale = Vector3(1.08, 1.08, 1.08)

	var badge := Label3D.new()
	badge.text = badge_text
	badge.font = FontHekayat
	badge.font_size = 64
	badge.pixel_size = 0.0011
	badge.modulate = badge_col
	badge.outline_size = 14
	badge.outline_modulate = Color(0.03, 0.02, 0.01, 0.98)
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.no_depth_test = true
	badge.position = Vector3(0.0, 0.17, 0.0)
	fly_c.add_child(badge)

	var mid_pos: Vector3 = (from_pos + to_pos) * 0.5 + Vector3(0.0, 0.26, 0.0)
	var tw := create_tween()
	if delay_s > 0.0:
		tw.tween_interval(delay_s)
	tw.tween_property(fly_c, "position", mid_pos, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(fly_c, "rotation_degrees", Vector3(16.0, 180.0, -8.0), 0.42)
	tw.parallel().tween_property(fly_c, "scale", Vector3(1.28, 1.28, 1.28), 0.42)
	tw.tween_interval(0.14)
	tw.tween_property(fly_c, "position", to_pos, 0.40).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(fly_c, "rotation_degrees", Vector3(0.0, 360.0, 0.0), 0.40)
	tw.parallel().tween_property(fly_c, "scale", Vector3(0.16, 0.16, 0.16) if shrink_end else Vector3(0.92, 0.92, 0.92), 0.40)
	tw.tween_callback(func() -> void:
		if is_instance_valid(fly_c):
			fly_c.queue_free()
	)

func _animate_3d_battle_capture_card(continent_id: String, atk_id: int, def_id: int, count: int) -> void:
	if count <= 0 or not is_instance_valid(_battle_board_3d) or not _battle_board_active:
		return
	var def_key: String = "my_bay" if def_id == my_player_index else "opp_bay"
	var atk_key: String = "my_bay" if atk_id == my_player_index else "opp_bay"
	var def_ref: Dictionary = _battle_board_refs.get(def_key, {})
	var atk_ref: Dictionary = _battle_board_refs.get(atk_key, {})
	var def_root: Node3D = def_ref.get("cont_root", null) as Node3D
	var atk_root: Node3D = atk_ref.get("cont_root", null) as Node3D
	var def_fallback := Vector3(Risk3DFactory.BATTLE_CONT_X, 0.105, -Risk3DFactory.BATTLE_BAY_Z + 0.024 if def_id != my_player_index else Risk3DFactory.BATTLE_BAY_Z + 0.024)
	var atk_fallback := Vector3(Risk3DFactory.BATTLE_CONT_X, 0.105, Risk3DFactory.BATTLE_BAY_Z + 0.024 if atk_id == my_player_index else -Risk3DFactory.BATTLE_BAY_Z + 0.024)
	var from_base: Vector3 = def_root.global_position + Vector3(0.0, 0.03, 0.0) if is_instance_valid(def_root) else def_fallback
	var to_base: Vector3 = atk_root.global_position + Vector3(0.0, 0.03, 0.0) if is_instance_valid(atk_root) else atk_fallback
	var from_local: Vector3 = _battle_board_3d.to_local(from_base)
	var to_local: Vector3 = _battle_board_3d.to_local(to_base)
	var rim_mat: Material = _mats.get("glow_gold", _mats["gold"])
	var badge_txt: String = "از دست رفت!" if def_id == my_player_index else "غنیمت!"
	var badge_col: Color = Color(1.0, 0.52, 0.42) if def_id == my_player_index else Color(1.0, 0.88, 0.36)
	for i: int in range(mini(count, 4)):
		var off := Vector3(float(i) * 0.012, float(i) * 0.004, 0.0)
		_spawn_3d_continent_fly_card(continent_id, from_local + off, to_local + off, float(i) * 0.16, rim_mat, badge_txt, badge_col, false)
	_pulse_bay_continent_stack(def_id, false)
	_pulse_bay_continent_stack(atk_id, true)

func _animate_3d_battle_loss_card(continent_id: String, owner_id: int, count: int) -> void:
	if count <= 0 or not is_instance_valid(_battle_board_3d) or not _battle_board_active:
		return
	var owner_key: String = "my_bay" if owner_id == my_player_index else "opp_bay"
	var owner_ref: Dictionary = _battle_board_refs.get(owner_key, {})
	var owner_root: Node3D = owner_ref.get("cont_root", null) as Node3D
	var owner_fallback := Vector3(Risk3DFactory.BATTLE_CONT_X, 0.105, Risk3DFactory.BATTLE_BAY_Z + 0.024 if owner_id == my_player_index else -Risk3DFactory.BATTLE_BAY_Z + 0.024)
	var from_base: Vector3 = owner_root.global_position + Vector3(0.0, 0.03, 0.0) if is_instance_valid(owner_root) else owner_fallback
	var from_local: Vector3 = _battle_board_3d.to_local(from_base)
	var to_local: Vector3 = Vector3(0.0, 0.06, 0.0)
	var rim_mat: Material = _mats.get("glow_crimson", _mats["gold"])
	for i: int in range(mini(count, 4)):
		var off := Vector3(float(i) * 0.012, float(i) * 0.004, 0.0)
		_spawn_3d_continent_fly_card(continent_id, from_local + off, to_local, float(i) * 0.16, rim_mat, "تسلیم شد!", Color(1.0, 0.52, 0.42), true)
	_pulse_bay_continent_stack(owner_id, false)

func _animate_captured_continent_cards(continent_id: String, atk_id: int, def_id: int, count: int) -> void:
	if count <= 0 or not is_instance_valid(_hud_root) or not is_inside_tree():
		return
	var def_pt: Vector2 = _get_battle_bay_screen_pos(def_id)
	var atk_pt: Vector2 = _get_battle_bay_screen_pos(atk_id)
	var cards_arr: Array = []
	for _i: int in range(mini(count, 4)):
		cards_arr.append(continent_id)
	if atk_id == my_player_index:
		# Local attacker: big face-up loot reveal flying from the defender's side into my hand.
		_animate_local_draw_reveal(cards_arr, 1, def_pt, "غنیمت جنگی! 🎁")
		_pulse_station_change(def_id, false, count)
		_pulse_station_change(atk_id, true, count)
		_pulse_battle_bay(def_id, false)
		_pulse_battle_bay(atk_id, true)
	elif def_id == my_player_index:
		# Local defender: my continent cards leave my side and fly to the attacker.
		_animate_station_transfer_cards(continent_id, def_pt, atk_pt, count, "از دست رفت!", Color(0.96, 0.36, 0.30))
		_pulse_station_change(def_id, false, count)
		_pulse_station_change(atk_id, true, count)
		_pulse_battle_bay(def_id, false)
		_pulse_battle_bay(atk_id, true)
	else:
		# Third-party view: cards visibly travel from the defender to the attacker.
		_animate_station_transfer_cards(continent_id, def_pt, atk_pt, count, "غنیمت!", Color(0.98, 0.84, 0.34))
		_pulse_station_change(def_id, false, count)
		_pulse_station_change(atk_id, true, count)
		_pulse_battle_bay(def_id, false)
		_pulse_battle_bay(atk_id, true)

func _process(delta: float) -> void:
	if not visible or not is_inside_tree():
		return

	_anim_clock += delta
	_hud_vis_accum += delta
	if _hud_vis_accum >= 0.15:
		_hud_vis_accum = 0.0
		_update_hud_visibility()

	# Sequential Action Presentation Queue (Prevents rapid events from jumping instantaneously)
	if _event_pace_timer > 0.0:
		_event_pace_timer = maxf(0.0, _event_pace_timer - delta)
	while _event_pace_timer <= 0.0 and not _event_queue.is_empty():
		var next_ev: Dictionary = _event_queue.pop_front() as Dictionary
		_event_pace_timer = _process_risk_event_now(str(next_ev["cmd"]), next_ev["payload"] as Dictionary)

	# Battle Table Stage post-roll hold timer (lets player savor dice, comparisons & captures before returning to map)
	if _battle_hold_timer > 0.0:
		_battle_hold_timer = maxf(0.0, _battle_hold_timer - delta)
		if _battle_hold_timer == 0.0 and not (game_state in ["AttackerArmy", "DefenderArmy", "Attack"]):
			_refresh_live_combat_clash_panel(false)

	# Subtle living breathing pulse on 3D Battle Arena turn accent bars & VS medallion
	if _battle_board_active and is_instance_valid(_battle_board_3d):
		var b_wave: float = 0.5 + 0.5 * sin(_anim_clock * 3.6)
		for bay_key: String in ["opp_bay", "my_bay"]:
			var b_ref: Dictionary = _battle_board_refs.get(bay_key, {})
			var t_bar: MeshInstance3D = b_ref.get("turn_bar", null) as MeshInstance3D
			if is_instance_valid(t_bar) and t_bar.visible and t_bar.mesh != null:
				var bm := t_bar.mesh as BoxMesh
				if bm != null and bm.material is StandardMaterial3D:
					var sm := bm.material as StandardMaterial3D
					var is_atk_b: bool = bool(t_bar.get_meta("is_attacker_role", false))
					var c_glow: Color = Color(0.98, 0.36, 0.28) if is_atk_b else Color(0.32, 0.78, 1.0)
					sm.albedo_color = c_glow
					sm.emission = c_glow
					sm.emission_energy_multiplier = lerpf(0.35, 1.55, b_wave)
		var vm: Node3D = _battle_board_refs.get("vs_medallion", null) as Node3D
		if is_instance_valid(vm):
			var vm_s: float = lerpf(0.98, 1.045, 0.5 + 0.5 * sin(_anim_clock * 2.2))
			vm.scale = Vector3(vm_s, 1.0, vm_s)

	# Gentle fade in/out pulse on eligible attack source continent rings when deciding where to attack
	var pulse_mat: StandardMaterial3D = _mats.get("glow_source_pulse", null) as StandardMaterial3D
	if pulse_mat != null:
		var pulse_wave: float = 0.5 + 0.5 * sin(_anim_clock * 2.8)
		var p_col: Color = pulse_mat.albedo_color
		p_col.a = lerpf(0.20, 0.90, pulse_wave)
		pulse_mat.albedo_color = p_col
		pulse_mat.emission_energy_multiplier = lerpf(0.16, 1.05, pulse_wave)

	# Animate draw-deck halos & floating beacons during the Draw phase
	for deck_key: String in ["continent_deck", "strategy_deck"]:
		if _table_refs.has(deck_key):
			var dref: Dictionary = _table_refs[deck_key]
			var d_phase: float = 0.0 if deck_key == "continent_deck" else 1.7
			var halo: MeshInstance3D = dref.get("halo", null) as MeshInstance3D
			if is_instance_valid(halo) and halo.visible:
				var hs: float = 1.0 + 0.07 * sin(_anim_clock * 3.2 + d_phase)
				halo.scale = Vector3(hs, 0.55, hs)
			var d_beacon: Node3D = dref.get("beacon", null) as Node3D
			if is_instance_valid(d_beacon) and d_beacon.visible:
				d_beacon.position.y = 0.115 + 0.014 * sin(_anim_clock * 3.4 + d_phase)
				d_beacon.rotation.y = _anim_clock * 1.6 + d_phase

	# Animate continent tactical beacons & selection aura rings
	for c_id: String in _continent_nodes:
		var c_ref: Dictionary = _continent_nodes[c_id]
		var c_phase: float = float(absi(c_id.hash()) % 100) * 0.05
		var c_beacon: Node3D = c_ref.get("beacon", null) as Node3D
		if is_instance_valid(c_beacon) and c_beacon.visible:
			c_beacon.position.y = 0.105 + 0.013 * sin(_anim_clock * 3.0 + c_phase)
			c_beacon.rotation.y = _anim_clock * 1.5 + c_phase
		var c_aura: MeshInstance3D = c_ref.get("aura", null) as MeshInstance3D
		if is_instance_valid(c_aura) and c_aura.visible:
			var a_pulse: float = 0.5 + 0.5 * sin(_anim_clock * 3.0 + c_phase)
			var a_s: float = lerpf(1.0, 1.10, a_pulse)
			c_aura.scale = Vector3(a_s, 0.65, a_s)

	# Gentle pulse on the active commander station glow
	for p_idx: int in _station_nodes:
		var st_ref: Dictionary = _station_nodes[p_idx]
		var ag: MeshInstance3D = st_ref.get("active_glow", null) as MeshInstance3D
		if is_instance_valid(ag) and ag.visible:
			var ag_pulse: float = 0.5 + 0.5 * sin(_anim_clock * 2.6)
			var ag_s: float = 1.0 + 0.035 * ag_pulse
			ag.scale = Vector3(ag_s, 1.0, ag_s)

	var act_src: String = str(active_attack.get("source_continent", ""))
	var act_tgt: String = str(active_attack.get("target_continent", ""))
	for c_id: String in _continent_nodes:
		var c_ref: Dictionary = _continent_nodes[c_id]
		var tok: Node3D = c_ref["token_node"]
		if is_instance_valid(tok) and tok.visible:
			tok.rotation.y = _anim_clock * 0.85

		var c_root: Node3D = c_ref["root"]
		if is_instance_valid(c_root):
			var base_p: Vector3 = c_ref["base_pos"]
			var is_elevated: bool = (c_id == selected_source_continent or c_id == selected_target_continent or act_src == c_id or act_tgt == c_id)
			var target_y: float = base_p.y + (0.012 if is_elevated else 0.0)
			if absf(c_root.position.y - target_y) > 0.0002:
				c_root.position.y = lerpf(c_root.position.y, target_y, 10.0 * delta)

# ==============================================================================
# 9. INSPECTORS & LOG PANEL
# ==============================================================================

func _populate_inspector_filter_chips() -> void:
	if not is_instance_valid(_opponent_quick_row):
		return
	for ch: Node in _opponent_quick_row.get_children():
		ch.queue_free()

	var is_all: bool = (_inspected_player_filter == 0)
	var btn_all: Button = _make_styled_button(
		"👥 همه",
		Color(0.28, 0.20, 0.08, 0.96) if is_all else Color(0.14, 0.10, 0.07, 0.92),
		Color(0.98, 0.84, 0.30) if is_all else Color(0.56, 0.42, 0.24),
		17,
		10,
		is_all
	)
	btn_all.custom_minimum_size = Vector2(96, 38)
	btn_all.pressed.connect(func() -> void:
		AudioManager.sfx_tap()
		_inspected_player_filter = 0
		_populate_inspector_filter_chips()
		_rebuild_inspector_cards_view(0)
	)
	_opponent_quick_row.add_child(btn_all)

	for p_idx: int in range(1, total_players + 1):
		var st: Dictionary = players_state.get(p_idx, {})
		var t_cnt: int = (st.get("tokens", []) as Array).size()
		var c_cnt: int = _sum_dict_values(st.get("continents", {}) as Dictionary)
		var s_cnt: int = _to_int(st.get("strategies_count", 0))
		var f_col: Color = RiskMaterials.FACTION_COLORS.get(p_idx, Color.WHITE)
		var is_sel: bool = (_inspected_player_filter == p_idx)
		var opp_btn: Button = _make_styled_button(
			"%s (👑%s | 🃏%s)" % [_get_player_name(p_idx), Risk3DFactory.fa_digits(t_cnt), Risk3DFactory.fa_digits(c_cnt + s_cnt)],
			f_col.darkened(0.45) if is_sel else f_col.darkened(0.68),
			Color(0.98, 0.86, 0.32) if is_sel else f_col.lightened(0.18),
			17,
			10,
			is_sel
		)
		opp_btn.custom_minimum_size = Vector2(150, 38)
		var target_p: int = p_idx
		opp_btn.pressed.connect(func() -> void:
			AudioManager.sfx_tap()
			_inspected_player_filter = target_p
			_populate_inspector_filter_chips()
			_rebuild_inspector_cards_view(target_p)
		)
		_opponent_quick_row.add_child(opp_btn)

func _toggle_opponent_inspector(target_p: int = 0) -> void:
	if not is_instance_valid(_inspector_backdrop):
		return
	if _inspector_backdrop.visible and target_p == 0 and _inspected_player_filter == 0:
		_inspector_backdrop.visible = false
		return

	_inspected_player_filter = target_p
	_inspector_backdrop.visible = true
	if is_instance_valid(_log_backdrop):
		_log_backdrop.visible = false
	_inspector_title_lbl.text = "👁️ وضعیت کارت‌ها و دارایی‌های بازیکنان"
	_populate_inspector_filter_chips()
	_rebuild_inspector_cards_view(_inspected_player_filter)

func _rebuild_inspector_cards_view(target_p: int = 0) -> void:
	if not is_instance_valid(_inspector_cards_vbox):
		return
	for ch: Node in _inspector_cards_vbox.get_children():
		ch.queue_free()

	for p_idx: int in range(1, total_players + 1):
		if target_p > 0 and p_idx != target_p:
			continue
		var player_card_box: Control = _build_player_inspector_section(p_idx)
		_inspector_cards_vbox.add_child(player_card_box)

func _build_player_inspector_section(p_idx: int) -> Control:
	var st: Dictionary = players_state.get(p_idx, {"continents": {}, "strategies_count": 0, "tokens": []})
	var p_name: String = _get_player_name(p_idx)
	var is_me: bool = (p_idx == my_player_index)
	var is_turn: bool = (_active_turn == p_idx)
	var f_col: Color = RiskMaterials.FACTION_COLORS.get(p_idx, Color(0.84, 0.68, 0.28))

	var section_panel: PanelContainer = PanelContainer.new()
	section_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	section_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color(0.12, 0.085, 0.058, 0.96),
			Color(0.98, 0.84, 0.32) if is_turn else f_col.lightened(0.12),
			16,
			2,
			14,
			10
		)
	)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	section_panel.add_child(vbox)

	var header_hbox: HBoxContainer = HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(header_hbox)

	var toks: Array = st.get("tokens", [])
	var conts: Dictionary = st.get("continents", {})
	var total_c: int = _sum_dict_values(conts)
	var total_s: int = my_strategies.size() if is_me else _to_int(st.get("strategies_count", 0))

	var stats_lbl: Label = Label.new()
	stats_lbl.text = "👑 %s/۲  |  🗺️ %s  |  ⚡ %s" % [
		Risk3DFactory.fa_digits(toks.size()),
		Risk3DFactory.fa_digits(total_c),
		Risk3DFactory.fa_digits(total_s)
	]
	stats_lbl.add_theme_font_override("font", FontHekayat)
	stats_lbl.add_theme_font_size_override("font_size", 19)
	stats_lbl.add_theme_color_override("font_color", Color(0.95, 0.89, 0.74))
	header_hbox.add_child(stats_lbl)

	var name_lbl: Label = Label.new()
	var turn_badge: String = " • 🟢" if is_turn else ""
	var me_badge: String = " (شما)" if is_me else ""
	name_lbl.text = "🛡️ %s%s%s" % [p_name, me_badge, turn_badge]
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_override("font", FontHekayat)
	name_lbl.add_theme_font_size_override("font_size", 22)
	name_lbl.add_theme_color_override("font_color", f_col.lightened(0.38))
	header_hbox.add_child(name_lbl)

	if not toks.is_empty():
		var tok_row: HBoxContainer = HBoxContainer.new()
		tok_row.alignment = BoxContainer.ALIGNMENT_END
		tok_row.add_theme_constant_override("separation", 6)
		vbox.add_child(tok_row)
		for t_id: Variant in toks:
			var c_str: String = str(t_id)
			var c_col: Color = RiskMaterials.CONTINENT_COLORS.get(c_str, Color(0.85, 0.68, 0.22))
			var tok_chip: PanelContainer = PanelContainer.new()
			tok_chip.add_theme_stylebox_override(
				"panel",
				_make_panel_style(c_col.darkened(0.45), Color(0.98, 0.84, 0.28), 9, 1, 9, 3)
			)
			var tl: Label = Label.new()
			tl.text = "👑 سلطه %s" % _continent_fa(c_str)
			tl.add_theme_font_override("font", FontHekayat)
			tl.add_theme_font_size_override("font_size", 18)
			tl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.72))
			tok_chip.add_child(tl)
			tok_row.add_child(tok_chip)

	var cards_scroll: ScrollContainer = ScrollContainer.new()
	cards_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	cards_scroll.custom_minimum_size = Vector2(0, 126)
	cards_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(cards_scroll)

	var cards_hbox: HBoxContainer = HBoxContainer.new()
	cards_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_hbox.alignment = BoxContainer.ALIGNMENT_END
	cards_hbox.add_theme_constant_override("separation", 8)
	cards_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	cards_scroll.add_child(cards_hbox)

	var has_any_card: bool = false

	var c_keys: Array = conts.keys()
	c_keys.sort()
	for ck: Variant in c_keys:
		var c_id: String = str(ck)
		var cnt: int = _to_int(conts[ck])
		if cnt <= 0:
			continue
		has_any_card = true
		var c_col: Color = RiskMaterials.CONTINENT_COLORS.get(c_id, Color(0.24, 0.54, 0.36))
		var dom_req: int = int(Risk3DFactory.CONTINENT_META.get(c_id, {}).get("domination", 4))
		var has_dom: bool = toks.has(c_id)
		var sub_str: String = ("👑 سلطه تصاحب شد (%s/%s)" if has_dom else "حد نصاب سلطه: %s/%s 👑") % [
			Risk3DFactory.fa_digits(cnt),
			Risk3DFactory.fa_digits(dom_req),
		]
		var card_ctrl: Control = _build_inspector_card_widget(
			"👑" if has_dom else "🗺️",
			_continent_fa(c_id),
			sub_str,
			cnt,
			c_col,
			false,
			p_idx,
			c_id
		)
		cards_hbox.add_child(card_ctrl)

	if is_me:
		var strat_counts: Dictionary = {}
		for s_name: String in my_strategies:
			strat_counts[s_name] = _to_int(strat_counts.get(s_name, 0)) + 1
		var s_keys: Array = strat_counts.keys()
		s_keys.sort()
		for sn: Variant in s_keys:
			has_any_card = true
			var sm: Dictionary = Risk3DFactory.STRATEGY_META.get(str(sn), {})
			var s_col: Color = sm.get("color", Color(0.76, 0.24, 0.24))
			var s_icon: String = str(sm.get("icon", "⚡"))
			var s_title: String = str(sm.get("fa", sn))
			var s_sub: String = str(sm.get("short", "کارت استراتژی"))
			var card_ctrl: Control = _build_inspector_card_widget(
				s_icon,
				s_title,
				s_sub,
				_to_int(strat_counts[sn]),
				s_col,
				false,
				p_idx,
				""
			)
			cards_hbox.add_child(card_ctrl)
	else:
		if total_s > 0:
			has_any_card = true
			if total_s <= 5:
				for _i: int in range(total_s):
					var mystery_card: Control = _build_inspector_card_widget(
						"⚡",
						"کارت استراتژی",
						"مخفی در دست حریف",
						1,
						Color(0.56, 0.16, 0.22),
						true,
						p_idx,
						""
					)
					cards_hbox.add_child(mystery_card)
			else:
				var mystery_stack: Control = _build_inspector_card_widget(
					"⚡",
					"کارت استراتژی",
					"مخفی در دست حریف",
					total_s,
					Color(0.56, 0.16, 0.22),
					true,
					p_idx,
					""
				)
				cards_hbox.add_child(mystery_stack)

	if not has_any_card:
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "هیچ کارتی در دست این بازیکن نیست"
		empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_override("font", FontHekayat)
		empty_lbl.add_theme_font_size_override("font_size", 31)
		empty_lbl.add_theme_color_override("font_color", Color(0.72, 0.66, 0.58))
		cards_hbox.add_child(empty_lbl)

	return section_panel

func _build_inspector_card_widget(
	icon_txt: String,
	title_txt: String,
	sub_txt: String,
	count: int,
	accent_col: Color,
	is_mystery_back: bool,
	owner_p_idx: int,
	continent_id: String
) -> Control:
	var card_panel: PanelContainer = PanelContainer.new()
	card_panel.custom_minimum_size = Vector2(132, 166)
	card_panel.mouse_filter = Control.MOUSE_FILTER_PASS

	var card_bg: Color = Color(0.24, 0.07, 0.09, 0.99) if is_mystery_back else Color(0.11, 0.085, 0.06, 0.98)
	var border_col: Color = Color(0.95, 0.76, 0.34)
	var ins_sb := _make_panel_style(card_bg, border_col, 13, 2, 0, 0)
	ins_sb.border_width_bottom = 5
	card_panel.add_theme_stylebox_override("panel", ins_sb)
	card_panel.clip_contents = true

	var ins_layers: Control = Control.new()
	ins_layers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ins_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_panel.add_child(ins_layers)

	if is_mystery_back:
		# Real painted Persian-Renaissance Risk card back for hidden opponent strategy cards!
		var rb_p: String = "res://assets/images/cards/back_risk.png"
		if ResourceLoader.exists(rb_p):
			var rb_tr := TextureRect.new()
			rb_tr.texture = load(rb_p) as Texture2D
			rb_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rb_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			rb_tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			rb_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ins_layers.add_child(rb_tr)
			var rb_dim := ColorRect.new()
			rb_dim.color = Color(0.06, 0.03, 0.02, 0.34)
			rb_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			rb_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ins_layers.add_child(rb_dim)
		else:
			var back_inner := Panel.new()
			back_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			back_inner.offset_left = 7
			back_inner.offset_right = -7
			back_inner.offset_top = 7
			back_inner.offset_bottom = -10
			back_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var bi_sb := StyleBoxFlat.new()
			bi_sb.bg_color = Color(0.16, 0.04, 0.06, 0.92)
			bi_sb.border_color = Color(0.96, 0.78, 0.34, 0.85)
			bi_sb.set_border_width_all(2)
			bi_sb.set_corner_radius_all(9)
			back_inner.add_theme_stylebox_override("panel", bi_sb)
			ins_layers.add_child(back_inner)

		var bv := VBoxContainer.new()
		bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bv.alignment = BoxContainer.ALIGNMENT_CENTER
		bv.add_theme_constant_override("separation", 2)
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ins_layers.add_child(bv)

		var c_lbl := Label.new()
		c_lbl.text = "×" + Risk3DFactory.fa_digits(count)
		c_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c_lbl.add_theme_font_override("font", FontHekayat)
		c_lbl.add_theme_font_size_override("font_size", 36)
		c_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.62))
		c_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
		c_lbl.add_theme_constant_override("outline_size", 4)
		c_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.add_child(c_lbl)

		var t_lbl := Label.new()
		t_lbl.text = title_txt
		t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t_lbl.add_theme_font_override("font", FontHekayat)
		t_lbl.add_theme_font_size_override("font_size", 18)
		t_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
		t_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
		t_lbl.add_theme_constant_override("outline_size", 3)
		t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.add_child(t_lbl)
		return card_panel

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 4
	vbox.offset_right = -4
	vbox.offset_top = 4
	vbox.offset_bottom = -6
	vbox.add_theme_constant_override("separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ins_layers.add_child(vbox)

	var ins_art_win := PanelContainer.new()
	ins_art_win.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ins_art_win.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ins_art_win.clip_contents = true
	ins_art_win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var iaw_sb := StyleBoxFlat.new()
	iaw_sb.bg_color = accent_col.darkened(0.42)
	iaw_sb.border_color = accent_col.lightened(0.28)
	iaw_sb.set_border_width_all(1)
	iaw_sb.set_corner_radius_all(8)
	ins_art_win.add_theme_stylebox_override("panel", iaw_sb)
	vbox.add_child(ins_art_win)

	var ins_art_layers := Control.new()
	ins_art_layers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ins_art_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ins_art_win.add_child(ins_art_layers)

	var ins_art_path: String = ""
	if not continent_id.is_empty():
		ins_art_path = "res://assets/images/cards/risk_continent_%s.png" % continent_id.to_lower()
	else:
		for sk: String in Risk3DFactory.STRATEGY_META.keys():
			if str(Risk3DFactory.STRATEGY_META[sk].get("fa", "")) == title_txt:
				ins_art_path = "res://assets/images/cards/risk_%s.png" % sk.to_lower()
				break
	if not ins_art_path.is_empty() and ResourceLoader.exists(ins_art_path):
		var itex := load(ins_art_path) as Texture2D
		if itex != null:
			var iart := TextureRect.new()
			iart.texture = itex
			iart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			iart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			iart.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			iart.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ins_art_layers.add_child(iart)

	var ins_pill := PanelContainer.new()
	ins_pill.position = Vector2(4, 4)
	ins_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ip_sb := StyleBoxFlat.new()
	ip_sb.bg_color = accent_col.darkened(0.18)
	ip_sb.border_color = Color(1.0, 0.88, 0.42)
	ip_sb.set_border_width_all(1)
	ip_sb.set_corner_radius_all(8)
	ip_sb.content_margin_left = 6
	ip_sb.content_margin_right = 6
	ins_pill.add_theme_stylebox_override("panel", ip_sb)
	ins_art_layers.add_child(ins_pill)

	var badge_lbl: Label = Label.new()
	badge_lbl.text = "×" + Risk3DFactory.fa_digits(count)
	badge_lbl.add_theme_font_override("font", FontHekayat)
	badge_lbl.add_theme_font_size_override("font_size", 20)
	badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.48) if count > 1 else Color(1.0, 0.98, 0.92))
	badge_lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.02, 0.96))
	badge_lbl.add_theme_constant_override("outline_size", 2)
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ins_pill.add_child(badge_lbl)

	# Signature CafeFekr main-menu style bottom espresso-and-gold plaque
	var ins_plate := PanelContainer.new()
	ins_plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ins_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inpl_sb := StyleBoxFlat.new()
	inpl_sb.bg_color = Color(0.09, 0.048, 0.022, 0.95)
	inpl_sb.border_color = Color(0.92, 0.74, 0.30, 0.92)
	inpl_sb.set_border_width_all(2)
	inpl_sb.set_corner_radius_all(9)
	inpl_sb.content_margin_left = 4
	inpl_sb.content_margin_right = 4
	inpl_sb.content_margin_top = 2
	inpl_sb.content_margin_bottom = 3
	ins_plate.add_theme_stylebox_override("panel", inpl_sb)
	vbox.add_child(ins_plate)

	var inpl_vb := VBoxContainer.new()
	inpl_vb.add_theme_constant_override("separation", -2)
	inpl_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ins_plate.add_child(inpl_vb)

	var title_lbl: Label = Label.new()
	var ins_display_title: String = title_txt
	if not continent_id.is_empty():
		ins_display_title = String(RISK_CARD_SHORT_FA.get(continent_id, title_txt))
	else:
		for sk_t: String in Risk3DFactory.STRATEGY_META.keys():
			if str(Risk3DFactory.STRATEGY_META[sk_t].get("fa", "")) == title_txt:
				ins_display_title = String(RISK_CARD_SHORT_FA.get(sk_t, title_txt))
				break
	title_lbl.text = ins_display_title
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.clip_text = true
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.add_theme_font_override("font", FontHekayat)
	title_lbl.add_theme_font_size_override("font_size", 19)
	title_lbl.add_theme_color_override("font_color", Color(0.99, 0.96, 0.86))
	title_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	title_lbl.add_theme_constant_override("outline_size", 3)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inpl_vb.add_child(title_lbl)

	var sub_lbl: Label = Label.new()
	sub_lbl.text = sub_txt
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.clip_text = true
	sub_lbl.add_theme_font_override("font", FontHekayat)
	ResponsiveUI.apply_text(sub_lbl, UITypography.Role.CAPTION, {"min_px": 14, "max_px": 17})
	sub_lbl.add_theme_color_override("font_color", accent_col.lightened(0.52))
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inpl_vb.add_child(sub_lbl)

	if continent_id != "" and owner_p_idx != my_player_index:
		card_panel.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
				if _is_my_turn() and game_state == "SelectAction" and selected_strategy_name == "Destroy":
					AudioManager.sfx_tap()
					selected_target_player = owner_p_idx
					selected_target_continent = continent_id
					if is_instance_valid(_inspector_backdrop):
						_inspector_backdrop.visible = false
					_refresh_all_3d_and_hud()
		)

	return card_panel

func _format_continent_enemy_compact(c_id: String) -> String:
	var defs: Array[int] = _get_defenders_on_continent(c_id)
	if defs.is_empty():
		return "خالی"
	var parts: Array[String] = []
	for p_idx: int in defs:
		var cnt: int = _to_int(players_state.get(p_idx, {}).get("continents", {}).get(c_id, 0))
		parts.append("%s ×%s" % [_get_player_name(p_idx), Risk3DFactory.fa_digits(cnt)])
	return "، ".join(parts)

func _build_my_continents_tactical_summary() -> String:
	var attack_ready: Array[String] = []
	var garrison_only: Array[String] = []
	for c_k: Variant in my_continents.keys():
		var c_id: String = str(c_k)
		var cnt: int = _to_int(my_continents[c_k])
		if cnt <= 0:
			continue
		var dice_n: int = clampi(cnt, 1, 3)
		var tgts: Array[String] = _get_valid_attack_target_continents(c_id)
		if tgts.is_empty():
			garrison_only.append("%s (×%s)" % [_continent_fa(c_id), Risk3DFactory.fa_digits(cnt)])
		else:
			attack_ready.append("%s (×%s • %s تاس • %s هدف)" % [
				_continent_fa(c_id),
				Risk3DFactory.fa_digits(cnt),
				Risk3DFactory.fa_digits(dice_n),
				Risk3DFactory.fa_digits(tgts.size()),
			])
	if not attack_ready.is_empty():
		var txt: String = "آماده حمله: %s — برای انتخاب مبدا، روی قاره سبز روی میز یا کارت دستتان بزنید." % " | ".join(attack_ready)
		if not garrison_only.is_empty():
			txt += " (بدون دشمن مجاور: %s)" % "، ".join(garrison_only)
		return txt
	if not garrison_only.is_empty():
		return "قاره‌های شما (%s) هم‌مرز با نیروی دشمن نیستند — می‌توانید کارت استراتژی بازی کنید یا پایان نوبت بزنید." % "، ".join(garrison_only)
	return "در حال حاضر هیچ قاره‌ای در اختیار ندارید — می‌توانید کارت استراتژی بازی کنید یا پایان نوبت بزنید."

func _build_continent_inspect_text(c_id: String) -> String:
	var c_fa: String = _continent_fa(c_id)
	var dom_req: int = int(Risk3DFactory.CONTINENT_META.get(c_id, {}).get("domination", 4))
	var has_tok: bool = board_tokens.has(c_id)
	var parts: Array[String] = []
	for p_idx: int in range(1, total_players + 1):
		var cnt: int = _to_int(players_state.get(p_idx, {}).get("continents", {}).get(c_id, 0))
		if cnt > 0:
			parts.append("%s: ×%s/%s" % [_get_player_name(p_idx), Risk3DFactory.fa_digits(cnt), Risk3DFactory.fa_digits(dom_req)])
	var garrison_str: String = " | ".join(parts) if not parts.is_empty() else "بدون نیرو"
	var tok_str: String = "👑 سلطه: %s کارت (%s)" % [
		Risk3DFactory.fa_digits(dom_req),
		"موجود" if has_tok else "تصاحب شده"
	]
	return "🗺️ «%s» — %s — نیروها: %s" % [c_fa, tok_str, garrison_str]

func _inspect_continent_summary(c_id: String) -> void:
	_inspected_continent_id = c_id
	_set_tactical_detail(_build_continent_inspect_text(c_id))

func _toggle_battle_log_panel() -> void:
	if is_instance_valid(_log_backdrop):
		_log_backdrop.visible = not _log_backdrop.visible
		if _log_backdrop.visible:
			if is_instance_valid(_inspector_backdrop):
				_inspector_backdrop.visible = false
			var vp_size = get_viewport().get_visible_rect().size
			var log_w = minf(650.0, vp_size.x - 28.0)
			var top_y: float = 140.0
			if is_instance_valid(_top_strip):
				top_y = _top_strip.offset_bottom + 6.0
			var max_h: float = clampf(vp_size.y - top_y - 180.0, 280.0, 520.0)
			_log_panel.offset_left = -log_w * 0.5
			_log_panel.offset_right = log_w * 0.5
			_log_panel.offset_top = top_y
			_log_panel.offset_bottom = top_y + max_h
			_rebuild_battle_log_view()

func _rebuild_battle_log_view() -> void:
	if not is_instance_valid(_log_vbox):
		return
	for ch: Node in _log_vbox.get_children():
		ch.queue_free()
	if _battle_logs.is_empty():
		var empty_l: Label = Label.new()
		empty_l.text = "هنوز واقعه‌ای در این نبرد ثبت نشده است."
		empty_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_l.add_theme_font_override("font", FontHekayat)
		empty_l.add_theme_font_size_override("font_size", 19)
		empty_l.add_theme_color_override("font_color", Color(0.78, 0.72, 0.62))
		_log_vbox.add_child(empty_l)
		return
	for line: String in _battle_logs:
		var l: Label = Label.new()
		l.text = line
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_override("font", FontHekayat)
		l.add_theme_font_size_override("font_size", 18)
		l.add_theme_color_override("font_color", Color(0.95, 0.91, 0.82))
		_log_vbox.add_child(l)

func _append_battle_log(entry: String) -> void:
	_battle_logs.push_front(entry)
	if _battle_logs.size() > 30:
		_battle_logs.pop_back()
	_rebuild_battle_log_view()

func _show_combat_toast(text: String, duration: float = 3.6) -> void:
	if not is_instance_valid(_combat_banner_panel) or not is_instance_valid(_combat_banner_lbl):
		return
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_combat_banner_lbl.text = text
	_combat_banner_panel.visible = true
	_combat_banner_panel.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(duration)
	_toast_tween.tween_property(_combat_banner_panel, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func() -> void:
		if is_instance_valid(_combat_banner_panel):
			_combat_banner_panel.visible = false
	)

# ==============================================================================
# 10. UTILITY HELPERS
# ==============================================================================

func _is_my_turn() -> bool:
	return _active_turn == my_player_index

func _get_player_name(p_idx: int) -> String:
	var d: Dictionary = GameManager.get_player_data_by_gamer_id(p_idx)
	var n: String = str(d.get("name", d.get("username", "")))
	if n.strip_edges() == "":
		return "فرمانده %s" % Risk3DFactory.fa_digits(p_idx)
	return n

func _continent_fa(c_id: String) -> String:
	return str(Risk3DFactory.CONTINENT_META.get(c_id, {}).get("fa", c_id))

func _phase_fa(st: String) -> String:
	match st:
		"Draw":
			return "فاز کشیدن کارت"
		"SelectAction":
			return "فاز عملیات"
		"AttackerArmy":
			return "تقویت ارتش مهاجم"
		"DefenderArmy":
			return "تصمیم دفاعی"
		"Attack":
			return "ادامه نبرد"
	return "در حال بازی"

func _format_dice_list(arr: Array) -> String:
	if arr.is_empty():
		return "-"
	var die_icons: Array[String] = ["⚀", "⚁", "⚂", "⚃", "⚄", "⚅"]
	var parts: Array[String] = []
	for v: Variant in arr:
		var iv: int = clampi(_to_int(v, 1), 1, 6)
		parts.append("%s%s" % [die_icons[iv - 1], Risk3DFactory.fa_digits(iv)])
	return "[" + " ، ".join(parts) + "]"

func _sum_dict_values(d: Dictionary) -> int:
	var total: int = 0
	for k: Variant in d.keys():
		total += _to_int(d[k])
	return total

func _to_int(val: Variant, default_val: int = 0) -> int:
	if val == null:
		return default_val
	var t: int = typeof(val)
	if t == TYPE_INT:
		return int(val)
	if t == TYPE_FLOAT:
		return int(val)
	if t == TYPE_BOOL:
		return 1 if bool(val) else 0
	if t == TYPE_ARRAY:
		return (val as Array).size()
	if t == TYPE_DICTIONARY:
		return (val as Dictionary).size()
	if t == TYPE_STRING or t == TYPE_STRING_NAME:
		var st: String = str(val).strip_edges()
		if st.is_valid_int():
			return st.to_int()
		if st.is_valid_float():
			return int(st.to_float())
		return default_val
	return default_val
