class_name BattleShip3D
extends "res://scripts/games/base_game_board.gd"

# ==============================================================================
# BattleShip 3D ("نبرد کشتی") for Cafe Fekr — Grand Naval Edition
# 2-Phase Naval Strategy Game:
# - Phase 1 (Setup - 60s): Large 8x8 Ocean Grid (CELL_PITCH = 0.122) + Bottom Command Bar.
#   * Real-time 3D ship dragging across the grid (ship model floats & follows cursor live!)
#   * Instant 1-tap ship rotation (clicking any segment of any ship rotates it 90° around
#     that point with smart 2D neighborhood collision resolution!)
# - Phase 2 (Combat - 12s/turn, Bonus Turn on Hit!):
#   * Switchable 3D Views (MY_BOARD Attack Radar, OPP_BOARD Defense Fleet, DUAL Side-by-Side)
#   * Large, high-contrast 3D typography, artillery shell arcs, water splashes, and
#     Full-Ship-Down chain explosions + sinking 3D warship reveal!
# ==============================================================================

const GRID_SIZE: int = 8
const TOTAL_CELLS: int = 64
const CELL_PITCH: float = 0.122
const SHIP_LENGTHS: Array[int] = [2, 3, 4, 5]

enum ViewMode {
	MY_BOARD = 0,   # Attack Radar Board (firing at opponent)
	OPP_BOARD = 1,  # My Fleet Defense Board (viewing own ships)
	DUAL = 2        # Both boards side-by-side
}

var view_mode: int = ViewMode.MY_BOARD
var is_play_phase: bool = false
var is_board_saved: bool = false
var is_waiting_server: bool = false

var p1_score: int = 0
var p2_score: int = 0

var _game_font: Font = null

# Phase 1 Ship Placement & Live Drag State
const FLEET_CACHE_PATH: String = "user://battleship_fleet_cache.cfg"
static var _saved_fleet_memory: Dictionary = {}
var fleet_state: Dictionary = {}
var _has_custom_phase1_edits: bool = false
var selected_ship_len: int = 5
var is_dragging_ship: bool = false
var _pointer_down: bool = false
var _pointer_down_screen: Vector2 = Vector2.ZERO
var _press_cell_idx: int = -1
var _drag_segment_offset: int = 0
var _drag_moved_cells: bool = false
var hover_grid_index: int = -1
var _last_piece_interaction_time: float = -10.0

# Phase 2 Input & Cell State
var hover_attack_index: int = -1
var attack_cells_state: Array[Dictionary] = []
var defense_cells_state: Array[Dictionary] = []
var sunk_enemy_ships: Dictionary = {2: false, 3: false, 4: false, 5: false}
var sunk_my_ships: Dictionary = {2: false, 3: false, 4: false, 5: false}

# Scene Hierarchy Nodes
var board_root: Node3D
var phase1_root: Node3D
var phase1_grid_root: Node3D
var drydock_root: Node3D
var ghost_preview_root: Node3D
var ghost_tile_meshes: Array[MeshInstance3D] = []
var phase1_cell_meshes: Array[MeshInstance3D] = []
var phase1_ship_nodes: Dictionary = {}
var selected_ship_rotate_badge: Node3D = null
var drydock_slot_highlights: Dictionary = {}
var lbl_phase1_hint: Label3D

var phase2_root: Node3D
var attack_board_root: Node3D
var my_fleet_board_root: Node3D

var attack_cell_meshes: Array[MeshInstance3D] = []
var attack_markers_root: Node3D
var attack_sunk_ships_root: Node3D
var attack_hover_reticle: Node3D
var enemy_status_badges: Dictionary = {}

var defense_cell_meshes: Array[MeshInstance3D] = []
var defense_ships_root: Node3D
var defense_markers_root: Node3D
var my_status_badges: Dictionary = {}

# Bottom Command Bar Layout (in drydock_root local XZ)
const CMD_BTN_RANDOM_X: float = 0.34
const CMD_BERTH_X: Array[float] = [-0.41, -0.25, -0.09, 0.07]
const CMD_BERTH_LENGTHS: Array[int] = [5, 4, 3, 2]

# Shared Materials (Strictly Opaque for Board/Grid to prevent Z-Fighting!)
var _mat_mahogany: StandardMaterial3D
var _mat_brass: StandardMaterial3D
var _mat_ocean_cell: Material
var _mat_ocean_alt: Material
var _mat_radar_cell: Material
var _mat_radar_alt: Material
var _mat_ghost_valid: StandardMaterial3D
var _mat_ghost_invalid: StandardMaterial3D
var _mat_ship_hull: StandardMaterial3D
var _mat_ship_deck: StandardMaterial3D
var _mat_ship_dark: StandardMaterial3D
var _mat_ship_sunk_hull: StandardMaterial3D
var _mat_ship_sunk_deck: StandardMaterial3D
var _mat_ship_sunk_dark: StandardMaterial3D
var _mat_ship_sunk_rust: StandardMaterial3D
var _mat_ship_sunk_fire: StandardMaterial3D
var _mat_smoke_puff: StandardMaterial3D
var _mat_cell_ship_sel: StandardMaterial3D
var _mat_cell_ship_placed: StandardMaterial3D
var _mat_cell_radar_hover: StandardMaterial3D
var _mat_cell_shot_hit: StandardMaterial3D
var _mat_cell_shot_miss: StandardMaterial3D
var _mat_cell_sunk_sea: StandardMaterial3D
var _mat_miss_ripple: StandardMaterial3D
var _mat_miss_drop: StandardMaterial3D
var _shared_cell_box_mesh: BoxMesh
var _shared_bollard_mesh: CylinderMesh
var _shared_crater_torus: TorusMesh
var _shared_shard_box: BoxMesh
var _shared_ember_sphere: SphereMesh
var _shared_ripple_torus: TorusMesh
var _shared_drop_sphere: SphereMesh
var _cached_warship_meshes: Dictionary = {} # key "len_sunk_ghost" -> ArrayMesh
var _shared_smoke_puff_mesh: SphereMesh = null
var _shared_smoke_scale_curve: Curve = null
var _shared_smoke_gradient: Gradient = null

func _init() -> void:
	game_type = GameTypes.BATTLESHIP

func is_interacting_with_piece() -> bool:
	if _pointer_down or is_dragging_ship:
		return true
	var now = Time.get_ticks_msec() / 1000.0
	return (now - _last_piece_interaction_time) < 0.28

func _mark_piece_interaction() -> void:
	_last_piece_interaction_time = Time.get_ticks_msec() / 1000.0

func _get_hud() -> Control:
	var hud = get_base_game_hud()
	if hud and is_instance_valid(hud):
		return hud as Control
	return null

func _is_gui_blocking_at(screen_pos: Vector2) -> bool:
	var hud = _get_hud()
	if not hud or not hud.visible:
		return false
	for modal_name in ["StartGameOverlay", "DisconnectPauseDialog", "SurrenderDialog", "RoundFinishBanner", "ReactionPicker", "GameResultDialog", "UserProfileDialog", "GameMenuDrawer", "CameraPopoverBackdrop"]:
		var node = hud.get_node_or_null(modal_name)
		if node and node is Control and node.visible:
			return true
	for bar_name in ["SubHeaderRail/BtnCameraMenu", "SubHeaderRail/RightGroup", "CameraPopover", "FekrBekrActions", "TopHeaderSlot"]:
		var bar = hud.get_node_or_null(bar_name)
		if bar and bar is Control and bar.visible and bar.get_global_rect().has_point(screen_pos):
			return true
	return false

func _ready() -> void:
	add_to_group("battleship_board")
	game_type = GameTypes.BATTLESHIP
	if ResourceLoader.exists("res://assets/fonts/hekayat.ttf"):
		_game_font = load("res://assets/fonts/hekayat.ttf")
	elif ResourceLoader.exists("res://assets/fonts/Vazir.ttf"):
		_game_font = load("res://assets/fonts/Vazir.ttf")
	_init_materials()
	_init_data_structures()
	_build_scene_hierarchy()
	_apply_default_initial_fleet()
	if not GameManager.active_game_id.is_empty() or not GameManager.get_open_game_id().is_empty():
		if _load_fleet_from_cache():
			_rebuild_phase1_ships_visuals()
			_highlight_selected_drydock_berth()
			_populate_defense_board_ships()
	_update_phase_visibility()
	super._ready()

func _process(_delta: float) -> void:
	if not visible or not is_inside_tree():
		return

	if not is_play_phase and not is_board_saved and GameManager.is_game_active:
		var hud = _get_hud()
		if hud and ("is_timer_active" in hud) and ("turn_time_left" in hud):
			if bool(hud.is_timer_active) and float(hud.turn_time_left) > 0.0 and float(hud.turn_time_left) <= 1.8:
				submit_code()

func _fa_num(n: int) -> String:
	var s = str(n)
	var fa = ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
	var out = ""
	for ch in s:
		var code = ch.unicode_at(0) - 48
		if code >= 0 and code <= 9:
			out += fa[code]
		else:
			out += ch
	return out

