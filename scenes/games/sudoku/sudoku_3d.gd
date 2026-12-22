class_name Sudoku3D
extends "res://scripts/games/base_game_board.gd"

# ==============================================================================
# Royal Persian Sudoku (سودوکو) 3D Tactile Physical Board & Arena
# 100% server parity with kafehfekrbackend and kafehfekr Flutter app:
# - Rich 3D physical board with beveled walnut plinth, polished mahogany frame & brass insets
# - 9x9 grid of 81 physical 3D recessed wells with tactile pop/spring plunge animations
# - Distinct 3D styling: Antique Ivory & Brass Rivet Clues vs Glowing Cyan Placed Digits
# - Real-time conflict detection (pulsing crimson glow) and same-number golden illumination
# - Tactile 3D console: 9 mechanical keys with remaining count badges + Erase + Submit & Solve
# - Large, crisp typography with Persian numerals (۱..۹) using hekayat.ttf / Vazir.ttf
# ==============================================================================

const TOTAL_CELLS: int = 81
const GRID_SIZE: int = 9
const BOX_SIZE: int = 3

const BOARD_SURFACE_Y: float = 0.048
const GRID_CENTER_Z: float = 0.0

# Cell & Block Metrics (Enlarged 3D cell wells with perfectly calibrated typography)
const CELL_W: float = 0.106
const CELL_GAP: float = 0.004
const BLOCK_GAP: float = 0.016
const BLOCK_W: float = (3.0 * CELL_W) + (2.0 * CELL_GAP) # 0.326m
const TOTAL_GRID_W: float = (3.0 * BLOCK_W) + (2.0 * BLOCK_GAP) # 1.010m

# Bottom Console Metrics (Extra-large mechanical digit buttons & centered submit button)
const CONSOLE_Z: float = 0.445
const PAD_BTN_W: float = 0.108
const PAD_BTN_D: float = 0.106
const PAD_BTN_H: float = 0.026
const PAD_SPACING: float = 0.116 # Total span = 8 * 0.116 = 0.928m
const ACTION_BTN_Y: float = 0.038
const ACTION_BTN_Z: float = 0.575

# Camera framing hints for CafeTable
var camera_pitch: float = -0.733
var camera_distance: float = 3.35
var start_in_2d_view: bool = true
var top_down_camera_height: float = 2.55
var _game_font: Font = null

# Logical Board State
var board_values: Array = []         # 0..9 (0 = empty)
var is_base_number: Array = []       # True for immutable starting clues
var selected_cell_idx: int = -1      # Currently focused cell (0..80, or -1)
var selected_digit: int = -1          # Currently selected digit in pad (1..9, or 0 for erase mode)
var numbers_count: Dictionary = {}   # digit (1..9) -> count on board (0..9)
var conflicting_indices: Array = []  # Indices of cells violating Sudoku rules
var completed_rows: Array = []       # Completed 9-cell rows (0..8)
var completed_cols: Array = []       # Completed 9-cell cols (0..8)
var completed_boxes: Array = []      # Completed 3x3 boxes (0..8)

# Input Tracking
var _raycast_down_pos: Vector2 = Vector2.ZERO
var _raycast_down_time: float = 0.0
var _raycast_is_down: bool = false
const DRAG_CLICK_THRESHOLD: float = 14.0

# 3D Node Hierarchy
var board_decor_root: Node3D
var cells_root: Node3D
var console_root: Node3D
var vfx_root: Node3D

# Cell Nodes Cache
var cell_centers: Array = []
var cell_nodes: Array = []
var cell_pivots: Array = []
var cell_tile_meshes: Array = []
var cell_highlight_meshes: Array = []
var cell_labels: Array = []
var cell_rivet_nodes: Array = []

# Console Nodes Cache
var pad_btn_roots: Array = []
var pad_btn_pivots: Array = []
var pad_btn_meshes: Array = []
var pad_btn_labels: Array = []
var pad_btn_count_labels: Array = []



var btn_solve_root: Node3D
var btn_solve_pivot: Node3D
var btn_solve_mesh: MeshInstance3D
var btn_solve_label: Label3D
var lbl_status_hint: Label3D

# 2D Action Dock Controls
var _action_dock_layer: CanvasLayer
var _action_dock_panel: Panel
var _action_digit_buttons: Array = []
var _action_solve_btn: Button
var _digit_selected_style: StyleBoxFlat
var _digit_completed_style: StyleBoxFlat
var _last_start_dialog_open: bool = true
var _last_game_active: bool = false

# Materials
var mat_plinth: StandardMaterial3D
var mat_frame: StandardMaterial3D
var mat_brass_trim: StandardMaterial3D
var mat_playing_bed: StandardMaterial3D
var mat_well_socket: StandardMaterial3D
var mat_tile_empty: StandardMaterial3D
var mat_tile_clue: StandardMaterial3D
var mat_tile_player: StandardMaterial3D
var mat_gold_rivet: StandardMaterial3D
var mat_highlight_select: StandardMaterial3D
var mat_highlight_match: StandardMaterial3D
var mat_highlight_conflict: StandardMaterial3D
var mat_pad_normal: StandardMaterial3D
var mat_pad_selected: StandardMaterial3D
var mat_pad_completed: StandardMaterial3D

var mat_btn_solve: StandardMaterial3D

func _init() -> void:
	game_type = GameTypes.SUDOKU

func _ready() -> void:
	# 1. Load Fonts Safely
	if ResourceLoader.exists("res://assets/fonts/hekayat.ttf"):
		_game_font = load("res://assets/fonts/hekayat.ttf")
	elif ResourceLoader.exists("res://assets/fonts/Vazir.ttf"):
		_game_font = load("res://assets/fonts/Vazir.ttf")

	# 2. Initialize Data & Default Starter Puzzle
	_init_data_structures()
	_apply_default_starter_puzzle()

	# 3. Build Physical 3D Materials & Geometry
	_init_materials()
	_build_scene_hierarchy()
	_build_master_cabinet()
	_build_sudoku_grid()
	_build_bottom_console()

	# 4. Synchronize Visuals & Counts
	_update_numbers_count()
	_refresh_board_visuals()

	# 5. Call base lifecycle after full setup
	super._ready()

func _exit_tree() -> void:
	super._exit_tree()

func _init_data_structures() -> void:
	board_values.clear()
	is_base_number.clear()
	conflicting_indices.clear()
	completed_rows.clear()
	completed_cols.clear()
	completed_boxes.clear()

	for i in range(TOTAL_CELLS):
		board_values.append(0)
		is_base_number.append(false)

	for d in range(1, 10):
		numbers_count[d] = 0

func _apply_default_starter_puzzle() -> void:
	# Classic valid starter Sudoku puzzle with 36 initial clues
	var default_puzzle: Array = [
		5, 3, 0,  0, 7, 0,  0, 0, 0,
		6, 0, 0,  1, 9, 5,  0, 0, 0,
		0, 9, 8,  0, 0, 0,  0, 6, 0,
		8, 0, 0,  0, 6, 0,  0, 0, 3,
		4, 0, 0,  8, 0, 3,  0, 0, 1,
		7, 0, 0,  0, 2, 0,  0, 0, 6,
		0, 6, 0,  0, 0, 0,  2, 8, 0,
		0, 0, 0,  4, 1, 9,  0, 0, 5,
		0, 0, 0,  0, 8, 0,  0, 7, 9
	]
	for i in range(min(TOTAL_CELLS, default_puzzle.size())):
		var val = default_puzzle[i]
		board_values[i] = val
		is_base_number[i] = (val > 0)

