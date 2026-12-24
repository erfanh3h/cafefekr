class_name RPC3D
extends "res://scripts/games/base_game_board.gd"

# Deluxe Royal 3D Rock-Paper-Scissors (سنگ کاغذ قیچی) Arena Board
# 100% logic & payload parity with:
# - kafehfekrbackend/Controllers/GameSession/rpc_game_session.py
# - kafehfekrbackend/Entities/Games/RPC/__init__.py
# - kafehfekr/lib/Feature/RPC/Controllers/rpc_controller.dart
#
# Rules & Mechanics:
# - Match: Best of 3 Rounds (RPC_Round_Count = 3, first to 2 round wins).
# - Each Round: Up to 5 Turn-Rounds (RPC_Turn_Round_Count = 5, first to 3 turn-round wins).
# - Turn-Round Time: 7.0 seconds simultaneous choice.
# - Selections: "rock" (سنگ), "paper" (کاغذ), "cutter" (قیچی).

const DRAG_THRESHOLD: float = 14.0
const _FONT_FA = preload("res://assets/fonts/hekayat.ttf")

enum RPCType {
	ROCK,
	PAPER,
	CUTTER
}

# State Variables
var current_round_num: int = 1
var current_turn_round_num: int = 1
var p1_turn_round_score: int = 0
var p2_turn_round_score: int = 0
var p1_match_score: int = 0
var p2_match_score: int = 0
var my_selected_choice: String = ""
var is_choice_confirmed: bool = false

# Interactive Pedestals & Visual Nodes
var pedestals: Dictionary = {}         # "rock", "paper", "cutter" -> Node3D
var pedestal_areas: Dictionary = {}    # "rock", "paper", "cutter" -> Area3D
var pedestal_objects: Dictionary = {}  # "rock", "paper", "cutter" -> Node3D
var selection_halos: Dictionary = {}         # "rock", "paper", "cutter" -> MeshInstance3D
var selection_aura_rings: Dictionary = {}    # "rock", "paper", "cutter" -> MeshInstance3D
var hover_rings: Dictionary = {}             # "rock", "paper", "cutter" -> MeshInstance3D

# Arena & Combatant Nodes
var arena_center: Node3D = null
var clash_container: Node3D = null
var p1_clash_node: Node3D = null
var p2_clash_node: Node3D = null

# Turn-Round Score Sockets (5 pips per player)
var p1_sockets: Array[MeshInstance3D] = []
var p1_gems: Array[MeshInstance3D] = []
var p2_sockets: Array[MeshInstance3D] = []
var p2_gems: Array[MeshInstance3D] = []
var lbl_turn_round_status: Label3D = null

# Input & Hover Tracking
var hovered_choice: String = ""
var _press_screen_pos: Vector2 = Vector2.ZERO
var _is_pointer_down: bool = false
var _last_click_time: float = 0.0
var _press_down_time: float = 0.0
var _anim_time: float = 0.0
var _active_tweens: Array[Tween] = []

# Procedural Materials
var mat_felt_base: StandardMaterial3D
var mat_mahogany_dark: StandardMaterial3D
var mat_walnut_frame: StandardMaterial3D
var mat_gold_trim: StandardMaterial3D
var mat_platinum_trim: StandardMaterial3D
var mat_arena_velvet: StandardMaterial3D
var mat_pedestal_velvet: StandardMaterial3D
var mat_pedestal_hover: StandardMaterial3D
var mat_selected_halo: StandardMaterial3D
var mat_ruby_gem: StandardMaterial3D
var mat_ruby_lit: StandardMaterial3D
var mat_sapphire_gem: StandardMaterial3D
var mat_sapphire_lit: StandardMaterial3D
var mat_socket_unlit: StandardMaterial3D

# Physical Object Materials
var mat_rock_obsidian: StandardMaterial3D
var mat_rock_crystal_p1: StandardMaterial3D
var mat_rock_crystal_p2: StandardMaterial3D
var mat_paper_parchment: StandardMaterial3D
var mat_paper_gold_leaf: StandardMaterial3D
var mat_paper_seal_p1: StandardMaterial3D
var mat_paper_seal_p2: StandardMaterial3D
var mat_scissors_damascus: StandardMaterial3D
var mat_scissors_edge: StandardMaterial3D
var mat_scissors_handle_p1: StandardMaterial3D
var mat_scissors_handle_p2: StandardMaterial3D
var mat_paper_ink: StandardMaterial3D
var mat_selected_halo_p1: StandardMaterial3D
var mat_selected_halo_p2: StandardMaterial3D
var mat_digest_rune: StandardMaterial3D
var mat_slash_beam: StandardMaterial3D

# 2D Action Dock Controls
var _action_dock_layer: CanvasLayer
var _action_dock_panel: Panel
var _action_choice_buttons: Dictionary = {}
var _last_start_dialog_open: bool = true
var _last_game_active: bool = false
var _sb_choice_normal: StyleBoxFlat
var _sb_choice_selected: StyleBoxFlat
var _cached_rpc_meshes: Dictionary = {}

func _ready() -> void:
	game_type = GameTypes.RPC
	_setup_materials()
	_build_board_architecture()
	_build_center_arena()
	_build_selection_pedestals()
	_build_score_trackers()
	_build_action_dock()
	super._ready()

func _process(delta: float) -> void:
	if not visible or not is_inside_tree():
		return

	_anim_time += delta * 3.5

	var current_start_open = _is_start_dialog_open()
	if _last_start_dialog_open != current_start_open or _last_game_active != GameManager.is_game_active:
		_last_start_dialog_open = current_start_open
		_last_game_active = GameManager.is_game_active
		_refresh_choice_buttons()

	# Gentle idle floating bob and rotation on pedestal objects
	if not pedestal_objects.is_empty():
		for k in pedestal_objects:
			var obj = pedestal_objects[k]
			if is_instance_valid(obj):
				var is_selected: bool = (k == my_selected_choice)
				if is_selected:
					obj.position.y = 0.082 + sin(_anim_time * 2.2) * 0.008
					obj.rotation_degrees.y += delta * 35.0
				else:
					obj.position.y = 0.050 + sin(_anim_time * 1.5 + (0.0 if k == "rock" else (1.8 if k == "paper" else 3.6))) * 0.003
					obj.rotation_degrees.y = 0.0

	# Pulsing and rotating selection halos and light pillars
	if not selection_halos.is_empty():
		var s: float = 1.0 + sin(_anim_time * 2.0) * 0.06
		var s_vec := Vector3(s, 1.0, s)
		for k in selection_halos:
			var halo = selection_halos[k]
			if is_instance_valid(halo) and halo.visible:
				halo.scale = s_vec
				halo.rotation_degrees.y += delta * 45.0

	if not selection_aura_rings.is_empty():
		var s_a: float = 1.0 + sin(_anim_time * 2.0 + 1.2) * 0.08
		var sa_vec := Vector3(s_a, 1.0, s_a)
		for k in selection_aura_rings:
			var aura = selection_aura_rings[k]
			if is_instance_valid(aura) and aura.visible:
				aura.scale = sa_vec
				aura.rotation_degrees.y -= delta * 30.0


# --- Materials Setup ---