func _create_3d_label(text_str: String, font_px: int, col: Color, px_size: float = 0.00185) -> Label3D:
	var lbl = Label3D.new()
	lbl.text = text_str
	if _game_font:
		lbl.font = _game_font
	lbl.font_size = font_px
	lbl.pixel_size = px_size
	lbl.modulate = col
	lbl.outline_modulate = Color(0.02, 0.03, 0.05, 0.96)
	lbl.outline_size = 9
	lbl.rotation_degrees = Vector3(-90, 0, 0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return lbl

func _init_materials() -> void:
	var wood_tex := BaseGameBoard.get_shared_wood_texture()
	_mat_mahogany = StandardMaterial3D.new()
	_mat_mahogany.albedo_color = Color(0.46, 0.27, 0.16) if wood_tex != null else Color(0.16, 0.09, 0.06)
	_mat_mahogany.albedo_texture = wood_tex
	_mat_mahogany.uv1_scale = Vector3(2.5, 2.5, 2.5)
	_mat_mahogany.roughness = 0.44
	_mat_mahogany.metallic = 0.06

	_mat_brass = StandardMaterial3D.new()
	_mat_brass.albedo_color = Color(0.85, 0.68, 0.28)
	_mat_brass.metallic = 0.85
	_mat_brass.roughness = 0.22

	var ocean_shader: Shader = null
	if ResourceLoader.exists("res://scripts/shaders/mobile_ocean.gdshader"):
		ocean_shader = load("res://scripts/shaders/mobile_ocean.gdshader") as Shader

	if ocean_shader != null:
		var m_oc := ShaderMaterial.new()
		m_oc.shader = ocean_shader
		m_oc.set_shader_parameter("deep_color", Color(0.03, 0.20, 0.36))
		m_oc.set_shader_parameter("shallow_color", Color(0.08, 0.40, 0.56))
		m_oc.set_shader_parameter("wave_speed", 1.0)
		m_oc.set_shader_parameter("wave_scale", 12.5)
		_mat_ocean_cell = m_oc

		var m_oa := ShaderMaterial.new()
		m_oa.shader = ocean_shader
		m_oa.set_shader_parameter("deep_color", Color(0.05, 0.25, 0.42))
		m_oa.set_shader_parameter("shallow_color", Color(0.11, 0.46, 0.62))
		m_oa.set_shader_parameter("wave_speed", 1.0)
		m_oa.set_shader_parameter("wave_scale", 12.5)
		_mat_ocean_alt = m_oa

		# Phase 2 enemy tactical sea: deeper sapphire ocean with calm rolling ripples
		var m_rc := ShaderMaterial.new()
		m_rc.shader = ocean_shader
		m_rc.set_shader_parameter("deep_color", Color(0.025, 0.14, 0.24))
		m_rc.set_shader_parameter("shallow_color", Color(0.065, 0.29, 0.42))
		m_rc.set_shader_parameter("foam_color", Color(0.55, 0.85, 0.92))
		m_rc.set_shader_parameter("wave_speed", 0.85)
		m_rc.set_shader_parameter("wave_scale", 14.0)
		m_rc.set_shader_parameter("foam_threshold", 0.74)
		_mat_radar_cell = m_rc

		var m_ra := ShaderMaterial.new()
		m_ra.shader = ocean_shader
		m_ra.set_shader_parameter("deep_color", Color(0.04, 0.18, 0.29))
		m_ra.set_shader_parameter("shallow_color", Color(0.09, 0.34, 0.48))
		m_ra.set_shader_parameter("foam_color", Color(0.55, 0.85, 0.92))
		m_ra.set_shader_parameter("wave_speed", 0.85)
		m_ra.set_shader_parameter("wave_scale", 14.0)
		m_ra.set_shader_parameter("foam_threshold", 0.74)
		_mat_radar_alt = m_ra
	else:
		var oc := StandardMaterial3D.new()
		oc.albedo_color = Color(0.06, 0.25, 0.40)
		oc.roughness = 0.22
		oc.metallic = 0.20
		_mat_ocean_cell = oc

		var oa := StandardMaterial3D.new()
		oa.albedo_color = Color(0.09, 0.31, 0.47)
		oa.roughness = 0.22
		oa.metallic = 0.20
		_mat_ocean_alt = oa

		var rc := StandardMaterial3D.new()
		rc.albedo_color = Color(0.05, 0.20, 0.30)
		rc.roughness = 0.22
		rc.metallic = 0.25
		_mat_radar_cell = rc

		var ra := StandardMaterial3D.new()
		ra.albedo_color = Color(0.08, 0.26, 0.37)
		ra.roughness = 0.22
		ra.metallic = 0.25
		_mat_radar_alt = ra

	_mat_cell_ship_sel = StandardMaterial3D.new()
	_mat_cell_ship_sel.albedo_color = Color(0.16, 0.58, 0.44)
	_mat_cell_ship_sel.roughness = 0.22
	_mat_cell_ship_sel.metallic = 0.20
	_mat_cell_ship_sel.emission_enabled = true
	_mat_cell_ship_sel.emission = Color(0.18, 0.78, 0.52)
	_mat_cell_ship_sel.emission_energy_multiplier = 0.40

	_mat_cell_ship_placed = StandardMaterial3D.new()
	_mat_cell_ship_placed.albedo_color = Color(0.10, 0.40, 0.55)
	_mat_cell_ship_placed.roughness = 0.22
	_mat_cell_ship_placed.metallic = 0.20

	_mat_cell_radar_hover = StandardMaterial3D.new()
	_mat_cell_radar_hover.albedo_color = Color(0.18, 0.55, 0.44)
	_mat_cell_radar_hover.roughness = 0.22
	_mat_cell_radar_hover.metallic = 0.25
	_mat_cell_radar_hover.emission_enabled = true
	_mat_cell_radar_hover.emission = Color(0.25, 0.85, 0.55)
	_mat_cell_radar_hover.emission_energy_multiplier = 0.45

	_mat_cell_shot_hit = StandardMaterial3D.new()
	_mat_cell_shot_hit.albedo_color = Color(0.42, 0.11, 0.12)
	_mat_cell_shot_hit.roughness = 0.22
	_mat_cell_shot_hit.metallic = 0.25
	_mat_cell_shot_hit.emission_enabled = true
	_mat_cell_shot_hit.emission = Color(0.65, 0.12, 0.08)
	_mat_cell_shot_hit.emission_energy_multiplier = 0.28

	_mat_cell_shot_miss = StandardMaterial3D.new()
	_mat_cell_shot_miss.albedo_color = Color(0.11, 0.36, 0.50)
	_mat_cell_shot_miss.roughness = 0.22
	_mat_cell_shot_miss.metallic = 0.25

	_mat_cell_sunk_sea = StandardMaterial3D.new()
	_mat_cell_sunk_sea.albedo_color = Color(0.24, 0.08, 0.10)
	_mat_cell_sunk_sea.roughness = 0.22
	_mat_cell_sunk_sea.metallic = 0.25

	_mat_miss_ripple = StandardMaterial3D.new()
	_mat_miss_ripple.albedo_color = Color(0.58, 0.88, 0.98)
	_mat_miss_ripple.roughness = 0.25

	_mat_miss_drop = StandardMaterial3D.new()
	_mat_miss_drop.albedo_color = Color(0.78, 0.95, 1.0)
	_mat_miss_drop.roughness = 0.18

	_shared_cell_box_mesh = BoxMesh.new()
	_shared_cell_box_mesh.size = Vector3(CELL_PITCH - 0.007, 0.006, CELL_PITCH - 0.007)

	_shared_bollard_mesh = CylinderMesh.new()
	_shared_bollard_mesh.top_radius = 0.016
	_shared_bollard_mesh.bottom_radius = 0.020
	_shared_bollard_mesh.height = 0.036
	_shared_bollard_mesh.radial_segments = 12
	_shared_bollard_mesh.rings = 1

	_shared_crater_torus = TorusMesh.new()
	_shared_crater_torus.inner_radius = 0.012
	_shared_crater_torus.outer_radius = 0.024
	_shared_crater_torus.rings = 14
	_shared_crater_torus.ring_segments = 8

	_shared_shard_box = BoxMesh.new()
	_shared_shard_box.size = Vector3(0.010, 0.015, 0.005)

	_shared_ember_sphere = SphereMesh.new()
	_shared_ember_sphere.radius = 0.010
	_shared_ember_sphere.height = 0.008
	_shared_ember_sphere.radial_segments = 10
	_shared_ember_sphere.rings = 5

	_shared_ripple_torus = TorusMesh.new()
	_shared_ripple_torus.inner_radius = 0.019
	_shared_ripple_torus.outer_radius = 0.025
	_shared_ripple_torus.rings = 16
	_shared_ripple_torus.ring_segments = 8

	_shared_drop_sphere = SphereMesh.new()
	_shared_drop_sphere.radius = 0.010
	_shared_drop_sphere.height = 0.014
	_shared_drop_sphere.radial_segments = 10
	_shared_drop_sphere.rings = 5

	_mat_ghost_valid = StandardMaterial3D.new()
	_mat_ghost_valid.albedo_color = Color(0.18, 0.92, 0.48)
	_mat_ghost_valid.emission_enabled = true
	_mat_ghost_valid.emission = Color(0.15, 0.85, 0.42)
	_mat_ghost_valid.emission_energy_multiplier = 0.75

	_mat_ghost_invalid = StandardMaterial3D.new()
	_mat_ghost_invalid.albedo_color = Color(0.95, 0.22, 0.25)
	_mat_ghost_invalid.emission_enabled = true
	_mat_ghost_invalid.emission = Color(0.92, 0.18, 0.20)
	_mat_ghost_invalid.emission_energy_multiplier = 0.95

	_mat_ship_hull = StandardMaterial3D.new()
	_mat_ship_hull.albedo_color = Color(0.40, 0.48, 0.56)
	_mat_ship_hull.metallic = 0.62
	_mat_ship_hull.roughness = 0.30

	_mat_ship_deck = StandardMaterial3D.new()
	_mat_ship_deck.albedo_color = Color(0.25, 0.31, 0.38)
	_mat_ship_deck.metallic = 0.48
	_mat_ship_deck.roughness = 0.40

	_mat_ship_dark = StandardMaterial3D.new()
	_mat_ship_dark.albedo_color = Color(0.14, 0.17, 0.22)
	_mat_ship_dark.metallic = 0.70
	_mat_ship_dark.roughness = 0.28

	_mat_ship_sunk_hull = StandardMaterial3D.new()
	_mat_ship_sunk_hull.albedo_color = Color(0.17, 0.19, 0.22)
	_mat_ship_sunk_hull.metallic = 0.52
	_mat_ship_sunk_hull.roughness = 0.78

	_mat_ship_sunk_deck = StandardMaterial3D.new()
	_mat_ship_sunk_deck.albedo_color = Color(0.10, 0.11, 0.13)
	_mat_ship_sunk_deck.metallic = 0.35
	_mat_ship_sunk_deck.roughness = 0.88

	_mat_ship_sunk_dark = StandardMaterial3D.new()
	_mat_ship_sunk_dark.albedo_color = Color(0.06, 0.07, 0.08)
	_mat_ship_sunk_dark.metallic = 0.45
	_mat_ship_sunk_dark.roughness = 0.85

	_mat_ship_sunk_rust = StandardMaterial3D.new()
	_mat_ship_sunk_rust.albedo_color = Color(0.30, 0.14, 0.09)
	_mat_ship_sunk_rust.metallic = 0.28
	_mat_ship_sunk_rust.roughness = 0.82

	_mat_ship_sunk_fire = StandardMaterial3D.new()
	_mat_ship_sunk_fire.albedo_color = Color(0.92, 0.20, 0.04)
	_mat_ship_sunk_fire.emission_enabled = true
	_mat_ship_sunk_fire.emission = Color(0.85, 0.14, 0.02)
	_mat_ship_sunk_fire.emission_energy_multiplier = 0.85

	_mat_smoke_puff = StandardMaterial3D.new()
	_mat_smoke_puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_smoke_puff.vertex_color_use_as_albedo = true
	_mat_smoke_puff.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_mat_smoke_puff.roughness = 0.96
	_mat_smoke_puff.metallic = 0.0

func _init_data_structures() -> void:
	fleet_state.clear()
	for s_len in SHIP_LENGTHS:
		fleet_state[s_len] = {
			"length": s_len,
			"cells": [],
			"is_horizontal": false,
			"placed": false
		}
	attack_cells_state.clear()
	defense_cells_state.clear()
	for i in range(TOTAL_CELLS):
		attack_cells_state.append({"is_selected": false, "number": 0})
		defense_cells_state.append({"is_selected": false, "number": 0})
	sunk_enemy_ships = {2: false, 3: false, 4: false, 5: false}
	sunk_my_ships = {2: false, 3: false, 4: false, 5: false}

func _cell_index_to_local_pos(idx: int) -> Vector3:
	var r: int = idx / GRID_SIZE
	var c: int = idx % GRID_SIZE
	var x: float = (float(c) - 3.5) * CELL_PITCH
	var z: float = (float(r) - 3.5) * CELL_PITCH
	return Vector3(x, 0.028, z)

func _build_scene_hierarchy() -> void:
	board_root = Node3D.new()
	board_root.name = "BattleShipBoardRoot"
	add_child(board_root)

	phase1_root = Node3D.new()
	phase1_root.name = "Phase1SetupRoot"
	board_root.add_child(phase1_root)
	_build_phase1_setup_ui()

	phase2_root = Node3D.new()
	phase2_root.name = "Phase2CombatRoot"
	board_root.add_child(phase2_root)
	_build_phase2_combat_ui()

func _build_naval_grid_frame(parent_node: Node3D, title_text: String, title_color: Color, is_radar: bool, out_cell_meshes: Array[MeshInstance3D], has_bottom_strip: bool = false) -> Node3D:
	var container = Node3D.new()
	parent_node.add_child(container)

	var board_span: float = GRID_SIZE * CELL_PITCH
	var frame_w: float = board_span + 0.18
	var extra_bottom: float = 0.11 if has_bottom_strip else 0.02
	var frame_z: float = board_span + 0.19 + extra_bottom
	var z_center_offset: float = (extra_bottom - 0.04) * 0.5

	var frame_static = Node3D.new()
	frame_static.name = "NavalFrameStatic"
	container.add_child(frame_static)

	# Layer 1: Outer Mahogany Base (top = 0.016)
	var base_box = MeshInstance3D.new()
	var b_mesh = BoxMesh.new()
	b_mesh.size = Vector3(frame_w, 0.016, frame_z)
	base_box.mesh = b_mesh
	base_box.position = Vector3(0, 0.008, z_center_offset)
	base_box.material_override = _mat_mahogany
	frame_static.add_child(base_box)

	# Layer 2: Brass Trim Rim (top = 0.020)
	var brass_rim = MeshInstance3D.new()
	var r_mesh = BoxMesh.new()
	r_mesh.size = Vector3(board_span + 0.036, 0.018, board_span + 0.036)
	brass_rim.mesh = r_mesh
	brass_rim.position = Vector3(0, 0.011, 0.0)
	brass_rim.material_override = _mat_brass
	frame_static.add_child(brass_rim)

	# Layer 3: Deep Basin Grout Floor (top = 0.024)
	var basin = MeshInstance3D.new()
	var basin_mesh = BoxMesh.new()
	basin_mesh.size = Vector3(board_span + 0.012, 0.020, board_span + 0.012)
	basin.mesh = basin_mesh
	basin.position = Vector3(0, 0.014, 0.0)
	var mat_basin = StandardMaterial3D.new()
	mat_basin.albedo_color = Color(0.02, 0.08, 0.14) if is_radar else Color(0.02, 0.10, 0.18)
	mat_basin.roughness = 0.30
	basin.material_override = mat_basin
	frame_static.add_child(basin)

	# Top Title Plaque (Large & Bold!)
	var lbl_title = _create_3d_label(title_text, 38, title_color, 0.00192)
	lbl_title.position = Vector3(0, 0.026, -board_span * 0.5 - 0.075)
	container.add_child(lbl_title)

	# Column Coordinate Labels (A..H) and Row Coordinate Labels (۱..۸)
	var cols_text = ["A", "B", "C", "D", "E", "F", "G", "H"]
	for i in range(GRID_SIZE):
		var lbl_c = _create_3d_label(cols_text[i], 32, Color(0.96, 0.84, 0.48), 0.00180)
		lbl_c.position = Vector3((float(i) - 3.5) * CELL_PITCH, 0.026, -board_span * 0.5 - 0.034)
		container.add_child(lbl_c)

		var lbl_r = _create_3d_label(_fa_num(i + 1), 34, Color(0.96, 0.84, 0.48), 0.00185)
		lbl_r.position = Vector3(-board_span * 0.5 - 0.042, 0.026, (float(i) - 3.5) * CELL_PITCH)
		container.add_child(lbl_r)

	# Layer 4: 64 Opaque Grid Cells (shared mesh + shared checkerboard materials, zero per-cell duplication)
	out_cell_meshes.clear()
	for idx in range(TOTAL_CELLS):
		var r: int = idx / GRID_SIZE
		var c: int = idx % GRID_SIZE
		var c_pos = _cell_index_to_local_pos(idx)

		var cell_mesh = MeshInstance3D.new()
		cell_mesh.mesh = _shared_cell_box_mesh
		cell_mesh.position = c_pos
		var is_checker: bool = ((r + c) % 2 == 0)
		if is_radar:
			cell_mesh.material_override = _mat_radar_cell if is_checker else _mat_radar_alt
		else:
			cell_mesh.material_override = _mat_ocean_cell if is_checker else _mat_ocean_alt
		container.add_child(cell_mesh)
		out_cell_meshes.append(cell_mesh)

	# 4 Brass Corner Bollards
	var corner_x: float = frame_w * 0.5 - 0.024
	var top_z: float = z_center_offset - frame_z * 0.5 + 0.024
	var bot_z: float = z_center_offset + frame_z * 0.5 - 0.024
	for sx in [-1.0, 1.0]:
		for zp in [top_z, bot_z]:
			var post = MeshInstance3D.new()
			post.mesh = _shared_bollard_mesh
			post.position = Vector3(sx * corner_x, 0.018, zp)
			post.material_override = _mat_brass
			frame_static.add_child(post)

	# Bake mahogany base + brass rim + deep basin + 4 corner bollards into a single draw call
	BaseGameBoard.bake_and_replace_static_meshes(frame_static, "BakedNavalFrame", true)

	return container

func _build_phase1_setup_ui() -> void:
	# Large Centered 8x8 Fleet Placement Grid (CELL_PITCH = 0.122 -> ~1.16m wide!)
	phase1_grid_root = _build_naval_grid_frame(
		phase1_root,
		"⚓ آرایش ناوگان (کشتی را بکشید یا برای چرخش لمس کنید)",
		Color(1.0, 0.88, 0.42),
		false,
		phase1_cell_meshes,
		false
	)
	phase1_grid_root.position = Vector3(-0.04, 0.0, 0.0)

	# Pre-allocated Ghost Preview Tiles
	ghost_preview_root = Node3D.new()
	ghost_preview_root.name = "GhostPreviewRoot"
	phase1_grid_root.add_child(ghost_preview_root)
	ghost_tile_meshes.clear()
	for _i in range(5):
		var g_box = MeshInstance3D.new()
		var bm = BoxMesh.new()
		bm.size = Vector3(CELL_PITCH - 0.012, 0.005, CELL_PITCH - 0.012)
		g_box.mesh = bm
		g_box.visible = false
		g_box.material_override = _mat_ghost_valid
		ghost_preview_root.add_child(g_box)
		ghost_tile_meshes.append(g_box)

	# Floating 3D Rotate Indicator Ring on Selected Ship
	selected_ship_rotate_badge = _create_selected_ship_rotate_indicator()
	phase1_grid_root.add_child(selected_ship_rotate_badge)

	# 3D drydock root kept for compatibility (ship selection now handled via 2D action dock)
	drydock_root = Node3D.new()
	drydock_root.name = "DrydockRoot"
	drydock_root.position = Vector3(-0.04, 0.0, 0.62)
	phase1_root.add_child(drydock_root)
	drydock_slot_highlights.clear()

func select_or_rotate_ship(s_len: int) -> void:
	if is_play_phase or is_board_saved:
		return
	_mark_piece_interaction()
	if selected_ship_len == s_len:
		_rotate_selected_ship()
	else:
		selected_ship_len = s_len
		_highlight_selected_drydock_berth()
		_rebuild_phase1_ships_visuals()
		_show_phase1_feedback("ناو %s انتخاب شد — برای چرخش دوباره کلیک کنید" % _fa_num(s_len), Color(1.0, 0.90, 0.45))

func _create_selected_ship_rotate_indicator() -> Node3D:
	var root = Node3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = CELL_PITCH * 0.28
	torus.outer_radius = CELL_PITCH * 0.36
	var ring = MeshInstance3D.new()
	ring.mesh = torus
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.88, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.78, 0.15)
	mat.emission_energy_multiplier = 1.4
	ring.material_override = mat
	root.add_child(ring)

	var lbl = _create_3d_label("🔄", 24, Color(1.0, 0.95, 0.55), 0.00165)
	lbl.position = Vector3(0, 0.012, 0)
	root.add_child(lbl)
	return root

func _create_drydock_3d_button(pos: Vector3, sz: Vector3, text_str: String, bg_col: Color) -> void:
	var btn_mesh = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = sz
	btn_mesh.mesh = bm
	btn_mesh.position = pos
	var mat = StandardMaterial3D.new()
	mat.albedo_color = bg_col
	mat.roughness = 0.28
	mat.metallic = 0.25
	btn_mesh.material_override = mat
	drydock_root.add_child(btn_mesh)

	var lbl = _create_3d_label(text_str, 32, Color.WHITE, 0.00175)
	lbl.position = pos + Vector3(0, 0.008, 0)
	drydock_root.add_child(lbl)