func _init_materials() -> void:
	var wood_tex := Mobile3DAssets.get_texture("walnut_frame_512.png")
	if wood_tex == null:
		wood_tex = BaseGameBoard.get_shared_wood_texture()
	var felt_tex := Mobile3DAssets.get_texture("generic_slate_512.png")
	if felt_tex == null:
		felt_tex = BaseGameBoard.get_shared_felt_texture()

	# Base Plinth: Dark Walnut
	mat_plinth = StandardMaterial3D.new()
	mat_plinth.albedo_color = Color(0.42, 0.25, 0.15, 1.0) if wood_tex != null else Color(0.12, 0.08, 0.05, 1.0)
	mat_plinth.albedo_texture = wood_tex
	mat_plinth.uv1_scale = Vector3(2.5, 2.5, 2.5)
	mat_plinth.metallic = 0.04
	mat_plinth.roughness = 0.52

	# Polished Frame: Rich Warm Mahogany
	mat_frame = StandardMaterial3D.new()
	mat_frame.albedo_color = Color(0.56, 0.34, 0.20, 1.0) if wood_tex != null else Color(0.25, 0.14, 0.08, 1.0)
	mat_frame.albedo_texture = wood_tex
	mat_frame.uv1_scale = Vector3(2.5, 2.5, 2.5)
	mat_frame.metallic = 0.05
	mat_frame.roughness = 0.42
	mat_frame.clearcoat_enabled = false

	# Polished Antique Gold & Brass Trim
	mat_brass_trim = StandardMaterial3D.new()
	mat_brass_trim.albedo_color = Color(0.92, 0.76, 0.28, 1.0)
	mat_brass_trim.metallic = 0.92
	mat_brass_trim.roughness = 0.22

	# Playing Bed: Persian Obsidian Velvet Tray
	mat_playing_bed = StandardMaterial3D.new()
	mat_playing_bed.albedo_color = Color(0.18, 0.22, 0.26, 1.0) if felt_tex != null else Color(0.08, 0.10, 0.12, 1.0)
	mat_playing_bed.albedo_texture = felt_tex
	mat_playing_bed.uv1_scale = Vector3(3.0, 3.0, 3.0)
	mat_playing_bed.metallic = 0.02
	mat_playing_bed.roughness = 0.88

	# Recessed Well Socket (3D Well Base)
	mat_well_socket = StandardMaterial3D.new()
	mat_well_socket.albedo_color = Color(0.11, 0.12, 0.15, 1.0)
	mat_well_socket.metallic = 0.10
	mat_well_socket.roughness = 0.60

	# Empty Cell Plaque (Light elegant cream parchment tile that gamer can fill)
	mat_tile_empty = StandardMaterial3D.new()
	mat_tile_empty.albedo_color = Color(0.90, 0.89, 0.84, 1.0)
	mat_tile_empty.metallic = 0.0
	mat_tile_empty.roughness = 0.70

	# Base Clue 3D Tile (Antique Carved Ivory & Brass)
	mat_tile_clue = StandardMaterial3D.new()
	mat_tile_clue.albedo_color = Color(0.24, 0.21, 0.17, 1.0)
	mat_tile_clue.metallic = 0.22
	mat_tile_clue.roughness = 0.35
	mat_tile_clue.clearcoat_enabled = false
	mat_tile_clue.clearcoat = 0.50

	# Player Placed 3D Tile (Light soft ivory/porcelain tile filled by gamer)
	mat_tile_player = StandardMaterial3D.new()
	mat_tile_player.albedo_color = Color(0.94, 0.95, 0.98, 1.0)
	mat_tile_player.metallic = 0.0
	mat_tile_player.roughness = 0.45
	mat_tile_player.clearcoat_enabled = false
	mat_tile_player.clearcoat = 0.60

	# Golden Rivets
	mat_gold_rivet = StandardMaterial3D.new()
	mat_gold_rivet.albedo_color = Color(0.96, 0.82, 0.34, 1.0)
	mat_gold_rivet.metallic = 0.95
	mat_gold_rivet.roughness = 0.18

	# 3D Highlight Overlays (Selection, Match, Conflict)
	mat_highlight_select = StandardMaterial3D.new()
	mat_highlight_select.albedo_color = Color(0.28, 0.88, 1.0, 0.75)
	mat_highlight_select.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_highlight_select.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	mat_highlight_match = StandardMaterial3D.new()
	mat_highlight_match.albedo_color = Color(1.0, 0.84, 0.28, 0.55)
	mat_highlight_match.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_highlight_match.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	mat_highlight_conflict = StandardMaterial3D.new()
	mat_highlight_conflict.albedo_color = Color(1.0, 0.22, 0.22, 0.85)
	mat_highlight_conflict.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_highlight_conflict.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Console Keycaps
	mat_pad_normal = StandardMaterial3D.new()
	mat_pad_normal.albedo_color = Color(0.22, 0.16, 0.12, 1.0)
	mat_pad_normal.metallic = 0.10
	mat_pad_normal.roughness = 0.38
	mat_pad_normal.clearcoat_enabled = false
	mat_pad_normal.clearcoat = 0.45

	mat_pad_selected = StandardMaterial3D.new()
	mat_pad_selected.albedo_color = Color(0.16, 0.52, 0.78, 1.0)
	mat_pad_selected.metallic = 0.25
	mat_pad_selected.roughness = 0.24
	mat_pad_selected.emission_enabled = true
	mat_pad_selected.emission = Color(0.18, 0.58, 0.88)
	mat_pad_selected.emission_energy_multiplier = 0.65

	mat_pad_completed = StandardMaterial3D.new()
	mat_pad_completed.albedo_color = Color(0.14, 0.40, 0.22, 1.0)
	mat_pad_completed.metallic = 0.18
	mat_pad_completed.roughness = 0.32

	# Action Buttons
	mat_btn_solve = StandardMaterial3D.new()
	mat_btn_solve.albedo_color = Color(0.16, 0.54, 0.34, 1.0)
	mat_btn_solve.metallic = 0.20
	mat_btn_solve.roughness = 0.26
	mat_btn_solve.clearcoat_enabled = false
	mat_btn_solve.clearcoat = 0.60

func _build_scene_hierarchy() -> void:
	board_decor_root = Node3D.new()
	board_decor_root.name = "BoardDecorRoot"
	add_child(board_decor_root)

	cells_root = Node3D.new()
	cells_root.name = "CellsRoot"
	add_child(cells_root)

	console_root = Node3D.new()
	console_root.name = "ConsoleRoot"
	add_child(console_root)

	vfx_root = Node3D.new()
	vfx_root.name = "VFXRoot"
	add_child(vfx_root)

func _build_master_cabinet() -> void:
	# 1. Master Base Plinth (Dark Walnut)
	var plinth = MeshInstance3D.new()
	var plinth_mesh = BoxMesh.new()
	plinth_mesh.size = Vector3(1.24, 0.030, 1.16)
	plinth.mesh = plinth_mesh
	plinth.material_override = mat_plinth
	plinth.position = Vector3(0, -0.012, GRID_CENTER_Z)
	board_decor_root.add_child(plinth)

	# 2. Polished Outer Frame (Warm Mahogany)
	var frame = MeshInstance3D.new()
	var frame_mesh = BoxMesh.new()
	frame_mesh.size = Vector3(1.20, 0.044, 1.12)
	frame.mesh = frame_mesh
	frame.material_override = mat_frame
	frame.position = Vector3(0, 0.016, GRID_CENTER_Z)
	board_decor_root.add_child(frame)

	# 3. Stepped Brass Perimeter Inset Ring
	var brass_ring = MeshInstance3D.new()
	var brass_ring_mesh = BoxMesh.new()
	brass_ring_mesh.size = Vector3(1.13, 0.008, 1.05)
	brass_ring.mesh = brass_ring_mesh
	brass_ring.material_override = mat_brass_trim
	brass_ring.position = Vector3(0, 0.038, GRID_CENTER_Z)
	board_decor_root.add_child(brass_ring)

	# 4. Recessed Obsidian Velvet Playing Bed (Encloses entire grid)
	var bed = MeshInstance3D.new()
	var bed_mesh = BoxMesh.new()
	bed_mesh.size = Vector3(1.11, 0.020, 1.03)
	bed.mesh = bed_mesh
	bed.material_override = mat_playing_bed
	bed.position = Vector3(0, 0.035, GRID_CENTER_Z)
	board_decor_root.add_child(bed)

	# 5. Four Corner Brass Bracket Plates & Dome Rivets
	var corner_mesh = BoxMesh.new()
	corner_mesh.size = Vector3(0.075, 0.050, 0.075)
	var rivet_mesh = SphereMesh.new()
	rivet_mesh.radius = 0.014
	rivet_mesh.height = 0.018

	var corners = [
		Vector3(-0.56, 0.022, GRID_CENTER_Z - 0.52),
		Vector3(0.56, 0.022, GRID_CENTER_Z - 0.52),
		Vector3(-0.56, 0.022, GRID_CENTER_Z + 0.52),
		Vector3(0.56, 0.022, GRID_CENTER_Z + 0.52)
	]
	for c_pos in corners:
		var c_inst = MeshInstance3D.new()
		c_inst.mesh = corner_mesh
		c_inst.material_override = mat_brass_trim
		c_inst.position = c_pos
		board_decor_root.add_child(c_inst)

		var r_inst = MeshInstance3D.new()
		r_inst.mesh = rivet_mesh
		r_inst.material_override = mat_brass_trim
		r_inst.position = Vector3(0, 0.026, 0)
		c_inst.add_child(r_inst)