func _setup_materials() -> void:
	var wood_tex := BaseGameBoard.get_shared_wood_texture()
	var felt_tex := BaseGameBoard.get_shared_felt_texture()

	mat_felt_base = StandardMaterial3D.new()
	mat_felt_base.albedo_color = Color(0.30, 0.48, 0.34) if felt_tex != null else Color(0.06, 0.16, 0.09)
	mat_felt_base.albedo_texture = felt_tex
	mat_felt_base.uv1_scale = Vector3(2.0, 2.0, 2.0)
	mat_felt_base.roughness = 0.94

	mat_mahogany_dark = StandardMaterial3D.new()
	mat_mahogany_dark.albedo_color = Color(0.46, 0.27, 0.16) if wood_tex != null else Color(0.15, 0.08, 0.05)
	mat_mahogany_dark.albedo_texture = wood_tex
	mat_mahogany_dark.uv1_scale = Vector3(2.0, 2.0, 2.0)
	mat_mahogany_dark.metallic = 0.04
	mat_mahogany_dark.roughness = 0.44
	mat_mahogany_dark.clearcoat_enabled = false

	mat_walnut_frame = StandardMaterial3D.new()
	mat_walnut_frame.albedo_color = Color(0.54, 0.34, 0.20) if wood_tex != null else Color(0.24, 0.14, 0.08)
	mat_walnut_frame.albedo_texture = wood_tex
	mat_walnut_frame.uv1_scale = Vector3(2.0, 2.0, 2.0)
	mat_walnut_frame.metallic = 0.04
	mat_walnut_frame.roughness = 0.40
	mat_walnut_frame.clearcoat_enabled = false

	mat_gold_trim = StandardMaterial3D.new()
	mat_gold_trim.albedo_color = Color(0.96, 0.80, 0.28)
	mat_gold_trim.metallic = 0.94
	mat_gold_trim.roughness = 0.18
	mat_gold_trim.clearcoat_enabled = false
	mat_gold_trim.clearcoat = 0.88
	mat_gold_trim.emission_enabled = true
	mat_gold_trim.emission = Color(0.32, 0.24, 0.06)

	mat_platinum_trim = StandardMaterial3D.new()
	mat_platinum_trim.albedo_color = Color(0.92, 0.95, 1.0)
	mat_platinum_trim.metallic = 0.95
	mat_platinum_trim.roughness = 0.14
	mat_platinum_trim.clearcoat_enabled = false
	mat_platinum_trim.clearcoat = 0.90

	mat_arena_velvet = StandardMaterial3D.new()
	mat_arena_velvet.albedo_color = Color(0.07, 0.09, 0.14)
	mat_arena_velvet.roughness = 0.80

	mat_pedestal_velvet = StandardMaterial3D.new()
	mat_pedestal_velvet.albedo_color = Color(0.12, 0.14, 0.20)
	mat_pedestal_velvet.roughness = 0.70

	mat_pedestal_hover = StandardMaterial3D.new()
	mat_pedestal_hover.albedo_color = Color(1.0, 0.90, 0.45)
	mat_pedestal_hover.metallic = 0.85
	mat_pedestal_hover.roughness = 0.16
	mat_pedestal_hover.emission_enabled = true
	mat_pedestal_hover.emission = Color(0.96, 0.78, 0.22)
	mat_pedestal_hover.emission_energy_multiplier = 0.85

	mat_selected_halo = StandardMaterial3D.new()
	mat_selected_halo.albedo_color = Color(1.0, 0.92, 0.35)
	mat_selected_halo.metallic = 0.90
	mat_selected_halo.roughness = 0.12
	mat_selected_halo.emission_enabled = true
	mat_selected_halo.emission = Color(1.0, 0.84, 0.20)
	mat_selected_halo.emission_energy_multiplier = 1.6

	# Score Gem Materials
	mat_socket_unlit = StandardMaterial3D.new()
	mat_socket_unlit.albedo_color = Color(0.18, 0.18, 0.20)
	mat_socket_unlit.metallic = 0.40
	mat_socket_unlit.roughness = 0.60

	mat_ruby_gem = StandardMaterial3D.new()
	mat_ruby_gem.albedo_color = Color(0.65, 0.08, 0.12)
	mat_ruby_gem.metallic = 0.10
	mat_ruby_gem.roughness = 0.20

	mat_ruby_lit = StandardMaterial3D.new()
	mat_ruby_lit.albedo_color = Color(1.0, 0.20, 0.25)
	mat_ruby_lit.metallic = 0.25
	mat_ruby_lit.roughness = 0.10
	mat_ruby_lit.emission_enabled = true
	mat_ruby_lit.emission = Color(1.0, 0.15, 0.22)
	mat_ruby_lit.emission_energy_multiplier = 2.2

	mat_sapphire_gem = StandardMaterial3D.new()
	mat_sapphire_gem.albedo_color = Color(0.08, 0.22, 0.65)
	mat_sapphire_gem.metallic = 0.10
	mat_sapphire_gem.roughness = 0.20

	mat_sapphire_lit = StandardMaterial3D.new()
	mat_sapphire_lit.albedo_color = Color(0.20, 0.55, 1.0)
	mat_sapphire_lit.metallic = 0.25
	mat_sapphire_lit.roughness = 0.10
	mat_sapphire_lit.emission_enabled = true
	mat_sapphire_lit.emission = Color(0.18, 0.50, 1.0)
	mat_sapphire_lit.emission_energy_multiplier = 2.2

	# Physical 3D Object Materials
	# Rock: Polished Slate & Granite Mineral with crisp rim lighting
	mat_rock_obsidian = StandardMaterial3D.new()
	mat_rock_obsidian.albedo_color = Color(0.68, 0.67, 0.65)
	mat_rock_obsidian.metallic = 0.28
	mat_rock_obsidian.roughness = 0.38
	mat_rock_obsidian.rim_enabled = true
	mat_rock_obsidian.rim = 0.85
	mat_rock_obsidian.rim_tint = 0.50

	mat_rock_crystal_p1 = StandardMaterial3D.new()
	mat_rock_crystal_p1.albedo_color = Color(1.0, 0.20, 0.25)
	mat_rock_crystal_p1.metallic = 0.30
	mat_rock_crystal_p1.roughness = 0.15
	mat_rock_crystal_p1.emission_enabled = true
	mat_rock_crystal_p1.emission = Color(1.0, 0.18, 0.22)
	mat_rock_crystal_p1.emission_energy_multiplier = 2.4

	mat_rock_crystal_p2 = StandardMaterial3D.new()
	mat_rock_crystal_p2.albedo_color = Color(0.20, 0.60, 1.0)
	mat_rock_crystal_p2.metallic = 0.30
	mat_rock_crystal_p2.roughness = 0.15
	mat_rock_crystal_p2.emission_enabled = true
	mat_rock_crystal_p2.emission = Color(0.18, 0.55, 1.0)
	mat_rock_crystal_p2.emission_energy_multiplier = 2.4

	# Paper: Antique Illuminated Parchment
	mat_paper_parchment = StandardMaterial3D.new()
	mat_paper_parchment.albedo_color = Color(0.95, 0.90, 0.78)
	mat_paper_parchment.roughness = 0.55

	mat_paper_gold_leaf = StandardMaterial3D.new()
	mat_paper_gold_leaf.albedo_color = Color(0.96, 0.82, 0.32)
	mat_paper_gold_leaf.metallic = 0.90
	mat_paper_gold_leaf.roughness = 0.20
	mat_paper_gold_leaf.emission_enabled = true
	mat_paper_gold_leaf.emission = Color(0.35, 0.28, 0.08)

	mat_paper_seal_p1 = StandardMaterial3D.new()
	mat_paper_seal_p1.albedo_color = Color(0.72, 0.10, 0.14)
	mat_paper_seal_p1.roughness = 0.30

	mat_paper_seal_p2 = StandardMaterial3D.new()
	mat_paper_seal_p2.albedo_color = Color(0.10, 0.30, 0.72)
	mat_paper_seal_p2.roughness = 0.30

	# Scissors: Damascus Steel & Royal Filigree Handles
	mat_scissors_damascus = StandardMaterial3D.new()
	mat_scissors_damascus.albedo_color = Color(0.90, 0.92, 0.96)
	mat_scissors_damascus.metallic = 0.96
	mat_scissors_damascus.roughness = 0.12
	mat_scissors_damascus.clearcoat_enabled = false
	mat_scissors_damascus.clearcoat = 0.95

	mat_scissors_handle_p1 = StandardMaterial3D.new()
	mat_scissors_handle_p1.albedo_color = Color(0.85, 0.65, 0.22)
	mat_scissors_handle_p1.metallic = 0.88
	mat_scissors_handle_p1.roughness = 0.22

	mat_scissors_handle_p2 = StandardMaterial3D.new()
	mat_scissors_handle_p2.albedo_color = Color(0.75, 0.82, 0.95)
	mat_scissors_handle_p2.metallic = 0.92
	mat_scissors_handle_p2.roughness = 0.18

	# Scissors Razor Edge (Chrome Mirror)
	mat_scissors_edge = StandardMaterial3D.new()
	mat_scissors_edge.albedo_color = Color(0.98, 0.99, 1.0)
	mat_scissors_edge.metallic = 0.99
	mat_scissors_edge.roughness = 0.04
	mat_scissors_edge.clearcoat_enabled = false
	mat_scissors_edge.clearcoat = 1.0

	# Persian Gilded Ink for Calligraphy Lines
	mat_paper_ink = StandardMaterial3D.new()
	mat_paper_ink.albedo_color = Color(0.28, 0.18, 0.08)
	mat_paper_ink.roughness = 0.85
	mat_paper_ink.metallic = 0.12

	# Color-Specific Selection Halos
	mat_selected_halo_p1 = StandardMaterial3D.new()
	mat_selected_halo_p1.albedo_color = Color(1.0, 0.22, 0.28)
	mat_selected_halo_p1.metallic = 0.85
	mat_selected_halo_p1.roughness = 0.15
	mat_selected_halo_p1.emission_enabled = true
	mat_selected_halo_p1.emission = Color(1.0, 0.18, 0.24)
	mat_selected_halo_p1.emission_energy_multiplier = 2.4

	mat_selected_halo_p2 = StandardMaterial3D.new()
	mat_selected_halo_p2.albedo_color = Color(0.20, 0.60, 1.0)
	mat_selected_halo_p2.metallic = 0.85
	mat_selected_halo_p2.roughness = 0.15
	mat_selected_halo_p2.emission_enabled = true
	mat_selected_halo_p2.emission = Color(0.18, 0.55, 1.0)
	mat_selected_halo_p2.emission_energy_multiplier = 2.4


	# Mystic Digestion Talisman Rune Material
	mat_digest_rune = StandardMaterial3D.new()
	mat_digest_rune.albedo_color = Color(0.35, 1.0, 0.55)
	mat_digest_rune.metallic = 0.50
	mat_digest_rune.roughness = 0.20
	mat_digest_rune.emission_enabled = true
	mat_digest_rune.emission = Color(0.30, 1.0, 0.50)
	mat_digest_rune.emission_energy_multiplier = 3.0

	# Slash Beam VFX Material
	mat_slash_beam = StandardMaterial3D.new()
	mat_slash_beam.albedo_color = Color(1.0, 0.95, 0.45)
	mat_slash_beam.metallic = 0.90
	mat_slash_beam.roughness = 0.10
	mat_slash_beam.emission_enabled = true
	mat_slash_beam.emission = Color(1.0, 0.88, 0.25)
	mat_slash_beam.emission_energy_multiplier = 2.5

# --- 3D Architecture & Dueling Arena ---

func _build_board_architecture() -> void:
	var arch = Node3D.new()
	arch.name = "BoardArchitecture"
	add_child(arch)

	# Felt Base Pad (Compacted to remove empty bottom space)
	var felt = MeshInstance3D.new()
	var felt_box = BoxMesh.new()
	felt_box.size = Vector3(1.38, 0.010, 0.86)
	felt.mesh = felt_box
	felt.material_override = mat_felt_base
	felt.position = Vector3(0, -0.024, -0.14)
	arch.add_child(felt)

func _build_center_arena() -> void:
	arena_center = Node3D.new()
	arena_center.name = "DuelingArenaCenter"
	arena_center.position = Vector3(0, 0.040, -0.14)
	add_child(arena_center)

	# Decorative circle and line rays removed per user request for clean, modern dueling field
	clash_container = Node3D.new()
	clash_container.name = "ClashContainer"
	arena_center.add_child(clash_container)

# --- 3D Selection Pedestals & Interactive Objects ---

func _build_selection_pedestals() -> void:
	# Board simplified per request: 3D pedestals removed from bottom of board,
	# choices cleanly moved to bottom action dock.
	pedestals.clear()
	pedestal_areas.clear()
	pedestal_objects.clear()
	selection_halos.clear()
	selection_aura_rings.clear()
	hover_rings.clear()

func _build_action_dock() -> void:
	_action_dock_layer = CanvasLayer.new()
	_action_dock_layer.name = "RPCActionLayer"
	_action_dock_layer.layer = 10
	add_child(_action_dock_layer)

	var dock_root = Control.new()
	dock_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	dock_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_dock_layer.add_child(dock_root)

	var bottom_pad: float = float(HudTheme.get_safe_insets(get_viewport()).get("bottom", 14))
	_action_dock_panel = Panel.new()
	_action_dock_panel.name = "RPCActionPanel"
	_action_dock_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_action_dock_panel.offset_left = 12.0
	_action_dock_panel.offset_right = -12.0
	_action_dock_panel.offset_bottom = -bottom_pad
	_action_dock_panel.offset_top = -bottom_pad - 74.0
	_action_dock_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_dock_panel.visible = false
	_action_dock_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	dock_root.add_child(_action_dock_panel)

	var hbox = HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 14)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action_dock_panel.add_child(hbox)

	var choices = [
		{"type": "rock", "label": "🪨 سنگ"},
		{"type": "paper", "label": "📜 کاغذ"},
		{"type": "cutter", "label": "✂️ قیچی"}
	]

	for item in choices:
		var c_type: String = item["type"]
		var c_label: String = item["label"]
		var btn = Button.new()
		btn.name = "BtnChoice_" + c_type
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.custom_minimum_size = Vector2(148.0, 62.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.text = c_label
		btn.clip_text = false
		btn.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		btn.add_theme_font_override("font", _FONT_FA)
		ResponsiveUI.apply_scaled_font(btn, 30, 23, 36)
		btn.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
		btn.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.95))
		btn.add_theme_constant_override("outline_size", 3)

		var normal_sb = StyleBoxFlat.new()
		normal_sb.bg_color = Color(0.14, 0.10, 0.08, 0.95)
		normal_sb.border_color = Color(0.84, 0.68, 0.35, 0.75)
		normal_sb.set_border_width_all(3)
		normal_sb.set_corner_radius_all(14)
		normal_sb.shadow_color = Color(0, 0, 0, 0.45)
		normal_sb.shadow_size = 0 if ResponsiveUI.is_mobile() else 4
		normal_sb.content_margin_left = 20
		normal_sb.content_margin_right = 20
		normal_sb.content_margin_top = 8
		normal_sb.content_margin_bottom = 8
		btn.add_theme_stylebox_override("normal", normal_sb)

		var hover_sb = normal_sb.duplicate() as StyleBoxFlat
		hover_sb.bg_color = Color(0.22, 0.16, 0.12, 0.98)
		hover_sb.border_color = Color(1.0, 0.88, 0.45, 0.98)
		btn.add_theme_stylebox_override("hover", hover_sb)

		var pressed_sb = normal_sb.duplicate() as StyleBoxFlat
		pressed_sb.bg_color = Color(0.35, 0.25, 0.10, 0.98)
		btn.add_theme_stylebox_override("pressed", pressed_sb)

		var dis_sb = StyleBoxFlat.new()
		dis_sb.bg_color = Color(0.14, 0.13, 0.16, 0.78)
		dis_sb.border_color = Color(0.36, 0.34, 0.38, 0.50)
		dis_sb.set_border_width_all(1)
		dis_sb.set_corner_radius_all(14)
		dis_sb.content_margin_left = 20
		dis_sb.content_margin_right = 20
		dis_sb.content_margin_top = 8
		dis_sb.content_margin_bottom = 8
		btn.add_theme_stylebox_override("disabled", dis_sb)

		var sel_type: String = c_type
		btn.pressed.connect(func() -> void:
			_select_choice(sel_type)
		)
		hbox.add_child(btn)
		_action_choice_buttons[c_type] = btn