func _build_phase2_combat_ui() -> void:
	# 1. Attack Radar Board (Firing at opponent's fleet)
	attack_board_root = _build_naval_grid_frame(
		phase2_root,
		"🎯 میدان حمله (ناوگان حریف)",
		Color(1.0, 0.48, 0.40),
		true,
		attack_cell_meshes,
		true
	)
	attack_sunk_ships_root = Node3D.new()
	attack_sunk_ships_root.name = "AttackSunkShipsRoot"
	attack_board_root.add_child(attack_sunk_ships_root)

	attack_markers_root = Node3D.new()
	attack_markers_root.name = "AttackMarkersRoot"
	attack_board_root.add_child(attack_markers_root)

	attack_hover_reticle = _create_target_reticle()
	attack_hover_reticle.visible = false
	attack_board_root.add_child(attack_hover_reticle)

	_build_fleet_status_strip(attack_board_root, enemy_status_badges)

	# 2. My Fleet Defense Board (Viewing own 3D ships + opponent's shots)
	my_fleet_board_root = _build_naval_grid_frame(
		phase2_root,
		"🛡️ ناوگان خودی (میدان دفاع)",
		Color(0.38, 0.90, 0.98),
		false,
		defense_cell_meshes,
		true
	)
	defense_ships_root = Node3D.new()
	defense_ships_root.name = "DefenseShipsRoot"
	my_fleet_board_root.add_child(defense_ships_root)

	defense_markers_root = Node3D.new()
	defense_markers_root.name = "DefenseMarkersRoot"
	my_fleet_board_root.add_child(defense_markers_root)

	_build_fleet_status_strip(my_fleet_board_root, my_status_badges)

func _build_fleet_status_strip(parent_board: Node3D, badge_dict: Dictionary) -> void:
	var strip_z: float = (GRID_SIZE * CELL_PITCH) * 0.5 + 0.068
	var x_positions = [-0.34, -0.115, 0.115, 0.34]
	var lengths = [5, 4, 3, 2]
	for i in range(4):
		var s_len: int = lengths[i]
		var pill = MeshInstance3D.new()
		var pm = BoxMesh.new()
		pm.size = Vector3(0.195, 0.008, 0.056)
		pill.mesh = pm
		pill.position = Vector3(x_positions[i], 0.022, strip_z)
		var pmat = StandardMaterial3D.new()
		pmat.albedo_color = Color(0.12, 0.36, 0.28)
		pmat.roughness = 0.3
		pill.material_override = pmat
		parent_board.add_child(pill)

		var slbl = _create_3d_label("ناو %s" % _fa_num(s_len), 32, Color(0.84, 1.0, 0.90), 0.00175)
		slbl.position = Vector3(x_positions[i], 0.029, strip_z)
		parent_board.add_child(slbl)

		badge_dict[s_len] = {"pill": pill, "label": slbl}

func _update_fleet_status_badge(badge_dict: Dictionary, s_len: int, is_sunk: bool) -> void:
	if not badge_dict.has(s_len):
		return
	var entry = badge_dict[s_len]
	var pill: MeshInstance3D = entry["pill"]
	var slbl: Label3D = entry["label"]
	if is_instance_valid(pill) and pill.material_override is StandardMaterial3D:
		var mat: StandardMaterial3D = pill.material_override
		if is_sunk:
			mat.albedo_color = Color(0.60, 0.12, 0.14)
			mat.emission_enabled = true
			mat.emission = Color(0.85, 0.15, 0.15)
			mat.emission_energy_multiplier = 0.55
		else:
			mat.albedo_color = Color(0.12, 0.36, 0.28)
			mat.emission_enabled = false
	if is_instance_valid(slbl):
		if is_sunk:
			slbl.text = "غرق %s" % _fa_num(s_len)
			slbl.modulate = Color(1.0, 0.55, 0.55)
		else:
			slbl.text = "ناو %s" % _fa_num(s_len)
			slbl.modulate = Color(0.84, 1.0, 0.90)

func _create_target_reticle() -> Node3D:
	var root = Node3D.new()
	var torus_mesh = TorusMesh.new()
	torus_mesh.inner_radius = CELL_PITCH * 0.32
	torus_mesh.outer_radius = CELL_PITCH * 0.42
	var ring = MeshInstance3D.new()
	ring.mesh = torus_mesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.22)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.80, 0.15)
	mat.emission_energy_multiplier = 1.6
	ring.material_override = mat
	root.add_child(ring)
	return root

# ==============================================================================
# PROCEDURAL 3D WARSHIP GENERATOR (Scaled for CELL_PITCH = 0.122)
# ==============================================================================
func _create_warship_3d_model(ship_len: int, is_enemy_sunk: bool = false, is_ghost: bool = false) -> Node3D:
	var ship_root = Node3D.new()
	var total_len: float = float(ship_len) * CELL_PITCH - 0.020
	var hull_width: float = CELL_PITCH * 0.66
	var hull_height: float = 0.030

	var b_override: Material = null
	if is_enemy_sunk:
		b_override = _mat_ship_sunk_hull
	elif is_ghost:
		b_override = _mat_ghost_valid
	var blender_ship: MeshInstance3D = Mobile3DAssets.create_warship(ship_len, total_len, b_override)
	if blender_ship != null:
		blender_ship.name = "BlenderWarship"
		ship_root.add_child(blender_ship)
		if is_enemy_sunk:
			_add_destroyed_ship_damage_and_smoke(ship_root, ship_len, total_len, hull_width, hull_height)
		return ship_root

	var cache_key: String = "%d_%d_%d" % [ship_len, int(is_enemy_sunk), int(is_ghost)]
	if not _cached_warship_meshes.has(cache_key):
		var temp_ship = Node3D.new()
		var mat_hull: Material = _mat_ship_hull
		var mat_deck: Material = _mat_ship_deck
		var mat_dark: Material = _mat_ship_dark
		var mat_accent: Material = _mat_brass

		if is_enemy_sunk:
			mat_hull = _mat_ship_sunk_hull
			mat_deck = _mat_ship_sunk_deck
			mat_dark = _mat_ship_sunk_dark
			mat_accent = _mat_ship_sunk_rust
		elif is_ghost:
			mat_hull = _mat_ghost_valid
			mat_deck = _mat_ghost_valid
			mat_dark = _mat_ghost_valid
			mat_accent = _mat_ghost_valid

		var main_len: float = maxf(0.06, total_len - 0.075)
		var hull_mesh = MeshInstance3D.new()
		var hm = BoxMesh.new()
		hm.size = Vector3(hull_width, hull_height, main_len)
		hull_mesh.mesh = hm
		hull_mesh.position = Vector3(0, hull_height * 0.5, 0)
		hull_mesh.material_override = mat_hull
		temp_ship.add_child(hull_mesh)

		var bow_prism = MeshInstance3D.new()
		var bpm = CylinderMesh.new()
		bpm.top_radius = hull_width * 0.48
		bpm.bottom_radius = hull_width * 0.36
		bpm.height = hull_height
		bpm.radial_segments = 6
		bow_prism.mesh = bpm
		bow_prism.position = Vector3(0, hull_height * 0.5, main_len * 0.5 + 0.016)
		bow_prism.material_override = mat_hull
		temp_ship.add_child(bow_prism)

		var stern_prism = MeshInstance3D.new()
		stern_prism.mesh = bpm
		stern_prism.position = Vector3(0, hull_height * 0.5, -main_len * 0.5 - 0.014)
		stern_prism.material_override = mat_hull
		temp_ship.add_child(stern_prism)

		var deck_mesh = MeshInstance3D.new()
		var dm = BoxMesh.new()
		dm.size = Vector3(hull_width * 0.84, 0.008, main_len * 0.94)
		deck_mesh.mesh = dm
		deck_mesh.position = Vector3(0, hull_height + 0.004, 0)
		deck_mesh.material_override = mat_deck
		temp_ship.add_child(deck_mesh)

		if ship_len == 2:
			_add_ship_box(temp_ship, Vector3(0, hull_height + 0.018, -0.018), Vector3(hull_width * 0.58, 0.026, 0.062), mat_hull)
			_add_ship_turret(temp_ship, Vector3(0, hull_height + 0.010, 0.044), mat_dark, mat_accent, 1)
		elif ship_len == 3:
			_add_ship_box(temp_ship, Vector3(0, hull_height + 0.022, 0.0), Vector3(hull_width * 0.52, 0.034, 0.092), mat_dark)
			_add_ship_box(temp_ship, Vector3(0, hull_height + 0.048, -0.006), Vector3(0.012, 0.028, 0.012), mat_accent)
			_add_ship_turret(temp_ship, Vector3(0, hull_height + 0.010, 0.095), mat_hull, mat_accent, 2)
			_add_ship_turret(temp_ship, Vector3(0, hull_height + 0.010, -0.095), mat_hull, mat_accent, 1)
		elif ship_len == 4:
			_add_ship_box(temp_ship, Vector3(0, hull_height + 0.026, 0.020), Vector3(hull_width * 0.62, 0.038, 0.090), mat_hull)
			_add_ship_box(temp_ship, Vector3(0, hull_height + 0.048, 0.026), Vector3(hull_width * 0.42, 0.024, 0.052), mat_dark)
			var funnel = MeshInstance3D.new()
			var fm = CylinderMesh.new()
			fm.top_radius = 0.016
			fm.bottom_radius = 0.020
			fm.height = 0.042
			funnel.mesh = fm
			funnel.position = Vector3(0, hull_height + 0.026, -0.044)
			funnel.material_override = mat_dark
			temp_ship.add_child(funnel)
			_add_ship_turret(temp_ship, Vector3(0, hull_height + 0.011, 0.135), mat_dark, mat_accent, 2)
			_add_ship_turret(temp_ship, Vector3(0, hull_height + 0.011, -0.135), mat_dark, mat_accent, 2)
		else:
			# 5-cell Heavy Battleship / Dreadnought matching cruiser style
			_add_ship_box(temp_ship, Vector3(0, hull_height + 0.020, 0.0), Vector3(hull_width * 0.66, 0.028, 0.240), mat_hull)
			_add_ship_box(temp_ship, Vector3(0, hull_height + 0.044, 0.032), Vector3(hull_width * 0.56, 0.034, 0.098), mat_hull)
			_add_ship_box(temp_ship, Vector3(0, hull_height + 0.068, 0.026), Vector3(hull_width * 0.40, 0.024, 0.060), mat_dark)
			for fz in [-0.026, -0.082]:
				var funnel = MeshInstance3D.new()
				var fm = CylinderMesh.new()
				fm.top_radius = 0.015
				fm.bottom_radius = 0.019
				fm.height = 0.048
				funnel.mesh = fm
				funnel.position = Vector3(0, hull_height + 0.034, fz)
				funnel.material_override = mat_dark
				temp_ship.add_child(funnel)
			_add_ship_turret(temp_ship, Vector3(0, hull_height + 0.011, 0.195), mat_dark, mat_accent, 2)
			_add_ship_turret(temp_ship, Vector3(0, hull_height + 0.024, 0.142), mat_dark, mat_accent, 2)
			_add_ship_turret(temp_ship, Vector3(0, hull_height + 0.024, -0.148), mat_dark, mat_accent, 2)
			_add_ship_turret(temp_ship, Vector3(0, hull_height + 0.011, -0.202), mat_dark, mat_accent, 2)

		if is_enemy_sunk:
			_add_destroyed_ship_damage_geometry(temp_ship, ship_len, total_len, hull_height)

		_cached_warship_meshes[cache_key] = BaseGameBoard.bake_node_tree_to_mesh(temp_ship, not is_ghost)
		temp_ship.free()

	var ship_mi = MeshInstance3D.new()
	ship_mi.name = "BakedWarship"
	ship_mi.mesh = _cached_warship_meshes[cache_key]
	if GameManager.is_mobile:
		ship_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ship_root.add_child(ship_mi)

	if is_enemy_sunk:
		_add_destroyed_ship_damage_and_smoke(ship_root, ship_len, total_len, hull_width, hull_height)

	return ship_root

func _add_destroyed_ship_damage_geometry(target_root: Node3D, ship_len: int, total_len: float, hull_height: float) -> void:
	var vent_count: int = clampi(ship_len - 1, 2, 4)
	var span: float = total_len * 0.66
	for i in range(vent_count):
		var t: float = 0.0 if vent_count <= 1 else (float(i) / float(vent_count - 1)) - 0.5
		var z_off: float = t * span
		var x_off: float = (-0.007 if (i % 2 == 0) else 0.007)
		var breach_pos: Vector3 = Vector3(x_off, hull_height + 0.014, z_off)

		# Scorched shell-breach crater rim
		var crater_rim = MeshInstance3D.new()
		crater_rim.mesh = _shared_crater_torus
		crater_rim.position = breach_pos
		crater_rim.material_override = _mat_ship_sunk_dark
		target_root.add_child(crater_rim)

		# Jagged twisted hull plates around breach
		for s_idx in range(3):
			var shard = MeshInstance3D.new()
			shard.mesh = _shared_shard_box
			var ang: float = float(s_idx) * (TAU / 3.0) + float(i) * 0.7
			shard.position = breach_pos + Vector3(cos(ang) * 0.013, 0.005, sin(ang) * 0.013)
			shard.rotation = Vector3(0.45, ang, -0.35)
			shard.material_override = _mat_ship_sunk_rust if (s_idx == 0) else _mat_ship_sunk_dark
			target_root.add_child(shard)

		# Subtle deep-crimson glowing ember crack inside the dark crater
		var ember_core = MeshInstance3D.new()
		ember_core.mesh = _shared_ember_sphere
		ember_core.position = breach_pos + Vector3(0, 0.001, 0)
		ember_core.material_override = _mat_ship_sunk_fire
		target_root.add_child(ember_core)

func _add_destroyed_ship_damage_and_smoke(ship_root: Node3D, ship_len: int, total_len: float, _hull_width: float, hull_height: float) -> void:
	var vent_count: int = clampi(ship_len - 1, 2, 4)
	var max_plumes: int = mini(vent_count, 2) if GameManager.is_mobile else vent_count
	var span: float = total_len * 0.66
	for i in range(max_plumes):
		var t: float = 0.0 if max_plumes <= 1 else (float(i) / float(max_plumes - 1)) - 0.5
		var z_off: float = t * span
		var x_off: float = (-0.007 if (i % 2 == 0) else 0.007)
		var breach_pos: Vector3 = Vector3(x_off, hull_height + 0.014, z_off)

		# Continuous rising 3D dark naval smoke plume + ember sparks
		var smoke_plume = _create_continuous_smoke_plume_node(1.0)
		smoke_plume.position = breach_pos + Vector3(0, 0.006, 0)
		ship_root.add_child(smoke_plume)

func _ensure_shared_smoke_resources(is_mobile: bool) -> void:
	if _shared_smoke_puff_mesh == null:
		_shared_smoke_puff_mesh = SphereMesh.new()
		_shared_smoke_puff_mesh.radius = 0.016
		_shared_smoke_puff_mesh.height = 0.028
		_shared_smoke_puff_mesh.radial_segments = 4 if is_mobile else 8
		_shared_smoke_puff_mesh.rings = 3 if is_mobile else 5
	if _shared_smoke_scale_curve == null:
		_shared_smoke_scale_curve = Curve.new()
		_shared_smoke_scale_curve.add_point(Vector2(0.0, 0.42))
		_shared_smoke_scale_curve.add_point(Vector2(0.45, 1.05))
		_shared_smoke_scale_curve.add_point(Vector2(1.0, 1.55))
	if _shared_smoke_gradient == null:
		_shared_smoke_gradient = Gradient.new()
		_shared_smoke_gradient.set_offset(0, 0.0)
		_shared_smoke_gradient.set_color(0, Color(0.09, 0.10, 0.12, 0.88))
		_shared_smoke_gradient.add_point(0.30, Color(0.16, 0.18, 0.21, 0.74))
		_shared_smoke_gradient.add_point(0.70, Color(0.26, 0.28, 0.32, 0.42))
		_shared_smoke_gradient.set_offset(1, 1.0)
		_shared_smoke_gradient.set_color(1, Color(0.34, 0.36, 0.40, 0.0))