func _get_cell_pos(r: int, c: int) -> Vector3:
	var c_block = c / 3
	var c_sub = c % 3
	var r_block = r / 3
	var r_sub = r % 3

	var half_w = TOTAL_GRID_W * 0.5 - (CELL_W * 0.5)
	var x = -half_w + float(c_block) * (BLOCK_W + BLOCK_GAP) + float(c_sub) * (CELL_W + CELL_GAP)
	var z = GRID_CENTER_Z - half_w + float(r_block) * (BLOCK_W + BLOCK_GAP) + float(r_sub) * (CELL_W + CELL_GAP)
	return Vector3(x, BOARD_SURFACE_Y, z)

func _build_sudoku_grid() -> void:
	# 1. 3x3 Major Subgrid Brass Divider Bars (Raised 3D Beams)
	var rib_mesh_v = BoxMesh.new()
	rib_mesh_v.size = Vector3(0.012, 0.016, TOTAL_GRID_W + 0.016)
	var rib_mesh_h = BoxMesh.new()
	rib_mesh_h.size = Vector3(TOTAL_GRID_W + 0.016, 0.016, 0.012)

	for b in [1, 2]:
		var offset = -TOTAL_GRID_W * 0.5 + float(b) * (BLOCK_W + BLOCK_GAP) - (BLOCK_GAP * 0.5)

		# Vertical major dividers
		var v_inst = MeshInstance3D.new()
		v_inst.mesh = rib_mesh_v
		v_inst.material_override = mat_brass_trim
		v_inst.position = Vector3(offset, BOARD_SURFACE_Y + 0.007, GRID_CENTER_Z)
		board_decor_root.add_child(v_inst)

		# Horizontal major dividers
		var h_inst = MeshInstance3D.new()
		h_inst.mesh = rib_mesh_h
		h_inst.material_override = mat_brass_trim
		h_inst.position = Vector3(0, BOARD_SURFACE_Y + 0.007, GRID_CENTER_Z + offset)
		board_decor_root.add_child(h_inst)

	# 2. Ornate Cross Rosettes at the 4 Subgrid Intersections
	var rosette_mesh = CylinderMesh.new()
	rosette_mesh.top_radius = 0.014
	rosette_mesh.bottom_radius = 0.014
	rosette_mesh.height = 0.018

	for b_x in [1, 2]:
		for b_z in [1, 2]:
			var off_x = -TOTAL_GRID_W * 0.5 + float(b_x) * (BLOCK_W + BLOCK_GAP) - (BLOCK_GAP * 0.5)
			var off_z = -TOTAL_GRID_W * 0.5 + float(b_z) * (BLOCK_W + BLOCK_GAP) - (BLOCK_GAP * 0.5)
			var ros = MeshInstance3D.new()
			ros.mesh = rosette_mesh
			ros.material_override = mat_brass_trim
			ros.position = Vector3(off_x, BOARD_SURFACE_Y + 0.009, GRID_CENTER_Z + off_z)
			board_decor_root.add_child(ros)

	# 3. Outer Perimeter Raised Brass Border
	var border_mesh_h = BoxMesh.new()
	border_mesh_h.size = Vector3(TOTAL_GRID_W + 0.032, 0.014, 0.014)
	var border_mesh_v = BoxMesh.new()
	border_mesh_v.size = Vector3(0.014, 0.014, TOTAL_GRID_W + 0.032)

	var half_tot = TOTAL_GRID_W * 0.5 + 0.008
	var b_top = MeshInstance3D.new()
	b_top.mesh = border_mesh_h
	b_top.material_override = mat_brass_trim
	b_top.position = Vector3(0, BOARD_SURFACE_Y + 0.006, GRID_CENTER_Z - half_tot)
	board_decor_root.add_child(b_top)

	var b_bot = MeshInstance3D.new()
	b_bot.mesh = border_mesh_h
	b_bot.material_override = mat_brass_trim
	b_bot.position = Vector3(0, BOARD_SURFACE_Y + 0.006, GRID_CENTER_Z + half_tot)
	board_decor_root.add_child(b_bot)

	var b_left = MeshInstance3D.new()
	b_left.mesh = border_mesh_v
	b_left.material_override = mat_brass_trim
	b_left.position = Vector3(-half_tot, BOARD_SURFACE_Y + 0.006, GRID_CENTER_Z)
	board_decor_root.add_child(b_left)

	var b_right = MeshInstance3D.new()
	b_right.mesh = border_mesh_v
	b_right.material_override = mat_brass_trim
	b_right.position = Vector3(half_tot, BOARD_SURFACE_Y + 0.006, GRID_CENTER_Z)
	board_decor_root.add_child(b_right)

	# Bake all static decorative dividers, rosettes, and outer border into 1 MeshInstance3D
	BaseGameBoard.bake_and_replace_static_meshes(board_decor_root, "BakedBoardDecor", true)

	# 4. 81 Rich 3D Physical Cell Wells & Plaque Tiles
	cell_centers.resize(TOTAL_CELLS)
	cell_nodes.resize(TOTAL_CELLS)
	cell_pivots.resize(TOTAL_CELLS)
	cell_tile_meshes.resize(TOTAL_CELLS)
	cell_highlight_meshes.resize(TOTAL_CELLS)
	cell_labels.resize(TOTAL_CELLS)
	cell_rivet_nodes.resize(TOTAL_CELLS)

	# Shared Geometries for Peak Rendering Performance
	var well_mesh = BoxMesh.new()
	well_mesh.size = Vector3(CELL_W, 0.006, CELL_W)

	# Single MultiMesh for all 81 static dark well sockets (81 draw calls -> 1!)
	var wells_mm = MultiMesh.new()
	wells_mm.transform_format = MultiMesh.TRANSFORM_3D
	wells_mm.mesh = well_mesh
	wells_mm.instance_count = TOTAL_CELLS
	var wells_mmi = MultiMeshInstance3D.new()
	wells_mmi.name = "BakedCellWells"
	wells_mmi.multimesh = wells_mm
	wells_mmi.material_override = mat_well_socket
	cells_root.add_child(wells_mmi)

	var tile_mesh = BoxMesh.new()
	tile_mesh.size = Vector3(CELL_W * 0.92, 0.010, CELL_W * 0.92)

	var highlight_mesh = BoxMesh.new()
	highlight_mesh.size = Vector3(CELL_W * 0.95, 0.004, CELL_W * 0.95)

	# Pre-bake 4 corner rivets into 1 shared ArrayMesh (4 meshes per clue cell -> 1!)
	var r_d = CELL_W * 0.38
	var rivet_mesh = SphereMesh.new()
	rivet_mesh.radius = 0.0045
	rivet_mesh.height = 0.007
	rivet_mesh.radial_segments = 8
	rivet_mesh.rings = 4
	var riv_temp = Node3D.new()
	for r_corner in [Vector3(-r_d, 0.006, -r_d), Vector3(r_d, 0.006, -r_d), Vector3(-r_d, 0.006, r_d), Vector3(r_d, 0.006, r_d)]:
		var r_dot = MeshInstance3D.new()
		r_dot.mesh = rivet_mesh
		r_dot.material_override = mat_gold_rivet
		r_dot.position = r_corner
		riv_temp.add_child(r_dot)
	var baked_4_rivets: ArrayMesh = BaseGameBoard.bake_node_tree_to_mesh(riv_temp, false)
	riv_temp.free()

	for r in range(GRID_SIZE):
		for c in range(GRID_SIZE):
			var idx = r * GRID_SIZE + c
			var pos = _get_cell_pos(r, c)
			cell_centers[idx] = pos
			wells_mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, pos + Vector3(0, -0.001, 0)))

			var cell_root = Node3D.new()
			cell_root.name = "Cell_%d" % idx
			cell_root.position = pos
			cells_root.add_child(cell_root)
			cell_nodes[idx] = cell_root

			# Tactile 3D Pivot (Handles plunge & elastic bounce animation)
			var pivot = Node3D.new()
			pivot.name = "Pivot"
			pivot.position = Vector3(0, 0.005, 0)
			cell_root.add_child(pivot)
			cell_pivots[idx] = pivot

			# 3D Physical Tile Plaque (Elevated physical stone/enamel tile)
			var t_mesh = MeshInstance3D.new()
			t_mesh.mesh = tile_mesh
			t_mesh.material_override = mat_tile_empty
			pivot.add_child(t_mesh)
			cell_tile_meshes[idx] = t_mesh

			# 4 Corner Antique Rivets for Base Clues (1 baked MeshInstance3D instead of 4!)
			var rivets_group = MeshInstance3D.new()
			rivets_group.name = "Rivets"
			rivets_group.mesh = baked_4_rivets
			rivets_group.visible = false
			pivot.add_child(rivets_group)
			cell_rivet_nodes[idx] = rivets_group

			# 3D Illuminated Highlight Frame
			var h_mesh = MeshInstance3D.new()
			h_mesh.mesh = highlight_mesh
			h_mesh.material_override = mat_highlight_select
			h_mesh.position = Vector3(0, 0.006, 0)
			h_mesh.visible = false
			pivot.add_child(h_mesh)
			cell_highlight_meshes[idx] = h_mesh

			# Prominent 3D Persian Number Label (Calibrated to fit with clean margins)
			var lbl = Label3D.new()
			if _game_font:
				lbl.font = _game_font
			lbl.font_size = 54
			lbl.pixel_size = 0.00125
			lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			lbl.rotation_degrees = Vector3(-90, 0, 0)
			lbl.position = Vector3(0, 0.008, 0)
			lbl.text = ""
			lbl.modulate = Color(1.0, 0.88, 0.50)
			lbl.outline_modulate = Color(0.08, 0.08, 0.10, 0.95)
			lbl.outline_size = 10
			pivot.add_child(lbl)
			cell_labels[idx] = lbl