func _is_start_dialog_open() -> bool:
	if not GameManager.is_game_active:
		return true
	var hud = get_base_game_hud()
	if is_instance_valid(hud):
		if "is_start_overlay_dismissed" in hud and not hud.is_start_overlay_dismissed:
			return true
		var so = hud.get_node_or_null("StartGameOverlay") as Control
		if is_instance_valid(so) and so.visible:
			return true
	return false

func _refresh_choice_buttons() -> void:
	var is_locked: bool = not GameManager.is_game_active or is_board_locked or _is_start_dialog_open() or is_choice_confirmed
	if is_instance_valid(_action_dock_panel):
		_action_dock_panel.visible = not is_locked
	if _sb_choice_selected == null:
		_sb_choice_selected = StyleBoxFlat.new()
		_sb_choice_selected.bg_color = Color(0.12, 0.44, 0.24, 0.98)
		_sb_choice_selected.border_color = Color(1.0, 0.90, 0.38, 1.0)
		_sb_choice_selected.set_border_width_all(3)
		_sb_choice_selected.set_corner_radius_all(14)
		_sb_choice_selected.shadow_color = Color(1.0, 0.85, 0.30, 0.50)
		_sb_choice_selected.shadow_size = 0 if ResponsiveUI.is_mobile() else 6
		_sb_choice_selected.content_margin_left = 20
		_sb_choice_selected.content_margin_right = 20
		_sb_choice_selected.content_margin_top = 8
		_sb_choice_selected.content_margin_bottom = 8
	if _sb_choice_normal == null:
		_sb_choice_normal = StyleBoxFlat.new()
		_sb_choice_normal.bg_color = Color(0.14, 0.10, 0.08, 0.95)
		_sb_choice_normal.border_color = Color(0.84, 0.68, 0.35, 0.75)
		_sb_choice_normal.set_border_width_all(3)
		_sb_choice_normal.set_corner_radius_all(14)
		_sb_choice_normal.shadow_color = Color(0, 0, 0, 0.45)
		_sb_choice_normal.shadow_size = 0 if ResponsiveUI.is_mobile() else 4
		_sb_choice_normal.content_margin_left = 20
		_sb_choice_normal.content_margin_right = 20
		_sb_choice_normal.content_margin_top = 8
		_sb_choice_normal.content_margin_bottom = 8
	for c_type in _action_choice_buttons:
		var btn: Button = _action_choice_buttons[c_type]
		if not is_instance_valid(btn):
			continue
		btn.disabled = is_locked
		var is_sel: bool = (c_type == my_selected_choice)
		btn.add_theme_stylebox_override("normal", _sb_choice_selected if is_sel else _sb_choice_normal)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		if is_instance_valid(_action_dock_panel):
			var bottom_pad: float = float(HudTheme.get_safe_insets(get_viewport()).get("bottom", 14))
			_action_dock_panel.offset_bottom = -bottom_pad
			_action_dock_panel.offset_top = -bottom_pad - 74.0

# --- Score Trackers & Status Labels ---

func _build_score_trackers() -> void:
	p1_sockets.clear()
	p1_gems.clear()
	p2_sockets.clear()
	p2_gems.clear()

	var tracker_group = Node3D.new()
	tracker_group.name = "ScoreTrackersGroup"
	tracker_group.position = Vector3(0, 0.040, -0.42)
	add_child(tracker_group)

	var is_mob: bool = GameManager.is_mobile
	var shared_sc = CylinderMesh.new()
	shared_sc.top_radius = 0.025
	shared_sc.bottom_radius = 0.027
	shared_sc.height = 0.015
	shared_sc.radial_segments = 14 if is_mob else 24
	shared_sc.rings = 1

	var shared_gc = SphereMesh.new()
	shared_gc.radius = 0.017
	shared_gc.height = 0.020
	shared_gc.radial_segments = 12 if is_mob else 20
	shared_gc.rings = 6 if is_mob else 12

	# 1. Player 1 (Red) Turn-Round Sockets (3 pips on Left - first to 3 wins round)
	for i in range(3):
		var sx: float = -0.38 + float(i) * 0.075
		var sock = MeshInstance3D.new()
		sock.mesh = shared_sc
		sock.material_override = mat_gold_trim
		sock.position = Vector3(sx, 0.007, 0)
		tracker_group.add_child(sock)
		p1_sockets.append(sock)

		var gem = MeshInstance3D.new()
		gem.mesh = shared_gc
		gem.material_override = mat_socket_unlit
		gem.position = Vector3(sx, 0.017, 0)
		gem.set_meta("skip_bake", true)
		tracker_group.add_child(gem)
		p1_gems.append(gem)

	# 2. Player 2 (Blue) Turn-Round Sockets (3 pips on Right - first to 3 wins round)
	for i in range(3):
		var sx: float = 0.23 + float(i) * 0.075
		var sock = MeshInstance3D.new()
		sock.mesh = shared_sc
		sock.material_override = mat_platinum_trim
		sock.position = Vector3(sx, 0.007, 0)
		tracker_group.add_child(sock)
		p2_sockets.append(sock)

		var gem = MeshInstance3D.new()
		gem.mesh = shared_gc
		gem.material_override = mat_socket_unlit
		gem.position = Vector3(sx, 0.017, 0)
		gem.set_meta("skip_bake", true)
		tracker_group.add_child(gem)
		p2_gems.append(gem)

	BaseGameBoard.bake_and_replace_static_meshes(tracker_group, "BakedScoreSockets", true)

	# Center Turn-Round Progress Label ("دست ۱ از ۵")
	lbl_turn_round_status = Label3D.new()
	lbl_turn_round_status.text = "دست %s از ۵" % _fa_digits(1)
	lbl_turn_round_status.font = _FONT_FA
	lbl_turn_round_status.font_size = 46
	lbl_turn_round_status.pixel_size = 0.00095
	lbl_turn_round_status.modulate = Color(1.0, 0.88, 0.45)
	lbl_turn_round_status.outline_size = 4
	lbl_turn_round_status.outline_modulate = Color(0.10, 0.05, 0.02)
	lbl_turn_round_status.rotation_degrees = Vector3(-90, 0, 0)
	lbl_turn_round_status.position = Vector3(0, 0.020, 0)
	tracker_group.add_child(lbl_turn_round_status)

func _update_score_trackers() -> void:
	for i in range(3):
		if i < p1_gems.size() and is_instance_valid(p1_gems[i]):
			p1_gems[i].material_override = mat_ruby_lit if (i < p1_turn_round_score) else mat_socket_unlit
		if i < p2_gems.size() and is_instance_valid(p2_gems[i]):
			p2_gems[i].material_override = mat_sapphire_lit if (i < p2_turn_round_score) else mat_socket_unlit
	if is_instance_valid(lbl_turn_round_status):
		lbl_turn_round_status.text = "دست %s از ۵" % _fa_digits(clamp(current_turn_round_num, 1, 5))

# --- Procedural 3D Model Constructors for Rock, Paper, Scissors ---

func _create_object_by_type(choice_type: String, gamer_id: int) -> Node3D:
	var b_prop: MeshInstance3D = Mobile3DAssets.create_rps_prop(choice_type, 0.145)
	if b_prop != null:
		var root := Node3D.new()
		root.add_child(b_prop)
		return root
	match choice_type:
		"rock":
			return _create_rock_node(gamer_id)
		"paper":
			return _create_paper_node(gamer_id)
		"cutter":
			return _create_scissors_node(gamer_id)
		_:
			return _create_rock_node(gamer_id)