func _create_continuous_smoke_plume_node(intensity_scale: float = 1.0) -> Node3D:
	var plume_root = Node3D.new()
	var is_mobile = GameManager.is_mobile
	_ensure_shared_smoke_resources(is_mobile)

	# 1. CPUParticles3D billowing dark charcoal/ash 3D smoke spheres (shared mesh/curve/gradient)
	var smoke_particles = CPUParticles3D.new()
	smoke_particles.amount = maxi(4, int(round((5.0 if is_mobile else 18.0) * intensity_scale)))
	smoke_particles.lifetime = 1.5 if is_mobile else 1.75
	smoke_particles.preprocess = 0.5 if is_mobile else 0.85
	smoke_particles.speed_scale = 1.0
	smoke_particles.explosiveness = 0.0
	smoke_particles.randomness = 0.35
	smoke_particles.local_coords = false

	smoke_particles.mesh = _shared_smoke_puff_mesh
	smoke_particles.material_override = _mat_smoke_puff

	smoke_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke_particles.emission_sphere_radius = 0.010 * intensity_scale
	smoke_particles.direction = Vector3(0.26, 1.0, -0.22).normalized()
	smoke_particles.spread = 22.0
	smoke_particles.gravity = Vector3(0.05, 0.14, -0.04)
	smoke_particles.initial_velocity_min = 0.042
	smoke_particles.initial_velocity_max = 0.082
	smoke_particles.damping_min = 0.02
	smoke_particles.damping_max = 0.05
	smoke_particles.scale_amount_min = 0.70 * intensity_scale
	smoke_particles.scale_amount_max = 1.45 * intensity_scale
	smoke_particles.scale_amount_curve = _shared_smoke_scale_curve
	smoke_particles.color_ramp = _shared_smoke_gradient
	smoke_particles.emitting = true
	plume_root.add_child(smoke_particles)

	# 2. Subtle rising glowing ember cinders at the base of the smoke (suppressed on mobile)
	if not is_mobile:
		var ember_particles = CPUParticles3D.new()
		ember_particles.amount = maxi(3, int(round(5.0 * intensity_scale)))
		ember_particles.lifetime = 0.95
		ember_particles.preprocess = 0.4
		ember_particles.local_coords = false

		var spark_mesh = BoxMesh.new()
		spark_mesh.size = Vector3(0.005, 0.005, 0.005) * intensity_scale
		ember_particles.mesh = spark_mesh
		ember_particles.material_override = _mat_ship_sunk_fire
		ember_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		ember_particles.emission_sphere_radius = 0.008 * intensity_scale
		ember_particles.direction = Vector3(0.18, 1.0, -0.15).normalized()
		ember_particles.spread = 28.0
		ember_particles.gravity = Vector3(0.03, 0.10, -0.03)
		ember_particles.initial_velocity_min = 0.05
		ember_particles.initial_velocity_max = 0.10
		ember_particles.scale_amount_min = 0.5
		ember_particles.scale_amount_max = 1.1
		ember_particles.emitting = true
		plume_root.add_child(ember_particles)

	return plume_root