func _build_bottom_console() -> void:
	pad_btn_roots.resize(10)
	pad_btn_pivots.resize(10)
	pad_btn_meshes.resize(10)
	pad_btn_labels.resize(10)
	pad_btn_count_labels.resize(10)
	_build_action_dock()

func _build_action_dock() -> void:
	_action_dock_layer = CanvasLayer.new()
	_action_dock_layer.name = "SudokuActionLayer"
	_action_dock_layer.layer = 10
	add_child(_action_dock_layer)

	var dock_root = Control.new()
	dock_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	dock_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_dock_layer.add_child(dock_root)

	var bottom_pad: float = float(HudTheme.get_safe_insets(get_viewport()).get("bottom", 14))
	_action_dock_panel = Panel.new()
	_action_dock_panel.name = "SudokuActionPanel"
	_action_dock_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_action_dock_panel.offset_left = 10.0
	_action_dock_panel.offset_right = -10.0
	_action_dock_panel.offset_bottom = -bottom_pad
	_action_dock_panel.offset_top = -bottom_pad - 142.0
	_action_dock_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_dock_panel.visible = false
	_action_dock_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	dock_root.add_child(_action_dock_panel)

	var vbox = VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_dock_panel.add_child(vbox)

	# Row 1: 1..9 Digits + Erase button (10 buttons)
	var hbox_digits = HBoxContainer.new()
	hbox_digits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox_digits.custom_minimum_size = Vector2(0, 68)
	hbox_digits.add_theme_constant_override("separation", 4)
	hbox_digits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(hbox_digits)

	_action_digit_buttons.resize(10)

	_digit_selected_style = StyleBoxFlat.new()
	_digit_selected_style.bg_color = Color(0.42, 0.30, 0.10, 0.98)
	_digit_selected_style.border_color = Color(1.0, 0.90, 0.38, 1.0)
	_digit_selected_style.set_border_width_all(3)
	_digit_selected_style.set_corner_radius_all(10)
	_digit_selected_style.shadow_color = Color(1.0, 0.85, 0.30, 0.45)
	_digit_selected_style.shadow_size = 0 if ResponsiveUI.is_mobile() else 5

	_digit_completed_style = StyleBoxFlat.new()
	_digit_completed_style.bg_color = Color(0.10, 0.22, 0.14, 0.90)
	_digit_completed_style.border_color = Color(0.40, 0.85, 0.50, 0.65)
	_digit_completed_style.set_border_width_all(2)
	_digit_completed_style.set_corner_radius_all(10)
	_digit_completed_style.shadow_color = Color(0, 0, 0, 0.35)
	_digit_completed_style.shadow_size = 0 if ResponsiveUI.is_mobile() else 2

	# Digits 1 to 9
	for d in range(1, 10):
		var btn = Button.new()
		btn.name = "BtnDigit_%d" % d
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 68)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.text = ""

		var vbox_lbls = VBoxContainer.new()
		vbox_lbls.name = "VBoxLabels"
		vbox_lbls.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox_lbls.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox_lbls.add_theme_constant_override("separation", -2)
		vbox_lbls.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var lbl_main = Label.new()
		lbl_main.name = "LblDigit"
		lbl_main.text = _fa_num(d)
		lbl_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_main.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if _game_font:
			lbl_main.add_theme_font_override("font", _game_font)
		ResponsiveUI.apply_scaled_font(lbl_main, 29, 22, 34)
		lbl_main.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82))
		lbl_main.add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.01, 0.95))
		lbl_main.add_theme_constant_override("shadow_offset_y", 1)
		lbl_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox_lbls.add_child(lbl_main)

		var lbl_sub = Label.new()
		lbl_sub.name = "LblSub"
		lbl_sub.text = "۰/۹"
		lbl_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if _game_font:
			lbl_sub.add_theme_font_override("font", _game_font)
		ResponsiveUI.apply_scaled_font(lbl_sub, 17, 14, 20)
		lbl_sub.add_theme_color_override("font_color", Color(0.85, 0.82, 0.75, 0.88))
		lbl_sub.add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.01, 0.90))
		lbl_sub.add_theme_constant_override("shadow_offset_y", 1)
		lbl_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox_lbls.add_child(lbl_sub)

		btn.add_child(vbox_lbls)

		var normal_sb = StyleBoxFlat.new()
		normal_sb.bg_color = Color(0.12, 0.09, 0.07, 0.94)
		normal_sb.border_color = Color(0.84, 0.68, 0.35, 0.65)
		normal_sb.set_border_width_all(2)
		normal_sb.set_corner_radius_all(10)
		normal_sb.shadow_color = Color(0, 0, 0, 0.40)
		normal_sb.shadow_size = 0 if ResponsiveUI.is_mobile() else 3
		btn.add_theme_stylebox_override("normal", normal_sb)

		var hover_sb = normal_sb.duplicate() as StyleBoxFlat
		hover_sb.bg_color = Color(0.18, 0.14, 0.10, 0.98)
		hover_sb.border_color = Color(1.0, 0.85, 0.45, 0.90)
		btn.add_theme_stylebox_override("hover", hover_sb)

		var pressed_sb = normal_sb.duplicate() as StyleBoxFlat
		pressed_sb.bg_color = Color(0.32, 0.22, 0.08, 0.98)
		btn.add_theme_stylebox_override("pressed", pressed_sb)

		var digit_val: int = d
		btn.pressed.connect(func() -> void:
			_on_digit_button_pressed(digit_val)
		)
		hbox_digits.add_child(btn)
		_action_digit_buttons[d] = btn

	# Erase Button (index 0)
	var btn_erase = Button.new()
	btn_erase.name = "BtnDigit_Erase"
	btn_erase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_erase.custom_minimum_size = Vector2(0, 68)
	btn_erase.focus_mode = Control.FOCUS_NONE
	btn_erase.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_erase.text = "✕\nپاک"
	if _game_font:
		btn_erase.add_theme_font_override("font", _game_font)
	ResponsiveUI.apply_scaled_font(btn_erase, 22, 16, 26)
	btn_erase.add_theme_color_override("font_color", Color(1.0, 0.70, 0.70))
	btn_erase.add_theme_color_override("font_outline_color", Color(0.08, 0.02, 0.02, 0.95))
	btn_erase.add_theme_constant_override("outline_size", 3)
	btn_erase.add_theme_constant_override("line_spacing", -3)

	var erase_sb = StyleBoxFlat.new()
	erase_sb.bg_color = Color(0.22, 0.08, 0.08, 0.92)
	erase_sb.border_color = Color(0.90, 0.35, 0.35, 0.70)
	erase_sb.set_border_width_all(2)
	erase_sb.set_corner_radius_all(10)
	btn_erase.add_theme_stylebox_override("normal", erase_sb)

	var erase_hover = erase_sb.duplicate() as StyleBoxFlat
	erase_hover.bg_color = Color(0.30, 0.10, 0.10, 0.98)
	btn_erase.add_theme_stylebox_override("hover", erase_hover)

	var erase_pressed = erase_sb.duplicate() as StyleBoxFlat
	erase_pressed.bg_color = Color(0.40, 0.12, 0.12, 0.98)
	btn_erase.add_theme_stylebox_override("pressed", erase_pressed)

	btn_erase.pressed.connect(func() -> void:
		_on_digit_button_pressed(0)
	)
	hbox_digits.add_child(btn_erase)
	_action_digit_buttons[0] = btn_erase

	# Row 2: Monopoly-styled Solve & Verify Button (Centered with padding, no stretched width)
	var hbox_solve = HBoxContainer.new()
	hbox_solve.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox_solve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(hbox_solve)

	_action_solve_btn = Button.new()
	_action_solve_btn.name = "BtnActionSolve"
	_action_solve_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_action_solve_btn.custom_minimum_size = Vector2(260.0, 56.0)
	_action_solve_btn.focus_mode = Control.FOCUS_NONE
	_action_solve_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_action_solve_btn.text = "✨ بررسی و ثبت حل سودوکو"
	if _game_font:
		_action_solve_btn.add_theme_font_override("font", _game_font)
	ResponsiveUI.apply_scaled_font(_action_solve_btn, 27, 21, 32)
	_action_solve_btn.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
	_action_solve_btn.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.95))
	_action_solve_btn.add_theme_constant_override("outline_size", 3)

	var solve_normal = StyleBoxFlat.new()
	solve_normal.bg_color = Color(0.12, 0.44, 0.24, 0.96)
	solve_normal.border_color = Color(1.0, 0.88, 0.35, 0.98)
	solve_normal.set_border_width_all(3)
	solve_normal.set_corner_radius_all(14)
	solve_normal.shadow_color = Color(0, 0, 0, 0.45)
	solve_normal.shadow_size = 0 if ResponsiveUI.is_mobile() else 4
	solve_normal.content_margin_left = 28
	solve_normal.content_margin_right = 28
	solve_normal.content_margin_top = 8
	solve_normal.content_margin_bottom = 8

	var solve_hover = solve_normal.duplicate() as StyleBoxFlat
	solve_hover.bg_color = Color(0.16, 0.52, 0.28, 0.98)

	var solve_pressed = solve_normal.duplicate() as StyleBoxFlat
	solve_pressed.bg_color = Color(0.09, 0.36, 0.18, 0.98)

	var solve_dis = StyleBoxFlat.new()
	solve_dis.bg_color = Color(0.14, 0.13, 0.16, 0.78)
	solve_dis.border_color = Color(0.36, 0.34, 0.38, 0.50)
	solve_dis.set_border_width_all(1)
	solve_dis.set_corner_radius_all(14)
	solve_dis.content_margin_left = 28
	solve_dis.content_margin_right = 28
	solve_dis.content_margin_top = 8
	solve_dis.content_margin_bottom = 8

	_action_solve_btn.add_theme_stylebox_override("normal", solve_normal)
	_action_solve_btn.add_theme_stylebox_override("hover", solve_hover)
	_action_solve_btn.add_theme_stylebox_override("pressed", solve_pressed)
	_action_solve_btn.add_theme_stylebox_override("disabled", solve_dis)
	_action_solve_btn.pressed.connect(_on_solve_button_tapped)
	hbox_solve.add_child(_action_solve_btn)