func _make_baked_rpc_part(cache_key: String, builder: Callable) -> MeshInstance3D:
	var baked_mesh: ArrayMesh = _cached_rpc_meshes.get(cache_key, null)
	if baked_mesh == null:
		var tmp_root := Node3D.new()
		builder.call(tmp_root)
		baked_mesh = BaseGameBoard.bake_node_tree_to_mesh(tmp_root, true)
		tmp_root.free()
		if baked_mesh != null:
			_cached_rpc_meshes[cache_key] = baked_mesh
	var mi := MeshInstance3D.new()
	mi.mesh = baked_mesh
	if GameManager.is_mobile:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _create_rock_node(gamer_id: int) -> Node3D:
	var rock = Node3D.new()
	var gid_key: int = 1 if gamer_id == 1 else 2
	var baked_rock = _make_baked_rpc_part("rock_%d" % gid_key, func(parent_node: Node3D) -> void:
		# 1. Main Granite Polyhedral Boulder with crisp facets
		var body = MeshInstance3D.new()
		var sphere = SphereMesh.new()
		sphere.radius = 0.070
		sphere.height = 0.118
		sphere.radial_segments = 12 if GameManager.is_mobile else 16
		sphere.rings = 7 if GameManager.is_mobile else 10
		body.mesh = sphere
		body.material_override = mat_rock_obsidian
		body.position = Vector3(0, 0.055, 0)
		parent_node.add_child(body)

		# 2. Raised Secondary Mineral Facet Shell
		var shell = MeshInstance3D.new()
		var prism_body = PrismMesh.new()
		prism_body.size = Vector3(0.088, 0.062, 0.088)
		shell.mesh = prism_body
		shell.material_override = mat_rock_obsidian
		shell.position = Vector3(0, 0.062, 0)
		shell.rotation_degrees = Vector3(15, 45, 10)
		parent_node.add_child(shell)

		# 3. Glowing Geode Crystalline Clusters
		var mat_crystal = mat_rock_crystal_p1 if gid_key == 1 else mat_rock_crystal_p2
		var prism = PrismMesh.new()
		prism.size = Vector3(0.030, 0.052, 0.030)
		for ang in [0.4, 2.2, 4.3]:
			var crystal = MeshInstance3D.new()
			crystal.mesh = prism
			crystal.material_override = mat_crystal
			crystal.position = Vector3(cos(ang) * 0.046, 0.068, sin(ang) * 0.046)
			crystal.rotation = Vector3(0.2, ang, 0.3)
			parent_node.add_child(crystal)

		# 4. 24K Gold Inlaid Runic Band with Metallic Highlights
		var band = MeshInstance3D.new()
		var torus = TorusMesh.new()
		torus.inner_radius = 0.058
		torus.outer_radius = 0.070
		torus.rings = 16 if GameManager.is_mobile else 24
		torus.ring_segments = 8 if GameManager.is_mobile else 12
		band.mesh = torus
		band.material_override = mat_gold_trim if gid_key == 1 else mat_platinum_trim
		band.position = Vector3(0, 0.052, 0)
		band.rotation_degrees = Vector3(18, 25, 0)
		parent_node.add_child(band)
	)
	baked_rock.name = "BakedRock"
	rock.add_child(baked_rock)

	# 5. Distinct 3D Stone Emoji Crest for instant recognition
	var rock_lbl = Label3D.new()
	rock_lbl.text = "🪨"
	rock_lbl.font_size = 36
	rock_lbl.pixel_size = 0.0015
	rock_lbl.position = Vector3(0, 0.135, 0)
	rock_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rock.add_child(rock_lbl)

	return rock

func _create_paper_node(gamer_id: int) -> Node3D:
	var paper = Node3D.new()
	var gid_key: int = 1 if gamer_id == 1 else 2
	var seal_mat = mat_paper_seal_p1 if gid_key == 1 else mat_paper_seal_p2
	var trim_mat = mat_gold_trim if gid_key == 1 else mat_platinum_trim

	# 1. LEFT HALF of the Illuminated Manuscript Scroll (baked to 1 draw call, preserves LeftHalf node for split VFX)
	var left_half = Node3D.new()
	left_half.name = "LeftHalf"
	paper.add_child(left_half)
	var left_mi = _make_baked_rpc_part("paper_l_%d" % gid_key, func(p_node: Node3D) -> void:
		var left_sheet = MeshInstance3D.new()
		var left_box = BoxMesh.new()
		left_box.size = Vector3(0.068, 0.005, 0.164)
		left_sheet.mesh = left_box
		left_sheet.material_override = mat_paper_parchment
		left_sheet.position = Vector3(-0.034, 0.052, 0)
		p_node.add_child(left_sheet)

		var left_border = MeshInstance3D.new()
		var lb_box = BoxMesh.new()
		lb_box.size = Vector3(0.006, 0.006, 0.166)
		left_border.mesh = lb_box
		left_border.material_override = mat_paper_gold_leaf
		left_border.position = Vector3(-0.066, 0.0525, 0)
		p_node.add_child(left_border)

		var s_box = BoxMesh.new()
		s_box.size = Vector3(0.068, 0.006, 0.006)
		for z_end in [-0.080, 0.080]:
			var strip = MeshInstance3D.new()
			strip.mesh = s_box
			strip.material_override = mat_paper_gold_leaf
			strip.position = Vector3(-0.034, 0.0525, z_end)
			p_node.add_child(strip)

		var il_box = BoxMesh.new()
		il_box.size = Vector3(0.046, 0.002, 0.0035)
		for l_z in [-0.050, -0.025, 0.0, 0.025, 0.050]:
			var ink_line = MeshInstance3D.new()
			ink_line.mesh = il_box
			ink_line.material_override = mat_paper_ink
			ink_line.position = Vector3(-0.034, 0.055, l_z)
			p_node.add_child(ink_line)

		var left_rod = MeshInstance3D.new()
		var l_cyl = CylinderMesh.new()
		l_cyl.top_radius = 0.008
		l_cyl.bottom_radius = 0.008
		l_cyl.height = 0.190
		l_cyl.radial_segments = 10
		l_cyl.rings = 1
		left_rod.mesh = l_cyl
		left_rod.material_override = mat_walnut_frame
		left_rod.position = Vector3(-0.071, 0.053, 0)
		left_rod.rotation_degrees = Vector3(90, 0, 0)
		p_node.add_child(left_rod)

		var f_sph = SphereMesh.new()
		f_sph.radius = 0.012
		f_sph.height = 0.022
		f_sph.radial_segments = 10
		f_sph.rings = 5
		for z_finial in [-0.098, 0.098]:
			var finial = MeshInstance3D.new()
			finial.mesh = f_sph
			finial.material_override = trim_mat
			finial.position = Vector3(-0.071, 0.053, z_finial)
			p_node.add_child(finial)

		var left_seal = MeshInstance3D.new()
		var ls_cyl = CylinderMesh.new()
		ls_cyl.top_radius = 0.018
		ls_cyl.bottom_radius = 0.018
		ls_cyl.height = 0.008
		ls_cyl.radial_segments = 14
		ls_cyl.rings = 1
		left_seal.mesh = ls_cyl
		left_seal.material_override = seal_mat
		left_seal.position = Vector3(-0.009, 0.057, 0.005)
		p_node.add_child(left_seal)

		var left_ribbon = MeshInstance3D.new()
		var lr_box = BoxMesh.new()
		lr_box.size = Vector3(0.010, 0.003, 0.040)
		left_ribbon.mesh = lr_box
		left_ribbon.material_override = seal_mat
		left_ribbon.position = Vector3(-0.016, 0.055, 0.026)
		left_ribbon.rotation_degrees = Vector3(0, -18, 0)
		p_node.add_child(left_ribbon)
	)
	left_half.add_child(left_mi)

	# 2. RIGHT HALF of the Illuminated Manuscript Scroll (baked to 1 draw call, preserves RightHalf node for split VFX)
	var right_half = Node3D.new()
	right_half.name = "RightHalf"
	paper.add_child(right_half)
	var right_mi = _make_baked_rpc_part("paper_r_%d" % gid_key, func(p_node: Node3D) -> void:
		var right_sheet = MeshInstance3D.new()
		var right_box = BoxMesh.new()
		right_box.size = Vector3(0.068, 0.005, 0.164)
		right_sheet.mesh = right_box
		right_sheet.material_override = mat_paper_parchment
		right_sheet.position = Vector3(0.034, 0.052, 0)
		p_node.add_child(right_sheet)

		var right_border = MeshInstance3D.new()
		var rb_box = BoxMesh.new()
		rb_box.size = Vector3(0.006, 0.006, 0.166)
		right_border.mesh = rb_box
		right_border.material_override = mat_paper_gold_leaf
		right_border.position = Vector3(0.066, 0.0525, 0)
		p_node.add_child(right_border)

		var s_box = BoxMesh.new()
		s_box.size = Vector3(0.068, 0.006, 0.006)
		for z_end in [-0.080, 0.080]:
			var strip = MeshInstance3D.new()
			strip.mesh = s_box
			strip.material_override = mat_paper_gold_leaf
			strip.position = Vector3(0.034, 0.0525, z_end)
			p_node.add_child(strip)

		var il_box = BoxMesh.new()
		il_box.size = Vector3(0.046, 0.002, 0.0035)
		for l_z in [-0.050, -0.025, 0.0, 0.025, 0.050]:
			var ink_line = MeshInstance3D.new()
			ink_line.mesh = il_box
			ink_line.material_override = mat_paper_ink
			ink_line.position = Vector3(0.034, 0.055, l_z)
			p_node.add_child(ink_line)

		var right_rod = MeshInstance3D.new()
		var r_cyl = CylinderMesh.new()
		r_cyl.top_radius = 0.008
		r_cyl.bottom_radius = 0.008
		r_cyl.height = 0.190
		r_cyl.radial_segments = 10
		r_cyl.rings = 1
		right_rod.mesh = r_cyl
		right_rod.material_override = mat_walnut_frame
		right_rod.position = Vector3(0.071, 0.053, 0)
		right_rod.rotation_degrees = Vector3(90, 0, 0)
		p_node.add_child(right_rod)

		var f_sph = SphereMesh.new()
		f_sph.radius = 0.012
		f_sph.height = 0.022
		f_sph.radial_segments = 10
		f_sph.rings = 5
		for z_finial in [-0.098, 0.098]:
			var finial = MeshInstance3D.new()
			finial.mesh = f_sph
			finial.material_override = trim_mat
			finial.position = Vector3(0.071, 0.053, z_finial)
			p_node.add_child(finial)

		var right_seal = MeshInstance3D.new()
		var rs_cyl = CylinderMesh.new()
		rs_cyl.top_radius = 0.018
		rs_cyl.bottom_radius = 0.018
		rs_cyl.height = 0.008
		rs_cyl.radial_segments = 14
		rs_cyl.rings = 1
		right_seal.mesh = rs_cyl
		right_seal.material_override = seal_mat
		right_seal.position = Vector3(0.009, 0.057, 0.005)
		p_node.add_child(right_seal)

		var right_ribbon = MeshInstance3D.new()
		var rr_box = BoxMesh.new()
		rr_box.size = Vector3(0.010, 0.003, 0.040)
		right_ribbon.mesh = rr_box
		right_ribbon.material_override = seal_mat
		right_ribbon.position = Vector3(0.016, 0.055, 0.026)
		right_ribbon.rotation_degrees = Vector3(0, 18, 0)
		p_node.add_child(right_ribbon)
	)
	right_half.add_child(right_mi)

	return paper