func _add_ship_box(parent_node: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var mi = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent_node.add_child(mi)

func _add_ship_turret(parent_node: Node3D, pos: Vector3, mat_base: Material, mat_barrel: Material, barrel_count: int) -> void:
	var base = MeshInstance3D.new()
	var cm = CylinderMesh.new()
	cm.top_radius = 0.019
	cm.bottom_radius = 0.023
	cm.height = 0.018
	base.mesh = cm
	base.position = pos
	base.material_override = mat_base
	parent_node.add_child(base)

	for i in range(barrel_count):
		var x_off: float = 0.0 if barrel_count == 1 else (-0.007 + float(i) * 0.014)
		var barrel = MeshInstance3D.new()
		var b_cyl = CylinderMesh.new()
		b_cyl.top_radius = 0.0035
		b_cyl.bottom_radius = 0.004
		b_cyl.height = 0.034
		barrel.mesh = b_cyl
		barrel.rotation.x = PI * 0.5
		barrel.position = pos + Vector3(x_off, 0.004, 0.022)
		barrel.material_override = mat_barrel
		parent_node.add_child(barrel)

# ==============================================================================
# PHASE 1: FLEET PLACEMENT, LIVE DRAGGING & EASY ROTATION LOGIC
# ==============================================================================
func _apply_default_initial_fleet() -> void:
	var default_layout = {
		5: {"cells": [0, 8, 16, 24, 32], "horiz": false},
		4: {"cells": [1, 9, 17, 25], "horiz": false},
		3: {"cells": [2, 10, 18], "horiz": false},
		2: {"cells": [3, 11], "horiz": false}
	}
	for s_len in SHIP_LENGTHS:
		fleet_state[s_len]["cells"] = default_layout[s_len]["cells"].duplicate()
		fleet_state[s_len]["is_horizontal"] = default_layout[s_len]["horiz"]
		fleet_state[s_len]["placed"] = true
	selected_ship_len = 5
	_rebuild_phase1_ships_visuals()
	_highlight_selected_drydock_berth()

func _get_fleet_cache_keys() -> Array[String]:
	var keys: Array[String] = []
	if not GameManager.active_game_id.is_empty():
		keys.append(str(GameManager.active_game_id))
	var open_id: String = GameManager.get_open_game_id()
	if not open_id.is_empty() and not (open_id in keys):
		keys.append(open_id)
	keys.append("latest")
	return keys

func _save_fleet_to_cache() -> void:
	var snap: Dictionary = {
		"is_board_saved": is_board_saved,
		"has_custom": _has_custom_phase1_edits,
		"ships": {}
	}
	for s_len in SHIP_LENGTHS:
		var cells_copy: Array[int] = []
		for c in fleet_state[s_len]["cells"]:
			cells_copy.append(int(c))
		snap["ships"][s_len] = {
			"cells": cells_copy,
			"is_horizontal": bool(fleet_state[s_len]["is_horizontal"]),
			"placed": bool(fleet_state[s_len]["placed"])
		}
	var keys = _get_fleet_cache_keys()
	for k in keys:
		_saved_fleet_memory[k] = snap.duplicate(true)
	var cfg = ConfigFile.new()
	cfg.load(FLEET_CACHE_PATH)
	for k in keys:
		cfg.set_value(k, "is_board_saved", is_board_saved)
		cfg.set_value(k, "has_custom", _has_custom_phase1_edits)
		for s_len in SHIP_LENGTHS:
			cfg.set_value(k, "cells_%d" % s_len, snap["ships"][s_len]["cells"])
			cfg.set_value(k, "horiz_%d" % s_len, snap["ships"][s_len]["is_horizontal"])
	cfg.save(FLEET_CACHE_PATH)

func _load_fleet_from_cache() -> bool:
	var keys = _get_fleet_cache_keys()
	for k in keys:
		if _saved_fleet_memory.has(k):
			var snap: Dictionary = _saved_fleet_memory[k]
			if _apply_cached_ships_dict(snap.get("ships", {})):
				_has_custom_phase1_edits = bool(snap.get("has_custom", true))
				return true
	var cfg = ConfigFile.new()
	if cfg.load(FLEET_CACHE_PATH) == OK:
		for k in keys:
			if cfg.has_section(k):
				var ships_dict: Dictionary = {}
				for s_len in SHIP_LENGTHS:
					var c_arr = cfg.get_value(k, "cells_%d" % s_len, [])
					var h_val = bool(cfg.get_value(k, "horiz_%d" % s_len, false))
					ships_dict[s_len] = {"cells": c_arr, "is_horizontal": h_val, "placed": true}
				if _apply_cached_ships_dict(ships_dict):
					_has_custom_phase1_edits = bool(cfg.get_value(k, "has_custom", true))
					return true
	return false

func _apply_cached_ships_dict(ships_dict: Dictionary) -> bool:
	if typeof(ships_dict) != TYPE_DICTIONARY:
		return false
	var used: Dictionary = {}
	var parsed: Dictionary = {}
	for s_len in SHIP_LENGTHS:
		var entry = ships_dict.get(s_len, ships_dict.get(str(s_len), null))
		if typeof(entry) != TYPE_DICTIONARY:
			return false
		var raw_cells = entry.get("cells", [])
		if typeof(raw_cells) != TYPE_ARRAY or raw_cells.size() != s_len:
			return false
		var clean_cells: Array[int] = []
		for c in raw_cells:
			var ci: int = int(c)
			if ci < 0 or ci >= TOTAL_CELLS or used.has(ci):
				return false
			used[ci] = true
			clean_cells.append(ci)
		clean_cells.sort()
		var is_horiz: bool = (clean_cells.size() >= 2 and (clean_cells[1] - clean_cells[0] == 1))
		parsed[s_len] = {"cells": clean_cells, "is_horizontal": is_horiz}
	for s_len in SHIP_LENGTHS:
		fleet_state[s_len]["cells"] = parsed[s_len]["cells"]
		fleet_state[s_len]["is_horizontal"] = parsed[s_len]["is_horizontal"]
		fleet_state[s_len]["placed"] = true
	return true

func _reconstruct_ship_from_hits(s_len: int, hit_cells: Array) -> void:
	if hit_cells.is_empty():
		return
	var clean_hits: Array[int] = []
	for h in hit_cells:
		clean_hits.append(int(h))
	clean_hits.sort()
	var cur_cells: Array = fleet_state[s_len]["cells"]
	var all_match: bool = (cur_cells.size() == s_len)
	for h in clean_hits:
		if not (h in cur_cells):
			all_match = false
			break
	if all_match:
		return
	var try_orientations: Array[bool] = [true, false]
	if clean_hits.size() >= 2:
		var diff: int = clean_hits[1] - clean_hits[0]
		if diff < GRID_SIZE:
			try_orientations = [true]
		else:
			try_orientations = [false]
	for is_horiz in try_orientations:
		for start_idx in range(TOTAL_CELLS):
			var r: int = start_idx / GRID_SIZE
			var c: int = start_idx % GRID_SIZE
			if is_horiz and (c + s_len > GRID_SIZE):
				continue
			if (not is_horiz) and (r + s_len > GRID_SIZE):
				continue
			var cand = _compute_candidate_cells(start_idx, s_len, is_horiz)
			var covers_all: bool = true
			for h in clean_hits:
				if not (h in cand):
					covers_all = false
					break
			if covers_all and _are_cells_free_for_ship(cand, s_len):
				fleet_state[s_len]["cells"] = cand
				fleet_state[s_len]["is_horizontal"] = is_horiz
				fleet_state[s_len]["placed"] = true
				return

func _compute_candidate_cells(anchor_idx: int, s_len: int, is_horiz: bool) -> Array[int]:
	var r: int = clampi(anchor_idx / GRID_SIZE, 0, GRID_SIZE - 1)
	var c: int = clampi(anchor_idx % GRID_SIZE, 0, GRID_SIZE - 1)
	if is_horiz:
		if c + s_len > GRID_SIZE:
			c = GRID_SIZE - s_len
	else:
		if r + s_len > GRID_SIZE:
			r = GRID_SIZE - s_len
	var result: Array[int] = []
	for step in range(s_len):
		var nr: int = r + (0 if is_horiz else step)
		var nc: int = c + (step if is_horiz else 0)
		result.append(nr * GRID_SIZE + nc)
	return result

func _compute_anchor_from_grabbed_cell(hovered_cell: int, s_len: int, is_horiz: bool, seg_offset: int) -> int:
	var r: int = hovered_cell / GRID_SIZE
	var c: int = hovered_cell % GRID_SIZE
	if is_horiz:
		c = clampi(c - seg_offset, 0, GRID_SIZE - s_len)
	else:
		r = clampi(r - seg_offset, 0, GRID_SIZE - s_len)
	return r * GRID_SIZE + c

func _are_cells_free_for_ship(candidate_cells: Array[int], ignore_ship_len: int) -> bool:
	if candidate_cells.is_empty():
		return false
	for idx in candidate_cells:
		if idx < 0 or idx >= TOTAL_CELLS:
			return false
	for other_len in SHIP_LENGTHS:
		if other_len == ignore_ship_len:
			continue
		if not fleet_state[other_len]["placed"]:
			continue
		var occupied: Array = fleet_state[other_len]["cells"]
		for idx in candidate_cells:
			if idx in occupied:
				return false
	return true

func _try_place_ship_at(s_len: int, anchor_idx: int, is_horiz: bool, play_sfx: bool = true) -> bool:
	var cells = _compute_candidate_cells(anchor_idx, s_len, is_horiz)
	if not _are_cells_free_for_ship(cells, s_len):
		return false
	fleet_state[s_len]["cells"] = cells
	fleet_state[s_len]["is_horizontal"] = is_horiz
	fleet_state[s_len]["placed"] = true
	_has_custom_phase1_edits = true
	_save_fleet_to_cache()
	if play_sfx:
		AudioManager.play_sound("tap_button")
	_rebuild_phase1_ships_visuals()
	_highlight_selected_drydock_berth()
	return true

func _rotate_selected_ship(pivot_cell_override: int = -1) -> void:
	if is_play_phase or is_board_saved:
		return
	var st = fleet_state.get(selected_ship_len)
	if st == null:
		return
	var new_horiz: bool = not st["is_horizontal"]
	if not st["placed"] or st["cells"].is_empty():
		st["is_horizontal"] = new_horiz
		_show_phase1_feedback("جهت ناو %s تغییر کرد" % _fa_num(selected_ship_len), Color(0.55, 0.92, 1.0))
		return

	var cur_cells: Array = st["cells"]
	# Determine pivot cell (either the clicked segment or the center of the ship!)
	var pivot_idx: int = pivot_cell_override
	var seg_idx: int = cur_cells.find(pivot_idx)
	if seg_idx == -1:
		seg_idx = cur_cells.size() / 2
		pivot_idx = int(cur_cells[seg_idx])

	var pivot_r: int = pivot_idx / GRID_SIZE
	var pivot_c: int = pivot_idx % GRID_SIZE

	# Ideal anchor in new orientation so ship rotates around pivot_idx
	var ideal_r: int = pivot_r - (0 if new_horiz else seg_idx)
	var ideal_c: int = pivot_c - (seg_idx if new_horiz else 0)
	ideal_r = clampi(ideal_r, 0, GRID_SIZE - (1 if new_horiz else selected_ship_len))
	ideal_c = clampi(ideal_c, 0, GRID_SIZE - (selected_ship_len if new_horiz else 1))

	# 2D spiral/Manhattan search around (ideal_r, ideal_c) so rotation ALWAYS finds nearest free spot!
	var best_cells: Array[int] = []
	var best_dist: int = 999
	for dr in range(-GRID_SIZE, GRID_SIZE + 1):
		for dc in range(-GRID_SIZE, GRID_SIZE + 1):
			var tr: int = ideal_r + dr
			var tc: int = ideal_c + dc
			if tr < 0 or tc < 0:
				continue
			if new_horiz and (tc + selected_ship_len > GRID_SIZE or tr >= GRID_SIZE):
				continue
			if (not new_horiz) and (tr + selected_ship_len > GRID_SIZE or tc >= GRID_SIZE):
				continue
			var dist: int = abs(dr) + abs(dc)
			if dist >= best_dist:
				continue
			var cand = _compute_candidate_cells(tr * GRID_SIZE + tc, selected_ship_len, new_horiz)
			if _are_cells_free_for_ship(cand, selected_ship_len):
				best_dist = dist
				best_cells = cand

	if not best_cells.is_empty():
		st["cells"] = best_cells
		st["is_horizontal"] = new_horiz
		_has_custom_phase1_edits = true
		_save_fleet_to_cache()
		AudioManager.play_sound("tap_button")
		_rebuild_phase1_ships_visuals()
		_highlight_selected_drydock_berth()
		_show_phase1_feedback("🔄 ناو %s چرخانده شد" % _fa_num(selected_ship_len), Color(0.55, 0.95, 1.0))
	else:
		_show_phase1_feedback("فضای کافی برای چرخش نیست!", Color(1.0, 0.45, 0.45))

func _randomize_fleet_placement() -> void:
	if is_play_phase or is_board_saved:
		return
	for s_len in SHIP_LENGTHS:
		fleet_state[s_len]["placed"] = false
		fleet_state[s_len]["cells"] = []

	var lengths_desc = [5, 4, 3, 2]
	for s_len in lengths_desc:
		var placed_ok: bool = false
		for _attempt in range(120):
			var rand_horiz: bool = (randi() % 2 == 0)
			var rand_idx: int = randi() % TOTAL_CELLS
			var cells = _compute_candidate_cells(rand_idx, s_len, rand_horiz)
			if _are_cells_free_for_ship(cells, s_len):
				fleet_state[s_len]["cells"] = cells
				fleet_state[s_len]["is_horizontal"] = rand_horiz
				fleet_state[s_len]["placed"] = true
				placed_ok = true
				break
		if not placed_ok:
			_apply_default_initial_fleet()
			return

	_has_custom_phase1_edits = true
	_save_fleet_to_cache()
	AudioManager.play_sound("tap_button")
	_rebuild_phase1_ships_visuals()
	_highlight_selected_drydock_berth()
	_show_phase1_feedback("🎲 ناوگان به صورت تصادفی چیده شد!", Color(0.45, 1.0, 0.68))

func _rebuild_phase1_ships_visuals() -> void:
	for s_len in phase1_ship_nodes.keys():
		var old_node = phase1_ship_nodes[s_len]
		if is_instance_valid(old_node):
			old_node.queue_free()
	phase1_ship_nodes.clear()

	for idx in range(phase1_cell_meshes.size()):
		var r: int = idx / GRID_SIZE
		var c: int = idx % GRID_SIZE
		var cm: MeshInstance3D = phase1_cell_meshes[idx]
		if is_instance_valid(cm):
			cm.material_override = _mat_ocean_cell if ((r + c) % 2 == 0) else _mat_ocean_alt

	if is_instance_valid(selected_ship_rotate_badge):
		selected_ship_rotate_badge.visible = false

	for s_len in SHIP_LENGTHS:
		var st = fleet_state[s_len]
		if not st["placed"] or st["cells"].is_empty():
			continue
		var cells: Array = st["cells"]
		var is_horiz: bool = st["is_horizontal"]
		var p_first: Vector3 = _cell_index_to_local_pos(int(cells[0]))
		var p_last: Vector3 = _cell_index_to_local_pos(int(cells[cells.size() - 1]))
		var center_pos: Vector3 = (p_first + p_last) * 0.5
		var is_sel: bool = (s_len == selected_ship_len)
		center_pos.y = 0.044 if (is_sel and is_dragging_ship) else 0.032

		var ship_node = _create_warship_3d_model(s_len, false, false)
		ship_node.position = center_pos
		ship_node.rotation.y = (PI * 0.5) if is_horiz else 0.0
		phase1_grid_root.add_child(ship_node)
		phase1_ship_nodes[s_len] = ship_node

		if is_sel and is_instance_valid(selected_ship_rotate_badge) and not is_board_saved:
			selected_ship_rotate_badge.visible = true
			selected_ship_rotate_badge.position = Vector3(center_pos.x, center_pos.y + 0.046, center_pos.z)

		for c_idx in cells:
			if c_idx >= 0 and c_idx < phase1_cell_meshes.size():
				var cm: MeshInstance3D = phase1_cell_meshes[c_idx]
				if is_instance_valid(cm):
					cm.material_override = _mat_cell_ship_sel if is_sel else _mat_cell_ship_placed

func _highlight_selected_drydock_berth() -> void:
	for s_len in drydock_slot_highlights.keys():
		var box: MeshInstance3D = drydock_slot_highlights[s_len]
		if not is_instance_valid(box) or not (box.material_override is StandardMaterial3D):
			continue
		var mat: StandardMaterial3D = box.material_override
		var is_placed: bool = fleet_state[s_len]["placed"]
		if s_len == selected_ship_len:
			mat.albedo_color = Color(0.85, 0.65, 0.18)
			mat.emission_enabled = true
			mat.emission = Color(0.95, 0.72, 0.20)
			mat.emission_energy_multiplier = 0.55
		elif is_placed:
			mat.albedo_color = Color(0.12, 0.38, 0.28)
			mat.emission_enabled = false
		else:
			mat.albedo_color = Color(0.14, 0.24, 0.34)
			mat.emission_enabled = false

func _update_ghost_preview(anchor_idx: int) -> void:
	if anchor_idx < 0 or is_play_phase or is_board_saved or selected_ship_len <= 0:
		for g_mesh in ghost_tile_meshes:
			if is_instance_valid(g_mesh):
				g_mesh.visible = false
		return

	var is_horiz: bool = fleet_state[selected_ship_len]["is_horizontal"]
	var candidate = _compute_candidate_cells(anchor_idx, selected_ship_len, is_horiz)
	var is_valid: bool = _are_cells_free_for_ship(candidate, selected_ship_len)
	var ghost_mat: StandardMaterial3D = _mat_ghost_valid if is_valid else _mat_ghost_invalid

	for i in range(ghost_tile_meshes.size()):
		var g_mesh: MeshInstance3D = ghost_tile_meshes[i]
		if not is_instance_valid(g_mesh):
			continue
		if i < candidate.size():
			var pos = _cell_index_to_local_pos(candidate[i])
			g_mesh.position = Vector3(pos.x, 0.034, pos.z)
			g_mesh.material_override = ghost_mat
			g_mesh.visible = true
		else:
			g_mesh.visible = false

func _show_phase1_feedback(msg: String, col: Color) -> void:
	if is_instance_valid(lbl_phase1_hint):
		lbl_phase1_hint.text = msg
		lbl_phase1_hint.modulate = col

# ==============================================================================
# HUD BUTTON CALLBACKS (Matches FekrBekr Interface in Main & BaseGameHUD)
# ==============================================================================
func _on_hud_submit_pressed() -> void:
	submit_code()

func _on_hud_clear_pressed() -> void:
	clear_current_row()

func _on_hud_opponent_pressed() -> void:
	toggle_opponent_view()

func _on_hud_dual_pressed() -> void:
	toggle_dual_view()

func clear_current_row() -> void:
	if is_play_phase or is_board_saved:
		return
	_randomize_fleet_placement()

func submit_code() -> void:
	if is_play_phase or is_board_saved:
		return
	for s_len in SHIP_LENGTHS:
		if not fleet_state[s_len]["placed"] or fleet_state[s_len]["cells"].size() != s_len:
			_apply_default_initial_fleet()
			break

	var payload: Dictionary = {}
	for s_len in SHIP_LENGTHS:
		var cells_arr: Array[int] = []
		for idx in fleet_state[s_len]["cells"]:
			cells_arr.append(int(idx))
		cells_arr.sort()
		payload[str(s_len)] = cells_arr

	is_board_saved = true
	_save_fleet_to_cache()
	set_board_locked(true)
	_update_ghost_preview(-1)
	if is_instance_valid(selected_ship_rotate_badge):
		selected_ship_rotate_badge.visible = false
	AudioManager.play_sound("tap_button")
	_show_phase1_feedback("✓ ناوگان ثبت شد! در انتظار آماده شدن حریف...", Color(0.45, 1.0, 0.65))
	NetworkManager.send_save_board(payload)

	var hud = _get_hud()
	if hud:
		if hud.has_method("show_toast_hint"):
			hud.show_toast_hint("⚓ آرایش ناوگان ثبت شد. منتظر آماده شدن حریف باشید...")
		if hud.has_method("set_waiting_opponent"):
			hud.set_waiting_opponent("ناوگان شما ثبت شد. در انتظار حریف...")

func toggle_opponent_view() -> void:
	if not is_play_phase:
		return
	AudioManager.play_sound("tap_button")
	if view_mode == ViewMode.OPP_BOARD:
		view_mode = ViewMode.MY_BOARD
		show_hint("🎯 نمایش میدان حمله (ناوگان حریف)")
	else:
		view_mode = ViewMode.OPP_BOARD
		show_hint("🛡️ نمایش ناوگان شما (میدان دفاع)")
	_animate_view_transition()

func toggle_dual_view() -> void:
	if not is_play_phase:
		return
	AudioManager.play_sound("tap_button")
	if view_mode == ViewMode.DUAL:
		view_mode = ViewMode.MY_BOARD
		show_hint("🎯 نمایش میدان حمله (ناوگان حریف)")
	else:
		view_mode = ViewMode.DUAL
		show_hint("👥 نمایش همزمان هر دو میدان نبرد")
	_animate_view_transition()

func _animate_view_transition() -> void:
	if not is_instance_valid(attack_board_root) or not is_instance_valid(my_fleet_board_root):
		return
	var tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if view_mode == ViewMode.MY_BOARD:
		attack_board_root.visible = true
		my_fleet_board_root.visible = true
		tw.tween_property(attack_board_root, "position", Vector3(-0.04, 0.0, 0.02), 0.32)
		tw.tween_property(attack_board_root, "scale", Vector3(1.04, 1.04, 1.04), 0.32)
		tw.tween_property(my_fleet_board_root, "position", Vector3(2.4, -0.05, 0.02), 0.32)
		tw.tween_property(my_fleet_board_root, "scale", Vector3(0.60, 0.60, 0.60), 0.32)
	elif view_mode == ViewMode.OPP_BOARD:
		attack_board_root.visible = true
		my_fleet_board_root.visible = true
		tw.tween_property(attack_board_root, "position", Vector3(-2.4, -0.05, 0.02), 0.32)
		tw.tween_property(attack_board_root, "scale", Vector3(0.60, 0.60, 0.60), 0.32)
		tw.tween_property(my_fleet_board_root, "position", Vector3(-0.04, 0.0, 0.02), 0.32)
		tw.tween_property(my_fleet_board_root, "scale", Vector3(1.04, 1.04, 1.04), 0.32)
	else:
		attack_board_root.visible = true
		my_fleet_board_root.visible = true
		tw.tween_property(attack_board_root, "position", Vector3(-0.42, 0.0, 0.02), 0.32)
		tw.tween_property(attack_board_root, "scale", Vector3(0.64, 0.64, 0.64), 0.32)
		tw.tween_property(my_fleet_board_root, "position", Vector3(0.35, 0.0, 0.02), 0.32)
		tw.tween_property(my_fleet_board_root, "scale", Vector3(0.64, 0.64, 0.64), 0.32)

func _update_phase_visibility() -> void:
	if is_instance_valid(phase1_root):
		phase1_root.visible = not is_play_phase
	if is_instance_valid(phase2_root):
		phase2_root.visible = is_play_phase
	if is_play_phase:
		_animate_view_transition()

func _populate_defense_board_ships() -> void:
	for ch in defense_ships_root.get_children():
		ch.queue_free()
	for s_len in SHIP_LENGTHS:
		var st = fleet_state[s_len]
		if not st["placed"] or st["cells"].is_empty():
			continue
		var cells: Array = st["cells"]
		var is_horiz: bool = st["is_horizontal"]
		var p_first: Vector3 = _cell_index_to_local_pos(int(cells[0]))
		var p_last: Vector3 = _cell_index_to_local_pos(int(cells[cells.size() - 1]))
		var center_pos: Vector3 = (p_first + p_last) * 0.5
		center_pos.y = 0.032

		var is_sunk_def: bool = bool(sunk_my_ships.get(s_len, false))
		var ship_node = _create_warship_3d_model(s_len, is_sunk_def, false)
		ship_node.name = "MyDefenseShip_%d" % s_len
		ship_node.position = center_pos
		ship_node.rotation.y = (PI * 0.5) if is_horiz else 0.0
		if is_sunk_def:
			ship_node.rotation.z = deg_to_rad(14.0)
			ship_node.position.y = 0.020
		defense_ships_root.add_child(ship_node)

# ==============================================================================
# MATHEMATICAL RAY-PLANE INTERSECTION (Live Dragging & 60fps Selection)
# ==============================================================================
func _project_screen_to_board_plane(screen_pos: Vector2, plane_h: float = 0.031) -> Variant:
	var vp = get_viewport()
	if vp == null:
		return null
	var cam = vp.get_camera_3d()
	if cam == null:
		return null
	var ray_origin = cam.project_ray_origin(screen_pos)
	var ray_dir = cam.project_ray_normal(screen_pos)
	var plane = Plane(Vector3.UP, global_position.y + plane_h)
	return plane.intersects_ray(ray_origin, ray_dir)

func _world_to_grid_cell(grid_node: Node3D, world_pt: Vector3) -> int:
	if not is_instance_valid(grid_node) or not grid_node.visible:
		return -1
	var local_pt: Vector3 = grid_node.to_local(world_pt)
	var half_span: float = (GRID_SIZE * CELL_PITCH) * 0.5
	if abs(local_pt.x) > half_span or abs(local_pt.z) > half_span:
		return -1
	var col: int = clampi(int(floor((local_pt.x + half_span) / CELL_PITCH)), 0, GRID_SIZE - 1)
	var row: int = clampi(int(floor((local_pt.z + half_span) / CELL_PITCH)), 0, GRID_SIZE - 1)
	return row * GRID_SIZE + col

func _get_ship_at_cell(cell_idx: int) -> int:
	for s_len in SHIP_LENGTHS:
		if fleet_state[s_len]["placed"] and (cell_idx in fleet_state[s_len]["cells"]):
			return s_len
	return 0

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not GameManager.is_game_active:
		return

	if not is_play_phase:
		_handle_phase1_input(event)
	else:
		_handle_phase2_input(event)

func _handle_phase1_input(event: InputEvent) -> void:
	if is_board_saved:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if _is_gui_blocking_at(event.position):
			return
		_mark_piece_interaction()
		_rotate_selected_ship()
		get_viewport().set_input_as_handled()
		return

	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch):
		var pos: Vector2 = event.position
		if event.pressed:
			if _is_gui_blocking_at(pos):
				return
			var world_pt = _project_screen_to_board_plane(pos)
			if world_pt == null:
				return

			# 1. Check Bottom Command Console Bar Hits
			var dock_local: Vector3 = drydock_root.to_local(world_pt)
			if abs(dock_local.x) <= 0.58 and abs(dock_local.z) <= 0.11:
				_mark_piece_interaction()
				if abs(dock_local.x - CMD_BTN_RANDOM_X) <= 0.185:
					_randomize_fleet_placement()
					get_viewport().set_input_as_handled()
					return
				for i in range(4):
					if abs(dock_local.x - CMD_BERTH_X[i]) <= 0.072:
						var s_len: int = CMD_BERTH_LENGTHS[i]
						if selected_ship_len == s_len:
							_rotate_selected_ship()
						else:
							selected_ship_len = s_len
							_highlight_selected_drydock_berth()
							_rebuild_phase1_ships_visuals()
							_show_phase1_feedback("ناو %s انتخاب شد — بکشید یا برای چرخش کلیک کنید" % _fa_num(s_len), Color(1.0, 0.90, 0.45))
						get_viewport().set_input_as_handled()
						return

			# 2. Check 8x8 Grid Cell Hits (Start Live Drag or Tap-to-Rotate!)
			var c_idx: int = _world_to_grid_cell(phase1_grid_root, world_pt)
			if c_idx != -1:
				_mark_piece_interaction()
				_pointer_down = true
				_pointer_down_screen = pos
				_press_cell_idx = c_idx
				_drag_moved_cells = false
				var occupant_len: int = _get_ship_at_cell(c_idx)
				if occupant_len > 0:
					selected_ship_len = occupant_len
					is_dragging_ship = true
					var ship_cells: Array = fleet_state[occupant_len]["cells"]
					var seg_idx: int = ship_cells.find(c_idx)
					_drag_segment_offset = max(0, seg_idx)
					hover_grid_index = c_idx
					_highlight_selected_drydock_berth()
					_rebuild_phase1_ships_visuals()
					_show_phase1_feedback("در حال جابجایی ناو %s (رها کردن در همین نقطه = چرخش 🔄)" % _fa_num(occupant_len), Color(0.55, 0.95, 1.0))
				else:
					# Clicked an empty cell -> immediately move currently selected ship there and allow dragging!
					_drag_segment_offset = selected_ship_len / 2
					var new_anchor: int = _compute_anchor_from_grabbed_cell(c_idx, selected_ship_len, fleet_state[selected_ship_len]["is_horizontal"], _drag_segment_offset)
					_try_place_ship_at(selected_ship_len, new_anchor, fleet_state[selected_ship_len]["is_horizontal"], true)
					is_dragging_ship = true
					_drag_moved_cells = true
					hover_grid_index = c_idx
				get_viewport().set_input_as_handled()
		else:
			if _pointer_down or is_dragging_ship:
				_mark_piece_interaction()
				var world_pt = _project_screen_to_board_plane(pos)
				var release_idx: int = _world_to_grid_cell(phase1_grid_root, world_pt) if world_pt != null else -1
				var was_tap: bool = (not _drag_moved_cells) and (pos.distance_to(_pointer_down_screen) < 22.0 or release_idx == _press_cell_idx)

				_pointer_down = false
				is_dragging_ship = false

				if was_tap and _press_cell_idx != -1:
					# Single tap/click on ANY segment of ANY ship rotates it 90° immediately!
					_rotate_selected_ship(_press_cell_idx)
				else:
					AudioManager.play_sound("tap_button")
					_rebuild_phase1_ships_visuals()
					_show_phase1_feedback("⚓ ناو %s مستقر شد (برای چرخش روی آن کلیک کنید)" % _fa_num(selected_ship_len), Color(0.45, 1.0, 0.68))

				_press_cell_idx = -1
				hover_grid_index = -1
				_update_ghost_preview(-1)
				get_viewport().set_input_as_handled()

	elif (event is InputEventMouseMotion) or (event is InputEventScreenDrag):
		var pos: Vector2 = event.position
		var world_pt = _project_screen_to_board_plane(pos)
		if world_pt == null:
			return
		var c_idx: int = _world_to_grid_cell(phase1_grid_root, world_pt)

		if is_dragging_ship and _pointer_down:
			_mark_piece_interaction()
			if c_idx != -1 and c_idx != hover_grid_index:
				hover_grid_index = c_idx
				if c_idx != _press_cell_idx:
					_drag_moved_cells = true
				var is_horiz: bool = fleet_state[selected_ship_len]["is_horizontal"]
				var target_anchor: int = _compute_anchor_from_grabbed_cell(c_idx, selected_ship_len, is_horiz, _drag_segment_offset)
				# Live-move the 3D ship immediately if target cells are free!
				if _try_place_ship_at(selected_ship_len, target_anchor, is_horiz, false):
					_update_ghost_preview(-1)
				else:
					# Show red blocked preview where cursor is aiming
					_update_ghost_preview(target_anchor)
			get_viewport().set_input_as_handled()