func _is_start_dialog_open() -> bool:
	if not GameManager.is_game_active:
		return true
	var hud = get_tree().root.find_child("BaseGameHUD", true, false)
	if is_instance_valid(hud):
		if "is_start_overlay_dismissed" in hud and not hud.is_start_overlay_dismissed:
			return true
		var so = hud.get_node_or_null("StartGameOverlay") as Control
		if is_instance_valid(so) and so.visible:
			return true
	return false

func _process(_delta: float) -> void:
	if not visible or not is_inside_tree():
		return

	var current_start_open = _is_start_dialog_open()
	if _last_start_dialog_open != current_start_open or _last_game_active != GameManager.is_game_active:
		_last_start_dialog_open = current_start_open
		_last_game_active = GameManager.is_game_active
		_update_numbers_count()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		if is_instance_valid(_action_dock_panel):
			var bottom_pad: float = float(HudTheme.get_safe_insets(get_viewport()).get("bottom", 14))
			_action_dock_panel.offset_bottom = -bottom_pad
			_action_dock_panel.offset_top = -bottom_pad - 134.0

func _on_digit_button_pressed(digit: int) -> void:
	if not GameManager.is_game_active or _is_start_dialog_open():
		return
	AudioManager.play_sound("tap_button")
	if selected_digit == digit:
		selected_digit = -1
		selected_cell_idx = -1
		if is_instance_valid(lbl_status_hint):
			lbl_status_hint.text = "یک عدد را از پایین انتخاب و روی خانه‌های جدول بزنید"
	else:
		selected_digit = digit
		if is_instance_valid(lbl_status_hint):
			if digit == 0:
				lbl_status_hint.text = "حالت پاک کردن فعال شد • روی خانه مورد نظر بزنید"
			else:
				lbl_status_hint.text = "عدد %s انتخاب شد • روی خانه مورد نظر بزنید" % _fa_num(digit)
	_update_numbers_count()
	_refresh_board_visuals()