func _create_scissors_node(gamer_id: int) -> Node3D:
	var shears = Node3D.new()
	var gid_key: int = 1 if gamer_id == 1 else 2
	var mat_handle = mat_scissors_handle_p1 if gid_key == 1 else mat_scissors_handle_p2
	var trim_mat = mat_gold_trim if gid_key == 1 else mat_platinum_trim

	# 1. Left Blade & Royal Handle (BladeLeft - baked to 1 draw call, preserves BladeLeft node)
	var left_half = Node3D.new()
	left_half.name = "BladeLeft"
	shears.add_child(left_half)
	var bl_mi = _make_baked_rpc_part("scis_l_%d" % gid_key, func(p_node: Node3D) -> void:
		var b_left = MeshInstance3D.new()
		var b_box = BoxMesh.new()
		b_box.size = Vector3(0.015, 0.005, 0.132)
		b_left.mesh = b_box
		b_left.material_override = mat_scissors_damascus
		b_left.position = Vector3(-0.013, 0.050, -0.054)
		b_left.rotation_degrees = Vector3(0, -11, 0)
		p_node.add_child(b_left)

		var edge_left = MeshInstance3D.new()
		var e_box = BoxMesh.new()
		e_box.size = Vector3(0.003, 0.004, 0.128)
		edge_left.mesh = e_box
		edge_left.material_override = mat_scissors_edge
		edge_left.position = Vector3(-0.006, 0.050, -0.054)
		edge_left.rotation_degrees = Vector3(0, -11, 0)
		p_node.add_child(edge_left)

		var shank_left = MeshInstance3D.new()
		var s_cyl = CylinderMesh.new()
		s_cyl.top_radius = 0.006
		s_cyl.bottom_radius = 0.007
		s_cyl.height = 0.046
		s_cyl.radial_segments = 10
		s_cyl.rings = 1
		shank_left.mesh = s_cyl
		shank_left.material_override = trim_mat
		shank_left.position = Vector3(-0.020, 0.050, 0.024)
		shank_left.rotation_degrees = Vector3(90, 20, 0)
		p_node.add_child(shank_left)

		var h_left = MeshInstance3D.new()
		var h_torus = TorusMesh.new()
		h_torus.inner_radius = 0.020
		h_torus.outer_radius = 0.032
		h_torus.rings = 16 if GameManager.is_mobile else 28
		h_torus.ring_segments = 8 if GameManager.is_mobile else 12
		h_left.mesh = h_torus
		h_left.material_override = mat_handle
		h_left.position = Vector3(-0.038, 0.050, 0.060)
		h_left.rotation_degrees = Vector3(0, 0, 90)
		p_node.add_child(h_left)

		var tang_left = MeshInstance3D.new()
		var t_prism = PrismMesh.new()
		t_prism.size = Vector3(0.008, 0.022, 0.008)
		tang_left.mesh = t_prism
		tang_left.material_override = trim_mat
		tang_left.position = Vector3(-0.052, 0.050, 0.088)
		tang_left.rotation_degrees = Vector3(180, 30, 0)
		p_node.add_child(tang_left)
	)
	left_half.add_child(bl_mi)

	# 2. Right Blade & Royal Handle (BladeRight - baked to 1 draw call, preserves BladeRight node)
	var right_half = Node3D.new()
	right_half.name = "BladeRight"
	shears.add_child(right_half)
	var br_mi = _make_baked_rpc_part("scis_r_%d" % gid_key, func(p_node: Node3D) -> void:
		var b_right = MeshInstance3D.new()
		var b_box = BoxMesh.new()
		b_box.size = Vector3(0.015, 0.005, 0.132)
		b_right.mesh = b_box
		b_right.material_override = mat_scissors_damascus
		b_right.position = Vector3(0.013, 0.052, -0.054)
		b_right.rotation_degrees = Vector3(0, 11, 0)
		p_node.add_child(b_right)

		var edge_right = MeshInstance3D.new()
		var e_box = BoxMesh.new()
		e_box.size = Vector3(0.003, 0.004, 0.128)
		edge_right.mesh = e_box
		edge_right.material_override = mat_scissors_edge
		edge_right.position = Vector3(0.006, 0.052, -0.054)
		edge_right.rotation_degrees = Vector3(0, 11, 0)
		p_node.add_child(edge_right)

		var shank_right = MeshInstance3D.new()
		var s_cyl = CylinderMesh.new()
		s_cyl.top_radius = 0.006
		s_cyl.bottom_radius = 0.007
		s_cyl.height = 0.046
		s_cyl.radial_segments = 10
		s_cyl.rings = 1
		shank_right.mesh = s_cyl
		shank_right.material_override = trim_mat
		shank_right.position = Vector3(0.020, 0.052, 0.024)
		shank_right.rotation_degrees = Vector3(90, -20, 0)
		p_node.add_child(shank_right)

		var h_right = MeshInstance3D.new()
		var h_torus = TorusMesh.new()
		h_torus.inner_radius = 0.020
		h_torus.outer_radius = 0.032
		h_torus.rings = 16 if GameManager.is_mobile else 28
		h_torus.ring_segments = 8 if GameManager.is_mobile else 12
		h_right.mesh = h_torus
		h_right.material_override = mat_handle
		h_right.position = Vector3(0.038, 0.050, 0.060)
		h_right.rotation_degrees = Vector3(0, 0, 90)
		p_node.add_child(h_right)
	)
	right_half.add_child(br_mi)

	# 3. Central Gold Pivot Joint & Gemstone Bolt (PivotJoint - baked to 1 draw call, preserves PivotJoint node)
	var pivot_node = Node3D.new()
	pivot_node.name = "PivotJoint"
	shears.add_child(pivot_node)
	var pj_mi = _make_baked_rpc_part("scis_p_%d" % gid_key, func(p_node: Node3D) -> void:
		var pivot = MeshInstance3D.new()
		var p_cyl = CylinderMesh.new()
		p_cyl.top_radius = 0.015
		p_cyl.bottom_radius = 0.015
		p_cyl.height = 0.014
		p_cyl.radial_segments = 12
		p_cyl.rings = 1
		pivot.mesh = p_cyl
		pivot.material_override = trim_mat
		pivot.position = Vector3(0, 0.051, 0)
		p_node.add_child(pivot)

		var jewel = MeshInstance3D.new()
		var j_sph = SphereMesh.new()
		j_sph.radius = 0.010
		j_sph.height = 0.015
		j_sph.radial_segments = 10
		j_sph.rings = 5
		jewel.mesh = j_sph
		jewel.material_override = mat_ruby_gem if gid_key == 1 else mat_sapphire_gem
		jewel.position = Vector3(0, 0.059, 0)
		p_node.add_child(jewel)

		var washer = MeshInstance3D.new()
		var w_torus = TorusMesh.new()
		w_torus.inner_radius = 0.014
		w_torus.outer_radius = 0.019
		w_torus.rings = 14 if GameManager.is_mobile else 20
		w_torus.ring_segments = 8
		washer.mesh = w_torus
		washer.material_override = trim_mat
		washer.position = Vector3(0, 0.046, 0)
		p_node.add_child(washer)
	)
	pivot_node.add_child(pj_mi)

	return shears