func _handle_phase2_input(event: InputEvent) -> void:
	my_player_index = GameManager.my_player_index
	if GameManager.current_turn in [1, 2]:
		current_turn = GameManager.current_turn
		is_my_turn = (current_turn == my_player_index)

	if (event is InputEventMouseMotion) or (event is InputEventScreenDrag):
		var pos: Vector2 = event.position
		if _is_gui_blocking_at(pos):
			_set_attack_hover_cell(-1)
			return
		var world_pt = _project_screen_to_board_plane(pos)
		if world_pt != null and is_my_turn and not is_waiting_server and view_mode != ViewMode.OPP_BOARD:
			var c_idx: int = _world_to_grid_cell(attack_board_root, world_pt)
			if c_idx >= 0 and c_idx < TOTAL_CELLS and not attack_cells_state[c_idx]["is_selected"]:
				_set_attack_hover_cell(c_idx)
				return
		_set_attack_hover_cell(-1)

	elif (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch):
		var pos: Vector2 = event.position
		if _is_gui_blocking_at(pos):
			return
		if event.pressed:
			var world_pt = _project_screen_to_board_plane(pos)
			if world_pt == null:
				return

			if is_my_turn and view_mode == ViewMode.OPP_BOARD:
				var def_idx: int = _world_to_grid_cell(my_fleet_board_root, world_pt)
				if def_idx != -1:
					_mark_piece_interaction()
					view_mode = ViewMode.MY_BOARD
					_animate_view_transition()
					show_hint("🎯 میدان حمله فعال شد — خانه هدف را انتخاب کنید")
					get_viewport().set_input_as_handled()
					return

			var c_idx: int = _world_to_grid_cell(attack_board_root, world_pt)
			if c_idx != -1:
				_mark_piece_interaction()
				if not is_my_turn:
					show_hint("⏳ نوبت شلیک حریف است...")
					get_viewport().set_input_as_handled()
					return
				if is_waiting_server:
					get_viewport().set_input_as_handled()
					return
				if attack_cells_state[c_idx]["is_selected"]:
					show_hint("این خانه قبلاً هدف قرار گرفته است!")
					AudioManager.play_sound("tap_wrong")
					get_viewport().set_input_as_handled()
					return

				is_waiting_server = true
				_set_attack_hover_cell(c_idx)
				AudioManager.play_sound("tap_button")
				NetworkManager.send_select_peace(c_idx)
				get_viewport().set_input_as_handled()

func _set_attack_hover_cell(c_idx: int) -> void:
	if hover_attack_index == c_idx:
		return
	if hover_attack_index >= 0 and hover_attack_index < attack_cell_meshes.size():
		if not attack_cells_state[hover_attack_index]["is_selected"]:
			var old_cm: MeshInstance3D = attack_cell_meshes[hover_attack_index]
			if is_instance_valid(old_cm):
				var r: int = hover_attack_index / GRID_SIZE
				var c: int = hover_attack_index % GRID_SIZE
				old_cm.material_override = _mat_radar_cell if ((r + c) % 2 == 0) else _mat_radar_alt

	hover_attack_index = c_idx
	if c_idx >= 0 and c_idx < attack_cell_meshes.size() and not attack_cells_state[c_idx]["is_selected"]:
		var cm: MeshInstance3D = attack_cell_meshes[c_idx]
		if is_instance_valid(cm):
			cm.material_override = _mat_cell_radar_hover
		if is_instance_valid(attack_hover_reticle):
			attack_hover_reticle.visible = true
			attack_hover_reticle.position = _cell_index_to_local_pos(c_idx) + Vector3(0, 0.008, 0)
	else:
		if is_instance_valid(attack_hover_reticle):
			attack_hover_reticle.visible = false

# ==============================================================================
# BASEGAMEBOARD VIRTUAL HOOKS & SERVER LIFECYCLE
# ==============================================================================
func sync_turn_state() -> void:
	my_player_index = GameManager.my_player_index
	if is_play_phase and GameManager.current_turn in [1, 2]:
		current_turn = GameManager.current_turn
		is_my_turn = (current_turn == my_player_index)
		set_board_locked(not is_my_turn)

func setup_board(_game_data: Dictionary) -> void:
	is_play_phase = false
	is_board_saved = false
	is_waiting_server = false
	set_board_locked(not GameManager.is_game_active)
	_update_phase_visibility()
	if GameManager.is_game_active:
		var hud = _get_hud()
		if hud and hud.has_method("set_setup_phase"):
			hud.set_setup_phase()

func on_start_game() -> void:
	is_play_phase = false
	is_board_saved = false
	is_waiting_server = false
	_has_custom_phase1_edits = false
	p1_score = 0
	p2_score = 0
	view_mode = ViewMode.MY_BOARD
	set_board_locked(false)
	_init_data_structures()
	_apply_default_initial_fleet()
	_save_fleet_to_cache()
	_update_phase_visibility()

	var hud = _get_hud()
	if hud:
		if hud.has_method("set_setup_phase"):
			hud.set_setup_phase()
		if hud.has_method("set_fekrbekr_hud_buttons"):
			hud.set_fekrbekr_hud_buttons(false)

func on_wait_time(time_sec: int) -> void:
	if not is_play_phase and not is_board_saved and _has_custom_phase1_edits:
		submit_code()
	set_board_locked(true)
	_set_attack_hover_cell(-1)
	var hud = _get_hud()
	if hud and hud.has_method("set_round_wait"):
		hud.set_round_wait(time_sec)

func on_turn_changed(turn: int, _is_me: bool) -> void:
	my_player_index = GameManager.my_player_index
	current_turn = turn
	is_waiting_server = false
	_set_attack_hover_cell(-1)

	if turn == 0:
		is_play_phase = false
		is_my_turn = true
		set_board_locked(not GameManager.is_game_active)
		_update_phase_visibility()
		return

	is_my_turn = (turn == my_player_index)
	set_board_locked(not is_my_turn)

	if not is_play_phase and turn in [1, 2]:
		is_play_phase = true
		_populate_defense_board_ships()
		view_mode = ViewMode.MY_BOARD if is_my_turn else ViewMode.OPP_BOARD
		_update_phase_visibility()

		var hud = _get_hud()
		if hud and hud.has_method("set_fekrbekr_hud_buttons"):
			hud.set_fekrbekr_hud_buttons(true)
	elif is_play_phase:
		if view_mode != ViewMode.DUAL:
			var target_mode = ViewMode.MY_BOARD if is_my_turn else ViewMode.OPP_BOARD
			if view_mode != target_mode:
				view_mode = target_mode
				_animate_view_transition()

func on_piece_selected(user_id: int, target_peace: int, extra: Dictionary = {}) -> void:
	var sdata: Dictionary = extra
	if extra.has("select_data") and typeof(extra["select_data"]) == TYPE_DICTIONARY:
		sdata = extra["select_data"]

	var cell_idx: int = int(sdata.get("index", target_peace))
	var shooter_id: int = int(sdata.get("gamer_id", user_id))
	var hit_number: int = int(sdata.get("number", 0))
	var is_bonus_turn: bool = bool(sdata.get("is_turn_win_happened", hit_number > 0))

	if cell_idx < 0 or cell_idx >= TOTAL_CELLS:
		is_waiting_server = false
		return

	_set_attack_hover_cell(-1)
	my_player_index = GameManager.my_player_index
	var is_my_shot: bool = (shooter_id == my_player_index)
	var target_board_root: Node3D = attack_board_root if is_my_shot else my_fleet_board_root
	var target_markers_root: Node3D = attack_markers_root if is_my_shot else defense_markers_root
	var cells_state: Array[Dictionary] = attack_cells_state if is_my_shot else defense_cells_state
	var cell_meshes: Array[MeshInstance3D] = attack_cell_meshes if is_my_shot else defense_cell_meshes

	if view_mode != ViewMode.DUAL:
		var desired_mode = ViewMode.MY_BOARD if is_my_shot else ViewMode.OPP_BOARD
		if view_mode != desired_mode:
			view_mode = desired_mode
			_animate_view_transition()

	cells_state[cell_idx]["is_selected"] = true
	cells_state[cell_idx]["number"] = hit_number

	var hud = _get_hud()
	if hit_number > 0:
		if shooter_id == 1:
			p1_score += 1
		else:
			p2_score += 1
		GameManager.p1_score = p1_score
		GameManager.p2_score = p2_score
		if hud and hud.has_method("update_scores"):
			hud.update_scores(p1_score, p2_score)

	var is_ship_sunk: bool = false
	var sunk_ship_cells: Array[int] = []
	if hit_number in [2, 3, 4, 5]:
		for idx in range(TOTAL_CELLS):
			if cells_state[idx]["is_selected"] and int(cells_state[idx]["number"]) == hit_number:
				sunk_ship_cells.append(idx)
		if not is_my_shot and not (cell_idx in fleet_state[hit_number]["cells"]):
			_reconstruct_ship_from_hits(hit_number, sunk_ship_cells)
			_save_fleet_to_cache()
			_populate_defense_board_ships()
		if sunk_ship_cells.size() >= hit_number:
			is_ship_sunk = true
			if is_my_shot:
				sunk_enemy_ships[hit_number] = true
				_update_fleet_status_badge(enemy_status_badges, hit_number, true)
			else:
				sunk_my_ships[hit_number] = true
				_update_fleet_status_badge(my_status_badges, hit_number, true)

	var impact_pos: Vector3 = _cell_index_to_local_pos(cell_idx)
	_play_shot_sequence_vfx(
		target_board_root,
		target_markers_root,
		cell_meshes,
		cell_idx,
		impact_pos,
		hit_number,
		is_ship_sunk,
		sunk_ship_cells,
		is_my_shot
	)

	if is_bonus_turn:
		is_waiting_server = false
		is_my_turn = (shooter_id == my_player_index)
		set_board_locked(not is_my_turn)
		if hud:
			if hud.has_method("start_turn_timer"):
				hud.start_turn_timer(12.0)
			if is_ship_sunk and hud.has_method("show_toast_hint"):
				if is_my_shot:
					hud.show_toast_hint("💥 ناو جنگی سایز %s حریف کاملاً غرق شد! شلیک جایزه دارید!" % _fa_num(hit_number))
				else:
					hud.show_toast_hint("⚠️ ناو جنگی سایز %s شما غرق شد!" % _fa_num(hit_number))