func _update_numbers_count() -> void:
	for d in range(1, 10):
		numbers_count[d] = 0
	for val in board_values:
		if val in numbers_count:
			numbers_count[val] += 1

	for d in range(1, 10):
		var cnt = numbers_count.get(d, 0)
		var is_full = (cnt >= 9)

		if is_instance_valid(pad_btn_count_labels[d]):
			if is_full:
				pad_btn_count_labels[d].text = "✓ کامل"
				pad_btn_count_labels[d].modulate = Color(0.40, 1.0, 0.50)
			else:
				pad_btn_count_labels[d].text = "%s/۹" % _fa_num(cnt)
				pad_btn_count_labels[d].modulate = Color(0.75, 0.82, 0.88)

		if is_instance_valid(pad_btn_meshes[d]):
			if d == selected_digit:
				pad_btn_meshes[d].material_override = mat_pad_selected
				pad_btn_pivots[d].position.y = -0.004
			elif is_full:
				pad_btn_meshes[d].material_override = mat_pad_completed
				pad_btn_pivots[d].position.y = 0.0
			else:
				pad_btn_meshes[d].material_override = mat_pad_normal
				pad_btn_pivots[d].position.y = 0.0

		# Update 2D action digit buttons
		if d < _action_digit_buttons.size() and is_instance_valid(_action_digit_buttons[d]):
			var btn: Button = _action_digit_buttons[d]
			var lbl_s = btn.get_node_or_null("VBoxLabels/LblSub") as Label
			if is_full:
				if is_instance_valid(lbl_s):
					lbl_s.text = "✓"
					lbl_s.add_theme_color_override("font_color", Color(0.40, 1.0, 0.60))
				btn.add_theme_stylebox_override("normal", _digit_completed_style)
			elif d == selected_digit:
				if is_instance_valid(lbl_s):
					lbl_s.text = "%s/۹" % _fa_num(cnt)
					lbl_s.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82))
				btn.add_theme_stylebox_override("normal", _digit_selected_style)
			else:
				if is_instance_valid(lbl_s):
					lbl_s.text = "%s/۹" % _fa_num(cnt)
					lbl_s.add_theme_color_override("font_color", Color(0.85, 0.82, 0.75, 0.88))
				var normal_sb = StyleBoxFlat.new()
				normal_sb.bg_color = Color(0.12, 0.09, 0.07, 0.94)
				normal_sb.border_color = Color(0.84, 0.68, 0.35, 0.65)
				normal_sb.set_border_width_all(2)
				normal_sb.set_corner_radius_all(10)
				btn.add_theme_stylebox_override("normal", normal_sb)

	if 0 < _action_digit_buttons.size() and is_instance_valid(_action_digit_buttons[0]):
		var btn0: Button = _action_digit_buttons[0]
		if selected_digit == 0:
			btn0.add_theme_stylebox_override("normal", _digit_selected_style)
		else:
			var erase_sb = StyleBoxFlat.new()
			erase_sb.bg_color = Color(0.22, 0.08, 0.08, 0.92)
			erase_sb.border_color = Color(0.90, 0.35, 0.35, 0.70)
			erase_sb.set_border_width_all(2)
			erase_sb.set_corner_radius_all(10)
			btn0.add_theme_stylebox_override("normal", erase_sb)

	# Update Solve Button styling (ready if all 81 filled)
	var filled_cnt = 0
	for v in board_values:
		if v > 0: filled_cnt += 1

	if is_instance_valid(btn_solve_label):
		if filled_cnt >= TOTAL_CELLS:
			btn_solve_label.text = "✨ ثبت و ارسال حل نهایی"
			btn_solve_label.modulate = Color(1.0, 0.95, 0.35)
		else:
			btn_solve_label.text = "✨ بررسی و ثبت حل (%s/۸۱)" % _fa_num(filled_cnt)
			btn_solve_label.modulate = Color(0.95, 0.95, 0.95)

	var is_locked: bool = not GameManager.is_game_active or _is_start_dialog_open()
	if is_instance_valid(_action_dock_panel):
		_action_dock_panel.visible = not is_locked
	for b in _action_digit_buttons:
		if is_instance_valid(b):
			b.disabled = is_locked

	if is_instance_valid(_action_solve_btn):
		_action_solve_btn.disabled = is_locked
		if is_locked:
			_action_solve_btn.text = "✨ آماده شروع بازی..."
		elif filled_cnt >= TOTAL_CELLS:
			_action_solve_btn.text = "✨ ثبت و ارسال حل نهایی"
		else:
			_action_solve_btn.text = "✨ بررسی و ثبت حل (%s/۸۱)" % _fa_num(filled_cnt)

func _refresh_board_visuals() -> void:
	_calculate_conflicts()

	for i in range(TOTAL_CELLS):
		var val = board_values[i]
		var is_base = is_base_number[i]
		var is_conflict = i in conflicting_indices
		var is_selected = (i == selected_cell_idx)
		var is_same_number = (selected_digit > 0 and val == selected_digit) or (selected_cell_idx >= 0 and val > 0 and val == board_values[selected_cell_idx])

		# Plaque material & 3D tactile elevation
		if is_instance_valid(cell_tile_meshes[i]):
			if is_base:
				cell_tile_meshes[i].material_override = mat_tile_clue
			elif val > 0:
				cell_tile_meshes[i].material_override = mat_tile_player
			else:
				cell_tile_meshes[i].material_override = mat_tile_empty

		# Corner antique rivets for starting clues
		if is_instance_valid(cell_rivet_nodes[i]):
			cell_rivet_nodes[i].visible = is_base

		# Number label text, font & modulation
		if is_instance_valid(cell_labels[i]):
			if val > 0:
				cell_labels[i].text = _fa_num(val)
				if is_conflict:
					cell_labels[i].modulate = Color(1.0, 0.32, 0.32)
					cell_labels[i].outline_modulate = Color(0.25, 0.0, 0.0, 0.9)
				elif is_base:
					cell_labels[i].modulate = Color(1.0, 0.88, 0.48)
					cell_labels[i].outline_modulate = Color(0.08, 0.08, 0.10, 0.95)
				else:
					# Player filled digit on light cell: royal cobalt blue with clean outline
					cell_labels[i].modulate = Color(0.08, 0.28, 0.72)
					cell_labels[i].outline_modulate = Color(0.95, 0.95, 1.0, 0.5)
			else:
				cell_labels[i].text = ""

		# 3D Highlight frame & tile float
		if is_instance_valid(cell_highlight_meshes[i]):
			if is_conflict:
				cell_highlight_meshes[i].material_override = mat_highlight_conflict
				cell_highlight_meshes[i].visible = true
				cell_pivots[i].position.y = 0.007
			elif is_selected:
				cell_highlight_meshes[i].material_override = mat_highlight_select
				cell_highlight_meshes[i].visible = true
				cell_pivots[i].position.y = 0.008
			elif is_same_number:
				cell_highlight_meshes[i].material_override = mat_highlight_match
				cell_highlight_meshes[i].visible = true
				cell_pivots[i].position.y = 0.007
			else:
				cell_highlight_meshes[i].visible = false
				cell_pivots[i].position.y = 0.005 if val > 0 else 0.002

func _calculate_conflicts() -> void:
	conflicting_indices.clear()

	# Check rows
	for r in range(GRID_SIZE):
		var seen: Dictionary = {}
		for c in range(GRID_SIZE):
			var idx = r * GRID_SIZE + c
			var val = board_values[idx]
			if val > 0:
				if not seen.has(val):
					seen[val] = []
				seen[val].append(idx)
		for val in seen.keys():
			var list = seen[val]
			if list.size() > 1:
				for i in list:
					if not i in conflicting_indices:
						conflicting_indices.append(i)

	# Check columns
	for c in range(GRID_SIZE):
		var seen: Dictionary = {}
		for r in range(GRID_SIZE):
			var idx = r * GRID_SIZE + c
			var val = board_values[idx]
			if val > 0:
				if not seen.has(val):
					seen[val] = []
				seen[val].append(idx)
		for val in seen.keys():
			var list = seen[val]
			if list.size() > 1:
				for i in list:
					if not i in conflicting_indices:
						conflicting_indices.append(i)

	# Check 3x3 boxes
	for b_r in range(3):
		for b_c in range(3):
			var seen: Dictionary = {}
			for r in range(b_r * 3, b_r * 3 + 3):
				for c in range(b_c * 3, b_c * 3 + 3):
					var idx = r * GRID_SIZE + c
					var val = board_values[idx]
					if val > 0:
						if not seen.has(val):
							seen[val] = []
						seen[val].append(idx)
			for val in seen.keys():
				var list = seen[val]
				if list.size() > 1:
					for i in list:
						if not i in conflicting_indices:
							conflicting_indices.append(i)

func _check_completions() -> void:
	# Check rows
	for r in range(GRID_SIZE):
		if not r in completed_rows:
			var is_full = true
			var nums: Array = []
			for c in range(GRID_SIZE):
				var v = board_values[r * GRID_SIZE + c]
				if v == 0 or v in nums:
					is_full = false
					break
				nums.append(v)
			if is_full:
				completed_rows.append(r)
				_spawn_line_completion_vfx(r, true)

	# Check columns
	for c in range(GRID_SIZE):
		if not c in completed_cols:
			var is_full = true
			var nums: Array = []
			for r in range(GRID_SIZE):
				var v = board_values[r * GRID_SIZE + c]
				if v == 0 or v in nums:
					is_full = false
					break
				nums.append(v)
			if is_full:
				completed_cols.append(c)
				_spawn_line_completion_vfx(c, false)

	# Check 3x3 boxes
	for b in range(9):
		if not b in completed_boxes:
			var b_r = b / 3
			var b_c = b % 3
			var is_full = true
			var nums: Array = []
			for r in range(b_r * 3, b_r * 3 + 3):
				for c in range(b_c * 3, b_c * 3 + 3):
					var v = board_values[r * GRID_SIZE + c]
					if v == 0 or v in nums:
						is_full = false
						break
					nums.append(v)
			if is_full:
				completed_boxes.append(b)
				_spawn_box_completion_vfx(b)