func _unhandled_input(event: InputEvent) -> void:
	if not GameManager.is_game_active:
		_clear_hover()
		return

	if event is InputEventMouseMotion:
		_handle_pointer_hover(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_is_pointer_down = true
			_press_screen_pos = event.position
			_press_down_time = Time.get_ticks_msec() / 1000.0
			_handle_pointer_hover(event.position)
		else:
			if _is_pointer_down:
				_is_pointer_down = false
				var dist = _press_screen_pos.distance_to(event.position)
				var elapsed = (Time.get_ticks_msec() / 1000.0) - _press_down_time
				if dist <= 28.0 and elapsed < 0.8:
					_handle_pointer_tap(event.position)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_is_pointer_down = true
			_press_screen_pos = event.position
			_press_down_time = Time.get_ticks_msec() / 1000.0
			_handle_pointer_hover(event.position)
		else:
			if _is_pointer_down:
				_is_pointer_down = false
				var dist = _press_screen_pos.distance_to(event.position)
				var elapsed = (Time.get_ticks_msec() / 1000.0) - _press_down_time
				if dist <= 28.0 and elapsed < 0.8:
					_handle_pointer_tap(event.position)

func _raycast_choice_at(screen_pos: Vector2) -> String:
	var viewport = get_viewport()
	if not viewport:
		return ""
	var cam = viewport.get_camera_3d()
	if not cam:
		return ""
	var from = cam.project_ray_origin(screen_pos)
	var to = from + cam.project_ray_normal(screen_pos) * 12.0
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var result = space_state.intersect_ray(query)
	if result and result.has("collider"):
		var col_obj = result["collider"]
		if col_obj and col_obj.has_meta("rpc_type"):
			return str(col_obj.get_meta("rpc_type"))
	return ""

func _handle_pointer_hover(screen_pos: Vector2) -> void:
	var choice = _raycast_choice_at(screen_pos)
	if choice == hovered_choice:
		return
	hovered_choice = choice
	_update_hover_visuals()

func _clear_hover() -> void:
	if hovered_choice.is_empty():
		return
	hovered_choice = ""
	_update_hover_visuals()

func _update_hover_visuals() -> void:
	for k in hover_rings.keys():
		var hr = hover_rings[k]
		if is_instance_valid(hr):
			hr.visible = (k == hovered_choice and not is_board_locked)

func _handle_pointer_tap(screen_pos: Vector2) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - _last_click_time < 0.20:
		return
	var choice = _raycast_choice_at(screen_pos)
	if choice.is_empty():
		return
	_select_choice(choice)

func _select_choice(choice: String) -> void:
	if is_board_locked or not GameManager.is_game_active or _is_start_dialog_open() or is_choice_confirmed:
		return
	_last_click_time = Time.get_ticks_msec() / 1000.0
	my_selected_choice = choice
	is_choice_confirmed = true
	AudioManager.play_sound("tap")

	var p_idx: int = my_player_index if my_player_index in [1, 2] else 1
	var halo_mat = mat_selected_halo_p1 if p_idx == 1 else mat_selected_halo_p2
	var p_color = Color(1.0, 0.22, 0.28) if p_idx == 1 else Color(0.20, 0.60, 1.0)

	# Update Selection Halos and Auras with player color (No tall cylinder)
	for k in selection_halos.keys():
		var halo = selection_halos[k]
		if is_instance_valid(halo):
			halo.material_override = halo_mat
			halo.visible = (k == choice)
	for k in selection_aura_rings.keys():
		var aura = selection_aura_rings[k]
		if is_instance_valid(aura):
			aura.material_override = halo_mat
			aura.visible = (k == choice)

	# Rich Radial Burst VFX at pedestal upon selection
	if pedestals.has(choice) and is_instance_valid(pedestals[choice]):
		_spawn_selection_burst(pedestals[choice].global_position + Vector3(0, 0.045, 0), p_color)

	# Tactile pop-lift animation on selected object
	if pedestal_objects.has(choice) and is_instance_valid(pedestal_objects[choice]):
		var obj = pedestal_objects[choice]
		var tw = _create_tracked_tween()
		tw.tween_property(obj, "scale", Vector3(1.32, 1.32, 1.32), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(obj, "scale", Vector3.ONE, 0.14)

	_refresh_choice_buttons()
	if _action_choice_buttons.has(choice) and is_instance_valid(_action_choice_buttons[choice]):
		var btn: Button = _action_choice_buttons[choice]
		btn.pivot_offset = btn.size * 0.5
		var tw_b = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw_b.tween_property(btn, "scale", Vector2(1.08, 1.08), 0.10)
		tw_b.tween_property(btn, "scale", Vector2.ONE, 0.12)

	# Update HUD banner in real-time
	var choice_names = {"rock": "سنگ", "paper": "کاغذ", "cutter": "قیچی"}
	var c_fa = choice_names.get(choice, choice)
	var hud = get_tree().root.find_child("BaseGameHUD", true, false)
	if is_instance_valid(hud) and hud.has_method("set_custom_banner"):
		hud.set_custom_banner("✅ انتخاب شما: %s" % c_fa)

	# 1:1 with Flutter RPCController.acceptSelection():
	send_move(Commands.Select_Peace, choice)

# --- BaseGameBoard Lifecycle & RPC Hooks ---
func setup_board(_game_data: Dictionary) -> void:
	reset_board()

func on_new_turn_round() -> void:
	# Unlock board and prepare next turn-round
	set_board_locked(false)
	is_choice_confirmed = false
	my_selected_choice = ""
	for k in selection_halos.keys():
		if is_instance_valid(selection_halos[k]):
			selection_halos[k].visible = false
	for k in selection_aura_rings.keys():
		if is_instance_valid(selection_aura_rings[k]):
			selection_aura_rings[k].visible = false
	_clear_clash_nodes()
	_update_score_trackers()
	_refresh_choice_buttons()

func on_finish_turn_round(data: Dictionary) -> void:
	# Both players' choices revealed! Play dramatic clash in arena.
	set_board_locked(true)
	_clear_hover()

	var turn_winner = int(data.get("Winner", 0))
	var p1_sel = str(data.get("P1_selection", "rock")).to_lower()
	var p2_sel = str(data.get("P2_selection", "rock")).to_lower()

	# Update internal turn-round scores (1:1 with backend check_turn_round_winner)
	if turn_winner == 1:
		p1_turn_round_score += 1
	elif turn_winner == 2:
		p2_turn_round_score += 1

	if current_turn_round_num < 5:
		current_turn_round_num += 1

	_play_clash_sequence(p1_sel, p2_sel, turn_winner)

func on_round_finished(payload: Variant) -> void:
	set_board_locked(true)
	var round_winner = int(payload.get("Winner", payload.get("winner", 0))) if typeof(payload) == TYPE_DICTIONARY else int(payload)

	# Update match total scores
	if round_winner == 1:
		p1_match_score += 1
	elif round_winner == 2:
		p2_match_score += 1

	# Reset turn-round score pips for next round
	p1_turn_round_score = 0
	p2_turn_round_score = 0
	current_turn_round_num = 1
	current_round_num += 1
	var hud = get_tree().root.find_child("BaseGameHUD", true, false)
	if is_instance_valid(hud) and hud.has_method("set_round"):
		hud.set_round(min(current_round_num, 3), 3)

	# Celebration VFX
	var my_idx = GameManager.my_player_index
	if round_winner == my_idx:
		AudioManager.play_sound("win")
		ActionVFXManager.play_win_celebration_vfx(self, arena_center.global_position, my_idx)
	elif round_winner > 0:
		AudioManager.play_sound("lose")
	else:
		AudioManager.play_sound("draw")

	get_tree().create_timer(1.8).timeout.connect(func():
		if is_instance_valid(self) and is_inside_tree():
			_update_score_trackers()
	)

func on_new_round(_round_num: int) -> void:
	reset_board()

func on_reconnect_data(payload: Dictionary) -> void:
	var g_data = payload.get("game_data", {})
	if typeof(g_data) == TYPE_DICTIONARY:
		if g_data.has("round_scores") and typeof(g_data["round_scores"]) == TYPE_ARRAY:
			var rs = g_data["round_scores"]
			if rs.size() >= 2:
				p1_turn_round_score = int(rs[0])
				p2_turn_round_score = int(rs[1])
		if g_data.has("total_scores") and typeof(g_data["total_scores"]) == TYPE_ARRAY:
			var ts = g_data["total_scores"]
			if ts.size() >= 2:
				p1_match_score = int(ts[0])
				p2_match_score = int(ts[1])
		current_round_num = int(g_data.get("current_round", 1))
		current_turn_round_num = int(g_data.get("current_turn__round", 1))

	_update_score_trackers()

func reset_board() -> void:
	_clear_hover()
	_kill_all_tweens()
	_clear_clash_nodes()
	p1_turn_round_score = 0
	p2_turn_round_score = 0
	is_choice_confirmed = false
	my_selected_choice = "rock"
	var p_idx: int = my_player_index if my_player_index in [1, 2] else 1
	var halo_mat = mat_selected_halo_p1 if p_idx == 1 else mat_selected_halo_p2
	for k in selection_halos.keys():
		if is_instance_valid(selection_halos[k]):
			selection_halos[k].material_override = halo_mat
			selection_halos[k].visible = (k == "rock")
	for k in selection_aura_rings.keys():
		if is_instance_valid(selection_aura_rings[k]):
			selection_aura_rings[k].material_override = halo_mat
			selection_aura_rings[k].visible = (k == "rock")
	_update_score_trackers()

func cleanup_board() -> void:
	_kill_all_tweens()
	_clear_clash_nodes()

# --- Clash Sequence & Cinematic VFX ---

func _clear_clash_nodes() -> void:
	if is_instance_valid(clash_container):
		for child in clash_container.get_children():
			child.queue_free()
	p1_clash_node = null
	p2_clash_node = null

func _get_rps_facing_yaw_deg(node: Node3D, is_my_side: bool) -> float:
	# My side (+Z) faces opponent (-Z); opponent side (-Z) faces me (+Z).
	if node.has_node("RPSProp_cutter"):
		# Blender rps_scissors.glb blades point along +X.
		# +90 deg rotates +X -> -Z (toward opponent); -90 deg rotates +X -> +Z (toward me).
		return 90.0 if is_my_side else -90.0
	if node.has_node("BladeLeft") or node.has_node("BladeRight"):
		# Procedural fallback scissors blades already point along -Z.
		return 0.0 if is_my_side else 180.0
	# Paper scroll and rock: align my side forward (0) and opponent side mirrored (180).
	return 0.0 if is_my_side else 180.0

func _play_clash_sequence(p1_sel: String, p2_sel: String, winner_id: int) -> void:
	_clear_clash_nodes()

	# Always spawn MY choice on my side (+Z, bottom of screen) and OPPONENT's choice on opponent side (-Z, top of screen)
	var my_idx: int = my_player_index if my_player_index in [1, 2] else 1
	var my_is_p1: bool = (my_idx == 1)

	p1_clash_node = _create_object_by_type(p1_sel, 1)
	p2_clash_node = _create_object_by_type(p2_sel, 2)
	clash_container.add_child(p1_clash_node)
	clash_container.add_child(p2_clash_node)

	var my_node: Node3D = p1_clash_node if my_is_p1 else p2_clash_node
	var opp_node: Node3D = p2_clash_node if my_is_p1 else p1_clash_node

	# Start from each player's own edge (+Z for me, -Z for opponent), angled slightly back as they swoop in
	var my_yaw: float = _get_rps_facing_yaw_deg(my_node, true)
	var opp_yaw: float = _get_rps_facing_yaw_deg(opp_node, false)

	my_node.position = Vector3(0.0, 0.24, 0.66)
	my_node.rotation_degrees = Vector3(-18.0, my_yaw, 0.0)
	my_node.scale = Vector3(0.55, 0.55, 0.55)

	opp_node.position = Vector3(0.0, 0.24, -0.66)
	opp_node.rotation_degrees = Vector3(18.0, opp_yaw, 0.0)
	opp_node.scale = Vector3(0.55, 0.55, 0.55)

	AudioManager.play_sound("move_peace")

	# 1. Entrance: Sweep cleanly in from each player's side onto the arena, rising and scaling up
	var tw = _create_tracked_tween().set_parallel(true)
	tw.tween_property(my_node, "position", Vector3(0.0, 0.14, 0.22), 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(my_node, "rotation_degrees:x", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(my_node, "scale", Vector3(1.32, 1.32, 1.32), 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	tw.tween_property(opp_node, "position", Vector3(0.0, 0.14, -0.22), 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(opp_node, "rotation_degrees:x", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(opp_node, "scale", Vector3(1.32, 1.32, 1.32), 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# 2. Anticipation: Pull back slightly toward each player's own side along Z
	var tw2 = _create_tracked_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw2.tween_property(my_node, "position", Vector3(0.0, 0.17, 0.29), 0.18).set_delay(0.38)
	tw2.tween_property(my_node, "rotation_degrees:x", -10.0, 0.18).set_delay(0.38)
	tw2.tween_property(opp_node, "position", Vector3(0.0, 0.17, -0.29), 0.18).set_delay(0.38)
	tw2.tween_property(opp_node, "rotation_degrees:x", 10.0, 0.18).set_delay(0.38)

	# 3. THE CLASH: Rush straight together toward center along Z
	var tw3 = _create_tracked_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw3.tween_property(my_node, "position", Vector3(0.0, 0.14, 0.045), 0.14).set_delay(0.56)
	tw3.tween_property(my_node, "rotation_degrees:x", 0.0, 0.14).set_delay(0.56)
	tw3.tween_property(opp_node, "position", Vector3(0.0, 0.14, -0.045), 0.14).set_delay(0.56)
	tw3.tween_property(opp_node, "rotation_degrees:x", 0.0, 0.14).set_delay(0.56)

	# 4. Impact Resolution based on outcome
	tw3.chain().tween_callback(func():
		if not is_instance_valid(self) or not is_inside_tree():
			return
		_resolve_clash_impact(p1_sel, p2_sel, winner_id)
	)

func _resolve_clash_impact(p1_sel: String, p2_sel: String, winner_id: int) -> void:
	if not is_instance_valid(p1_clash_node) or not is_instance_valid(p2_clash_node):
		return

	var my_idx: int = my_player_index if my_player_index in [1, 2] else 1
	var my_node: Node3D = p1_clash_node if my_idx == 1 else p2_clash_node
	var opp_node: Node3D = p2_clash_node if my_idx == 1 else p1_clash_node
	var center_world = arena_center.global_position + Vector3(0, 0.18, 0)

	if winner_id == 0:
		# DRAW: Clash and bounce back toward each player's own side
		AudioManager.play_sound("hit")
		var tw = _create_tracked_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(my_node, "position:z", 0.17, 0.22)
		tw.tween_property(opp_node, "position:z", -0.17, 0.22)
		_spawn_clash_ring(center_world, Color(1.0, 0.90, 0.40))
		_spawn_clash_ring(center_world + Vector3(0, 0.02, 0), Color(0.9, 0.95, 1.0))
	else:
		var winning_node = p1_clash_node if winner_id == 1 else p2_clash_node
		var losing_node = p2_clash_node if winner_id == 1 else p1_clash_node
		var win_color = Color(1.0, 0.25, 0.30) if winner_id == 1 else Color(0.28, 0.65, 1.0)
		var win_sel = p1_sel if winner_id == 1 else p2_sel
		var lose_sel = p2_sel if winner_id == 1 else p1_sel

		if win_sel == "rock" and lose_sel == "cutter":
			# 1. Rock SMASHES and BREAKS Scissors into flying pieces!
			_play_rock_smash_scissors_vfx(center_world, winning_node, losing_node, winner_id, win_color)
		elif win_sel == "cutter" and lose_sel == "paper":
			# 2. Scissors SNIPS and CUTS Paper scroll into two separate halves!
			_play_scissors_cut_paper_vfx(center_world, winning_node, losing_node, winner_id, win_color)
		elif win_sel == "paper" and lose_sel == "rock":
			# 3. Paper scroll ENFOLDS and DIGESTS Rock into itself!
			_play_paper_digest_rock_vfx(center_world, winning_node, losing_node, winner_id, win_color)

		# Winning halo on victor
		_spawn_victory_halo(winning_node, win_color)

	_update_score_trackers()

# --- 1. Clash VFX: Rock Smashes Scissors (Physical Fracture & Break) ---
func _play_rock_smash_scissors_vfx(center_world: Vector3, winning_node: Node3D, losing_node: Node3D, winner_id: int, win_color: Color) -> void:
	# Heavy camera shake & impact SFX
	ActionVFXManager.shake_camera(0.12, 0.50)
	AudioManager.play_sound("hit")
	AudioManager.play_sound("add_peace")

	# Dual expanding shockwaves
	_spawn_clash_ring(center_world, win_color)
	_spawn_clash_ring(center_world + Vector3(0, 0.02, 0), Color(1.0, 0.90, 0.35))

	# Flying physical stone debris shards & metallic fracture sparks
	_spawn_stone_debris(center_world)
	_spawn_metallic_sparks(center_world)
	ActionVFXManager.play_piece_drop_vfx(self, center_world, win_color)

	# Rock meteor crushing movement: heavy squash on impact, then elastic rebound
	var tw_rock = _create_tracked_tween()
	tw_rock.tween_property(winning_node, "position:y", 0.40, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_rock.parallel().tween_property(winning_node, "rotation_degrees:x", -25.0, 0.12)
	tw_rock.chain().tween_property(winning_node, "position:y", 0.07, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw_rock.parallel().tween_property(winning_node, "scale", Vector3(1.50, 0.70, 1.50), 0.06)
	tw_rock.parallel().tween_property(winning_node, "rotation_degrees:x", 0.0, 0.06)
	tw_rock.chain().tween_property(winning_node, "position:y", 0.14, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw_rock.parallel().tween_property(winning_node, "scale", Vector3(1.25, 1.25, 1.25), 0.12)

	# Scissors Physical Destruction:
	# 1. Pivot joint snaps off and pops upward spinning
	if losing_node.has_node("PivotJoint"):
		var pivot = losing_node.get_node("PivotJoint")
		var tw_p = _create_tracked_tween()
		tw_p.tween_property(pivot, "position", pivot.position + Vector3(randf_range(-0.04, 0.04), 0.32, randf_range(0.12, 0.24)), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_p.parallel().tween_property(pivot, "rotation_degrees", Vector3(540, 720, 360), 0.45)
		tw_p.chain().tween_property(pivot, "position:y", -0.05, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw_p.parallel().tween_property(pivot, "scale", Vector3.ZERO, 0.22)

	# 2. BladeLeft snaps, spins 920 deg, rockets towards left boundary
	if losing_node.has_node("BladeLeft"):
		var bl = losing_node.get_node("BladeLeft")
		var tw_bl = _create_tracked_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_bl.tween_property(bl, "position", bl.position + Vector3(-0.36, -0.04, 0.15), 0.42)
		tw_bl.tween_property(bl, "rotation_degrees:z", -920.0, 0.42)
		tw_bl.tween_property(bl, "rotation_degrees:x", 75.0, 0.42)
		tw_bl.tween_property(bl, "scale", Vector3(0.35, 0.35, 0.35), 0.42)

	# 3. BladeRight snaps, spins -920 deg, rockets towards right boundary
	if losing_node.has_node("BladeRight"):
		var br = losing_node.get_node("BladeRight")
		var tw_br = _create_tracked_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_br.tween_property(br, "position", br.position + Vector3(0.36, -0.04, 0.15), 0.42)
		tw_br.tween_property(br, "rotation_degrees:z", 920.0, 0.42)
		tw_br.tween_property(br, "rotation_degrees:x", -75.0, 0.42)
		tw_br.tween_property(br, "scale", Vector3(0.35, 0.35, 0.35), 0.42)

	# Fallback for unexpected hierarchy
	if not losing_node.has_node("BladeLeft") and not losing_node.has_node("BladeRight"):
		var tw_scissors = _create_tracked_tween().set_parallel(true)
		var loser_side_sign: float = 1.0 if losing_node.position.z >= 0.0 else -1.0
		tw_scissors.tween_property(losing_node, "position", losing_node.position + Vector3(loser_side_sign * 0.12, -0.06, loser_side_sign * 0.34), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_scissors.tween_property(losing_node, "rotation_degrees:x", loser_side_sign * 720.0, 0.42)
		tw_scissors.tween_property(losing_node, "scale", Vector3(0.35, 0.35, 0.35), 0.42)

# --- 2. Clash VFX: Scissors Cuts Paper (Physical Severance & Flutter) ---
func _play_scissors_cut_paper_vfx(center_world: Vector3, winning_node: Node3D, losing_node: Node3D, winner_id: int, win_color: Color) -> void:
	# 1. Scissors Open Blades and Lunge Forward
	var bl: Node3D = winning_node.get_node_or_null("BladeLeft")
	var br: Node3D = winning_node.get_node_or_null("BladeRight")

	if is_instance_valid(bl) and is_instance_valid(br):
		var tw_open = _create_tracked_tween().set_parallel(true)
		tw_open.tween_property(bl, "rotation_degrees:y", -32.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_open.tween_property(br, "rotation_degrees:y", 32.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# 2. Shears thrust forward to center along Z
	var tw_thrust = _create_tracked_tween()
	tw_thrust.tween_property(winning_node, "position:z", 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# 3. SNIP SHUT & SLICE!
	tw_thrust.chain().tween_callback(func():
		AudioManager.play_sound("hit")
		AudioManager.play_sound("move_peace")
		ActionVFXManager.shake_camera(0.07, 0.30)
		_spawn_slash_arc(center_world)
		_spawn_clash_ring(center_world, win_color)
		_spawn_paper_cut_fragments(center_world)
	)

	if is_instance_valid(bl) and is_instance_valid(br):
		var tw_snip = _create_tracked_tween().set_parallel(true)
		tw_snip.tween_property(bl, "rotation_degrees:y", 0.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(0.16)
		tw_snip.tween_property(br, "rotation_degrees:y", 0.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(0.16)

	# 4. Paper scroll physically severs into LeftHalf and RightHalf
	var p_left: Node3D = losing_node.get_node_or_null("LeftHalf")
	var p_right: Node3D = losing_node.get_node_or_null("RightHalf")

	if is_instance_valid(p_left) and is_instance_valid(p_right):
		var tw_cut = _create_tracked_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		# Left half separates left, tilts and drifts down
		tw_cut.tween_property(p_left, "position", Vector3(-0.18, -0.015, 0.04), 0.48).set_delay(0.17)
		tw_cut.tween_property(p_left, "rotation_degrees", Vector3(18.0, -28.0, -42.0), 0.48).set_delay(0.17)
		tw_cut.tween_property(p_left, "scale", Vector3(0.5, 0.5, 0.5), 0.48).set_delay(0.17)
		# Right half separates right, tilts and drifts down
		tw_cut.tween_property(p_right, "position", Vector3(0.18, -0.015, 0.04), 0.48).set_delay(0.17)
		tw_cut.tween_property(p_right, "rotation_degrees", Vector3(18.0, 28.0, 42.0), 0.48).set_delay(0.17)
		tw_cut.tween_property(p_right, "scale", Vector3(0.5, 0.5, 0.5), 0.48).set_delay(0.17)
	else:
		var tw_lose = _create_tracked_tween().set_parallel(true)
		tw_lose.tween_property(losing_node, "position:y", 0.04, 0.38).set_delay(0.17)
		tw_lose.tween_property(losing_node, "rotation_degrees:x", 75.0, 0.38).set_delay(0.17)
		tw_lose.tween_property(losing_node, "scale", Vector3(0.2, 0.2, 0.2), 0.38).set_delay(0.17)

	# 5. Winning scissors victory snip flourish
	var tw_flourish = _create_tracked_tween()
	tw_flourish.tween_property(winning_node, "position", Vector3(0, 0.18, 0), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.25)
	tw_flourish.parallel().tween_property(winning_node, "scale", Vector3(1.4, 1.4, 1.4), 0.25)

# --- 3. Clash VFX: Paper Digests Rock (Absorption & Talisman Cocoon) ---
func _play_paper_digest_rock_vfx(center_world: Vector3, winning_node: Node3D, losing_node: Node3D, winner_id: int, win_color: Color) -> void:
	AudioManager.play_sound("move_peace")
	AudioManager.play_sound("tap")

	# 1. Paper scroll ascends majestically above the rock
	var tw_scroll = _create_tracked_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw_scroll.tween_property(winning_node, "position", Vector3(0, 0.28, 0), 0.35)
	tw_scroll.tween_property(winning_node, "scale", Vector3(1.55, 1.55, 1.55), 0.35)
	tw_scroll.tween_property(winning_node, "rotation_degrees:x", 25.0, 0.35)

	# 2. Mystic Talisman Digestion Runes illuminate beneath rock
	_spawn_digestion_runes(arena_center.global_position + Vector3(0, 0.026, 0), win_color)

	# 3. Glowing parchment ribbons wrap around rock
	_spawn_digest_wrapping_ribbons(center_world)

	# 4. Rock trembles and is absorbed/digested into the parchment cocoon
	var tw_rock = _create_tracked_tween()
	for s in range(4):
		tw_rock.tween_property(losing_node, "position:x", randf_range(-0.015, 0.015), 0.04)
	# Rock shrinks and ascends directly into scroll center
	tw_rock.chain().tween_property(losing_node, "position:y", 0.26, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw_rock.parallel().tween_property(losing_node, "scale", Vector3(0.04, 0.04, 0.04), 0.35)
	tw_rock.chain().tween_callback(func():
		AudioManager.play_sound("add_peace")
		ActionVFXManager.shake_camera(0.06, 0.30)
		_spawn_digest_motes(center_world + Vector3(0, 0.12, 0))
		_spawn_clash_ring(center_world + Vector3(0, 0.12, 0), Color(0.35, 1.0, 0.55))
		if is_instance_valid(losing_node):
			losing_node.visible = false
	)

	# 5. Enchanted Scroll seals shut triumphantly
	tw_scroll.chain().tween_property(winning_node, "scale", Vector3(1.35, 1.35, 1.35), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw_scroll.parallel().tween_property(winning_node, "position:y", 0.18, 0.18)

# --- Procedural VFX Mesh Generators ---
func _spawn_selection_burst(world_pos: Vector3, player_color: Color) -> void:
	var burst_root = Node3D.new()
	add_child(burst_root)
	burst_root.global_position = world_pos

	# Expanding Ring
	var ring = MeshInstance3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = 0.08
	torus.outer_radius = 0.11
	torus.rings = 24
	ring.mesh = torus
	var mat_ring = StandardMaterial3D.new()
	mat_ring.albedo_color = player_color
	mat_ring.emission_enabled = true
	mat_ring.emission = player_color
	mat_ring.emission_energy_multiplier = 3.2
	ring.material_override = mat_ring
	burst_root.add_child(ring)

	var tw_ring = _create_tracked_tween().set_parallel(true)
	tw_ring.tween_property(ring, "scale", Vector3(2.4, 1.0, 2.4), 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw_ring.tween_property(mat_ring, "albedo_color:a", 0.0, 0.30)

	# 10 Rising Radiant Sparks
	for i in range(10):
		var spark = MeshInstance3D.new()
		var sph = SphereMesh.new()
		sph.radius = 0.007
		sph.height = 0.014
		spark.mesh = sph
		spark.material_override = mat_ring
		burst_root.add_child(spark)

		var angle: float = float(i) * (TAU / 10.0)
		var dist: float = randf_range(0.08, 0.16)
		var end_pos = Vector3(cos(angle) * dist, randf_range(0.12, 0.28), sin(angle) * dist)
		var tw_sp = _create_tracked_tween()
		tw_sp.tween_property(spark, "position", end_pos, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_sp.parallel().tween_property(spark, "scale", Vector3.ZERO, 0.32)

	get_tree().create_timer(0.40).timeout.connect(burst_root.queue_free)

func _spawn_paper_cut_fragments(world_pos: Vector3) -> void:
	var root = Node3D.new()
	arena_center.add_child(root)
	root.global_position = world_pos

	for i in range(16):
		var scrap = MeshInstance3D.new()
		var box = BoxMesh.new()
		var sx = randf_range(0.015, 0.032)
		var sz = randf_range(0.015, 0.032)
		box.size = Vector3(sx, 0.002, sz)
		scrap.mesh = box
		scrap.material_override = mat_paper_parchment if (i % 2 == 0) else mat_paper_gold_leaf
		root.add_child(scrap)

		var angle = randf_range(0, TAU)
		var dist = randf_range(0.12, 0.36)
		var peak_y = randf_range(0.14, 0.32)
		var mid_pos = Vector3(cos(angle) * dist * 0.5, peak_y, sin(angle) * dist * 0.5)
		var end_pos = Vector3(cos(angle) * dist, -0.04, sin(angle) * dist)

		var tw = _create_tracked_tween()
		tw.tween_property(scrap, "position", mid_pos, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(scrap, "rotation_degrees", Vector3(randf_range(-360, 360), randf_range(-360, 360), randf_range(-360, 360)), 0.65)
		tw.chain().tween_property(scrap, "position", end_pos, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(scrap, "scale", Vector3.ZERO, 0.45)

	get_tree().create_timer(0.70).timeout.connect(root.queue_free)

func _spawn_digestion_runes(world_pos: Vector3, tint: Color) -> void:
	var rune_root = Node3D.new()
	arena_center.add_child(rune_root)
	rune_root.global_position = world_pos

	# Outer Runic Circle
	var circle = MeshInstance3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = 0.16
	torus.outer_radius = 0.18
	torus.rings = 28
	circle.mesh = torus
	circle.material_override = mat_digest_rune
	rune_root.add_child(circle)

	# 6 Radial Talisman Glyph Boxes
	for i in range(6):
		var angle: float = float(i) * (TAU / 6.0)
		var glyph = MeshInstance3D.new()
		var g_box = BoxMesh.new()
		g_box.size = Vector3(0.012, 0.003, 0.045)
		glyph.mesh = g_box
		glyph.material_override = mat_digest_rune
		glyph.position = Vector3(cos(angle) * 0.17, 0.002, sin(angle) * 0.17)
		glyph.rotation = Vector3(0, -angle, 0)
		rune_root.add_child(glyph)

	var tw = _create_tracked_tween().set_parallel(true)
	tw.tween_property(rune_root, "scale", Vector3(1.3, 1.0, 1.3), 0.60)
	tw.tween_property(rune_root, "rotation_degrees:y", 90.0, 0.60)
	tw.chain().tween_property(rune_root, "scale", Vector3.ZERO, 0.20)
	tw.chain().tween_callback(rune_root.queue_free)

func _spawn_digest_wrapping_ribbons(world_pos: Vector3) -> void:
	var ribbon_root = Node3D.new()
	arena_center.add_child(ribbon_root)
	ribbon_root.global_position = world_pos

	for i in range(3):
		var rib = MeshInstance3D.new()
		var torus = TorusMesh.new()
		torus.inner_radius = 0.075 + float(i) * 0.015
		torus.outer_radius = 0.088 + float(i) * 0.015
		torus.rings = 24
		rib.mesh = torus
		rib.material_override = mat_paper_gold_leaf
		rib.rotation_degrees = Vector3(randf_range(-35, 35), float(i) * 60.0, randf_range(-35, 35))
		ribbon_root.add_child(rib)

		var tw = _create_tracked_tween().set_parallel(true)
		tw.tween_property(rib, "rotation_degrees:y", rib.rotation_degrees.y + 360.0, 0.55)
		tw.tween_property(rib, "position:y", 0.10 + float(i) * 0.04, 0.55)
		tw.chain().tween_property(rib, "scale", Vector3.ZERO, 0.18)

	get_tree().create_timer(0.75).timeout.connect(ribbon_root.queue_free)

func _spawn_digest_motes(world_pos: Vector3) -> void:
	var mote_root = Node3D.new()
	arena_center.add_child(mote_root)
	mote_root.global_position = world_pos

	for i in range(14):
		var mote = MeshInstance3D.new()
		var sph = SphereMesh.new()
		sph.radius = 0.009
		sph.height = 0.018
		mote.mesh = sph
		mote.material_override = mat_digest_rune if (i % 2 == 0) else mat_paper_gold_leaf
		mote_root.add_child(mote)

		var angle = randf_range(0, TAU)
		var dist = randf_range(0.08, 0.28)
		var end_pos = Vector3(cos(angle) * dist, randf_range(0.10, 0.35), sin(angle) * dist)
		var tw = _create_tracked_tween()
		tw.tween_property(mote, "position", end_pos, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(mote, "scale", Vector3.ZERO, 0.38)

	get_tree().create_timer(0.45).timeout.connect(mote_root.queue_free)

func _spawn_stone_debris(world_pos: Vector3) -> void:
	var debris_root = Node3D.new()
	arena_center.add_child(debris_root)
	debris_root.global_position = world_pos
	for i in range(14):
		var shard = MeshInstance3D.new()
		var prism = PrismMesh.new()
		var s_size = randf_range(0.018, 0.038)
		prism.size = Vector3(s_size, s_size * 1.4, s_size * 0.8)
		shard.mesh = prism
		shard.material_override = mat_rock_obsidian
		shard.rotation_degrees = Vector3(randf_range(-180, 180), randf_range(-180, 180), randf_range(-180, 180))
		debris_root.add_child(shard)
		var angle = randf_range(0, TAU)
		var dist = randf_range(0.18, 0.42)
		var peak_y = randf_range(0.22, 0.48)
		var end_pos = Vector3(cos(angle) * dist, -0.10, sin(angle) * dist)
		var mid_pos = Vector3(cos(angle) * dist * 0.5, peak_y, sin(angle) * dist * 0.5)
		var tw = _create_tracked_tween()
		tw.tween_property(shard, "position", mid_pos, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(shard, "rotation_degrees", shard.rotation_degrees + Vector3(randf_range(-360, 360), randf_range(-360, 360), 0), 0.55)
		tw.chain().tween_property(shard, "position", end_pos, 0.33).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(shard, "scale", Vector3.ZERO, 0.33)
	get_tree().create_timer(0.65).timeout.connect(debris_root.queue_free)

func _spawn_metallic_sparks(world_pos: Vector3) -> void:
	var sparks_root = Node3D.new()
	arena_center.add_child(sparks_root)
	sparks_root.global_position = world_pos
	for i in range(12):
		var spark = MeshInstance3D.new()
		var sphere = SphereMesh.new()
		sphere.radius = 0.007
		sphere.height = 0.014
		spark.mesh = sphere
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.90, 0.40)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.85, 0.25)
		mat.emission_energy_multiplier = 4.0
		spark.material_override = mat
		sparks_root.add_child(spark)
		var angle = randf_range(0, TAU)
		var dist = randf_range(0.15, 0.38)
		var peak_y = randf_range(0.15, 0.35)
		var end_pos = Vector3(cos(angle) * dist, -0.05, sin(angle) * dist)
		var tw = _create_tracked_tween()
		tw.tween_property(spark, "position", Vector3(cos(angle) * dist * 0.5, peak_y, sin(angle) * dist * 0.5), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.chain().tween_property(spark, "position", end_pos, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(spark, "scale", Vector3.ZERO, 0.24)
	get_tree().create_timer(0.5).timeout.connect(sparks_root.queue_free)

func _spawn_clash_ring(world_pos: Vector3, tint: Color) -> void:
	var ring = MeshInstance3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = 0.04
	torus.outer_radius = 0.07
	torus.rings = 24
	ring.mesh = torus
	var mat = StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 2.0
	ring.material_override = mat
	arena_center.add_child(ring)
	ring.global_position = world_pos
	var tw = _create_tracked_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(3.2, 3.2, 3.2), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.chain().tween_callback(ring.queue_free)

func _spawn_slash_arc(world_pos: Vector3) -> void:
	var slash = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = 0.008
	cyl.bottom_radius = 0.008
	cyl.height = 0.36
	slash.mesh = cyl
	slash.material_override = mat_slash_beam
	arena_center.add_child(slash)
	slash.global_position = world_pos
	slash.rotation_degrees = Vector3(45, 0, 45)
	slash.scale = Vector3(1.0, 0.05, 1.0)
	var tw = _create_tracked_tween()
	tw.tween_property(slash, "scale", Vector3(1.2, 1.2, 1.2), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(slash, "scale", Vector3.ZERO, 0.18)
	tw.tween_callback(slash.queue_free)

func _spawn_victory_halo(parent_node: Node3D, tint: Color) -> void:
	var halo = MeshInstance3D.new()
	var torus = TorusMesh.new()
	torus.inner_radius = 0.08
	torus.outer_radius = 0.10
	torus.rings = 24
	halo.mesh = torus
	var mat = StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 2.4
	halo.material_override = mat
	halo.position = Vector3(0, 0.06, 0)
	parent_node.add_child(halo)
	var tw = _create_tracked_tween().set_loops(3)
	tw.tween_property(halo, "scale", Vector3(1.15, 1.15, 1.15), 0.22)
	tw.tween_property(halo, "scale", Vector3.ONE, 0.22)

func _create_tracked_tween() -> Tween:
	var tw = create_tween()
	_active_tweens.append(tw)
	return tw

func _kill_all_tweens() -> void:
	for tw in _active_tweens:
		if tw and tw.is_valid():
			tw.kill()
	_active_tweens.clear()

func _fa_digits(val: Variant) -> String:
	var s = str(val)
	var fa = ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
	for i in range(10):
		s = s.replace(str(i), fa[i])
	return s