func on_reconnect_data(payload: Dictionary) -> void:
	if payload.has("gamers") and typeof(payload["gamers"]) == TYPE_ARRAY:
		GameManager.set_match_gamers(payload["gamers"])
	var g_data: Dictionary = payload.get("game_data", payload)
	if typeof(g_data) != TYPE_DICTIONARY:
		return
	my_player_index = GameManager.my_player_index
	is_play_phase = bool(g_data.get("is_play_phase", false))
	is_board_saved = bool(g_data.get("is_player_rdy", false))
	var c_turn: int = int(g_data.get("current_turn", 0))

	var sc = g_data.get("scores", [0, 0])
	var hud = _get_hud()
	if typeof(sc) == TYPE_ARRAY and sc.size() >= 2:
		p1_score = int(sc[0])
		p2_score = int(sc[1])
		GameManager.p1_score = p1_score
		GameManager.p2_score = p2_score
		if hud and hud.has_method("update_scores"):
			hud.update_scores(p1_score, p2_score)

	# Restore cached Phase 1 ship placement (or server default if Save_Board was never sent)
	if is_play_phase and not is_board_saved:
		_apply_default_initial_fleet()
	else:
		_load_fleet_from_cache()

	var p1_board: Array = g_data.get("player1_board", [])
	var p2_board: Array = g_data.get("player2_board", [])
	var my_board_raw: Array = p1_board if my_player_index == 1 else p2_board
	var opp_board_raw: Array = p2_board if my_player_index == 1 else p1_board

	var by_num: Dictionary = {2: [], 3: [], 4: [], 5: []}
	for idx in range(mini(TOTAL_CELLS, my_board_raw.size())):
		var item = my_board_raw[idx]
		if typeof(item) == TYPE_DICTIONARY:
			var num: int = int(item.get("number", 0))
			var sel: bool = bool(item.get("is_selected", false))
			defense_cells_state[idx] = {"is_selected": sel, "number": num}
			if num in [2, 3, 4, 5]:
				by_num[num].append(idx)

	for s_len in SHIP_LENGTHS:
		var cells_arr: Array = by_num[s_len]
		if cells_arr.size() == s_len:
			var typed_cells: Array[int] = []
			for c in cells_arr:
				typed_cells.append(int(c))
			typed_cells.sort()
			var is_horiz: bool = (typed_cells.size() >= 2 and (typed_cells[1] - typed_cells[0] == 1))
			fleet_state[s_len]["cells"] = typed_cells
			fleet_state[s_len]["is_horizontal"] = is_horiz
			fleet_state[s_len]["placed"] = true
		elif cells_arr.size() > 0:
			_reconstruct_ship_from_hits(s_len, cells_arr)

	_save_fleet_to_cache()
	_rebuild_phase1_ships_visuals()
	_populate_defense_board_ships()

	for ch in attack_markers_root.get_children():
		ch.queue_free()
	for ch in attack_sunk_ships_root.get_children():
		ch.queue_free()
	for ch in defense_markers_root.get_children():
		ch.queue_free()

	var opp_hit_counts: Dictionary = {2: [], 3: [], 4: [], 5: []}
	var my_hit_counts: Dictionary = {2: [], 3: [], 4: [], 5: []}

	for idx in range(mini(TOTAL_CELLS, opp_board_raw.size())):
		var item = opp_board_raw[idx]
		if typeof(item) == TYPE_DICTIONARY:
			var sel: bool = bool(item.get("is_selected", false))
			var num: int = int(item.get("number", 0))
			attack_cells_state[idx] = {"is_selected": sel, "number": num}
			if sel:
				var pos = _cell_index_to_local_pos(idx)
				_place_persistent_shot_marker(attack_markers_root, attack_cell_meshes, idx, pos, num > 0)
				if num in [2, 3, 4, 5]:
					opp_hit_counts[num].append(idx)

	for idx in range(TOTAL_CELLS):
		if defense_cells_state[idx]["is_selected"]:
			var num: int = int(defense_cells_state[idx]["number"])
			var pos = _cell_index_to_local_pos(idx)
			_place_persistent_shot_marker(defense_markers_root, defense_cell_meshes, idx, pos, num > 0)
			if num in [2, 3, 4, 5]:
				my_hit_counts[num].append(idx)

	for s_len in SHIP_LENGTHS:
		if opp_hit_counts[s_len].size() >= s_len:
			sunk_enemy_ships[s_len] = true
			_update_fleet_status_badge(enemy_status_badges, s_len, true)
			_apply_sunk_ship_board_cleanup(attack_markers_root, attack_cell_meshes, opp_hit_counts[s_len])
			_spawn_sunk_enemy_warship_model(opp_hit_counts[s_len], s_len, false)
		if my_hit_counts[s_len].size() >= s_len:
			sunk_my_ships[s_len] = true
			_update_fleet_status_badge(my_status_badges, s_len, true)
			_apply_sunk_ship_board_cleanup(defense_markers_root, defense_cell_meshes, my_hit_counts[s_len])
	_populate_defense_board_ships()

	if is_play_phase and c_turn in [1, 2]:
		current_turn = c_turn
		is_my_turn = (c_turn == my_player_index)
		is_waiting_server = false
		set_board_locked(not is_my_turn)
		view_mode = ViewMode.MY_BOARD if is_my_turn else ViewMode.OPP_BOARD

	_update_phase_visibility()
	if hud and hud.has_method("set_fekrbekr_hud_buttons"):
		hud.set_fekrbekr_hud_buttons(is_play_phase)

# ==============================================================================
# 3D NAVAL COMBAT VFX (Naval Cannon Battery, Ballistic Shell, Splash, Hit & Smoke!)
# ==============================================================================
func _play_shot_sequence_vfx(
	target_board: Node3D,
	markers_root: Node3D,
	cell_meshes: Array[MeshInstance3D],
	cell_idx: int,
	impact_pos: Vector3,
	hit_number: int,
	is_ship_sunk: bool,
	sunk_ship_cells: Array[int],
	is_my_shot: bool
) -> void:
	# 1. Spawn 3D Twin-Barrel Naval Artillery Cannon Battery at the firing edge aimed at impact_pos
	var cannon_z: float = 0.56 if is_my_shot else -0.56
	var cannon_x: float = clampf(impact_pos.x * 0.42, -0.34, 0.34)
	var cannon_pos: Vector3 = Vector3(cannon_x, 0.048, cannon_z)
	var muzzle_pos: Vector3 = _spawn_firing_naval_cannon(target_board, cannon_pos, impact_pos)

	# 2. Build 3D Aerodynamic Nose-Coned Naval Artillery Projectile
	var shell: Node3D = _create_artillery_shell_3d()
	shell.position = muzzle_pos
	target_board.add_child(shell)

	var flight_dur: float = 0.34
	var arc_height: float = 0.28
	var last_trail_step: Array[int] = [-1]

	var tw = create_tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(shell):
			var p_cur: Vector3 = muzzle_pos.lerp(impact_pos, t)
			p_cur.y += sin(t * PI) * arc_height
			shell.position = p_cur

			var t_next: float = minf(1.0, t + 0.03)
			var p_next: Vector3 = muzzle_pos.lerp(impact_pos, t_next)
			p_next.y += sin(t_next * PI) * arc_height
			var dir_vec: Vector3 = p_next - p_cur
			if dir_vec.length_squared() > 0.000001:
				var global_target: Vector3 = shell.global_position + dir_vec.normalized()
				if not shell.global_position.is_equal_approx(global_target):
					shell.look_at(global_target, Vector3.UP)

			# Spawn arcing smoke & tracer puffs along the trajectory
			var step_idx: int = int(t * 9.0)
			if step_idx > last_trail_step[0] and t > 0.06 and t < 0.92:
				last_trail_step[0] = step_idx
				_spawn_shell_trail_puff(target_board, p_cur)
	, 0.0, 1.0, flight_dur)

	tw.tween_callback(func():
		if is_instance_valid(shell):
			shell.queue_free()
		_place_persistent_shot_marker(markers_root, cell_meshes, cell_idx, impact_pos, hit_number > 0)
		if hit_number == 0:
			AudioManager.play_sound("tap_wrong")
			_spawn_water_splash_vfx(target_board, impact_pos)
		else:
			AudioManager.play_sound("win" if is_ship_sunk else "bell")
			_spawn_ship_hit_vfx(target_board, impact_pos)
			if is_ship_sunk:
				_trigger_full_ship_sunk_vfx(target_board, hit_number, sunk_ship_cells, is_my_shot)
	)

func _spawn_firing_naval_cannon(target_board: Node3D, cannon_pos: Vector3, target_pos: Vector3) -> Vector3:
	var cannon_root = Node3D.new()
	cannon_root.position = cannon_pos
	target_board.add_child(cannon_root)

	var to_target: Vector3 = target_pos - cannon_pos
	var yaw_angle: float = atan2(to_target.x, to_target.z)
	cannon_root.rotation.y = yaw_angle

	# 1. Armored Turret Ring & Pedestal
	var pedestal = MeshInstance3D.new()
	var pm = CylinderMesh.new()
	pm.top_radius = 0.044
	pm.bottom_radius = 0.052
	pm.height = 0.022
	pm.radial_segments = 12
	pedestal.mesh = pm
	pedestal.material_override = _mat_ship_dark
	cannon_root.add_child(pedestal)

	var brass_ring = MeshInstance3D.new()
	var brm = TorusMesh.new()
	brm.inner_radius = 0.038
	brm.outer_radius = 0.048
	brass_ring.mesh = brm
	brass_ring.position = Vector3(0, 0.011, 0)
	brass_ring.material_override = _mat_brass
	cannon_root.add_child(brass_ring)

	# 2. Sloped Heavy Armored Gunhouse
	var gunhouse = MeshInstance3D.new()
	var ghm = BoxMesh.new()
	ghm.size = Vector3(0.068, 0.028, 0.076)
	gunhouse.mesh = ghm
	gunhouse.position = Vector3(0, 0.024, -0.004)
	gunhouse.material_override = _mat_ship_hull
	cannon_root.add_child(gunhouse)

	var gunhouse_roof = MeshInstance3D.new()
	var grm = BoxMesh.new()
	grm.size = Vector3(0.052, 0.008, 0.058)
	gunhouse_roof.mesh = grm
	gunhouse_roof.position = Vector3(0, 0.040, -0.006)
	gunhouse_roof.material_override = _mat_ship_deck
	cannon_root.add_child(gunhouse_roof)

	# 3. Elevating Twin Heavy Naval Cannon Barrels (with Recoil Pivot)
	var barrel_pivot = Node3D.new()
	barrel_pivot.position = Vector3(0, 0.028, 0.026)
	barrel_pivot.rotation.x = deg_to_rad(-24.0)
	cannon_root.add_child(barrel_pivot)

	var barrels_recoil_holder = Node3D.new()
	barrel_pivot.add_child(barrels_recoil_holder)

	for b_idx in range(2):
		var bx: float = -0.015 if b_idx == 0 else 0.015

		# Brass Breech Jacket
		var jacket = MeshInstance3D.new()
		var jm = CylinderMesh.new()
		jm.top_radius = 0.0085
		jm.bottom_radius = 0.0105
		jm.height = 0.036
		jacket.mesh = jm
		jacket.rotation.x = PI * 0.5
		jacket.position = Vector3(bx, 0, 0.014)
		jacket.material_override = _mat_brass
		barrels_recoil_holder.add_child(jacket)

		# Main Steel Cannon Barrel
		var barrel = MeshInstance3D.new()
		var bm = CylinderMesh.new()
		bm.top_radius = 0.0058
		bm.bottom_radius = 0.0076
		bm.height = 0.078
		barrel.mesh = bm
		barrel.rotation.x = PI * 0.5
		barrel.position = Vector3(bx, 0, 0.046)
		barrel.material_override = _mat_ship_dark
		barrels_recoil_holder.add_child(barrel)

		# Heavy Muzzle Brake
		var brake = MeshInstance3D.new()
		var bkm = CylinderMesh.new()
		bkm.top_radius = 0.0082
		bkm.bottom_radius = 0.0082
		bkm.height = 0.014
		brake.mesh = bkm
		brake.rotation.x = PI * 0.5
		brake.position = Vector3(bx, 0, 0.084)
		brake.material_override = _mat_brass
		barrels_recoil_holder.add_child(brake)

	# Compute world/board-local muzzle blast position
	var forward_dir: Vector3 = Vector3(sin(yaw_angle), 0.22, cos(yaw_angle)).normalized()
	var muzzle_board_pos: Vector3 = cannon_pos + Vector3(0, 0.032, 0) + forward_dir * 0.095

	# 4. Muzzle Flash Starburst + Blast Ring + Cannon Smoke Cloud
	_spawn_cannon_muzzle_blast_vfx(target_board, muzzle_board_pos, forward_dir)

	# 5. Snappy Barrel Recoil Kickback & Turret Fade-Out after Firing
	barrels_recoil_holder.position.z = -0.028
	var tw = create_tween()
	tw.tween_property(barrels_recoil_holder, "position:z", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.18)
	tw.tween_property(cannon_root, "scale", Vector3(0.05, 0.05, 0.05), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		if is_instance_valid(cannon_root):
			cannon_root.queue_free()
	)

	return muzzle_board_pos