func _spawn_placement_vfx(pos: Vector3, is_erase: bool) -> void:
	var ring = MeshInstance3D.new()
	var ring_mesh = TorusMesh.new()
	ring_mesh.inner_radius = 0.015
	ring_mesh.outer_radius = 0.025
	ring.mesh = ring_mesh

	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.40, 0.30, 0.9) if is_erase else Color(0.35, 0.88, 1.0, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	ring.position = pos + Vector3(0, 0.012, 0)
	vfx_root.add_child(ring)

	var tween = create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(2.4, 1.0, 2.4), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tween.chain().tween_callback(ring.queue_free)

func _spawn_line_completion_vfx(line_index: int, is_row: bool) -> void:
	AudioManager.play_sound("correct")
	var streak = MeshInstance3D.new()
	var streak_mesh = BoxMesh.new()
	if is_row:
		streak_mesh.size = Vector3(TOTAL_GRID_W, 0.012, CELL_W)
	else:
		streak_mesh.size = Vector3(CELL_W, 0.012, TOTAL_GRID_W)
	streak.mesh = streak_mesh

	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.88, 0.35, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material_override = mat

	var center_pos: Vector3
	if is_row:
		var p = _get_cell_pos(line_index, 4)
		center_pos = Vector3(0, BOARD_SURFACE_Y + 0.012, p.z)
	else:
		var p = _get_cell_pos(4, line_index)
		center_pos = Vector3(p.x, BOARD_SURFACE_Y + 0.012, GRID_CENTER_Z)

	streak.position = center_pos
	streak.scale = Vector3(0.1, 1.0, 0.1)
	vfx_root.add_child(streak)

	var tw = create_tween().set_parallel(true)
	tw.tween_property(streak, "scale", Vector3(1.05, 1.0, 1.05), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.50).set_delay(0.20)
	tw.chain().tween_callback(streak.queue_free)

func _spawn_box_completion_vfx(box_index: int) -> void:
	AudioManager.play_sound("correct")
	var b_r = box_index / 3
	var b_c = box_index % 3
	var center_cell = _get_cell_pos(b_r * 3 + 1, b_c * 3 + 1)

	var box_sweep = MeshInstance3D.new()
	var box_mesh = BoxMesh.new()
	box_mesh.size = Vector3(BLOCK_W, 0.012, BLOCK_W)
	box_sweep.mesh = box_mesh

	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.40, 1.0, 0.65, 0.80)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box_sweep.material_override = mat
	box_sweep.position = Vector3(center_cell.x, BOARD_SURFACE_Y + 0.012, center_cell.z)
	box_sweep.scale = Vector3(0.2, 1.0, 0.2)
	vfx_root.add_child(box_sweep)

	var tw = create_tween().set_parallel(true)
	tw.tween_property(box_sweep, "scale", Vector3(1.08, 1.0, 1.08), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.50).set_delay(0.20)
	tw.chain().tween_callback(box_sweep.queue_free)

# ==============================================================================
# Input & Raycasting
# ==============================================================================

func _get_hud() -> Control:
	var hud = get_tree().root.find_child("BaseGameHUD", true, false)
	if hud and is_instance_valid(hud):
		return hud
	return null

func _is_gui_blocking_at(screen_pos: Vector2) -> bool:
	var hud = _get_hud()
	if not hud or not hud.visible:
		return false
	# Modal overlays
	for modal_name in ["StartGameOverlay", "DisconnectPauseDialog", "SurrenderDialog", "RoundFinishBanner", "ReactionPicker", "GameResultDialog", "UserProfileDialog", "GameMenuDrawer", "CameraPopoverBackdrop"]:
		var node = hud.get_node_or_null(modal_name)
		if node and node is Control and node.visible:
			return true
	# Bars (sub-header rail buttons, camera popover & top header)
	for bar_name in ["SubHeaderRail/BtnCameraMenu", "SubHeaderRail/RightGroup", "CameraPopover", "TopHeaderSlot"]:
		var bar = hud.get_node_or_null(bar_name)
		if bar and bar is Control and bar.visible and bar.get_global_rect().has_point(screen_pos):
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if is_board_locked:
		return

	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch):
		var pos = event.position
		if _is_gui_blocking_at(pos):
			return

		if event.pressed:
			_raycast_down_pos = pos
			_raycast_down_time = Time.get_ticks_msec() / 1000.0
			_raycast_is_down = true
		else:
			if _raycast_is_down:
				_raycast_is_down = false
				var dist = _raycast_down_pos.distance_to(pos)
				var dur = (Time.get_ticks_msec() / 1000.0) - _raycast_down_time
				if dist < DRAG_CLICK_THRESHOLD and dur < 0.60:
					_handle_tap_at(pos)

func _project_screen_to_board_plane(screen_pos: Vector2) -> Variant:
	var cam = get_viewport().get_camera_3d()
	if not cam: return null
	var ray_origin = cam.project_ray_origin(screen_pos)
	var ray_normal = cam.project_ray_normal(screen_pos)
	var plane_y = global_position.y + BOARD_SURFACE_Y
	var plane = Plane(Vector3.UP, plane_y)
	var hit = plane.intersects_ray(ray_origin, ray_normal)
	if hit == null: return null
	return to_local(hit)

func _handle_tap_at(screen_pos: Vector2) -> void:
	var hit = _project_screen_to_board_plane(screen_pos)
	if hit == null: return
	var hit_pos: Vector3 = hit

	# 1. Check Console Buttons Hit
	# Check Digit Pad Buttons (1..9)
	for d in range(1, 10):
		var btn = pad_btn_roots[d]
		if btn and is_instance_valid(btn):
			var b_pos = btn.position
			var half_w = PAD_BTN_W * 0.58
			var half_d = PAD_BTN_D * 0.58
			if abs(hit_pos.x - b_pos.x) <= half_w and abs(hit_pos.z - b_pos.z) <= half_d:
				_on_pad_button_tapped(d)
				return

	# Check Centered Submit Solve Button
	if btn_solve_root and is_instance_valid(btn_solve_root):
		var s_pos = btn_solve_root.position
		if abs(hit_pos.x - s_pos.x) <= 0.29 and abs(hit_pos.z - s_pos.z) <= 0.038:
			_on_solve_button_tapped()
			return

	# 2. Check 9x9 Board Cells Hit
	var best_idx = -1
	var min_dist = 999.0
	for i in range(TOTAL_CELLS):
		var c_pos = cell_centers[i]
		var d = Vector2(hit_pos.x - c_pos.x, hit_pos.z - c_pos.z).length()
		if d <= (CELL_W * 0.58) and d < min_dist:
			min_dist = d
			best_idx = i

	if best_idx != -1:
		_on_cell_tapped(best_idx)

func _on_pad_button_tapped(digit: int) -> void:
	AudioManager.play_sound("tap_button")

	if selected_digit == digit:
		# UNSELECT: Animate button popping back UP to 0.0
		if is_instance_valid(pad_btn_pivots[digit]):
			var tw_up = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw_up.tween_property(pad_btn_pivots[digit], "position:y", 0.0, 0.16)
		selected_digit = -1
		selected_cell_idx = -1
		if is_instance_valid(lbl_status_hint):
			lbl_status_hint.text = "یک عدد را از پایین انتخاب کنید"
	else:
		# If a previous button was selected, pop it back UP
		if selected_digit in range(1, 10) and is_instance_valid(pad_btn_pivots[selected_digit]):
			var tw_prev = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw_prev.tween_property(pad_btn_pivots[selected_digit], "position:y", 0.0, 0.16)

		# SELECT NEW DIGIT: Depress keycap down
		selected_digit = digit
		if is_instance_valid(pad_btn_pivots[digit]):
			var tw = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			pad_btn_pivots[digit].position.y = -0.008
			tw.tween_property(pad_btn_pivots[digit], "position:y", -0.005, 0.16)

		if is_instance_valid(lbl_status_hint):
			lbl_status_hint.text = "عدد %s انتخاب شد • روی خانه مورد نظر بزنید" % _fa_num(digit)

		# If a non-base cell was already focused, apply this digit immediately
		if selected_cell_idx >= 0 and not is_base_number[selected_cell_idx]:
			_place_number_on_cell(selected_cell_idx, selected_digit)

	_update_numbers_count()
	_refresh_board_visuals()