func _spawn_cannon_muzzle_blast_vfx(target_board: Node3D, muzzle_pos: Vector3, forward_dir: Vector3) -> void:
	var flash_mat = StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1.0, 0.62, 0.16, 0.95)
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.45, 0.08)
	flash_mat.emission_energy_multiplier = 2.4

	var flash_core = MeshInstance3D.new()
	var fsm = SphereMesh.new()
	fsm.radius = 0.026
	fsm.height = 0.052
	flash_core.mesh = fsm
	flash_core.material_override = flash_mat
	flash_core.position = muzzle_pos
	flash_core.scale = Vector3(0.4, 0.4, 0.8)
	target_board.add_child(flash_core)

	var blast_ring = MeshInstance3D.new()
	var btm = TorusMesh.new()
	btm.inner_radius = 0.015
	btm.outer_radius = 0.025
	blast_ring.mesh = btm
	blast_ring.material_override = flash_mat
	blast_ring.position = muzzle_pos
	target_board.add_child(blast_ring)

	# 4 Billowing Dark-Gray Cannon Smoke Puffs from Muzzle
	for i in range(4):
		var puff = MeshInstance3D.new()
		var psm = SphereMesh.new()
		psm.radius = 0.018
		psm.height = 0.032
		puff.mesh = psm
		var p_mat = StandardMaterial3D.new()
		p_mat.albedo_color = Color(0.22, 0.24, 0.27, 0.82)
		p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		p_mat.roughness = 0.95
		puff.material_override = p_mat
		puff.position = muzzle_pos
		target_board.add_child(puff)

		var spread_vec: Vector3 = Vector3(randf_range(-0.045, 0.045), randf_range(0.015, 0.055), randf_range(-0.025, 0.025))
		var dest_p: Vector3 = muzzle_pos + forward_dir * randf_range(0.03, 0.07) + spread_vec
		var ptw = create_tween().set_parallel(true)
		ptw.tween_property(puff, "position", dest_p, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ptw.tween_property(puff, "scale", Vector3(1.8, 1.8, 1.8), 0.34)
		ptw.tween_property(p_mat, "albedo_color:a", 0.0, 0.34)
		ptw.chain().tween_callback(func():
			if is_instance_valid(puff):
				puff.queue_free()
		)

	var ftw = create_tween().set_parallel(true)
	ftw.tween_property(flash_core, "scale", Vector3(1.5, 1.5, 2.1), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ftw.tween_property(blast_ring, "scale", Vector3(2.2, 1.0, 2.2), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ftw.tween_property(flash_mat, "albedo_color:a", 0.0, 0.16)
	ftw.chain().tween_callback(func():
		if is_instance_valid(flash_core):
			flash_core.queue_free()
		if is_instance_valid(blast_ring):
			blast_ring.queue_free()
	)

func _create_artillery_shell_3d() -> Node3D:
	var shell_root = Node3D.new()

	var blender_shell: MeshInstance3D = Mobile3DAssets.create_artillery_shell(0.064)
	if blender_shell != null:
		shell_root.add_child(blender_shell)
	else:
		# Sleek Brass/Steel Artillery Casing aligned along -Z (for look_at)
		var body = MeshInstance3D.new()
		var bm = CylinderMesh.new()
		bm.top_radius = 0.008
		bm.bottom_radius = 0.012
		bm.height = 0.038
		body.mesh = bm
		body.rotation.x = PI * 0.5
		body.position = Vector3(0, 0, 0.008)
		body.material_override = _mat_brass
		shell_root.add_child(body)

		# Tapered Armor-Piercing Ballistic Nose Cone pointing toward -Z
		var nose = MeshInstance3D.new()
		var nm = CylinderMesh.new()
		nm.top_radius = 0.001
		nm.bottom_radius = 0.008
		nm.height = 0.024
		nose.mesh = nm
		nose.rotation.x = PI * 0.5
		nose.position = Vector3(0, 0, -0.022)
		nose.material_override = _mat_ship_sunk_fire
		shell_root.add_child(nose)

	# Glowing Tracer Tail Plume at +Z
	var tracer = MeshInstance3D.new()
	var tm = SphereMesh.new()
	tm.radius = 0.010
	tm.height = 0.026
	tracer.mesh = tm
	tracer.position = Vector3(0, 0, 0.030)
	var t_mat = StandardMaterial3D.new()
	t_mat.albedo_color = Color(1.0, 0.52, 0.12)
	t_mat.emission_enabled = true
	t_mat.emission = Color(1.0, 0.38, 0.06)
	t_mat.emission_energy_multiplier = 2.4
	tracer.material_override = t_mat
	shell_root.add_child(tracer)

	return shell_root

func _spawn_shell_trail_puff(target_board: Node3D, pos: Vector3) -> void:
	var puff = MeshInstance3D.new()
	var sm = SphereMesh.new()
	sm.radius = 0.011
	sm.height = 0.020
	puff.mesh = sm
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.30, 0.34, 0.68)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.95
	puff.material_override = mat
	puff.position = pos
	target_board.add_child(puff)

	var tw = create_tween().set_parallel(true)
	tw.tween_property(puff, "scale", Vector3(1.9, 1.9, 1.9), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(puff, "position:y", pos.y + 0.022, 0.26)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.26)
	tw.chain().tween_callback(func():
		if is_instance_valid(puff):
			puff.queue_free()
	)

func _place_persistent_shot_marker(markers_root: Node3D, cell_meshes: Array[MeshInstance3D], cell_idx: int, pos: Vector3, is_hit: bool) -> void:
	var marker_name: String = "ShotMarker_%d" % cell_idx
	var old_marker = markers_root.get_node_or_null(marker_name)
	if is_instance_valid(old_marker):
		old_marker.queue_free()

	if cell_idx >= 0 and cell_idx < cell_meshes.size():
		var cm: MeshInstance3D = cell_meshes[cell_idx]
		if is_instance_valid(cm):
			cm.material_override = _mat_cell_shot_hit if is_hit else _mat_cell_shot_miss

	var marker_root = Node3D.new()
	marker_root.name = marker_name
	marker_root.position = pos + Vector3(0, 0.008, 0)
	markers_root.add_child(marker_root)

	if is_hit:
		# 3D Scorched Armor Breach Crater + Twisted Shrapnel + Rising Dark Smoke Plume (shared meshes)
		var crater = MeshInstance3D.new()
		crater.mesh = _shared_crater_torus
		crater.material_override = _mat_ship_sunk_dark
		marker_root.add_child(crater)

		for i in range(3):
			var shard = MeshInstance3D.new()
			shard.mesh = _shared_shard_box
			var ang: float = float(i) * (TAU / 3.0) + 0.4
			shard.position = Vector3(cos(ang) * 0.015, 0.006, sin(ang) * 0.015)
			shard.rotation = Vector3(0.42, ang, -0.35)
			shard.material_override = _mat_ship_sunk_rust if (i == 0) else _mat_ship_sunk_hull
			marker_root.add_child(shard)

		var ember = MeshInstance3D.new()
		ember.mesh = _shared_ember_sphere
		ember.position = Vector3(0, 0.002, 0)
		ember.material_override = _mat_ship_sunk_fire
		marker_root.add_child(ember)

		var hit_smoke = _create_continuous_smoke_plume_node(0.75)
		hit_smoke.position = Vector3(0, 0.006, 0)
		marker_root.add_child(hit_smoke)
	else:
		# 3D Concentric Ocean Ripple Rings & Naval Sonar Splash Marker (shared meshes & materials)
		var outer_ring = MeshInstance3D.new()
		outer_ring.mesh = _shared_ripple_torus
		outer_ring.material_override = _mat_miss_ripple
		marker_root.add_child(outer_ring)

		var inner_drop = MeshInstance3D.new()
		inner_drop.mesh = _shared_drop_sphere
		inner_drop.position = Vector3(0, 0.003, 0)
		inner_drop.material_override = _mat_miss_drop
		marker_root.add_child(inner_drop)

func _apply_sunk_ship_board_cleanup(markers_root: Node3D, cell_meshes: Array[MeshInstance3D], ship_cells: Array) -> void:
	for c_val in ship_cells:
		var c_idx: int = int(c_val)
		# Remove individual cell hit marker so it doesn't poke through the 3D wrecked ship
		if is_instance_valid(markers_root):
			var old_m = markers_root.get_node_or_null("ShotMarker_%d" % c_idx)
			if is_instance_valid(old_m):
				old_m.queue_free()
		# Set cell tile under sunk ship to dark scorched-crimson sea (never bright neon orange/yellow)
		if c_idx >= 0 and c_idx < cell_meshes.size():
			var cm: MeshInstance3D = cell_meshes[c_idx]
			if is_instance_valid(cm):
				cm.material_override = _mat_cell_sunk_sea

func _spawn_water_splash_vfx(target_board: Node3D, pos: Vector3) -> void:
	var r_mat = StandardMaterial3D.new()
	r_mat.albedo_color = Color(0.72, 0.96, 1.0, 0.92)
	r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	r_mat.emission_enabled = true
	r_mat.emission = Color(0.45, 0.88, 1.0)
	r_mat.emission_energy_multiplier = 1.1

	# 2 Concentric Expanding Seafoam Ripple Rings
	var ring1 = MeshInstance3D.new()
	var tm1 = TorusMesh.new()
	tm1.inner_radius = 0.015
	tm1.outer_radius = 0.025
	ring1.mesh = tm1
	ring1.material_override = r_mat
	ring1.position = pos + Vector3(0, 0.008, 0)
	ring1.scale = Vector3(0.35, 1.0, 0.35)
	target_board.add_child(ring1)

	var ring2 = MeshInstance3D.new()
	ring2.mesh = tm1
	ring2.material_override = r_mat
	ring2.position = pos + Vector3(0, 0.010, 0)
	ring2.scale = Vector3(0.20, 1.0, 0.20)
	target_board.add_child(ring2)

	# 8 Parabolic 3D Water Droplets splashing outward (NO Cylinder!)
	for i in range(8):
		var drop = MeshInstance3D.new()
		var dsm = SphereMesh.new()
		dsm.radius = 0.009
		dsm.height = 0.020
		drop.mesh = dsm
		drop.material_override = r_mat
		drop.position = pos + Vector3(0, 0.014, 0)
		target_board.add_child(drop)

		var ang: float = float(i) * (TAU / 8.0) + randf_range(-0.2, 0.2)
		var rad: float = randf_range(0.032, 0.068)
		var peak_h: float = randf_range(0.055, 0.105)
		var dtw = create_tween()
		dtw.tween_method(func(t: float):
			if is_instance_valid(drop):
				var dp = pos + Vector3(cos(ang) * rad * t, 0.012 + sin(t * PI) * peak_h, sin(ang) * rad * t)
				drop.position = dp
				drop.scale = Vector3.ONE * (1.15 - 0.75 * t)
		, 0.0, 1.0, 0.38)
		dtw.tween_callback(func():
			if is_instance_valid(drop):
				drop.queue_free()
		)

	var tw = create_tween().set_parallel(true)
	tw.tween_property(ring1, "scale", Vector3(2.8, 1.0, 2.8), 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring2, "scale", Vector3(1.8, 1.0, 1.8), 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(r_mat, "albedo_color:a", 0.0, 0.44)
	tw.chain().tween_callback(func():
		if is_instance_valid(ring1):
			ring1.queue_free()
		if is_instance_valid(ring2):
			ring2.queue_free()
	)

func _spawn_ship_hit_vfx(target_board: Node3D, pos: Vector3) -> void:
	var fireball = MeshInstance3D.new()
	var sm = SphereMesh.new()
	sm.radius = 0.032
	sm.height = 0.064
	fireball.mesh = sm
	var f_mat = StandardMaterial3D.new()
	f_mat.albedo_color = Color(0.96, 0.32, 0.06, 0.95)
	f_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_mat.emission_enabled = true
	f_mat.emission = Color(0.95, 0.24, 0.04)
	f_mat.emission_energy_multiplier = 2.2
	fireball.material_override = f_mat
	fireball.position = pos + Vector3(0, 0.024, 0)
	fireball.scale = Vector3(0.3, 0.3, 0.3)
	target_board.add_child(fireball)

	var shock = MeshInstance3D.new()
	var tm = TorusMesh.new()
	tm.inner_radius = 0.022
	tm.outer_radius = 0.034
	shock.mesh = tm
	shock.material_override = f_mat
	shock.position = pos + Vector3(0, 0.010, 0)
	shock.scale = Vector3(0.4, 1.0, 0.4)
	target_board.add_child(shock)

	# Rising dark blast-smoke cloud
	var smoke_cloud = MeshInstance3D.new()
	var ssm = SphereMesh.new()
	ssm.radius = 0.028
	ssm.height = 0.052
	smoke_cloud.mesh = ssm
	var s_mat = StandardMaterial3D.new()
	s_mat.albedo_color = Color(0.14, 0.15, 0.18, 0.86)
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.roughness = 0.95
	smoke_cloud.material_override = s_mat
	smoke_cloud.position = pos + Vector3(0, 0.030, 0)
	smoke_cloud.scale = Vector3(0.4, 0.4, 0.4)
	target_board.add_child(smoke_cloud)

	_spawn_sunk_debris_burst(target_board, pos)

	var tw = create_tween().set_parallel(true)
	tw.tween_property(fireball, "scale", Vector3(1.85, 1.85, 1.85), 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(shock, "scale", Vector3(2.8, 1.0, 2.8), 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(f_mat, "albedo_color:a", 0.0, 0.36)
	tw.tween_property(smoke_cloud, "scale", Vector3(2.1, 2.1, 2.1), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(smoke_cloud, "position:y", pos.y + 0.095, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(s_mat, "albedo_color:a", 0.0, 0.55)
	tw.chain().tween_callback(func():
		if is_instance_valid(fireball):
			fireball.queue_free()
		if is_instance_valid(shock):
			shock.queue_free()
		if is_instance_valid(smoke_cloud):
			smoke_cloud.queue_free()
	)

func _trigger_full_ship_sunk_vfx(target_board: Node3D, ship_len: int, ship_cells: Array[int], is_enemy_board: bool) -> void:
	ship_cells.sort()
	if is_enemy_board:
		_apply_sunk_ship_board_cleanup(attack_markers_root, attack_cell_meshes, ship_cells)
		_spawn_sunk_enemy_warship_model(ship_cells, ship_len, true)
	else:
		_apply_sunk_ship_board_cleanup(defense_markers_root, defense_cell_meshes, ship_cells)
		var old_my_ship = defense_ships_root.get_node_or_null("MyDefenseShip_%d" % ship_len)
		if is_instance_valid(old_my_ship):
			old_my_ship.queue_free()
		var is_horiz: bool = (ship_cells.size() >= 2 and (int(ship_cells[1]) - int(ship_cells[0]) == 1))
		var pf: Vector3 = _cell_index_to_local_pos(int(ship_cells[0]))
		var pl: Vector3 = _cell_index_to_local_pos(int(ship_cells[ship_cells.size() - 1]))
		var cpos: Vector3 = (pf + pl) * 0.5
		cpos.y = 0.032
		var wrecked_my_ship = _create_warship_3d_model(ship_len, true, false)
		wrecked_my_ship.name = "MyDefenseShip_%d" % ship_len
		wrecked_my_ship.position = cpos
		wrecked_my_ship.rotation.y = (PI * 0.5) if is_horiz else 0.0
		defense_ships_root.add_child(wrecked_my_ship)
		var stw = create_tween().set_parallel(true)
		stw.tween_property(wrecked_my_ship, "rotation:z", deg_to_rad(15.0), 0.65).set_trans(Tween.TRANS_SINE)
		stw.tween_property(wrecked_my_ship, "position:y", 0.020, 0.65).set_trans(Tween.TRANS_SINE)

	for i in range(ship_cells.size()):
		var c_idx: int = int(ship_cells[i])
		var c_pos: Vector3 = _cell_index_to_local_pos(c_idx)
		get_tree().create_timer(float(i) * 0.11).timeout.connect(func():
			if is_instance_valid(target_board):
				_spawn_ship_hit_vfx(target_board, c_pos)
		)

	var p_first = _cell_index_to_local_pos(int(ship_cells[0]))
	var p_last = _cell_index_to_local_pos(int(ship_cells[ship_cells.size() - 1]))
	var ship_center = (p_first + p_last) * 0.5

	var mega_ring = MeshInstance3D.new()
	var mtm = TorusMesh.new()
	mtm.inner_radius = 0.042
	mtm.outer_radius = 0.066
	mega_ring.mesh = mtm
	var m_mat = StandardMaterial3D.new()
	m_mat.albedo_color = Color(0.95, 0.35, 0.08, 0.92)
	m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_mat.emission_enabled = true
	m_mat.emission = Color(0.92, 0.25, 0.05)
	m_mat.emission_energy_multiplier = 2.2
	mega_ring.material_override = m_mat
	mega_ring.position = ship_center + Vector3(0, 0.018, 0)
	mega_ring.scale = Vector3(0.4, 1.0, 0.4)
	target_board.add_child(mega_ring)

	var base_pos = target_board.position
	var tw = create_tween()
	tw.tween_property(target_board, "position", base_pos + Vector3(0.018, 0, -0.014), 0.05)
	tw.tween_property(target_board, "position", base_pos + Vector3(-0.018, 0, 0.014), 0.05)
	tw.tween_property(target_board, "position", base_pos + Vector3(0.010, 0, 0.008), 0.05)
	tw.tween_property(target_board, "position", base_pos, 0.06)

	var rtw = create_tween().set_parallel(true)
	rtw.tween_property(mega_ring, "scale", Vector3(4.5, 1.0, 4.5), 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rtw.tween_property(m_mat, "albedo_color:a", 0.0, 0.65)
	rtw.chain().tween_callback(func():
		if is_instance_valid(mega_ring):
			mega_ring.queue_free()
	)

func _spawn_sunk_enemy_warship_model(ship_cells: Array, ship_len: int, animate_sink: bool) -> void:
	if ship_cells.is_empty():
		return
	ship_cells.sort()
	var is_horiz: bool = (ship_cells.size() >= 2 and (int(ship_cells[1]) - int(ship_cells[0]) == 1))
	var p_first: Vector3 = _cell_index_to_local_pos(int(ship_cells[0]))
	var p_last: Vector3 = _cell_index_to_local_pos(int(ship_cells[ship_cells.size() - 1]))
	var center_pos: Vector3 = (p_first + p_last) * 0.5
	center_pos.y = 0.032

	var sunk_ship = _create_warship_3d_model(ship_len, true, false)
	sunk_ship.position = center_pos
	sunk_ship.rotation.y = (PI * 0.5) if is_horiz else 0.0
	attack_sunk_ships_root.add_child(sunk_ship)

	if animate_sink:
		sunk_ship.scale = Vector3(0.2, 0.2, 0.2)
		var tw = create_tween().set_parallel(true)
		tw.tween_property(sunk_ship, "scale", Vector3.ONE, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(sunk_ship, "rotation:z", deg_to_rad(14.0), 0.70).set_trans(Tween.TRANS_SINE)
		tw.tween_property(sunk_ship, "position:y", 0.020, 0.70).set_trans(Tween.TRANS_SINE)
	else:
		sunk_ship.rotation.z = deg_to_rad(14.0)
		sunk_ship.position.y = 0.020

func _spawn_sunk_debris_burst(target_board: Node3D, pos: Vector3) -> void:
	for i in range(6):
		var spark = MeshInstance3D.new()
		var bm = BoxMesh.new()
		bm.size = Vector3(0.011, 0.008, 0.014)
		spark.mesh = bm
		spark.material_override = _mat_ship_sunk_fire if (i % 2 == 0) else _mat_ship_sunk_dark
		spark.position = pos + Vector3(0, 0.02, 0)
		target_board.add_child(spark)

		var angle: float = float(i) * (TAU / 6.0) + randf_range(-0.3, 0.3)
		var dist: float = randf_range(0.05, 0.11)
		var target_p = pos + Vector3(cos(angle) * dist, randf_range(0.06, 0.13), sin(angle) * dist)
		var tw = create_tween().set_parallel(true)
		tw.tween_property(spark, "position", target_p, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(spark, "rotation", Vector3(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0), randf_range(-3.0, 3.0)), 0.38)
		tw.tween_property(spark, "scale", Vector3(0.1, 0.1, 0.1), 0.38)
		tw.chain().tween_callback(func():
			if is_instance_valid(spark):
				spark.queue_free()
		)