func _on_cell_tapped(idx: int) -> void:
	# Tactile Plaque Plunge Animation
	if is_instance_valid(cell_pivots[idx]):
		var tw = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		cell_pivots[idx].position.y = -0.003
		var target_y = 0.006 if is_base_number[idx] else (0.007 if board_values[idx] > 0 else 0.002)
		tw.tween_property(cell_pivots[idx], "position:y", target_y, 0.20)

	var is_base = is_base_number[idx]
	if is_base:
		AudioManager.play_sound("tap")
		selected_cell_idx = idx
		var val = board_values[idx]
		if is_instance_valid(lbl_status_hint):
			lbl_status_hint.text = "خانه پیش‌فرض (%s) • غیرقابل تغییر" % _fa_num(val)
		_refresh_board_visuals()
		return

	selected_cell_idx = idx

	# If a digit (1..9) is active:
	if selected_digit in range(1, 10):
		# If cell already has this exact digit, toggle/erase it!
		if board_values[idx] == selected_digit:
			_erase_cell(idx)
		else:
			_place_number_on_cell(idx, selected_digit)
	elif selected_digit == 0:
		if board_values[idx] > 0 and not is_base:
			_erase_cell(idx)
	else:
		# No digit selected in pad:
		# Tapping an already filled player cell removes it directly!
		if board_values[idx] > 0 and not is_base:
			_erase_cell(idx)
		else:
			AudioManager.play_sound("tap")
			if is_instance_valid(lbl_status_hint):
				lbl_status_hint.text = "خانه انتخاب شد • یک عدد را از پایین بزنید"

	_update_numbers_count()
	_refresh_board_visuals()

func _place_number_on_cell(idx: int, num: int) -> void:
	AudioManager.play_sound("add_peace")
	board_values[idx] = num
	_spawn_placement_vfx(cell_centers[idx], false)

	# Label pop bounce
	if is_instance_valid(cell_labels[idx]):
		var tw = create_tween()
		cell_labels[idx].scale = Vector3(1.35, 1.35, 1.35)
		tw.tween_property(cell_labels[idx], "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Send command to server (Network parity with Flutter & backend)
	_send_sudoku_command(Commands.Select_Peace, {
		"piece_id": idx,
		"number": num
	})

	_update_numbers_count()
	_refresh_board_visuals()
	_check_completions()

func _erase_cell(idx: int) -> void:
	if board_values[idx] == 0: return
	AudioManager.play_sound("remove_peace")
	board_values[idx] = 0
	_spawn_placement_vfx(cell_centers[idx], true)

	_send_sudoku_command(Commands.Remove_Peace, {
		"piece_id": idx
	})

	_update_numbers_count()
	_refresh_board_visuals()

func _on_solve_button_tapped() -> void:
	if not GameManager.is_game_active or _is_start_dialog_open():
		return
	AudioManager.play_sound("tap_button")
	
	if is_instance_valid(btn_solve_pivot):
		var tw = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		btn_solve_pivot.position.y = -0.006
		tw.tween_property(btn_solve_pivot, "position:y", 0.0, 0.18)

	# Check if all 81 are filled
	var empty_count = 0
	for v in board_values:
		if v == 0: empty_count += 1

	if empty_count > 0:
		AudioManager.play_sound("tap_wrong")
		if is_instance_valid(lbl_status_hint):
			lbl_status_hint.text = "⚠️ لطفاً ابتدا تمام خانه‌ها را پر کنید (%s خانه خالیست)" % _fa_num(empty_count)
		return

	# If local conflicts exist, notify user gently
	if conflicting_indices.size() > 0:
		AudioManager.play_sound("tap_wrong")
		ActionVFXManager.shake_camera(0.03, 0.25)
		if is_instance_valid(lbl_status_hint):
			lbl_status_hint.text = "⚠️ در جدول تناقض وجود دارد! خانه‌های قرمز را بررسی کنید"
		return

	# Dispatch Solve command to server
	if is_instance_valid(lbl_status_hint):
		lbl_status_hint.text = "در حال بررسی و ثبت حل جدول..."
	_send_sudoku_command(Commands.Solve, {})

func _send_sudoku_command(cmd_id: String, params: Dictionary) -> void:
	var payload = {
		"id": cmd_id,
		"data": params
	}
	for k in params.keys():
		payload[k] = params[k]
	NetworkManager.socket.emit_event("/game", "user_command", payload)

# ==============================================================================
# BaseGameBoard Network Hooks & Lifecycle
# ==============================================================================

func setup_board(game_data: Dictionary) -> void:
	if game_data.has("board") and typeof(game_data["board"]) == TYPE_ARRAY:
		sync_board_state(game_data["board"])

func on_start_game() -> void:
	is_board_locked = false
	is_my_turn = true
	_update_numbers_count()

func on_start_game_data(payload: Dictionary) -> void:
	if payload.has("board") and typeof(payload["board"]) == TYPE_ARRAY:
		sync_board_state(payload["board"])

func on_wrong_solve() -> void:
	AudioManager.play_sound("tap_wrong")
	ActionVFXManager.shake_camera(0.045, 0.35)
	if is_instance_valid(lbl_status_hint):
		lbl_status_hint.text = "❌ حل نادرست است! ردیف‌ها و ستون‌ها را دوباره بررسی کنید"
	_refresh_board_visuals()

func sync_board_state(board_data: Variant) -> void:
	if typeof(board_data) != TYPE_ARRAY:
		return
	var board_array: Array = board_data as Array
	if board_array.size() < TOTAL_CELLS:
		return
	for i in range(min(TOTAL_CELLS, board_array.size())):
		var item = board_array[i]
		if typeof(item) == TYPE_DICTIONARY:
			var num = int(item.get("number", 0))
			var is_base = bool(item.get("is_base_number", false))
			board_values[i] = num
			is_base_number[i] = is_base
		elif typeof(item) in [TYPE_INT, TYPE_FLOAT]:
			board_values[i] = int(item)
			is_base_number[i] = (int(item) > 0)
	_update_numbers_count()
	_refresh_board_visuals()
	_check_completions()

func on_reconnect_data(payload: Dictionary) -> void:
	var g_data = payload.get("game_data", {})
	if typeof(g_data) == TYPE_DICTIONARY and g_data.has("board"):
		sync_board_state(g_data["board"])
	is_board_locked = false
	is_my_turn = true

func on_piece_selected(user_id: int, target_peace: int, extra: Dictionary = {}) -> void:
	var num = int(extra.get("number", 0))
	if target_peace >= 0 and target_peace < TOTAL_CELLS:
		if not is_base_number[target_peace]:
			board_values[target_peace] = num
			_update_numbers_count()
			_refresh_board_visuals()
			_check_completions()

func on_piece_removed(data: Dictionary) -> void:
	var p_id = int(data.get("piece_id", data.get("index", -1)))
	if p_id >= 0 and p_id < TOTAL_CELLS:
		if not is_base_number[p_id]:
			board_values[p_id] = 0
			_update_numbers_count()
			_refresh_board_visuals()

func on_game_finished(data: Dictionary) -> void:
	is_board_locked = true
	var winner = int(data.get("winner", data.get("Winner", 0)))
	if winner == GameManager.my_player_index:
		ActionVFXManager.spawn_victory_celebration(vfx_root, Vector3(0, 0.1, GRID_CENTER_Z), winner)
		if is_instance_valid(lbl_status_hint):
			lbl_status_hint.text = "🏆 تبریک! شما برنده شدید و سودوکو را حل کردید!"
			lbl_status_hint.modulate = Color(0.40, 1.0, 0.50)

func _fa_num(n: int) -> String:
	var fa = ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
	var s = str(n)
	var res = ""
	for ch in s:
		if ch >= "0" and ch <= "9":
			res += fa[int(ch)]
		else:
			res += ch
	return res
