extends Node3D

signal camera_mode_changed(is_top_down: bool)

@onready var camera: Camera3D = $Camera3D
@onready var board_container: Node3D = $BoardContainer
@onready var candle_light: OmniLight3D = null

# Camera Presets (3D Cafe Fekr Game Lounge Perspective)
const TABLE_TOP_Y: float = -0.35
const CAM_POS_MENU: Vector3 = Vector3(0.0, 1.25, 3.75)
const CAM_ROT_MENU: Vector3 = Vector3(-11.2, 0.0, 0.0)
const MENU_FOV: float = 66.0
const BOARD_FOV: float = 54.0

# Focus points:
# - TARGET_FOCUS: Exact center of the active game board on the green felt tabletop.
# - LOUNGE_FOCUS: Slightly elevated focal point used at lounge angles so the board sits in the
#   lower half of the portrait frame while the 3D Cafe Fekr Game Lounge fills the upper half.
const TARGET_FOCUS: Vector3 = Vector3(0.0, TABLE_TOP_Y, 0.0)
const LOUNGE_FOCUS: Vector3 = Vector3(0.0, 0.35, -0.8)

const ZOOM_DEFAULT: float = 3.25
const ZOOM_MIN: float = 1.95
const ZOOM_MAX: float = 4.10

const YAW_DEFAULT: float = 0.0
const YAW_MIN: float = -0.32
const YAW_MAX: float = 0.32

const PITCH_LOUNGE_REF: float = -0.34 # Wide establishing cafe lounge horizon angle (-19.5 deg)
const PITCH_DEFAULT: float = -0.88    # -50.4 degrees (Low sofreh tabletop angle showing the parlor behind)
const PITCH_MIN: float = -1.420       # -81.4 degrees (Near top-down 3D board inspection angle)
const PITCH_MAX: float = -0.300       # -17.2 degrees (Panoramic lounge view, stays inside the room)

# Cinematic Match Opening Approach (starts wide in the warm cafe parlor, then glides slowly into the desk)
const INTRO_START_DISTANCE: float = 3.55
const INTRO_START_PITCH: float = -0.34
const INTRO_START_YAW: float = 0.065
const INTRO_GLIDE_DURATION: float = 1.85

# Sensitivity
const SENSITIVITY_YAW: float = 0.0035
const SENSITIVITY_PITCH: float = 0.0028
const SENSITIVITY_PINCH: float = 0.0035
const DRAG_THRESHOLD: float = 12.0

# Dynamic State
var is_board_view_active: bool = false
var is_transitioning: bool = false
var is_top_down_view: bool = false
var _camera_tween: Tween = null
var _is_mobile_gpu: bool = false
var _intro_glide_pending: bool = false
var _intro_glide_active: bool = false
var _intro_glide_played_for_board: bool = false
var _intro_glide_elapsed: float = 0.0
var _intro_start_pitch: float = INTRO_START_PITCH
var _intro_start_distance: float = INTRO_START_DISTANCE
var _intro_start_yaw: float = INTRO_START_YAW

func _kill_camera_tween() -> void:
	if _camera_tween and is_instance_valid(_camera_tween):
		_camera_tween.kill()
		_camera_tween = null
	_intro_glide_active = false

# Top-Down 2D Camera Heights (Meters above board center in portrait)
const TOP_DOWN_HEIGHT_DEFAULT: float = 3.45
const TOP_DOWN_HEIGHT_MIN: float = 2.30
const TOP_DOWN_HEIGHT_MAX: float = 5.00
const TOP_DOWN_ZOOM_STEP: float = 0.42
var top_down_target_height: float = TOP_DOWN_HEIGHT_DEFAULT
var top_down_current_height: float = TOP_DOWN_HEIGHT_DEFAULT

var target_distance: float = ZOOM_DEFAULT
var current_distance: float = ZOOM_DEFAULT
var target_yaw: float = YAW_DEFAULT
var current_yaw: float = YAW_DEFAULT
var target_pitch: float = PITCH_DEFAULT
var current_pitch: float = PITCH_DEFAULT

# Input tracking
var _is_dragging: bool = false
var _drag_start_pos: Vector2 = Vector2.ZERO
var _mouse_pressed: bool = false
var _mouse_start_pos: Vector2 = Vector2.ZERO
var _active_touches: Dictionary = {}
var _prev_pinch_dist: float = -1.0
var _last_tap_time: float = 0.0
var _last_tap_pos: Vector2 = Vector2.ZERO

# Active Board, Lounge Backdrop & Animation State
var current_board_node: Node3D = null
var _lounge_root: Node3D = null
var _lounge_backdrop_root: Node3D = null
var _ceiling_root: Node3D = null

var _dynamic_props_root: Node3D = null
var _menu_showcase_root: Node3D = null
var _shared_mats: Dictionary = {}

var _menu_sway_time: float = 0.0
var _menu_parallax_target: Vector2 = Vector2.ZERO
var _menu_parallax_current: Vector2 = Vector2.ZERO

var _steam_wisps: Array[MeshInstance3D] = []
var _steam_base_positions: Array[Vector3] = []
var _steam_phases: Array[float] = []
var _lounge_anim_time: float = 0.0
var _steam_step_accum: float = 0.0
var _side_lamp_light: OmniLight3D = null
var _board_node_added_connected: bool = false
var _baked_bucket_mats: Dictionary = {}
var _window_vista_mat: StandardMaterial3D = null
var _last_window_view_idx: int = -1
var _carpet_mat: StandardMaterial3D = null
var _last_carpet_idx: int = -1

# Interactive Cafe Environment Props (Zero-Physics Ray-Sphere Picking + Tweens)
var _interactive_props: Array[Dictionary] = []
var _prop_tweens: Dictionary = {}
var _last_prop_interact_ms: int = 0
var _desk_lamp_shade_mat: StandardMaterial3D = null
var _left_lamp_shade_mat: StandardMaterial3D = null
var _right_lantern_glow_mat: StandardMaterial3D = null
var _desk_lamp_glow_pool: MeshInstance3D = null
var _right_lantern_glow_pool: MeshInstance3D = null
var _warm_glow_pool_mat: StandardMaterial3D = null
var _desk_lamp_on: bool = true
var _left_lamp_on: bool = true
var _right_lantern_on: bool = true
var _window_door_left: Node3D = null
var _window_door_right: Node3D = null
var _window_doors_open: bool = false
var _khatam_lid_pivot: Node3D = null
var _khatam_box_open: bool = false
var _armillary_rings_pivot: Node3D = null
var _clock_hands_pivot: Node3D = null
var _samovar_teapot_pivot: Node3D = null
var _hero_book_pivot: Node3D = null
var _hero_book_pulled: bool = false

const WINDOW_VIEW_TEXTURES: Array[String] = [
	"persian_window_view.jpg",
	"persian_window_rain.jpg",
	"persian_window_garden.jpg",
	"persian_window_snow.jpg",
	"persian_window_sunset.jpg"
]

const CARPET_TEXTURES: Array[String] = [
	"persian_carpet.jpg",
	"persian_carpet_isfahan.jpg",
	"persian_carpet_tabriz.jpg",
	"persian_carpet_shiraz.jpg",
	"persian_carpet_kerman.jpg"
]


func _ready() -> void:
	add_to_group("cafe_table")
	_is_mobile_gpu = GameManager.is_mobile or OS.has_feature("mobile") or (OS.get_name() in ["Android", "iOS"])
	if camera:
		camera.fov = MENU_FOV

	_build_luxury_game_environment()
	_build_menu_showcase()
	update_player_chairs(2)

	if _is_mobile_gpu:
		# Mobile GPU: keep the warm parlor lit by the sun + ambient, skip real-time shadows.
		if has_node("SunLight"):
			var sun_mob: DirectionalLight3D = get_node("SunLight") as DirectionalLight3D
			if sun_mob:
				sun_mob.shadow_enabled = false
				sun_mob.light_energy = 1.05

	var static_paths: Array[String] = [
		"FloorMesh", "TableRoot/TableMat"
	]
	for m_path: String in static_paths:
		if has_node(m_path):
			var n: Node = get_node(m_path)
			if n is GeometryInstance3D:
				(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if NetworkManager and NetworkManager.has_signal("game_data_received") and not NetworkManager.game_data_received.is_connected(_on_cafe_game_data_received):
		NetworkManager.game_data_received.connect(_on_cafe_game_data_received)

	transition_to_menu_view(0.1)

func _on_cafe_game_data_received(_payload: Dictionary) -> void:
	update_player_chairs(_get_active_player_count())


func _process(delta: float) -> void:
	if not visible or not is_inside_tree():
		return
	if _mouse_pressed and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_mouse_pressed = false
		_is_dragging = false

	if _intro_glide_active:
		_intro_glide_elapsed += delta

	if _intro_glide_pending:
		if not _is_start_overlay_covering_screen():
			play_desk_approach_intro(INTRO_GLIDE_DURATION)
		else:
			_menu_sway_time += delta * 0.28
			current_yaw = _intro_start_yaw + sin(_menu_sway_time) * 0.014
			current_pitch = _intro_start_pitch + cos(_menu_sway_time * 0.7) * 0.006
			current_distance = _intro_start_distance
			_apply_orbit_transform()

	if is_board_view_active and not is_transitioning:
		if is_top_down_view:
			if absf(top_down_current_height - top_down_target_height) > 0.001:
				top_down_current_height = lerpf(top_down_current_height, top_down_target_height, 10.0 * delta)
				camera.position = Vector3(TARGET_FOCUS.x, TARGET_FOCUS.y + top_down_current_height, TARGET_FOCUS.z)
				camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		else:
			if absf(current_yaw - target_yaw) > 0.002 or absf(current_pitch - target_pitch) > 0.002 or absf(current_distance - target_distance) > 0.002:
				current_yaw = lerpf(current_yaw, target_yaw, 10.0 * delta)
				current_pitch = lerpf(current_pitch, target_pitch, 10.0 * delta)
				current_distance = lerpf(current_distance, target_distance, 10.0 * delta)
				_apply_orbit_transform()

	if not is_board_view_active and not is_transitioning and not _intro_glide_pending:
		_menu_sway_time += delta * 0.35
		var sway_x: float = sin(_menu_sway_time) * 0.035
		var sway_y: float = cos(_menu_sway_time * 0.65) * 0.018
		_menu_parallax_current = _menu_parallax_current.lerp(_menu_parallax_target, 5.0 * delta)
		camera.position = CAM_POS_MENU + Vector3(sway_x + _menu_parallax_current.x, sway_y + _menu_parallax_current.y, 0.0)
		camera.look_at(LOUNGE_FOCUS, Vector3.UP)
		camera.fov = MENU_FOV

	# Animate rising porcelain teacup steam wisps only in 3D view (throttled for mobile efficiency)
	if not is_top_down_view and not _steam_wisps.is_empty():
		_lounge_anim_time += delta
		_steam_step_accum += delta
		if not _is_mobile_gpu or _steam_step_accum >= 0.045:
			_steam_step_accum = 0.0
			for i: int in range(_steam_wisps.size()):
				var wisp: MeshInstance3D = _steam_wisps[i]
				if not is_instance_valid(wisp):
					continue
				var base_p: Vector3 = _steam_base_positions[i]
				var phase: float = _steam_phases[i]
				var cyc: float = fmod(_lounge_anim_time * 0.40 + phase, 1.0)
				var rise_y: float = cyc * 0.20
				var curl_x: float = sin(_lounge_anim_time * 1.7 + phase * 6.28) * (0.007 + cyc * 0.015)
				var curl_z: float = cos(_lounge_anim_time * 1.3 + phase * 6.28) * (0.005 + cyc * 0.010)
				wisp.position = base_p + Vector3(curl_x, rise_y, curl_z)
				var s_xy: float = 0.75 + cyc * 0.90
				var s_y: float = 0.85 + sin(cyc * PI) * 0.60
				wisp.scale = Vector3(s_xy, s_y, s_xy)


func _get_orbit_focus_for_pitch(pitch_rad: float) -> Vector3:
	var t_lounge: float = clampf((pitch_rad - (-0.82)) / (PITCH_LOUNGE_REF - (-0.82)), 0.0, 1.0)
	return TARGET_FOCUS.lerp(LOUNGE_FOCUS, t_lounge)


func _apply_orbit_transform() -> void:
	var focus: Vector3 = _get_orbit_focus_for_pitch(current_pitch)
	var cos_pitch: float = cos(-current_pitch)
	var sin_pitch: float = sin(-current_pitch)

	var cam_x: float = focus.x + current_distance * sin(current_yaw) * cos_pitch
	var cam_y: float = focus.y + current_distance * sin_pitch
	var cam_z: float = focus.z + current_distance * cos(current_yaw) * cos_pitch

	camera.position = Vector3(cam_x, cam_y, cam_z)
	camera.look_at(focus, Vector3.UP)


func _sync_2d_3d_visibility_and_lighting(top_down: bool) -> void:
	# In 2D Top-Down mode:
	# 1. Hide distant wall/bookcase backdrop outside the top-down frustum to maximize mobile FPS.
	# 2. Keep lighting completely even and glare-free so the board is 100% crisp and easy to read.
	if _lounge_backdrop_root and is_instance_valid(_lounge_backdrop_root):
		_lounge_backdrop_root.visible = not top_down
	if _ceiling_root and is_instance_valid(_ceiling_root):
		_ceiling_root.visible = not top_down

	if has_node("TableLampLight"):
		var tl: OmniLight3D = get_node("TableLampLight") as OmniLight3D
		if tl:
			tl.light_specular = 0.0
			tl.light_energy = 0.55 if top_down else 1.15

	if has_node("SunLight"):
		var sun: DirectionalLight3D = get_node("SunLight") as DirectionalLight3D
		if sun:
			sun.light_specular = 0.05 if top_down else (0.16 if _is_mobile_gpu else 0.20)


# --- Dynamic Player Chairs Management (2, 3, or 4 Players) ---

func _get_active_player_count() -> int:
	var count: int = 2
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm and "match_players" in gm:
		var mp: Variant = gm.get("match_players")
		if typeof(mp) == TYPE_ARRAY:
			var arr_sz: int = (mp as Array).size()
			if arr_sz >= 2:
				count = arr_sz
	if current_board_node and is_instance_valid(current_board_node):
		if "total_players" in current_board_node:
			var tp: int = int(current_board_node.get("total_players"))
			if tp > count:
				count = tp
		elif "player_count" in current_board_node:
			var pc: int = int(current_board_node.get("player_count"))
			if pc > count:
				count = pc
	return clampi(count, 2, 4)


func set_player_chair_count(_count: int) -> void:
	pass


func update_player_chairs(_player_count: int = -1) -> void:
	pass


func randomize_chair_style() -> void:
	pass


# --- Camera Transitions ---

func _is_start_overlay_covering_screen() -> bool:
	var parent_node: Node = get_parent()
	if not is_instance_valid(parent_node):
		return false
	var hud: Node = parent_node.get_node_or_null("CanvasLayer/BaseGameHUD")
	if not is_instance_valid(hud):
		return false
	var overlay: Control = hud.get_node_or_null("StartGameOverlay") as Control
	return is_instance_valid(overlay) and overlay.visible


func _resolve_board_camera_framing() -> Dictionary:
	var desired_pitch: float = PITCH_DEFAULT
	var desired_dist: float = ZOOM_DEFAULT
	var has_custom_dist: bool = false

	if current_board_node and is_instance_valid(current_board_node):
		if "camera_pitch" in current_board_node:
			var bp: float = float(current_board_node.get("camera_pitch"))
			if bp >= PITCH_MIN and bp <= PITCH_MAX:
				desired_pitch = bp
		if "camera_distance" in current_board_node:
			var bd: float = float(current_board_node.get("camera_distance"))
			if bd >= ZOOM_MIN and bd <= ZOOM_MAX:
				desired_dist = bd
				has_custom_dist = true

	# Add subtle framing cushion on extra-tall portrait screens (e.g. 9:19.5) so wide boards never clip horizontally
	var vp: Viewport = get_viewport()
	if vp and not has_custom_dist:
		var vp_size: Vector2 = vp.get_visible_rect().size
		if vp_size.y > 0.0:
			var aspect: float = vp_size.x / vp_size.y
			if aspect < 0.54:
				var extra_pull: float = clampf((0.54 - aspect) * 1.45, 0.0, 0.20)
				desired_dist += extra_pull

	desired_pitch = clampf(desired_pitch, _get_effective_pitch_min(), PITCH_MAX)
	desired_dist = clampf(desired_dist, ZOOM_MIN, ZOOM_MAX)
	return {"pitch": desired_pitch, "distance": desired_dist}


func _should_start_in_top_down_view() -> bool:
	if current_board_node and is_instance_valid(current_board_node):
		if "start_in_2d_view" in current_board_node:
			return bool(current_board_node.get("start_in_2d_view"))
	return false


func _resolve_top_down_height() -> float:
	var desired_h: float = TOP_DOWN_HEIGHT_DEFAULT
	if current_board_node and is_instance_valid(current_board_node):
		if "top_down_camera_height" in current_board_node:
			var bh: float = float(current_board_node.get("top_down_camera_height"))
			if bh >= TOP_DOWN_HEIGHT_MIN and bh <= TOP_DOWN_HEIGHT_MAX:
				desired_h = bh

	# Scale height proportionally on narrower portrait screens (aspect < 9:16) so wide boards stay fully visible
	var vp: Viewport = get_viewport()
	if vp:
		var vp_size: Vector2 = vp.get_visible_rect().size
		if vp_size.y > 0.0:
			var aspect: float = vp_size.x / vp_size.y
			if aspect < 0.5625:
				desired_h *= 0.5625 / maxf(aspect, 0.42)

	return clampf(desired_h, TOP_DOWN_HEIGHT_MIN, TOP_DOWN_HEIGHT_MAX)


func _apply_intro_glide_progress(t: float) -> void:
	# Smooth curved spherical dolly-in & downward tilt from the wide cafe parlor toward the gaming desk
	var s_pos: float = clampf(t, 0.0, 1.0)
	# Pitch tilts gently a touch later so you first glide closer across the warm lounge before settling onto the board
	var s_pitch: float = clampf(pow(s_pos, 0.92), 0.0, 1.0)
	current_distance = lerpf(_intro_start_distance, target_distance, s_pos)
	current_pitch = lerpf(_intro_start_pitch, target_pitch, s_pitch)
	current_yaw = lerpf(_intro_start_yaw, target_yaw, s_pos)
	camera.fov = lerpf(MENU_FOV, BOARD_FOV, s_pos)
	_apply_orbit_transform()


func _cancel_intro_glide_for_user_input() -> void:
	if not _intro_glide_active:
		return
	_kill_camera_tween()
	is_transitioning = false
	is_board_view_active = true
	_intro_glide_pending = false
	target_distance = current_distance
	target_pitch = current_pitch
	target_yaw = current_yaw
	camera.fov = BOARD_FOV


func transition_to_menu_view(duration: float = 1.0) -> void:
	_kill_camera_tween()
	_intro_glide_pending = false
	_intro_glide_played_for_board = false
	is_board_view_active = false
	set_menu_showcase_visible(true)
	is_transitioning = true
	is_top_down_view = false
	_sync_2d_3d_visibility_and_lighting(false)
	camera_mode_changed.emit(false)
	_camera_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_camera_tween.tween_property(camera, "position", CAM_POS_MENU, duration)
	_camera_tween.tween_property(camera, "rotation_degrees", CAM_ROT_MENU, duration)
	_camera_tween.tween_property(camera, "fov", MENU_FOV, duration)
	_camera_tween.chain().tween_callback(func() -> void:
		is_transitioning = false
		_camera_tween = null
	)


func transition_to_board_view(duration: float = INTRO_GLIDE_DURATION) -> void:
	_kill_camera_tween()
	set_menu_showcase_visible(false)
	camera.fov = BOARD_FOV
	update_player_chairs(_get_active_player_count())

	var framing: Dictionary = _resolve_board_camera_framing()
	target_pitch = float(framing["pitch"])
	target_distance = float(framing["distance"])
	target_yaw = YAW_DEFAULT

	var resolved_2d_h: float = _resolve_top_down_height()
	top_down_target_height = resolved_2d_h
	top_down_current_height = resolved_2d_h

	if _should_start_in_top_down_view():
		is_top_down_view = true
		_sync_2d_3d_visibility_and_lighting(true)
		if _lounge_backdrop_root and is_instance_valid(_lounge_backdrop_root):
			_lounge_backdrop_root.visible = true
		camera_mode_changed.emit(true)

		current_distance = target_distance
		current_pitch = target_pitch
		current_yaw = target_yaw
		camera.position = Vector3(TARGET_FOCUS.x, TARGET_FOCUS.y + top_down_current_height, TARGET_FOCUS.z)
		camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)

		_intro_glide_pending = false
		_intro_glide_played_for_board = true
		_intro_glide_active = false
		is_board_view_active = true
		is_transitioning = false
		return

	is_top_down_view = false
	_sync_2d_3d_visibility_and_lighting(false)
	camera_mode_changed.emit(is_top_down_view)

	# Establish the wide warm Cafe Parlor pose first so the camera always smoothly closes in toward the desk
	_intro_start_distance = maxf(INTRO_START_DISTANCE, target_distance + 0.72)
	_intro_start_pitch = INTRO_START_PITCH
	_intro_start_yaw = INTRO_START_YAW
	current_distance = _intro_start_distance
	current_pitch = _intro_start_pitch
	current_yaw = _intro_start_yaw
	_apply_orbit_transform()

	_intro_glide_played_for_board = false
	if _is_start_overlay_covering_screen():
		# Hold the atmospheric wide parlor shot behind the countdown dialog, then glide smoothly in when it reveals!
		_intro_glide_pending = true
		is_board_view_active = false
		is_transitioning = false
	else:
		_intro_glide_pending = false
		play_desk_approach_intro(duration)


func play_desk_approach_intro(duration: float = INTRO_GLIDE_DURATION) -> void:
	if _intro_glide_played_for_board and not _intro_glide_pending:
		return
	if is_top_down_view:
		_intro_glide_pending = false
		_intro_glide_played_for_board = true
		return

	_kill_camera_tween()
	_intro_glide_pending = false
	_intro_glide_played_for_board = true
	_intro_glide_active = true
	_intro_glide_elapsed = 0.0
	is_transitioning = true
	is_board_view_active = false

	# Capture current wide parlor pose as start; destination stays live on target_* so board overrides land seamlessly
	_intro_start_distance = current_distance
	_intro_start_pitch = current_pitch
	_intro_start_yaw = current_yaw

	var glide_dur: float = clampf(duration, 0.9, 2.6)
	_camera_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_method(_apply_intro_glide_progress, 0.0, 1.0, glide_dur)
	_camera_tween.tween_callback(func() -> void:
		current_distance = target_distance
		current_pitch = target_pitch
		current_yaw = target_yaw
		camera.fov = BOARD_FOV
		_apply_orbit_transform()
		_intro_glide_active = false
		is_board_view_active = true
		is_transitioning = false
		_camera_tween = null
	)


# --- Board Spawning & Lifecycle ---

func spawn_board(board_packed_scene: PackedScene) -> Node3D:
	clear_board()
	randomize_window_view()
	randomize_carpet()
	randomize_chair_style()
	set_menu_showcase_visible(false)
	is_top_down_view = false
	_sync_2d_3d_visibility_and_lighting(false)
	camera_mode_changed.emit(false)
	if board_packed_scene:
		current_board_node = board_packed_scene.instantiate() as Node3D
		board_container.add_child(current_board_node)
		if _is_mobile_gpu:
			_optimize_board_for_mobile(current_board_node)
			call_deferred("_optimize_board_for_mobile", current_board_node)
			_set_mobile_board_watcher_active(true)
		var g_type: String = ""
		if "game_type" in current_board_node:
			g_type = str(current_board_node.get("game_type"))
		if g_type == "":
			var gm: Node = get_node_or_null("/root/GameManager")
			if gm and "current_game_type" in gm:
				g_type = str(gm.get("current_game_type"))
		populate_props_for_game(g_type)
		update_player_chairs(_get_active_player_count())
		transition_to_board_view(INTRO_GLIDE_DURATION)
	return current_board_node


func clear_board() -> void:
	_kill_camera_tween()
	_intro_glide_pending = false
	_intro_glide_played_for_board = false
	_set_mobile_board_watcher_active(false)
	if current_board_node and is_instance_valid(current_board_node):
		if current_board_node.has_method("_disconnect_network_signals"):
			current_board_node.call("_disconnect_network_signals")
		if current_board_node.has_method("cleanup_board"):
			current_board_node.call("cleanup_board")
		if current_board_node.get_parent():
			current_board_node.get_parent().remove_child(current_board_node)
		current_board_node.queue_free()
		current_board_node = null


func _exit_tree() -> void:
	_set_mobile_board_watcher_active(false)


func reset_table_state() -> void:
	_kill_camera_tween()
	_intro_glide_pending = false
	_intro_glide_played_for_board = false
	is_board_view_active = false
	is_transitioning = false
	is_top_down_view = false
	_sync_2d_3d_visibility_and_lighting(false)
	top_down_target_height = TOP_DOWN_HEIGHT_DEFAULT
	top_down_current_height = TOP_DOWN_HEIGHT_DEFAULT
	target_distance = ZOOM_DEFAULT
	current_distance = ZOOM_DEFAULT
	target_yaw = YAW_DEFAULT
	current_yaw = YAW_DEFAULT
	target_pitch = PITCH_DEFAULT
	current_pitch = PITCH_DEFAULT
	update_player_chairs(2)
	camera_mode_changed.emit(false)
	set_opponent_thinking(false)


# --- Public Camera Control API (for HUD or Gestures) ---

func toggle_top_down_view() -> void:
	set_top_down_view(not is_top_down_view)


func set_top_down_view(enabled: bool, duration: float = 0.55) -> void:
	if is_top_down_view == enabled:
		return
	_kill_camera_tween()
	_intro_glide_pending = false
	_intro_glide_played_for_board = true
	is_top_down_view = enabled
	if not is_top_down_view:
		_sync_2d_3d_visibility_and_lighting(false)
	else:
		# Soften lighting immediately so top-down transition has zero glare
		_sync_2d_3d_visibility_and_lighting(true)
		if _lounge_backdrop_root and is_instance_valid(_lounge_backdrop_root):
			_lounge_backdrop_root.visible = true

	camera_mode_changed.emit(is_top_down_view)
	is_transitioning = true

	var end_pos: Vector3 = Vector3.ZERO
	var end_rot_deg: Vector3 = Vector3.ZERO

	if is_top_down_view:
		top_down_current_height = top_down_target_height
		end_pos = Vector3(TARGET_FOCUS.x, TARGET_FOCUS.y + top_down_target_height, TARGET_FOCUS.z)
		end_rot_deg = Vector3(-90.0, 0.0, 0.0)
	else:
		var focus: Vector3 = _get_orbit_focus_for_pitch(target_pitch)
		var cos_pitch: float = cos(-target_pitch)
		var sin_pitch: float = sin(-target_pitch)
		end_pos = Vector3(
			focus.x + target_distance * sin(target_yaw) * cos_pitch,
			focus.y + target_distance * sin_pitch,
			focus.z + target_distance * cos(target_yaw) * cos_pitch
		)
		var look_dir: Vector3 = focus - end_pos
		if look_dir.length_squared() > 1e-8:
			var look_basis: Basis = Basis.looking_at(look_dir.normalized(), Vector3.UP)
			end_rot_deg = look_basis.get_euler() * (180.0 / PI)
		else:
			end_rot_deg = camera.rotation_degrees

	_camera_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_camera_tween.tween_property(camera, "position", end_pos, duration)
	_camera_tween.tween_property(camera, "rotation_degrees", end_rot_deg, duration)
	_camera_tween.chain().tween_callback(func() -> void:
		is_transitioning = false
		_camera_tween = null
		_sync_2d_3d_visibility_and_lighting(is_top_down_view)
	)


func reset_camera_orbit() -> void:
	top_down_target_height = _resolve_top_down_height()
	var framing: Dictionary = _resolve_board_camera_framing()
	target_yaw = YAW_DEFAULT
	target_pitch = float(framing["pitch"])
	target_distance = float(framing["distance"])


func zoom_in(step: float = 0.28) -> void:
	if is_top_down_view:
		top_down_target_height = clampf(top_down_target_height - TOP_DOWN_ZOOM_STEP, TOP_DOWN_HEIGHT_MIN, TOP_DOWN_HEIGHT_MAX)
	else:
		target_distance = clampf(target_distance - step, ZOOM_MIN, ZOOM_MAX)


func zoom_out(step: float = 0.28) -> void:
	if is_top_down_view:
		top_down_target_height = clampf(top_down_target_height + TOP_DOWN_ZOOM_STEP, TOP_DOWN_HEIGHT_MIN, TOP_DOWN_HEIGHT_MAX)
	else:
		target_distance = clampf(target_distance + step, ZOOM_MIN, ZOOM_MAX)


# --- Table Callbacks ---

func update_opponent_avatar(_avatar_id: int) -> void:
	pass

func update_hand_colors() -> void:
	pass

func set_opponent_thinking(_thinking: bool) -> void:
	pass

func play_opponent_reaction() -> void:
	pass

func animate_place_piece(_user_id: int, _target_world_pos: Vector3, _piece_node: Node3D, on_dropped: Callable) -> void:
	if on_dropped.is_valid():
		on_dropped.call()

func populate_props_for_game(_game_type: String = "") -> void:
	pass

func set_menu_parallax(normalized_offset: Vector2) -> void:
	_menu_parallax_target = Vector2(normalized_offset.x * 0.10, -normalized_offset.y * 0.06)

func set_menu_showcase_visible(_vis: bool) -> void:
	if _menu_showcase_root and is_instance_valid(_menu_showcase_root):
		_menu_showcase_root.visible = false

func _build_menu_showcase() -> void:
	if _menu_showcase_root and is_instance_valid(_menu_showcase_root):
		_menu_showcase_root.queue_free()
		_menu_showcase_root = null


# --- Input Handling for Orbit & Zoom ---

func _is_board_consuming_input() -> bool:
	if not current_board_node or not is_instance_valid(current_board_node):
		return false
	if current_board_node.has_method("is_interacting_with_piece") and bool(current_board_node.call("is_interacting_with_piece")):
		return true
	if "is_dragging_piece" in current_board_node and bool(current_board_node.get("is_dragging_piece")):
		return true
	return false


func _get_effective_pitch_min() -> float:
	var p_min: float = PITCH_MIN
	if current_board_node and is_instance_valid(current_board_node) and "camera_pitch" in current_board_node:
		p_min = minf(p_min, float(current_board_node.get("camera_pitch")) - 0.05)
	return p_min


func _unhandled_input(event: InputEvent) -> void:
	if _intro_glide_active and _intro_glide_elapsed >= 0.25:
		if event is InputEventScreenDrag:
			var sd: InputEventScreenDrag = event as InputEventScreenDrag
			_cancel_intro_glide_for_user_input()
			_active_touches[sd.index] = sd.position
			if _active_touches.size() == 1:
				_drag_start_pos = sd.position
				_is_dragging = true
		elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			_cancel_intro_glide_for_user_input()
			_mouse_pressed = true
			_mouse_start_pos = mm.position
			_is_dragging = true
		elif event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				_cancel_intro_glide_for_user_input()
	if not is_board_view_active or is_transitioning:
		return
	if _is_board_consuming_input():
		_mouse_pressed = false
		_is_dragging = false
		_active_touches.clear()
		_prev_pinch_dist = -1.0
		return

	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		zoom_in(0.25)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		zoom_out(0.25)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_mouse_pressed = true
			_mouse_start_pos = event.position
			_is_dragging = false
		else:
			var was_clean_tap: bool = _mouse_pressed and not _is_dragging and event.position.distance_to(_mouse_start_pos) <= DRAG_THRESHOLD
			_mouse_pressed = false
			_is_dragging = false
			if was_clean_tap:
				_try_interact_with_cafe_prop(event.position)


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if is_top_down_view:
		return
	if _mouse_pressed:
		if not _is_dragging:
			if event.position.distance_to(_mouse_start_pos) > DRAG_THRESHOLD:
				_is_dragging = true
		if _is_dragging:
			target_yaw -= event.relative.x * SENSITIVITY_YAW
			target_pitch -= event.relative.y * SENSITIVITY_PITCH
			target_yaw = clampf(target_yaw, YAW_MIN, YAW_MAX)
			target_pitch = clampf(target_pitch, _get_effective_pitch_min(), PITCH_MAX)


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_active_touches[event.index] = event.position
		if _active_touches.size() == 1:
			_drag_start_pos = event.position
			_is_dragging = false
		elif _active_touches.size() == 2:
			var pts: Array = _active_touches.values()
			var p0: Vector2 = pts[0] as Vector2
			var p1: Vector2 = pts[1] as Vector2
			_prev_pinch_dist = p0.distance_to(p1)
	else:
		var was_single_tap: bool = (_active_touches.size() == 1 and not _is_dragging and event.position.distance_to(_drag_start_pos) <= DRAG_THRESHOLD)
		_active_touches.erase(event.index)
		if _active_touches.size() < 2:
			_prev_pinch_dist = -1.0
		if _active_touches.is_empty():
			_is_dragging = false
			if was_single_tap:
				_try_interact_with_cafe_prop(event.position)


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if not _active_touches.has(event.index):
		return
	_active_touches[event.index] = event.position
	if _active_touches.size() >= 2:
		var pts: Array = _active_touches.values()
		var p0: Vector2 = pts[0] as Vector2
		var p1: Vector2 = pts[1] as Vector2
		var current_dist: float = p0.distance_to(p1)
		if _prev_pinch_dist > 0.0:
			var delta_dist: float = current_dist - _prev_pinch_dist
			if is_top_down_view:
				top_down_target_height = clampf(top_down_target_height - delta_dist * 0.0055, TOP_DOWN_HEIGHT_MIN, TOP_DOWN_HEIGHT_MAX)
			else:
				target_distance = clampf(target_distance - delta_dist * SENSITIVITY_PINCH, ZOOM_MIN, ZOOM_MAX)
		_prev_pinch_dist = current_dist
	else:
		if is_top_down_view:
			return
		if not _is_dragging:
			if event.position.distance_to(_drag_start_pos) > DRAG_THRESHOLD:
				_is_dragging = true
		if _is_dragging:
			target_yaw -= event.relative.x * SENSITIVITY_YAW
			target_pitch -= event.relative.y * SENSITIVITY_PITCH
			target_yaw = clampf(target_yaw, YAW_MIN, YAW_MAX)
			target_pitch = clampf(target_pitch, _get_effective_pitch_min(), PITCH_MAX)


# ============================================================================
# MOBILE-OPTIMIZED 3D "CAFE FEKR GAME LOUNGE" ENVIRONMENT BUILDER
# ============================================================================

func _set_mobile_board_watcher_active(active: bool) -> void:
	if not is_inside_tree():
		_board_node_added_connected = false
		return
	var tree: SceneTree = get_tree()
	if not tree:
		return
	if active and _is_mobile_gpu:
		if not _board_node_added_connected:
			if not tree.node_added.is_connected(_on_tree_node_added):
				tree.node_added.connect(_on_tree_node_added)
			_board_node_added_connected = true
	else:
		if _board_node_added_connected or tree.node_added.is_connected(_on_tree_node_added):
			if tree.node_added.is_connected(_on_tree_node_added):
				tree.node_added.disconnect(_on_tree_node_added)
			_board_node_added_connected = false


func _on_tree_node_added(node: Node) -> void:
	if not _is_mobile_gpu or not is_instance_valid(board_container) or not is_instance_valid(current_board_node):
		return
	if not (node is GeometryInstance3D or node is Area3D):
		return
	if not board_container.is_ancestor_of(node):
		return
	_optimize_single_node_for_mobile(node)


func _optimize_single_node_for_mobile(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node.has_meta("_mob_opt"):
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null:
			call_deferred("_optimize_mesh_instance_deferred", mi)
		else:
			_optimize_primitive_mesh_for_mobile(mi.mesh)
			mi.set_meta("_mob_opt", true)
	elif node is Area3D:
		node.set_meta("_mob_opt", true)
		call_deferred("_optimize_area3d_deferred", node as Area3D)


func _optimize_mesh_instance_deferred(mi: MeshInstance3D) -> void:
	if not is_instance_valid(mi):
		return
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mi.mesh != null:
		_optimize_primitive_mesh_for_mobile(mi.mesh)
		mi.set_meta("_mob_opt", true)


func _optimize_area3d_deferred(area: Area3D) -> void:
	if not is_instance_valid(area):
		return
	# On touch mobile, disable automatic mouse-hover ray-picking on Area3Ds that don't handle input_event clicks.
	# Physics space intersect_ray() used by board _unhandled_input() is completely unaffected.
	if area.get_signal_connection_list("input_event").is_empty():
		area.input_ray_pickable = false


func _optimize_primitive_mesh_for_mobile(mesh_res: Mesh) -> void:
	if mesh_res is SphereMesh:
		var sm: SphereMesh = mesh_res as SphereMesh
		if sm.radial_segments > 14 or sm.rings > 7:
			sm.radial_segments = mini(sm.radial_segments, 12)
			sm.rings = mini(sm.rings, 6)
	elif mesh_res is CylinderMesh:
		var cm: CylinderMesh = mesh_res as CylinderMesh
		if cm.radial_segments > 16 or cm.rings > 1:
			cm.radial_segments = mini(cm.radial_segments, 14)
			cm.rings = 1
	elif mesh_res is TorusMesh:
		var tm: TorusMesh = mesh_res as TorusMesh
		if tm.rings > 18 or tm.ring_segments > 10:
			tm.rings = mini(tm.rings, 16)
			tm.ring_segments = mini(tm.ring_segments, 8)
	elif mesh_res is CapsuleMesh:
		var cap: CapsuleMesh = mesh_res as CapsuleMesh
		if cap.radial_segments > 14 or cap.rings > 4:
			cap.radial_segments = mini(cap.radial_segments, 12)
			cap.rings = mini(cap.rings, 4)


func _optimize_board_for_mobile(node: Node) -> void:
	if not _is_mobile_gpu or not is_instance_valid(node):
		return
	_optimize_single_node_for_mobile(node)
	for ch: Node in node.get_children():
		_optimize_board_for_mobile(ch)


func _collect_static_meshes_recursive(node: Node, root_ref: Node3D, out_list: Array[MeshInstance3D]) -> void:
	if node != root_ref and node.has_meta("skip_bake"):
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.visible and mi.mesh != null and not mi.has_meta("skip_bake"):
			out_list.append(mi)
	for ch: Node in node.get_children():
		_collect_static_meshes_recursive(ch, root_ref, out_list)


func _compute_relative_transform(leaf: Node3D, ancestor: Node3D) -> Transform3D:
	var xf: Transform3D = leaf.transform
	var p: Node = leaf.get_parent()
	while p != null and p != ancestor:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


func _get_baked_bucket_info(mat: Material) -> Dictionary:
	if mat == null:
		return {"key": "null", "mat": null, "color": Color.WHITE, "uv_scale": Vector2.ONE}
	if not (mat is StandardMaterial3D):
		return {"key": "raw_%d" % mat.get_instance_id(), "mat": mat, "color": Color.WHITE, "uv_scale": Vector2.ONE}
	var sm: StandardMaterial3D = mat as StandardMaterial3D
	if _window_vista_mat != null and sm == _window_vista_mat:
		return {"key": "window_vista", "mat": _window_vista_mat, "color": Color.WHITE, "uv_scale": Vector2.ONE}
	if _carpet_mat != null and sm == _carpet_mat:
		return {"key": "floor_carpet", "mat": _carpet_mat, "color": Color.WHITE, "uv_scale": Vector2.ONE}
	if _desk_lamp_shade_mat != null and sm == _desk_lamp_shade_mat:
		return {"key": "desk_lamp_shade", "mat": _desk_lamp_shade_mat, "color": Color.WHITE, "uv_scale": Vector2.ONE}
	if _left_lamp_shade_mat != null and sm == _left_lamp_shade_mat:
		return {"key": "left_lamp_shade", "mat": _left_lamp_shade_mat, "color": Color.WHITE, "uv_scale": Vector2.ONE}
	if _right_lantern_glow_mat != null and sm == _right_lantern_glow_mat:
		return {"key": "right_lantern_glow", "mat": _right_lantern_glow_mat, "color": Color.WHITE, "uv_scale": Vector2.ONE}
	if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return {"key": "raw_%d" % sm.get_instance_id(), "mat": sm, "color": Color.WHITE, "uv_scale": Vector2.ONE}

	if sm.albedo_texture != null and sm.emission_enabled:
		var k_tex_em: String = "vc_tex_em_%d" % sm.albedo_texture.get_instance_id()
		if not _baked_bucket_mats.has(k_tex_em):
			var bm_te: StandardMaterial3D = StandardMaterial3D.new()
			bm_te.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			bm_te.albedo_texture = sm.albedo_texture
			bm_te.vertex_color_use_as_albedo = true
			bm_te.vertex_color_is_srgb = true
			_baked_bucket_mats[k_tex_em] = bm_te
		return {
			"key": k_tex_em,
			"mat": _baked_bucket_mats[k_tex_em],
			"color": sm.albedo_color,
			"uv_scale": Vector2(sm.uv1_scale.x, sm.uv1_scale.y)
		}

	if sm.emission_enabled:
		var k_em: String = "vc_emissive"
		if not _baked_bucket_mats.has(k_em):
			var bm_em: StandardMaterial3D = StandardMaterial3D.new()
			bm_em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			bm_em.vertex_color_use_as_albedo = true
			bm_em.vertex_color_is_srgb = false
			_baked_bucket_mats[k_em] = bm_em
		var ca: Color = sm.albedo_color.srgb_to_linear()
		var ce: Color = sm.emission.srgb_to_linear()
		var em_e: float = sm.emission_energy_multiplier
		var hdr_col: Color = Color(
			ca.r * 0.42 + ce.r * em_e,
			ca.g * 0.42 + ce.g * em_e,
			ca.b * 0.42 + ce.b * em_e,
			1.0
		)
		return {"key": k_em, "mat": _baked_bucket_mats[k_em], "color": hdr_col, "uv_scale": Vector2.ONE}

	if sm.albedo_texture != null:
		var k_tex: String = "vc_tex_%d" % sm.albedo_texture.get_instance_id()
		if not _baked_bucket_mats.has(k_tex):
			var bm_tex: StandardMaterial3D = StandardMaterial3D.new()
			bm_tex.albedo_texture = sm.albedo_texture
			bm_tex.roughness = sm.roughness
			bm_tex.metallic = sm.metallic
			bm_tex.specular_mode = sm.specular_mode
			bm_tex.vertex_color_use_as_albedo = true
			bm_tex.vertex_color_is_srgb = true
			_baked_bucket_mats[k_tex] = bm_tex
		return {
			"key": k_tex,
			"mat": _baked_bucket_mats[k_tex],
			"color": sm.albedo_color,
			"uv_scale": Vector2(sm.uv1_scale.x, sm.uv1_scale.y)
		}

	if sm.metallic >= 0.5:
		var k_met: String = "vc_metal"
		if not _baked_bucket_mats.has(k_met):
			var bm_met: StandardMaterial3D = StandardMaterial3D.new()
			bm_met.roughness = 0.27
			bm_met.metallic = 0.84
			bm_met.vertex_color_use_as_albedo = true
			bm_met.vertex_color_is_srgb = true
			_baked_bucket_mats[k_met] = bm_met
		return {"key": k_met, "mat": _baked_bucket_mats[k_met], "color": sm.albedo_color, "uv_scale": Vector2.ONE}

	var k_sol: String = "vc_solid"
	if not _baked_bucket_mats.has(k_sol):
		var bm_sol: StandardMaterial3D = StandardMaterial3D.new()
		bm_sol.roughness = 0.52
		bm_sol.metallic = 0.02
		bm_sol.vertex_color_use_as_albedo = true
		bm_sol.vertex_color_is_srgb = true
		_baked_bucket_mats[k_sol] = bm_sol
	return {"key": k_sol, "mat": _baked_bucket_mats[k_sol], "color": sm.albedo_color, "uv_scale": Vector2.ONE}


func _bake_node_tree_to_array_mesh(branch_root: Node3D, box_project_tex_uv: bool = false) -> ArrayMesh:
	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_static_meshes_recursive(branch_root, branch_root, mesh_nodes)
	if mesh_nodes.is_empty():
		return null

	var buckets: Dictionary = {} # bucket_key -> {"mat": Material, "items": Array}
	var bucket_keys: Array[String] = []

	for mi: MeshInstance3D in mesh_nodes:
		var m_res: Mesh = mi.mesh
		if m_res == null or m_res.get_surface_count() == 0:
			continue
		var mat: Material = mi.material_override
		if mat == null:
			mat = m_res.surface_get_material(0)
		var b_info: Dictionary = _get_baked_bucket_info(mat)
		var b_key: String = b_info["key"] as String
		if not buckets.has(b_key):
			buckets[b_key] = {"mat": b_info["mat"], "items": []}
			bucket_keys.append(b_key)
		var rel_xf: Transform3D = _compute_relative_transform(mi, branch_root)
		var arr: Array = buckets[b_key]["items"] as Array
		arr.append({
			"mesh": m_res,
			"xform": rel_xf,
			"color": b_info["color"],
			"uv_scale": b_info["uv_scale"]
		})

	var merged: ArrayMesh = ArrayMesh.new()
	for b_key: String in bucket_keys:
		var b_data: Dictionary = buckets[b_key] as Dictionary
		var bucket_mat: Material = b_data["mat"] as Material
		var entries: Array = b_data["items"] as Array

		# Pass 1: Fetch surface arrays once and compute exact vertex/index counts for single-allocation baking
		var surf_jobs: Array = []
		var total_verts: int = 0
		var total_indices: int = 0
		for item_v: Variant in entries:
			var item: Dictionary = item_v as Dictionary
			var sub_mesh: Mesh = item["mesh"] as Mesh
			var src_arrays: Array = sub_mesh.surface_get_arrays(0)
			if src_arrays.is_empty():
				continue
			var src_verts: PackedVector3Array = src_arrays[Mesh.ARRAY_VERTEX]
			var v_count: int = src_verts.size()
			if v_count == 0:
				continue
			var src_idx: PackedInt32Array = src_arrays[Mesh.ARRAY_INDEX] if src_arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var i_count: int = src_idx.size() if not src_idx.is_empty() else (v_count - (v_count % 3))
			total_verts += v_count
			total_indices += i_count
			surf_jobs.append({
				"src": src_arrays,
				"verts": src_verts,
				"idx": src_idx,
				"v_count": v_count,
				"xf": item["xform"],
				"col": item["color"],
				"uv_sc": item["uv_scale"]
			})

		if total_verts == 0:
			continue

		# Pass 2: Pre-size all Packed*Arrays once and write by index
		var out_verts: PackedVector3Array = PackedVector3Array()
		var out_norms: PackedVector3Array = PackedVector3Array()
		var out_uvs: PackedVector2Array = PackedVector2Array()
		var out_colors: PackedColorArray = PackedColorArray()
		var out_indices: PackedInt32Array = PackedInt32Array()
		out_verts.resize(total_verts)
		out_norms.resize(total_verts)
		out_uvs.resize(total_verts)
		out_colors.resize(total_verts)
		out_indices.resize(total_indices)

		var v_cursor: int = 0
		var i_cursor: int = 0
		for job_v: Variant in surf_jobs:
			var job: Dictionary = job_v as Dictionary
			var src_arrays: Array = job["src"] as Array
			var src_verts: PackedVector3Array = job["verts"] as PackedVector3Array
			var src_idx: PackedInt32Array = job["idx"] as PackedInt32Array
			var v_count: int = int(job["v_count"])
			var sub_xf: Transform3D = job["xf"] as Transform3D
			var v_col: Color = job["col"] as Color
			var uv_sc: Vector2 = job["uv_sc"] as Vector2

			var has_norms: bool = src_arrays[Mesh.ARRAY_NORMAL] != null and (src_arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() == v_count
			var src_norms: PackedVector3Array = src_arrays[Mesh.ARRAY_NORMAL] if has_norms else PackedVector3Array()
			var has_uvs: bool = src_arrays[Mesh.ARRAY_TEX_UV] != null and (src_arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() == v_count
			var src_uvs: PackedVector2Array = src_arrays[Mesh.ARRAY_TEX_UV] if has_uvs else PackedVector2Array()

			var det: float = sub_xf.basis.determinant()
			var norm_basis: Basis = sub_xf.basis.inverse().transposed() if absf(det) > 1e-8 else Basis.IDENTITY
			var flip_winding: bool = det < 0.0
			var base_offset: int = v_cursor

			for vi: int in range(v_count):
				var w: int = base_offset + vi
				var out_v: Vector3 = sub_xf * src_verts[vi]
				var out_n: Vector3 = (norm_basis * src_norms[vi]).normalized() if has_norms else Vector3.UP
				out_verts[w] = out_v
				out_norms[w] = out_n
				if box_project_tex_uv and b_key.begins_with("vc_tex_"):
					var an: Vector3 = Vector3(absf(out_n.x), absf(out_n.y), absf(out_n.z))
					var proj: Vector2
					if an.y >= an.x and an.y >= an.z:
						proj = Vector2(out_v.x, out_v.z)
					elif an.x >= an.z:
						proj = Vector2(out_v.z, out_v.y)
					else:
						proj = Vector2(out_v.x, out_v.y)
					out_uvs[w] = Vector2(proj.x * uv_sc.x, proj.y * uv_sc.y)
				elif has_uvs:
					var uv0: Vector2 = src_uvs[vi]
					out_uvs[w] = Vector2(uv0.x * uv_sc.x, uv0.y * uv_sc.y)
				else:
					out_uvs[w] = Vector2.ZERO
				out_colors[w] = v_col
			v_cursor += v_count

			if src_idx.is_empty():
				for ti: int in range(0, v_count - 2, 3):
					out_indices[i_cursor] = base_offset + ti
					if flip_winding:
						out_indices[i_cursor + 1] = base_offset + ti + 2
						out_indices[i_cursor + 2] = base_offset + ti + 1
					else:
						out_indices[i_cursor + 1] = base_offset + ti + 1
						out_indices[i_cursor + 2] = base_offset + ti + 2
					i_cursor += 3
			else:
				var idx_count: int = src_idx.size()
				if flip_winding:
					for ti: int in range(0, idx_count - 2, 3):
						out_indices[i_cursor] = base_offset + src_idx[ti]
						out_indices[i_cursor + 1] = base_offset + src_idx[ti + 2]
						out_indices[i_cursor + 2] = base_offset + src_idx[ti + 1]
						i_cursor += 3
				else:
					for ii: int in range(idx_count):
						out_indices[i_cursor + ii] = base_offset + src_idx[ii]
					i_cursor += idx_count

		var surf_arrays: Array = []
		surf_arrays.resize(Mesh.ARRAY_MAX)
		surf_arrays[Mesh.ARRAY_VERTEX] = out_verts
		surf_arrays[Mesh.ARRAY_NORMAL] = out_norms
		surf_arrays[Mesh.ARRAY_TEX_UV] = out_uvs
		surf_arrays[Mesh.ARRAY_COLOR] = out_colors
		surf_arrays[Mesh.ARRAY_INDEX] = out_indices
		var surf_idx: int = merged.get_surface_count()
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surf_arrays)
		if bucket_mat != null:
			merged.surface_set_material(surf_idx, bucket_mat)

	for mi_free: MeshInstance3D in mesh_nodes:
		if is_instance_valid(mi_free):
			mi_free.queue_free()

	return merged


func _bake_static_branch_to_merged_mesh(branch_root: Node3D, baked_name: String = "BakedStaticMesh") -> MeshInstance3D:
	var merged: ArrayMesh = _bake_node_tree_to_array_mesh(branch_root)
	if merged == null:
		return null
	var baked_mi: MeshInstance3D = MeshInstance3D.new()
	baked_mi.name = baked_name
	baked_mi.mesh = merged
	baked_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	branch_root.add_child(baked_mi)
	return baked_mi


func _bake_interactive_prop_branch(prop_root: Node3D, baked_name: String) -> MeshInstance3D:
	var baked_mi: MeshInstance3D = _bake_static_branch_to_merged_mesh(prop_root, baked_name)
	prop_root.set_meta("skip_bake", true)
	return baked_mi


func _make_mat(albedo: Color, rough: float = 0.4, metal: float = 0.0, tex: Texture2D = null, uv_scale: Vector3 = Vector3.ONE) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = rough
	m.metallic = metal
	if tex != null:
		m.albedo_texture = tex
		m.uv1_scale = uv_scale
	return m


func _make_emissive_mat(albedo: Color, emit_col: Color, energy: float = 2.0, rough: float = 0.35, alpha: float = 1.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	if alpha < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(albedo.r, albedo.g, albedo.b, alpha)
	m.roughness = rough
	m.emission_enabled = true
	m.emission = emit_col
	m.emission_energy_multiplier = energy
	return m


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_plane(parent: Node3D, size: Vector2, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = size
	pm.material = mat
	mi.mesh = pm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 12) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = clampi(segs, 6, 20)
	cm.rings = 1
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_sphere(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 10) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = r
	sm.height = h
	sm.radial_segments = clampi(segs, 8, 16)
	sm.rings = clampi(segs / 2, 4, 8)
	sm.material = mat
	mi.mesh = sm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _add_torus(parent: Node3D, inner_r: float, outer_r: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, rings: int = 14) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = inner_r
	tm.outer_radius = outer_r
	tm.rings = clampi(rings, 8, 20)
	tm.ring_segments = 6
	tm.material = mat
	mi.mesh = tm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _load_cafe_tex(filename: String) -> Texture2D:
	var path: String = "res://assets/images/cafe_textures/" + filename
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func randomize_window_view() -> void:
	# The orosi window keeps its fixed sunlit-garden vista; only the door state tints it.
	if _window_vista_mat == null:
		return
	var open_boost: Color = Color(1.02, 0.99, 0.95) if _window_doors_open else Color(0.92, 0.90, 0.86)
	_window_vista_mat.albedo_color = open_boost


func randomize_carpet() -> void:
	# The parlor keeps its fixed red medallion Kashan carpet from the reference.
	pass


# ============================================================================
# SENIOR UI/UX INTERACTIVE CAFE PROPS (ZERO-PHYSICS RAY-SPHERE PICKING)
# ============================================================================

func _register_interactive_prop(prop_id: String, node: Node3D, local_offset: Vector3, radius: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	_interactive_props.append({
		"id": prop_id,
		"node": node,
		"offset": local_offset,
		"radius": radius,
		"base_pos": node.position,
		"base_rot": node.rotation_degrees,
		"base_scale": node.scale
	})


func _play_cafe_sfx(sound_name: String) -> void:
	var am: Node = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sound"):
		am.call("play_sound", sound_name)


func _kill_prop_tween(prop_id: String) -> void:
	if _prop_tweens.has(prop_id):
		var old_tw: Variant = _prop_tweens[prop_id]
		if old_tw is Tween and is_instance_valid(old_tw as Tween):
			(old_tw as Tween).kill()
		_prop_tweens.erase(prop_id)


func _spawn_steam_puff(world_origin: Vector3, count: int = 3) -> void:
	if not _lounge_root or not is_instance_valid(_lounge_root):
		return
	var mat_steam: Material = _shared_mats.get("steam", null) as Material
	if mat_steam == null:
		return
	for i: int in range(count):
		var puff: MeshInstance3D = _add_sphere(_lounge_root, 0.015, 0.032, Vector3.ZERO, mat_steam, Vector3.ZERO, 8)
		puff.set_meta("skip_bake", true)
		var jitter: Vector3 = Vector3((float(i) - float(count - 1) * 0.5) * 0.016, float(i) * 0.012, sin(float(i) * 2.1) * 0.012)
		puff.global_position = world_origin + jitter
		puff.scale = Vector3(0.45, 0.45, 0.45)
		var target_pos: Vector3 = puff.position + Vector3(jitter.x * 1.9, 0.21 + float(i) * 0.04, jitter.z * 1.5)
		var tw: Tween = create_tween().set_parallel(true)
		var delay_s: float = float(i) * 0.09
		tw.tween_property(puff, "position", target_pos, 1.15).set_delay(delay_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3(1.55, 1.85, 1.55), 0.55).set_delay(delay_s).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3(0.02, 0.02, 0.02), 0.60).set_delay(delay_s + 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(func() -> void:
			if is_instance_valid(puff):
				puff.queue_free()
		)


func _try_interact_with_cafe_prop(screen_pos: Vector2) -> bool:
	if not is_board_view_active or is_transitioning or is_top_down_view:
		return false
	if camera == null or not is_instance_valid(camera) or _interactive_props.is_empty():
		return false
	if _is_board_consuming_input():
		return false
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_prop_interact_ms < 120:
		return false

	var ray_origin: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = camera.project_ray_normal(screen_pos)

	# Protect active game board felt surface: never steal taps aimed at the playing surface!
	var board_hit_t: float = INF
	if absf(ray_dir.y) > 0.0001:
		var t_plane: float = (TABLE_TOP_Y - 0.012 - ray_origin.y) / ray_dir.y
		if t_plane > 0.0:
			var p_hit: Vector3 = ray_origin + ray_dir * t_plane
			if absf(p_hit.x) <= 0.755 and absf(p_hit.z) <= 0.735:
				board_hit_t = t_plane

	var best_t: float = INF
	var best_entry: Dictionary = {}

	for entry: Dictionary in _interactive_props:
		var prop_node: Node3D = entry["node"] as Node3D
		if prop_node == null or not is_instance_valid(prop_node) or not prop_node.is_visible_in_tree():
			continue
		var world_center: Vector3 = prop_node.to_global(entry["offset"] as Vector3)
		var oc: Vector3 = world_center - ray_origin
		var proj: float = oc.dot(ray_dir)
		if proj <= 0.0:
			continue
		var r: float = float(entry["radius"])
		var perp_sq: float = oc.length_squared() - proj * proj
		if perp_sq <= r * r:
			var t_hit: float = proj - sqrt(maxf(0.0, r * r - perp_sq))
			if t_hit < board_hit_t and t_hit < best_t:
				best_t = t_hit
				best_entry = entry

	if best_entry.is_empty():
		return false

	_last_prop_interact_ms = now_ms
	_trigger_cafe_prop_interaction(best_entry)
	var vp: Viewport = get_viewport()
	if vp:
		vp.set_input_as_handled()
	return true


func _tween_tactile_squash_pulse(prop_id: String, node: Node3D, base_scale: Vector3, stretch_y: float = 1.09, squash_xz: float = 0.94) -> Tween:
	_kill_prop_tween(prop_id)
	var tw: Tween = create_tween()
	_prop_tweens[prop_id] = tw
	tw.tween_property(node, "scale", Vector3(base_scale.x * squash_xz, base_scale.y * stretch_y, base_scale.z * squash_xz), 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector3(base_scale.x * 1.03, base_scale.y * 0.97, base_scale.z * 1.03), 0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(node, "scale", base_scale, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return tw


func _toggle_window_doors() -> void:
	_window_doors_open = not _window_doors_open
	_kill_prop_tween("window_doors")
	_play_cafe_sfx("tap_button")

	# Right-hand rule around +Y: left hinge swings -104 deg, right hinge swings +104 deg -> both open INWARD into the parlor!
	var left_target: float = -104.0 if _window_doors_open else 0.0
	var right_target: float = 104.0 if _window_doors_open else 0.0
	var dur: float = 0.62 if _window_doors_open else 0.48
	var trans_type: int = Tween.TRANS_BACK if _window_doors_open else Tween.TRANS_CUBIC
	var ease_type: int = Tween.EASE_OUT if _window_doors_open else Tween.EASE_IN_OUT

	var tw: Tween = create_tween().set_parallel(true)
	_prop_tweens["window_doors"] = tw
	if _window_door_left and is_instance_valid(_window_door_left):
		tw.tween_property(_window_door_left, "rotation_degrees:y", left_target, dur).set_trans(trans_type).set_ease(ease_type)
	if _window_door_right and is_instance_valid(_window_door_right):
		tw.tween_property(_window_door_right, "rotation_degrees:y", right_target, dur).set_delay(0.04).set_trans(trans_type).set_ease(ease_type)
	if _window_vista_mat != null:
		var target_vista: Color = Color(1.03, 1.00, 0.96) if _window_doors_open else Color(0.92, 0.90, 0.86)
		tw.tween_property(_window_vista_mat, "albedo_color", target_vista, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _toggle_lamp_material(prop_id: String, mat: StandardMaterial3D, is_on: bool, on_albedo: Color, on_emit: Color, on_energy: float, off_albedo: Color) -> void:
	if mat == null:
		return
	var mat_key: String = prop_id + "_mat"
	_kill_prop_tween(mat_key)
	var tw: Tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_prop_tweens[mat_key] = tw
	tw.tween_property(mat, "albedo_color", on_albedo if is_on else off_albedo, 0.24)
	tw.tween_property(mat, "emission", on_emit if is_on else Color(0.06, 0.04, 0.02), 0.24)
	tw.tween_property(mat, "emission_energy_multiplier", on_energy if is_on else 0.04, 0.24)


func _trigger_cafe_prop_interaction(entry: Dictionary) -> void:
	var prop_id: String = entry["id"] as String
	var node: Node3D = entry["node"] as Node3D
	if node == null or not is_instance_valid(node):
		return
	var base_pos: Vector3 = entry["base_pos"] as Vector3
	var base_rot: Vector3 = entry["base_rot"] as Vector3
	var base_scale: Vector3 = entry["base_scale"] as Vector3

	match prop_id:
		"window_doors":
			_toggle_window_doors()

		"desk_abajour":
			_desk_lamp_on = not _desk_lamp_on
			_play_cafe_sfx("tap_button")
			_tween_tactile_squash_pulse(prop_id, node, base_scale, 1.08, 0.95)
			_toggle_lamp_material(
				prop_id, _desk_lamp_shade_mat, _desk_lamp_on,
				Color(0.96, 0.84, 0.60), Color(1.0, 0.75, 0.36), 1.28, Color(0.46, 0.38, 0.28)
			)
			if is_instance_valid(_desk_lamp_glow_pool):
				_desk_lamp_glow_pool.visible = _desk_lamp_on
			if not _is_mobile_gpu and has_node("TableLampLight"):
				var tl: OmniLight3D = get_node("TableLampLight") as OmniLight3D
				if tl:
					var l_tw: Tween = create_tween()
					l_tw.tween_property(tl, "light_energy", 0.84 if _desk_lamp_on else 0.28, 0.24)

		"desk_hourglass":
			_kill_prop_tween(prop_id)
			_play_cafe_sfx("time")
			var tw_hg: Tween = create_tween()
			_prop_tweens[prop_id] = tw_hg
			var cur_z: float = node.rotation_degrees.z
			var next_z: float = cur_z + 180.0
			tw_hg.tween_property(node, "position:y", base_pos.y + 0.085, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_hg.tween_property(node, "rotation_degrees:z", next_z, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
			tw_hg.tween_property(node, "position:y", base_pos.y, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			tw_hg.tween_callback(func() -> void:
				if is_instance_valid(node):
					node.rotation_degrees.z = fmod(node.rotation_degrees.z, 360.0)
			)

		"desk_khatam_box":
			_khatam_box_open = not _khatam_box_open
			_kill_prop_tween(prop_id)
			_play_cafe_sfx("move_peace")
			var tw_kb: Tween = create_tween().set_parallel(true)
			_prop_tweens[prop_id] = tw_kb
			if _khatam_lid_pivot and is_instance_valid(_khatam_lid_pivot):
				var lid_ang: float = -108.0 if _khatam_box_open else 0.0
				var t_trans: int = Tween.TRANS_BACK if _khatam_box_open else Tween.TRANS_BOUNCE
				tw_kb.tween_property(_khatam_lid_pivot, "rotation_degrees:x", lid_ang, 0.42).set_trans(t_trans).set_ease(Tween.EASE_OUT)
			tw_kb.tween_property(node, "scale", Vector3(base_scale.x * 1.05, base_scale.y * 0.94, base_scale.z * 1.05), 0.10)
			tw_kb.chain().tween_property(node, "scale", base_scale, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		"desk_tea_tray":
			_kill_prop_tween(prop_id)
			_play_cafe_sfx("bell")
			var tw_tea: Tween = create_tween()
			_prop_tweens[prop_id] = tw_tea
			tw_tea.tween_property(node, "position:y", base_pos.y + 0.016, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_tea.parallel().tween_property(node, "rotation_degrees:z", base_rot.z + 4.5, 0.10)
			tw_tea.tween_property(node, "position:y", base_pos.y, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw_tea.parallel().tween_property(node, "rotation_degrees:z", base_rot.z - 3.0, 0.14)
			tw_tea.tween_property(node, "rotation_degrees:z", base_rot.z, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_spawn_steam_puff(node.to_global(Vector3(-0.026, 0.085, 0.014)), 3)

		"desk_ajil_dish":
			_kill_prop_tween(prop_id)
			_play_cafe_sfx("dice")
			var tw_aj: Tween = create_tween()
			_prop_tweens[prop_id] = tw_aj
			tw_aj.tween_property(node, "position:y", base_pos.y + 0.024, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_aj.parallel().tween_property(node, "rotation_degrees:y", node.rotation_degrees.y + 28.0, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw_aj.tween_property(node, "position:y", base_pos.y, 0.16).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

		"estante_armillary":
			_kill_prop_tween(prop_id)
			_play_cafe_sfx("bell")
			var tw_arm: Tween = create_tween().set_parallel(true)
			_prop_tweens[prop_id] = tw_arm
			if _armillary_rings_pivot and is_instance_valid(_armillary_rings_pivot):
				var cur_y: float = _armillary_rings_pivot.rotation_degrees.y
				var cur_z: float = _armillary_rings_pivot.rotation_degrees.z
				tw_arm.tween_property(_armillary_rings_pivot, "rotation_degrees:y", cur_y + 360.0, 1.25).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
				tw_arm.tween_property(_armillary_rings_pivot, "rotation_degrees:z", cur_z + 18.0, 0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
				tw_arm.chain().tween_property(_armillary_rings_pivot, "rotation_degrees:z", cur_z, 0.55).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
			else:
				tw_arm.tween_property(node, "rotation_degrees:y", node.rotation_degrees.y + 360.0, 1.15).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

		"estante_clock":
			_kill_prop_tween(prop_id)
			_play_cafe_sfx("time")
			var tw_clk: Tween = create_tween()
			_prop_tweens[prop_id] = tw_clk
			if _clock_hands_pivot and is_instance_valid(_clock_hands_pivot):
				var h_tw: Tween = create_tween()
				h_tw.tween_property(_clock_hands_pivot, "rotation_degrees:z", _clock_hands_pivot.rotation_degrees.z - 360.0, 0.72).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
			tw_clk.tween_property(node, "position:y", base_pos.y + 0.018, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_clk.parallel().tween_property(node, "rotation_degrees:z", base_rot.z + 8.0, 0.08)
			tw_clk.tween_property(node, "rotation_degrees:z", base_rot.z - 8.0, 0.10)
			tw_clk.tween_property(node, "rotation_degrees:z", base_rot.z + 4.5, 0.09)
			tw_clk.tween_property(node, "position:y", base_pos.y, 0.12).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			tw_clk.parallel().tween_property(node, "rotation_degrees:z", base_rot.z, 0.12)

		"estante_samovar":
			_kill_prop_tween(prop_id)
			_play_cafe_sfx("bell")
			var tw_sam: Tween = create_tween()
			_prop_tweens[prop_id] = tw_sam
			if _samovar_teapot_pivot and is_instance_valid(_samovar_teapot_pivot):
				var tp: Node3D = _samovar_teapot_pivot
				tw_sam.tween_property(tp, "position:y", base_pos.y + 0.018, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw_sam.parallel().tween_property(tp, "rotation_degrees:z", 13.0, 0.08)
				tw_sam.tween_property(tp, "rotation_degrees:z", -11.0, 0.11)
				tw_sam.tween_property(tp, "rotation_degrees:z", 6.0, 0.10)
				tw_sam.tween_property(tp, "position:y", base_pos.y, 0.12).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
				tw_sam.parallel().tween_property(tp, "rotation_degrees:z", 0.0, 0.12)
			else:
				_tween_tactile_squash_pulse(prop_id, node, base_scale, 1.07, 0.96)
			_spawn_steam_puff(node.to_global(Vector3(0.0, 0.62, 0.0)), 4)

		"estante_bust":
			_kill_prop_tween(prop_id)
			_play_cafe_sfx("tap")
			var tw_b: Tween = create_tween()
			_prop_tweens[prop_id] = tw_b
			tw_b.tween_property(node, "rotation_degrees", base_rot + Vector3(11.0, 12.0, 0.0), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_b.tween_property(node, "rotation_degrees", base_rot + Vector3(-4.0, -6.0, 0.0), 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw_b.tween_property(node, "rotation_degrees", base_rot, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		"estante_books":
			_hero_book_pulled = not _hero_book_pulled
			_kill_prop_tween(prop_id)
			_play_cafe_sfx("move_peace")
			if _hero_book_pivot and is_instance_valid(_hero_book_pivot):
				var tw_bk: Tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				_prop_tweens[prop_id] = tw_bk
				var target_z: float = 0.115 if _hero_book_pulled else 0.02
				var target_yaw: float = 11.5 if _hero_book_pulled else 1.5
				var target_pitch: float = -6.0 if _hero_book_pulled else 0.0
				tw_bk.tween_property(_hero_book_pivot, "position:z", target_z, 0.36)
				tw_bk.tween_property(_hero_book_pivot, "rotation_degrees:y", target_yaw, 0.36)
				tw_bk.tween_property(_hero_book_pivot, "rotation_degrees:x", target_pitch, 0.36)

		"estante_sign":
			_kill_prop_tween(prop_id)
			_play_cafe_sfx("bell")
			var tw_sg: Tween = create_tween()
			_prop_tweens[prop_id] = tw_sg
			tw_sg.tween_property(node, "scale", base_scale * 1.045, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_sg.parallel().tween_property(node, "rotation_degrees:x", base_rot.x - 5.5, 0.12)
			tw_sg.tween_property(node, "rotation_degrees:x", base_rot.x + 3.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw_sg.parallel().tween_property(node, "scale", base_scale, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw_sg.tween_property(node, "rotation_degrees:x", base_rot.x, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		"left_table_lamp":
			_left_lamp_on = not _left_lamp_on
			_play_cafe_sfx("tap_button")
			_tween_tactile_squash_pulse(prop_id, node, base_scale, 1.07, 0.95)
			_toggle_lamp_material(
				prop_id, _left_lamp_shade_mat, _left_lamp_on,
				Color(0.96, 0.84, 0.62), Color(1.0, 0.76, 0.38), 1.32, Color(0.45, 0.37, 0.27)
			)

		"right_table_lantern":
			_right_lantern_on = not _right_lantern_on
			_play_cafe_sfx("tap_button")
			_kill_prop_tween(prop_id)
			var tw_rl: Tween = create_tween()
			_prop_tweens[prop_id] = tw_rl
			tw_rl.tween_property(node, "rotation_degrees:z", base_rot.z + 7.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw_rl.tween_property(node, "rotation_degrees:z", base_rot.z - 5.0, 0.13)
			tw_rl.tween_property(node, "rotation_degrees:z", base_rot.z, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_toggle_lamp_material(
				prop_id, _right_lantern_glow_mat, _right_lantern_on,
				Color(0.98, 0.76, 0.34), Color(1.0, 0.70, 0.22), 1.55, Color(0.36, 0.28, 0.20)
			)
			if is_instance_valid(_right_lantern_glow_pool):
				_right_lantern_glow_pool.visible = _right_lantern_on



# ============================================================================
# WARM PERSIAN VAULTED PARLOR — ENVIRONMENT BUILDERS (REFERENCE REBUILD)
# ============================================================================

const ROOM_FLOOR_Y: float = -0.78
const ROOM_HALF_W: float = 1.85
const ROOM_BACK_Z: float = -2.65
const ROOM_FRONT_Z: float = 4.4
const ROOM_WALL_TOP: float = 4.80
const ROOM_INNER_HALF_W: float = 1.75
const ROOM_INNER_BACK_Z: float = -2.55
const WINDOW_Z_MIN: float = -1.75
const WINDOW_Z_MAX: float = -0.75
const WINDOW_Y_MIN: float = 0.20
const WINDOW_Y_MAX: float = 1.95


func _init_lounge_materials() -> void:
	var wood_tex: Texture2D = _load_cafe_tex("walnut_warm.png")
	if wood_tex == null and ResourceLoader.exists("res://assets/images/background2.jpg"):
		wood_tex = load("res://assets/images/background2.jpg") as Texture2D

	var tex_plaster: Texture2D = _load_cafe_tex("plaster_warm.png")
	var tex_parquet: Texture2D = _load_cafe_tex("herringbone_parquet.png")
	var tex_stained: Texture2D = _load_cafe_tex("stained_glass_orosi.png")
	var tex_tile: Texture2D = _load_cafe_tex("tile_mosaic_turquoise.png")
	var tex_felt_border: Texture2D = _load_cafe_tex("felt_gold_border.png")
	var tex_garden: Texture2D = _load_cafe_tex("sunlit_garden.png")
	var tex_table_top: Texture2D = _load_cafe_tex("table_walnut_top.png")
	var tex_contact: Texture2D = _load_cafe_tex("table_contact_shadow.png")
	var tex_baize: Texture2D = _load_cafe_tex("parlor_baize_felt.jpg")
	var tex_minakari: Texture2D = _load_cafe_tex("persian_minakari.jpg")
	var tex_khatam: Texture2D = _load_cafe_tex("persian_khatam.jpg")
	var tex_termeh: Texture2D = _load_cafe_tex("persian_termeh.jpg")
	var tex_carpet: Texture2D = _load_cafe_tex("persian_carpet.jpg")
	var tex_book_hafez: Texture2D = _load_cafe_tex("book_hafez_tazhib.jpg")
	var tex_book_shamseh: Texture2D = _load_cafe_tex("book_leather_shamseh.jpg")
	var tex_book_spine: Texture2D = _load_cafe_tex("book_spine_ornate.jpg")
	var tex_book_cloth: Texture2D = _load_cafe_tex("book_vintage_cloth.jpg")
	var tex_book_shahnameh: Texture2D = _load_cafe_tex("book_shahnameh_epic.jpg")
	var tex_book_abru: Texture2D = _load_cafe_tex("book_marbled_abru.jpg")
	var tex_book_golestan: Texture2D = _load_cafe_tex("book_golestan_floral.jpg")
	var tex_book_filigree: Texture2D = _load_cafe_tex("book_spine_filigree.jpg")

	# --- Room shell: warm plaster, herringbone parquet, turquoise tile mosaic ---
	var mat_plaster_wall: StandardMaterial3D = _make_mat(Color(0.86, 0.80, 0.72), 0.92, 0.0, tex_plaster, Vector3(2.6, 2.0, 1.0))
	var mat_plaster_vault: StandardMaterial3D = _make_mat(Color(0.72, 0.66, 0.58), 0.94, 0.0, tex_plaster, Vector3(2.2, 2.2, 2.2))
	var mat_plaster_alcove: StandardMaterial3D = _make_mat(Color(0.70, 0.62, 0.53), 0.94, 0.0, tex_plaster, Vector3(1.4, 1.4, 1.0))
	var mat_parquet: StandardMaterial3D = _make_mat(Color(0.82, 0.76, 0.70), 0.52, 0.0, tex_parquet, Vector3(1.4, 1.9, 1.0))
	var mat_tile_mosaic: StandardMaterial3D = _make_mat(Color(1.0, 0.98, 0.94), 0.32, 0.04, tex_tile, Vector3(0.4, 1.0, 1.0))

	# --- Walnut & brass ---
	var mat_walnut_polished: StandardMaterial3D = _make_mat(Color(0.95, 0.88, 0.80), 0.34, 0.04, wood_tex, Vector3(1.5, 1.5, 1.5))
	var mat_walnut_mid: StandardMaterial3D = _make_mat(Color(0.82, 0.76, 0.70), 0.40, 0.03, wood_tex, Vector3(1.8, 1.8, 1.8))
	var mat_walnut_dark: StandardMaterial3D = _make_mat(Color(0.55, 0.50, 0.46), 0.44, 0.02, wood_tex, Vector3(2.0, 2.0, 2.0))
	var mat_mahogany: StandardMaterial3D = _make_mat(Color(0.95, 0.78, 0.68), 0.36, 0.04, wood_tex, Vector3(1.4, 1.4, 1.4))
	var mat_ebony_wood: StandardMaterial3D = _make_mat(Color(0.16, 0.09, 0.05), 0.38, 0.04)
	var mat_brass: StandardMaterial3D = _make_mat(Color(1.0, 0.82, 0.42), 0.30, 0.55)
	var mat_aged_brass: StandardMaterial3D = _make_mat(Color(0.82, 0.64, 0.30), 0.38, 0.50)
	var mat_emerald_jade: StandardMaterial3D = _make_mat(Color(0.11, 0.42, 0.25), 0.24, 0.15)

	# --- Emissive accents ---
	var mat_bulb_glow: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.94, 0.78), Color(1.0, 0.84, 0.48), 2.35, 0.15)
	var mat_lampshade_glow: StandardMaterial3D = _make_emissive_mat(Color(0.96, 0.84, 0.62), Color(1.0, 0.76, 0.38), 1.32, 0.44)
	_desk_lamp_shade_mat = _make_emissive_mat(Color(0.96, 0.84, 0.60), Color(1.0, 0.75, 0.36), 1.28, 0.40)
	_left_lamp_shade_mat = _make_emissive_mat(Color(0.96, 0.84, 0.62), Color(1.0, 0.76, 0.38), 1.32, 0.44)
	_right_lantern_glow_mat = _make_emissive_mat(Color(1.0, 0.72, 0.34), Color(1.0, 0.55, 0.16), 1.15, 0.22)
	var mat_abajour_shade: StandardMaterial3D = _desk_lamp_shade_mat

	# --- Window glass, stained glass & sunlit garden vista ---
	var mat_window_glass: StandardMaterial3D = StandardMaterial3D.new()
	mat_window_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_window_glass.albedo_color = Color(0.84, 0.92, 1.0, 0.20)
	mat_window_glass.roughness = 0.08
	mat_window_glass.metallic = 0.14
	mat_window_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _is_mobile_gpu:
		mat_window_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var mat_window_glass_glint: StandardMaterial3D = StandardMaterial3D.new()
	mat_window_glass_glint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_window_glass_glint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_window_glass_glint.albedo_color = Color(1.0, 0.97, 0.88, 0.11)
	mat_window_glass_glint.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mat_stained_glass: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.98, 0.94), Color(1.0, 0.86, 0.62), 0.55, 0.30)
	mat_stained_glass.albedo_texture = tex_stained
	mat_stained_glass.uv1_scale = Vector3(1.0, 1.0, 1.0)

	_window_vista_mat = StandardMaterial3D.new()
	_window_vista_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_window_vista_mat.roughness = 0.85
	_window_vista_mat.albedo_texture = tex_garden
	_window_vista_mat.albedo_color = Color(1.0, 0.98, 0.92)
	var mat_window_twilight_view: StandardMaterial3D = _window_vista_mat

	# --- Upholstery, curtain, porcelain, steam, foliage ---
	var mat_leather_green: StandardMaterial3D = _make_mat(Color(0.10, 0.36, 0.22), 0.52, 0.02)
	var mat_leather_green_dark: StandardMaterial3D = _make_mat(Color(0.06, 0.22, 0.13), 0.58, 0.02)
	var mat_velvet_curtain: StandardMaterial3D = _make_mat(Color(0.85, 0.28, 0.26) if tex_termeh != null else Color(0.50, 0.09, 0.11), 0.86, 0.02, tex_termeh, Vector3(1.2, 2.2, 1.0))
	mat_velvet_curtain.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat_velvet_curtain.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mat_marble: StandardMaterial3D = _make_mat(Color(0.84, 0.79, 0.71), 0.34, 0.02)
	var mat_porcelain: StandardMaterial3D = _make_mat(Color(0.92, 0.88, 0.80), 0.18, 0.04)
	var mat_coffee_dark: StandardMaterial3D = _make_mat(Color(0.16, 0.07, 0.03), 0.10, 0.05)
	var mat_steam: StandardMaterial3D = _make_emissive_mat(Color(0.96, 0.92, 0.88), Color(0.90, 0.82, 0.72), 0.40, 0.80, 0.22)
	var mat_leaf_dark: StandardMaterial3D = _make_mat(Color(0.13, 0.33, 0.12), 0.44, 0.02)
	var mat_leaf_mid: StandardMaterial3D = _make_mat(Color(0.20, 0.44, 0.15), 0.40, 0.02)
	var mat_leaf_bright: StandardMaterial3D = _make_mat(Color(0.28, 0.52, 0.19), 0.38, 0.02)

	# --- Book bindings ---
	var mat_book_red: StandardMaterial3D = _make_mat(Color(0.92, 0.34, 0.30) if tex_book_spine != null else Color(0.56, 0.13, 0.12), 0.48, 0.03, tex_book_spine, Vector3.ONE)
	var mat_book_green: StandardMaterial3D = _make_mat(Color(0.36, 0.72, 0.46) if tex_book_spine != null else Color(0.12, 0.34, 0.19), 0.48, 0.03, tex_book_spine, Vector3.ONE)
	var mat_book_navy: StandardMaterial3D = _make_mat(Color(0.36, 0.52, 0.86) if tex_book_spine != null else Color(0.13, 0.22, 0.40), 0.48, 0.03, tex_book_spine, Vector3.ONE)
	var mat_book_brown: StandardMaterial3D = _make_mat(Color(0.84, 0.62, 0.42) if tex_book_spine != null else Color(0.39, 0.21, 0.10), 0.50, 0.03, tex_book_spine, Vector3.ONE)
	var mat_book_ochre: StandardMaterial3D = _make_mat(Color(0.64, 0.43, 0.18), 0.48, 0.02)
	var mat_book_burgundy: StandardMaterial3D = _make_mat(Color(0.78, 0.28, 0.38) if tex_book_spine != null else Color(0.42, 0.10, 0.15), 0.48, 0.03, tex_book_spine, Vector3.ONE)
	var mat_book_hafez: StandardMaterial3D = _make_mat(Color(0.96, 0.94, 0.90) if tex_book_hafez != null else Color(0.16, 0.26, 0.52), 0.42, 0.06, tex_book_hafez, Vector3.ONE)
	var mat_book_shahnameh: StandardMaterial3D = _make_mat(Color(0.96, 0.94, 0.90) if tex_book_shahnameh != null else Color(0.56, 0.10, 0.12), 0.42, 0.06, tex_book_shahnameh, Vector3.ONE)
	var mat_book_golestan: StandardMaterial3D = _make_mat(Color(0.96, 0.95, 0.92) if tex_book_golestan != null else Color(0.08, 0.36, 0.32), 0.40, 0.05, tex_book_golestan, Vector3.ONE)
	var mat_book_abru_cobalt: StandardMaterial3D = _make_mat(Color(0.95, 0.94, 0.92) if tex_book_abru != null else Color(0.14, 0.36, 0.54), 0.56, 0.02, tex_book_abru, Vector3.ONE)
	var mat_book_abru_amber: StandardMaterial3D = _make_mat(Color(0.98, 0.84, 0.62) if tex_book_abru != null else Color(0.62, 0.46, 0.24), 0.56, 0.02, tex_book_abru, Vector3.ONE)
	var mat_book_shamseh_ruby: StandardMaterial3D = _make_mat(Color(0.80, 0.26, 0.26) if tex_book_shamseh != null else Color(0.54, 0.12, 0.12), 0.46, 0.05, tex_book_shamseh, Vector3.ONE)
	var mat_book_shamseh_emerald: StandardMaterial3D = _make_mat(Color(0.28, 0.64, 0.40) if tex_book_shamseh != null else Color(0.12, 0.36, 0.20), 0.46, 0.05, tex_book_shamseh, Vector3.ONE)
	var mat_book_shamseh_lapis: StandardMaterial3D = _make_mat(Color(0.30, 0.48, 0.82) if tex_book_shamseh != null else Color(0.14, 0.24, 0.46), 0.46, 0.05, tex_book_shamseh, Vector3.ONE)
	var mat_book_shamseh_tan: StandardMaterial3D = _make_mat(Color(0.96, 0.88, 0.74) if tex_book_shamseh != null else Color(0.66, 0.48, 0.24), 0.46, 0.05, tex_book_shamseh, Vector3.ONE)
	var mat_book_cloth_ochre: StandardMaterial3D = _make_mat(Color(0.92, 0.76, 0.44) if tex_book_cloth != null else Color(0.64, 0.46, 0.20), 0.72, 0.0, tex_book_cloth, Vector3.ONE)
	var mat_book_cloth_teal: StandardMaterial3D = _make_mat(Color(0.36, 0.70, 0.68) if tex_book_cloth != null else Color(0.14, 0.42, 0.44), 0.72, 0.0, tex_book_cloth, Vector3.ONE)
	var mat_book_cloth_crimson: StandardMaterial3D = _make_mat(Color(0.80, 0.28, 0.28) if tex_book_cloth != null else Color(0.52, 0.12, 0.14), 0.72, 0.0, tex_book_cloth, Vector3.ONE)
	var mat_book_cloth_olive: StandardMaterial3D = _make_mat(Color(0.58, 0.66, 0.40) if tex_book_cloth != null else Color(0.30, 0.38, 0.18), 0.72, 0.0, tex_book_cloth, Vector3.ONE)
	var mat_book_filigree_plum: StandardMaterial3D = _make_mat(Color(0.68, 0.30, 0.56) if tex_book_filigree != null else Color(0.36, 0.14, 0.30), 0.46, 0.05, tex_book_filigree, Vector3.ONE)
	var mat_book_filigree_saffron: StandardMaterial3D = _make_mat(Color(0.94, 0.72, 0.28) if tex_book_filigree != null else Color(0.72, 0.50, 0.16), 0.46, 0.05, tex_book_filigree, Vector3.ONE)
	var mat_book_filigree_copper: StandardMaterial3D = _make_mat(Color(0.84, 0.44, 0.26) if tex_book_filigree != null else Color(0.58, 0.26, 0.14), 0.46, 0.05, tex_book_filigree, Vector3.ONE)
	var mat_book_filigree_teal: StandardMaterial3D = _make_mat(Color(0.24, 0.62, 0.60) if tex_book_filigree != null else Color(0.12, 0.38, 0.38), 0.46, 0.05, tex_book_filigree, Vector3.ONE)
	var mat_book_filigree_ivory: StandardMaterial3D = _make_mat(Color(0.95, 0.90, 0.80) if tex_book_filigree != null else Color(0.78, 0.72, 0.60), 0.48, 0.04, tex_book_filigree, Vector3.ONE)
	var mat_book_pages: StandardMaterial3D = _make_mat(Color(0.84, 0.77, 0.65), 0.68, 0.0)

	# --- Persian craft accents ---
	var mat_rug_crimson: StandardMaterial3D = _make_mat(Color(0.48, 0.10, 0.11), 0.88, 0.0)
	var mat_rug_navy: StandardMaterial3D = _make_mat(Color(0.09, 0.14, 0.26), 0.88, 0.0)
	var mat_rug_gold: StandardMaterial3D = _make_mat(Color(0.78, 0.60, 0.24), 0.78, 0.04)
	var mat_rug_cream: StandardMaterial3D = _make_mat(Color(0.82, 0.74, 0.60), 0.86, 0.0)
	var mat_terracotta: StandardMaterial3D = _make_mat(Color(0.58, 0.27, 0.15), 0.54, 0.04)
	var mat_cream_plaster: StandardMaterial3D = _make_mat(Color(0.78, 0.70, 0.58), 0.80, 0.0)
	var mat_tea_amber: StandardMaterial3D = _make_emissive_mat(Color(0.76, 0.26, 0.05), Color(0.88, 0.32, 0.05), 0.72, 0.18)
	var mat_stained_amber: StandardMaterial3D = _make_emissive_mat(Color(0.98, 0.76, 0.34), Color(1.0, 0.70, 0.22), 1.55, 0.22)
	var mat_stained_emerald: StandardMaterial3D = _make_emissive_mat(Color(0.22, 0.70, 0.44), Color(0.18, 0.66, 0.38), 1.25, 0.24)
	var mat_stained_ruby: StandardMaterial3D = _make_emissive_mat(Color(0.88, 0.24, 0.22), Color(0.90, 0.20, 0.18), 1.30, 0.24)
	var mat_stained_cobalt: StandardMaterial3D = _make_emissive_mat(Color(0.18, 0.38, 0.84), Color(0.16, 0.36, 0.88), 1.30, 0.24)
	var mat_stained_turquoise: StandardMaterial3D = _make_emissive_mat(Color(0.14, 0.72, 0.76), Color(0.12, 0.70, 0.74), 1.28, 0.24)
	var mat_fairy_glow: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.90, 0.66), Color(1.0, 0.78, 0.36), 2.15, 0.12)
	var mat_cove_glow: StandardMaterial3D = _make_emissive_mat(Color(0.96, 0.80, 0.50), Color(1.0, 0.72, 0.28), 1.15, 0.30)
	var mat_persian_turquoise: StandardMaterial3D = _make_mat(Color(0.08, 0.56, 0.62), 0.28, 0.06)
	var mat_persian_cobalt: StandardMaterial3D = _make_mat(Color(0.11, 0.23, 0.54), 0.32, 0.06)
	var mat_persian_copper: StandardMaterial3D = _make_mat(Color(0.76, 0.37, 0.19), 0.30, 0.78)
	var mat_persian_saffron: StandardMaterial3D = _make_mat(Color(0.88, 0.64, 0.16), 0.42, 0.04)

	# --- Persian rug (red medallion, matching the reference) ---
	_carpet_mat = StandardMaterial3D.new()
	_carpet_mat.roughness = 0.92
	_carpet_mat.metallic = 0.0
	_carpet_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_carpet_mat.albedo_texture = tex_carpet
	_carpet_mat.albedo_color = Color(0.95, 0.92, 0.88) if tex_carpet != null else Color(0.48, 0.10, 0.11)
	var mat_persian_carpet: StandardMaterial3D = _carpet_mat

	var mat_minakari_ceramic: StandardMaterial3D = _make_mat(Color(0.95, 0.97, 0.98) if tex_minakari != null else Color(0.08, 0.56, 0.62), 0.22, 0.05, tex_minakari, Vector3.ONE)
	var mat_khatam_inlay: StandardMaterial3D = _make_mat(Color(0.92, 0.88, 0.82) if tex_khatam != null else Color(0.68, 0.52, 0.24), 0.30, 0.08, tex_khatam, Vector3(1.2, 1.2, 1.2))
	var mat_termeh_fabric: StandardMaterial3D = _make_mat(Color(0.88, 0.84, 0.80) if tex_termeh != null else Color(0.48, 0.10, 0.11), 0.86, 0.0, tex_termeh, Vector3(1.4, 1.4, 1.4))
	mat_termeh_fabric.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	# --- Table felt with woven gold ornamental border ---
	var mat_baize: StandardMaterial3D = _make_mat(Color(0.16, 0.46, 0.30) if tex_baize != null else Color(0.10, 0.36, 0.22), 0.90, 0.0, tex_baize, Vector3(4.5, 4.5, 4.5))
	mat_baize.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var mat_baize_border: StandardMaterial3D = _make_mat(Color(0.10, 0.32, 0.20) if tex_baize != null else Color(0.06, 0.24, 0.14), 0.92, 0.0, tex_baize, Vector3(4.0, 4.0, 4.0))
	mat_baize_border.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var mat_felt_border: StandardMaterial3D = _make_mat(Color(0.94, 0.97, 0.94), 0.90, 0.0, tex_felt_border, Vector3.ONE)
	mat_felt_border.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var mat_table_top: StandardMaterial3D = _make_mat(Color(1.0, 0.98, 0.95), 0.30, 0.03, tex_table_top, Vector3(1.6, 1.6, 1.6))
	var mat_contact_shadow: StandardMaterial3D = StandardMaterial3D.new()
	mat_contact_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_contact_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_contact_shadow.albedo_texture = tex_contact
	mat_contact_shadow.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat_contact_shadow.cull_mode = BaseMaterial3D.CULL_DISABLED

	_shared_mats = {
		"plaster_wall": mat_plaster_wall,
		"plaster_vault": mat_plaster_vault,
		"plaster_alcove": mat_plaster_alcove,
		"parquet": mat_parquet,
		"tile_mosaic": mat_tile_mosaic,
		"stained_glass": mat_stained_glass,
		"felt_border": mat_felt_border,
		"table_top": mat_table_top,
		"contact_shadow": mat_contact_shadow,
		"baize_emerald": mat_baize,
		"baize_border": mat_baize_border,
		"walnut_polished": mat_walnut_polished,
		"walnut_mid": mat_walnut_mid,
		"walnut_dark": mat_walnut_dark,
		"mahogany": mat_mahogany,
		"ebony": mat_ebony_wood,
		"brass": mat_brass,
		"aged_brass": mat_aged_brass,
		"emerald_jade": mat_emerald_jade,
		"bulb_glow": mat_bulb_glow,
		"lampshade_glow": mat_lampshade_glow,
		"abajour_shade": mat_abajour_shade,
		"desk_lamp_shade": _desk_lamp_shade_mat,
		"left_lamp_shade": _left_lamp_shade_mat,
		"right_lantern_glow": _right_lantern_glow_mat,
		"window_glass": mat_window_glass,
		"window_glass_glint": mat_window_glass_glint,
		"leather_green": mat_leather_green,
		"leather_green_dark": mat_leather_green_dark,
		"velvet_curtain": mat_velvet_curtain,
		"marble": mat_marble,
		"porcelain": mat_porcelain,
		"coffee": mat_coffee_dark,
		"steam": mat_steam,
		"leaf_dark": mat_leaf_dark,
		"leaf_mid": mat_leaf_mid,
		"leaf_bright": mat_leaf_bright,
		"book_red": mat_book_red,
		"book_green": mat_book_green,
		"book_navy": mat_book_navy,
		"book_brown": mat_book_brown,
		"book_ochre": mat_book_ochre,
		"book_burgundy": mat_book_burgundy,
		"book_hafez": mat_book_hafez,
		"book_shahnameh": mat_book_shahnameh,
		"book_golestan": mat_book_golestan,
		"book_abru_cobalt": mat_book_abru_cobalt,
		"book_abru_amber": mat_book_abru_amber,
		"book_shamseh_ruby": mat_book_shamseh_ruby,
		"book_shamseh_emerald": mat_book_shamseh_emerald,
		"book_shamseh_lapis": mat_book_shamseh_lapis,
		"book_shamseh_tan": mat_book_shamseh_tan,
		"book_cloth_ochre": mat_book_cloth_ochre,
		"book_cloth_teal": mat_book_cloth_teal,
		"book_cloth_crimson": mat_book_cloth_crimson,
		"book_cloth_olive": mat_book_cloth_olive,
		"book_filigree_plum": mat_book_filigree_plum,
		"book_filigree_saffron": mat_book_filigree_saffron,
		"book_filigree_copper": mat_book_filigree_copper,
		"book_filigree_teal": mat_book_filigree_teal,
		"book_filigree_ivory": mat_book_filigree_ivory,
		"book_pages": mat_book_pages,
		"window_twilight_view": mat_window_twilight_view,
		"rug_crimson": mat_rug_crimson,
		"rug_navy": mat_rug_navy,
		"rug_gold": mat_rug_gold,
		"rug_cream": mat_rug_cream,
		"terracotta": mat_terracotta,
		"cream_plaster": mat_cream_plaster,
		"tea_amber": mat_tea_amber,
		"stained_amber": mat_stained_amber,
		"stained_emerald": mat_stained_emerald,
		"stained_ruby": mat_stained_ruby,
		"stained_cobalt": mat_stained_cobalt,
		"stained_turquoise": mat_stained_turquoise,
		"fairy_glow": mat_fairy_glow,
		"cove_glow": mat_cove_glow,
		"persian_turquoise": mat_persian_turquoise,
		"persian_cobalt": mat_persian_cobalt,
		"persian_copper": mat_persian_copper,
		"persian_saffron": mat_persian_saffron,
		"persian_carpet": mat_persian_carpet,
		"minakari_ceramic": mat_minakari_ceramic,
		"khatam_inlay": mat_khatam_inlay,
		"termeh_fabric": mat_termeh_fabric
	}


func _build_luxury_game_environment() -> void:
	_init_lounge_materials()

	var props_root: Node3D = get_node_or_null("CafeProps") as Node3D
	if not props_root:
		props_root = Node3D.new()
		props_root.name = "CafeProps"
		add_child(props_root)

	for ch: Node in props_root.get_children():
		ch.queue_free()

	_lounge_root = Node3D.new()
	_lounge_root.name = "CafeFekrLounge3D"
	props_root.add_child(_lounge_root)

	_lounge_backdrop_root = Node3D.new()
	_lounge_backdrop_root.name = "LoungeBackdrop3D"
	_lounge_root.add_child(_lounge_backdrop_root)

	_ceiling_root = Node3D.new()
	_ceiling_root.name = "Ceiling3D"
	_lounge_backdrop_root.add_child(_ceiling_root)

	_steam_wisps.clear()
	_steam_base_positions.clear()
	_steam_phases.clear()
	_interactive_props.clear()
	_prop_tweens.clear()
	_desk_lamp_on = true
	_left_lamp_on = true
	_right_lantern_on = true
	_window_doors_open = false
	_khatam_box_open = false
	_hero_book_pulled = false
	_window_door_left = null
	_window_door_right = null
	_khatam_lid_pivot = null
	_armillary_rings_pivot = null
	_clock_hands_pivot = null
	_samovar_teapot_pivot = null
	_hero_book_pivot = null
	_desk_lamp_glow_pool = null
	_right_lantern_glow_pool = null

	# 1. Low carved walnut sofreh table with green felt & gold border
	if board_container:
		board_container.position = Vector3(0.0, TABLE_TOP_Y, 0.0)
	var table_root: Node3D = get_node_or_null("TableRoot") as Node3D
	if table_root:
		_build_foreground_gaming_table(table_root)

	# 2. Herringbone parquet floor & Persian rug
	_build_floor_rug_and_corners(_lounge_root)

	# 3. Warm plaster room shell: walls, barrel-vault ceiling, tile-banded pilasters
	_build_room_shell(_lounge_backdrop_root)

	# 4. Back arched alcove with built-in walnut bookshelf & brass plaque
	_build_back_bookcase_and_sign(_lounge_backdrop_root)

	# 5. Left wall orosi stained-glass window with interactive casement doors
	_build_left_stained_glass_window(_lounge_backdrop_root)

	# 6. Right wall red paisley curtain + round brass samovar side table
	_build_right_curtain_and_side_table(_lounge_backdrop_root)

	# 7. Hanging brass lantern from the vault
	_build_hanging_lantern(_lounge_backdrop_root)

	# 8. Warm sunlit parlor lighting
	_apply_parlor_lighting()


func _apply_parlor_lighting() -> void:
	var env_node: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node and env_node.environment:
		var env: Environment = env_node.environment
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.20, 0.13, 0.08, 1.0)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(1.0, 0.90, 0.78, 1.0)
		env.ambient_light_energy = 0.64
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 0.98
		env.glow_enabled = false

	var sun: DirectionalLight3D = get_node_or_null("SunLight") as DirectionalLight3D
	if sun:
		sun.look_at_from_position(Vector3(-4.5, 2.7, -1.5), Vector3(0.2, 0.2, 0.0), Vector3.UP)
		sun.light_color = Color(1.0, 0.90, 0.74)
		sun.light_energy = 1.35
		sun.light_specular = 0.25
		sun.shadow_enabled = not _is_mobile_gpu
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 9.0
		sun.shadow_blur = 0.35
		sun.shadow_bias = 0.04

	var lantern_light: OmniLight3D = get_node_or_null("TableLampLight") as OmniLight3D
	if lantern_light:
		lantern_light.position = Vector3(0.0, 1.92, -0.55)
		lantern_light.light_color = Color(1.0, 0.80, 0.50)
		lantern_light.light_energy = 1.30
		lantern_light.light_specular = 0.0
		lantern_light.omni_range = 5.5
		lantern_light.omni_attenuation = 1.2
		lantern_light.shadow_enabled = false
		lantern_light.visible = true

	var fill_light: OmniLight3D = get_node_or_null("WallFillLight") as OmniLight3D
	if fill_light:
		fill_light.position = Vector3(-0.6, 1.5, 0.8)
		fill_light.light_color = Color(1.0, 0.90, 0.78)
		fill_light.light_energy = 0.45
		fill_light.light_specular = 0.0
		fill_light.omni_range = 7.0
		fill_light.omni_attenuation = 1.0
		fill_light.shadow_enabled = false
		fill_light.visible = true


func _build_room_shell(parent: Node3D) -> void:
	var mat_wall: Material = _shared_mats["plaster_wall"]
	var mat_vault: Material = _shared_mats["plaster_vault"]
	var mat_walnut_mid: Material = _shared_mats["walnut_mid"]
	var mat_walnut_dark: Material = _shared_mats["walnut_dark"]
	var mat_walnut_pol: Material = _shared_mats["walnut_polished"]
	var mat_tile: Material = _shared_mats["tile_mosaic"]
	var mat_parquet: Material = _shared_mats["parquet"]

	# Floor: herringbone walnut parquet
	var floor_mesh: MeshInstance3D = get_node_or_null("FloorMesh") as MeshInstance3D
	if floor_mesh:
		var pm: PlaneMesh = PlaneMesh.new()
		pm.size = Vector2(3.7, 7.0)
		pm.material = mat_parquet
		floor_mesh.mesh = pm
		floor_mesh.position = Vector3(0.0, ROOM_FLOOR_Y, 0.85)
		floor_mesh.rotation_degrees = Vector3.ZERO
		floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var old_wall: Node = get_node_or_null("WallMesh")
	if old_wall:
		(old_wall as Node3D).visible = false
	var old_wain: Node = get_node_or_null("WallWainscot")
	if old_wain:
		(old_wain as Node3D).visible = false

	var shell: Node3D = Node3D.new()
	shell.name = "ParlorShell3D"
	parent.add_child(shell)

	var wall_h: float = ROOM_WALL_TOP - ROOM_FLOOR_Y
	var wall_cy: float = ROOM_FLOOR_Y + wall_h * 0.5
	var room_depth: float = ROOM_FRONT_Z - ROOM_BACK_Z
	var room_cz: float = (ROOM_FRONT_Z + ROOM_BACK_Z) * 0.5

	# Back & front walls
	_add_box(shell, Vector3(ROOM_HALF_W * 2.0, wall_h, 0.2), Vector3(0.0, wall_cy, ROOM_BACK_Z), mat_wall)
	_add_box(shell, Vector3(ROOM_HALF_W * 2.0, wall_h, 0.2), Vector3(0.0, wall_cy, ROOM_FRONT_Z), mat_wall)
	# Right wall
	_add_box(shell, Vector3(0.2, wall_h, room_depth), Vector3(ROOM_HALF_W, wall_cy, room_cz), mat_wall)
	# Left wall built around the window opening
	var win_h: float = WINDOW_Y_MAX - WINDOW_Y_MIN
	var left_below_h: float = WINDOW_Y_MIN - ROOM_FLOOR_Y
	_add_box(shell, Vector3(0.2, left_below_h, room_depth), Vector3(-ROOM_HALF_W, ROOM_FLOOR_Y + left_below_h * 0.5, room_cz), mat_wall)
	var left_above_h: float = (ROOM_FLOOR_Y + wall_h) - WINDOW_Y_MAX
	_add_box(shell, Vector3(0.2, left_above_h, room_depth), Vector3(-ROOM_HALF_W, WINDOW_Y_MAX + left_above_h * 0.5, room_cz), mat_wall)
	var left_back_len: float = WINDOW_Z_MIN - ROOM_BACK_Z
	_add_box(shell, Vector3(0.2, win_h, left_back_len), Vector3(-ROOM_HALF_W, WINDOW_Y_MIN + win_h * 0.5, ROOM_BACK_Z + left_back_len * 0.5), mat_wall)
	var left_front_len: float = ROOM_FRONT_Z - WINDOW_Z_MAX
	_add_box(shell, Vector3(0.2, win_h, left_front_len), Vector3(-ROOM_HALF_W, WINDOW_Y_MIN + win_h * 0.5, WINDOW_Z_MAX + left_front_len * 0.5), mat_wall)

	# Dark walnut baseboards
	_add_box(shell, Vector3(ROOM_HALF_W * 2.0 - 0.1, 0.15, 0.05), Vector3(0.0, ROOM_FLOOR_Y + 0.075, ROOM_INNER_BACK_Z + 0.025), mat_walnut_dark)
	_add_box(shell, Vector3(0.05, 0.15, room_depth - 0.1), Vector3(ROOM_INNER_HALF_W - 0.025, ROOM_FLOOR_Y + 0.075, room_cz), mat_walnut_dark)
	_add_box(shell, Vector3(0.05, 0.15, room_depth - 0.1), Vector3(-ROOM_INNER_HALF_W + 0.025, ROOM_FLOOR_Y + 0.075, room_cz), mat_walnut_dark)

	# Two walnut pilasters with turquoise tile mosaic bands flanking the alcove
	for side_s: float in [-1.0, 1.0]:
		var px: float = side_s * 1.36
		var pz: float = -2.42
		_add_box(shell, Vector3(0.30, wall_h, 0.28), Vector3(px, wall_cy, pz), mat_walnut_mid)
		_add_box(shell, Vector3(0.36, 0.20, 0.34), Vector3(px, ROOM_FLOOR_Y + 0.10, pz), mat_walnut_dark)
		_add_box(shell, Vector3(0.38, 0.10, 0.36), Vector3(px, ROOM_FLOOR_Y + 0.22, pz), mat_walnut_pol)
		_add_box(shell, Vector3(0.38, 0.14, 0.36), Vector3(px, ROOM_WALL_TOP - 0.10, pz), mat_walnut_pol)
		_add_box(shell, Vector3(0.42, 0.08, 0.40), Vector3(px, ROOM_WALL_TOP - 0.02, pz), mat_walnut_dark)
		for band_y: float in [0.36, 1.52]:
			_add_box(shell, Vector3(0.32, 0.24, 0.30), Vector3(px, band_y, pz), mat_tile)
			_add_box(shell, Vector3(0.34, 0.03, 0.32), Vector3(px, band_y + 0.135, pz), mat_walnut_pol)
			_add_box(shell, Vector3(0.34, 0.03, 0.32), Vector3(px, band_y - 0.135, pz), mat_walnut_pol)

	var baked_shell: MeshInstance3D = _bake_static_branch_to_merged_mesh(shell, "BakedParlorShellMesh")
	if baked_shell:
		baked_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _build_foreground_gaming_table(table_root: Node3D) -> void:
	var mat_baize: Material = _shared_mats["baize_emerald"]
	var mat_felt_border: Material = _shared_mats["felt_border"]
	var mat_table_top: Material = _shared_mats["table_top"]
	var mat_walnut_pol: Material = _shared_mats["walnut_polished"]
	var mat_walnut_mid: Material = _shared_mats["walnut_mid"]
	var mat_walnut_dark: Material = _shared_mats["walnut_dark"]
	var mat_brass: Material = _shared_mats["brass"]
	var mat_aged_brass: Material = _shared_mats["aged_brass"]

	var top_y: float = TABLE_TOP_Y
	var felt_y: float = top_y - 0.0145

	# Soft grounding contact shadow on the rug beneath the low table (1 cheap unshaded plane)
	var old_shadow: Node = table_root.get_node_or_null("TableContactShadow")
	if old_shadow:
		old_shadow.queue_free()
	var contact_shadow: MeshInstance3D = _add_plane(table_root, Vector2(2.75, 2.65), Vector3(0.0, -0.7655, 0.0), _shared_mats["contact_shadow"])
	contact_shadow.name = "TableContactShadow"
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if table_root.has_node("TableMesh"):
		var t_mesh: MeshInstance3D = table_root.get_node("TableMesh") as MeshInstance3D
		var bm_top: BoxMesh = BoxMesh.new()
		bm_top.size = Vector3(1.96, 0.055, 1.88)
		bm_top.material = mat_table_top
		t_mesh.mesh = bm_top
		t_mesh.position = Vector3(0.0, felt_y - 0.0285, 0.0)
		t_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	if table_root.has_node("TableMat"):
		var tm_node: MeshInstance3D = table_root.get_node("TableMat") as MeshInstance3D
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(1.56, 0.008, 1.52)
		bm.material = mat_baize
		tm_node.mesh = bm
		tm_node.position = Vector3(0.0, felt_y - 0.004, 0.0)
		tm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if table_root.has_node("TableRim"):
		(table_root.get_node("TableRim") as Node3D).visible = false
	for hidden_name: String in ["TablePedestal", "Foot1", "Foot2"]:
		var hn: Node = table_root.get_node_or_null(hidden_name)
		if hn:
			(hn as Node3D).visible = false

	var old_frame: Node = table_root.get_node_or_null("LuxuryArenaFrame")
	if old_frame:
		old_frame.queue_free()

	var arena_frame: Node3D = Node3D.new()
	arena_frame.name = "LuxuryArenaFrame"
	table_root.add_child(arena_frame)

	# Green felt with woven gold ornamental border (top face)
	_add_plane(arena_frame, Vector2(1.56, 1.52), Vector3(0.0, felt_y + 0.0005, 0.0), mat_felt_border)

	# Inner dark lip framing the felt
	var inner_x: float = 0.78
	var inner_z: float = 0.76
	_add_box(arena_frame, Vector3(inner_x * 2.0 + 0.04, 0.014, 0.024), Vector3(0.0, felt_y - 0.003, -inner_z), mat_walnut_dark)
	_add_box(arena_frame, Vector3(inner_x * 2.0 + 0.04, 0.014, 0.024), Vector3(0.0, felt_y - 0.003, inner_z), mat_walnut_dark)
	_add_box(arena_frame, Vector3(0.024, 0.014, inner_z * 2.0), Vector3(-inner_x, felt_y - 0.003, 0.0), mat_walnut_dark)
	_add_box(arena_frame, Vector3(0.024, 0.014, inner_z * 2.0), Vector3(inner_x, felt_y - 0.003, 0.0), mat_walnut_dark)

	# Wide polished walnut top rails
	var rail_w: float = 0.21
	var rail_h: float = 0.022
	var rail_y: float = top_y - 0.007
	var rail_cx: float = inner_x + rail_w * 0.5
	var rail_cz: float = inner_z + rail_w * 0.5
	var full_w: float = (inner_x + rail_w) * 2.0
	var full_d: float = (inner_z + rail_w) * 2.0
	_add_box(arena_frame, Vector3(full_w, rail_h, rail_w), Vector3(0.0, rail_y, -rail_cz), mat_walnut_pol)
	_add_box(arena_frame, Vector3(full_w, rail_h, rail_w), Vector3(0.0, rail_y, rail_cz), mat_walnut_pol)
	_add_box(arena_frame, Vector3(rail_w, rail_h, inner_z * 2.0), Vector3(-rail_cx, rail_y, 0.0), mat_walnut_pol)
	_add_box(arena_frame, Vector3(rail_w, rail_h, inner_z * 2.0), Vector3(rail_cx, rail_y, 0.0), mat_walnut_pol)

	# Molded outer bullnose lip
	var groove_x: float = inner_x + rail_w * 0.76
	var groove_z: float = inner_z + rail_w * 0.76
	_add_box(arena_frame, Vector3(groove_x * 2.0, 0.004, 0.010), Vector3(0.0, top_y + 0.0045, -groove_z), mat_walnut_dark)
	_add_box(arena_frame, Vector3(groove_x * 2.0, 0.004, 0.010), Vector3(0.0, top_y + 0.0045, groove_z), mat_walnut_dark)
	_add_box(arena_frame, Vector3(0.010, 0.004, groove_z * 2.0), Vector3(-groove_x, top_y + 0.0045, 0.0), mat_walnut_dark)
	_add_box(arena_frame, Vector3(0.010, 0.004, groove_z * 2.0), Vector3(groove_x, top_y + 0.0045, 0.0), mat_walnut_dark)

	# Outer stepped ogee rim overhang
	_add_box(arena_frame, Vector3(full_w + 0.06, 0.026, 0.032), Vector3(0.0, top_y - 0.024, -(inner_z + rail_w + 0.01)), mat_walnut_mid)
	_add_box(arena_frame, Vector3(full_w + 0.06, 0.026, 0.032), Vector3(0.0, top_y - 0.024, (inner_z + rail_w + 0.01)), mat_walnut_mid)
	_add_box(arena_frame, Vector3(0.032, 0.026, full_d + 0.06), Vector3(-(inner_x + rail_w + 0.01), top_y - 0.024, 0.0), mat_walnut_mid)
	_add_box(arena_frame, Vector3(0.032, 0.026, full_d + 0.06), Vector3((inner_x + rail_w + 0.01), top_y - 0.024, 0.0), mat_walnut_mid)

	# Low carved apron with molded panels (sofreh table proportions)
	var apron_y: float = felt_y - 0.1055
	var apron_h: float = 0.10
	var apron_z: float = 0.93
	var apron_x: float = 0.95
	_add_box(arena_frame, Vector3(1.88, apron_h, 0.045), Vector3(0.0, apron_y, apron_z), mat_walnut_dark)
	_add_box(arena_frame, Vector3(1.88, apron_h, 0.045), Vector3(0.0, apron_y, -apron_z), mat_walnut_dark)
	_add_box(arena_frame, Vector3(0.045, apron_h, 1.82), Vector3(-apron_x, apron_y, 0.0), mat_walnut_dark)
	_add_box(arena_frame, Vector3(0.045, apron_h, 1.82), Vector3(apron_x, apron_y, 0.0), mat_walnut_dark)
	_add_box(arena_frame, Vector3(1.16, 0.062, 0.018), Vector3(0.0, apron_y, apron_z + 0.022), mat_walnut_mid)
	_add_box(arena_frame, Vector3(1.10, 0.042, 0.022), Vector3(0.0, apron_y, apron_z + 0.024), mat_walnut_dark)
	_add_box(arena_frame, Vector3(1.92, 0.018, 0.058), Vector3(0.0, apron_y + 0.047, apron_z), mat_walnut_mid)
	_add_box(arena_frame, Vector3(1.92, 0.020, 0.062), Vector3(0.0, apron_y - 0.047, apron_z), mat_walnut_mid)
	for side_sign: float in [-1.0, 1.0]:
		var rx: float = side_sign * 0.65
		var rz: float = apron_z + 0.025
		_add_box(arena_frame, Vector3(0.16, 0.085, 0.028), Vector3(rx, apron_y, rz), mat_walnut_mid)
		_add_box(arena_frame, Vector3(0.125, 0.058, 0.032), Vector3(rx, apron_y, rz + 0.003), mat_walnut_dark)
		_add_sphere(arena_frame, 0.016, 0.014, Vector3(rx, apron_y, rz + 0.020), mat_aged_brass)

	# Short turned legs with brass collars and foot caps
	var leg_top: float = apron_y - apron_h * 0.5
	var leg_h: float = leg_top - ROOM_FLOOR_Y
	var leg_cy: float = ROOM_FLOOR_Y + leg_h * 0.5
	for lx_sign: float in [-1.0, 1.0]:
		for lz_sign: float in [-1.0, 1.0]:
			var leg_x: float = lx_sign * 0.84
			var leg_z: float = lz_sign * 0.84
			_add_cyl(arena_frame, 0.068, 0.048, leg_h, Vector3(leg_x, leg_cy, leg_z), mat_walnut_dark, Vector3.ZERO, 12)
			_add_cyl(arena_frame, 0.074, 0.074, 0.018, Vector3(leg_x, leg_top - 0.012, leg_z), mat_aged_brass, Vector3.ZERO, 12)
			_add_sphere(arena_frame, 0.062, 0.075, Vector3(leg_x, leg_top - 0.055, leg_z), mat_walnut_mid, Vector3.ZERO, 10)
			_add_cyl(arena_frame, 0.054, 0.058, 0.022, Vector3(leg_x, ROOM_FLOOR_Y + 0.011, leg_z), mat_aged_brass, Vector3.ZERO, 12)

	# Senior polish: polished edge highlight strips along the outer rim
	for edge_s: float in [-1.0, 1.0]:
		_add_box(arena_frame, Vector3(full_w + 0.07, 0.006, 0.018), Vector3(0.0, top_y + 0.0055, edge_s * (inner_z + rail_w + 0.012)), mat_walnut_pol)
		_add_box(arena_frame, Vector3(0.018, 0.006, full_d + 0.07), Vector3(edge_s * (inner_x + rail_w + 0.012), top_y + 0.0055, 0.0), mat_walnut_pol)

	# Brass corner brackets on the four outer corners of the table top
	for cx_s: float in [-1.0, 1.0]:
		for cz_s: float in [-1.0, 1.0]:
			_add_box(arena_frame, Vector3(0.12, 0.005, 0.045), Vector3(cx_s * 0.925, top_y + 0.0065, cz_s * 0.90), mat_brass)
			_add_box(arena_frame, Vector3(0.045, 0.005, 0.12), Vector3(cx_s * 0.9625, top_y + 0.0065, cz_s * 0.8625), mat_brass)
			_add_sphere(arena_frame, 0.012, 0.010, Vector3(cx_s * 0.945, top_y + 0.0085, cz_s * 0.885), mat_aged_brass, Vector3.ZERO, 8)

	# Brass inlay line and central medallion on the carved apron
	_add_box(arena_frame, Vector3(1.04, 0.012, 0.006), Vector3(0.0, apron_y, apron_z + 0.036), mat_aged_brass)
	for side_s: float in [-1.0, 1.0]:
		_add_box(arena_frame, Vector3(0.006, 0.012, 1.02), Vector3(side_s * (apron_x + 0.025), apron_y, 0.0), mat_aged_brass)
	_add_cyl(arena_frame, 0.042, 0.042, 0.012, Vector3(0.0, apron_y, apron_z + 0.038), mat_brass, Vector3(90.0, 0.0, 0.0), 14)
	_add_cyl(arena_frame, 0.026, 0.026, 0.016, Vector3(0.0, apron_y, apron_z + 0.040), mat_aged_brass, Vector3(90.0, 0.0, 0.0), 12)
	_add_sphere(arena_frame, 0.011, 0.011, Vector3(0.0, apron_y, apron_z + 0.050), mat_brass, Vector3.ZERO, 8)

	var baked_frame: MeshInstance3D = _bake_static_branch_to_merged_mesh(arena_frame, "BakedTableFrameMesh")
	if baked_frame:
		baked_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _build_floor_rug_and_corners(parent: Node3D) -> void:
	var floor_grp: Node3D = Node3D.new()
	floor_grp.name = "FloorRug3D"
	parent.add_child(floor_grp)

	var mat_navy: Material = _shared_mats["rug_navy"]
	var mat_cream: Material = _shared_mats["rug_cream"]
	var mat_carpet: Material = _shared_mats["persian_carpet"]

	var rug_y: float = ROOM_FLOOR_Y + 0.008
	_add_box(floor_grp, Vector3(3.08, 0.010, 2.68), Vector3(0.0, rug_y - 0.003, 0.20), mat_navy)
	_add_plane(floor_grp, Vector2(3.00, 2.60), Vector3(0.0, rug_y + 0.003, 0.20), mat_carpet)
	for side_s: float in [-1.0, 1.0]:
		_add_box(floor_grp, Vector3(0.07, 0.006, 2.58), Vector3(side_s * 1.52, rug_y - 0.001, 0.20), mat_cream)

	_bake_static_branch_to_merged_mesh(floor_grp, "BakedFloorLoungeMesh")


func _pick_random_book_cover_mats(count: int) -> Array[Material]:
	var pool: Array[Material] = [
		_shared_mats["book_hafez"],
		_shared_mats["book_shahnameh"],
		_shared_mats["book_golestan"],
		_shared_mats["book_abru_cobalt"],
		_shared_mats["book_abru_amber"],
		_shared_mats["book_shamseh_ruby"],
		_shared_mats["book_shamseh_emerald"],
		_shared_mats["book_shamseh_lapis"],
		_shared_mats["book_shamseh_tan"],
		_shared_mats["book_cloth_ochre"],
		_shared_mats["book_cloth_teal"],
		_shared_mats["book_cloth_crimson"],
		_shared_mats["book_cloth_olive"],
		_shared_mats["book_filigree_plum"],
		_shared_mats["book_filigree_saffron"],
		_shared_mats["book_filigree_copper"],
		_shared_mats["book_filigree_teal"],
		_shared_mats["book_filigree_ivory"]
	]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var n: int = pool.size()
	for i: int in range(n - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Material = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var result: Array[Material] = []
	for k: int in range(count):
		result.append(pool[k % n])
	return result


func _populate_book_row(parent: Node3D, x_start: float, x_end: float, y_shelf: float, z_pos: float, count: int, h_min: float, h_max: float) -> void:
	var book_mats: Array[Material] = [
		_shared_mats["book_red"],
		_shared_mats["book_green"],
		_shared_mats["book_navy"],
		_shared_mats["book_brown"],
		_shared_mats["book_burgundy"],
		_shared_mats["book_cloth_ochre"],
		_shared_mats["book_cloth_teal"],
		_shared_mats["book_cloth_crimson"],
		_shared_mats["book_cloth_olive"],
		_shared_mats["book_shamseh_ruby"],
		_shared_mats["book_shamseh_emerald"],
		_shared_mats["book_shamseh_lapis"],
		_shared_mats["book_shamseh_tan"],
		_shared_mats["book_hafez"],
		_shared_mats["book_shahnameh"],
		_shared_mats["book_golestan"],
		_shared_mats["book_abru_cobalt"],
		_shared_mats["book_abru_amber"],
		_shared_mats["book_filigree_plum"],
		_shared_mats["book_filigree_saffron"],
		_shared_mats["book_filigree_copper"],
		_shared_mats["book_filigree_teal"],
		_shared_mats["book_filigree_ivory"]
	]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var mat_brass: Material = _shared_mats["aged_brass"]
	var total_w: float = x_end - x_start
	var step_x: float = total_w / float(maxi(count, 1))
	var prev_mat_idx: int = -1

	for i: int in range(count):
		var bx: float = x_start + (float(i) + 0.5) * step_x
		var bw: float = step_x * rng.randf_range(0.84, 0.92)
		var bh: float = lerpf(h_min, h_max, rng.randf())
		var bd: float = rng.randf_range(0.155, 0.195)
		var mat_idx: int = rng.randi_range(0, book_mats.size() - 1)
		if mat_idx == prev_mat_idx:
			mat_idx = (mat_idx + 1 + rng.randi_range(0, book_mats.size() - 2)) % book_mats.size()
		prev_mat_idx = mat_idx
		var b_mat: Material = book_mats[mat_idx]
		var tilt_z: float = 0.0
		if i == count - 1 and count >= 5:
			tilt_z = 7.5
		_add_box(parent, Vector3(bw, bh, bd), Vector3(bx, y_shelf + bh * 0.5, z_pos), b_mat, Vector3(0.0, 0.0, tilt_z))
		_add_box(parent, Vector3(bw * 0.92, 0.008, 0.006), Vector3(bx, y_shelf + bh * 0.78, z_pos + bd * 0.5 + 0.002), mat_brass, Vector3(0.0, 0.0, tilt_z))
		_add_box(parent, Vector3(bw * 0.92, 0.008, 0.006), Vector3(bx, y_shelf + bh * 0.24, z_pos + bd * 0.5 + 0.002), mat_brass, Vector3(0.0, 0.0, tilt_z))


func _build_horizontal_book(parent: Node3D, pos: Vector3, size: Vector3, mat_cover: Material, yaw_deg: float) -> Node3D:
	var b_node: Node3D = Node3D.new()
	b_node.position = pos
	b_node.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	parent.add_child(b_node)
	_add_box(b_node, size, Vector3.ZERO, mat_cover)
	_add_box(b_node, Vector3(size.x * 0.94, size.y * 0.74, size.z * 0.92), Vector3(0.0, 0.0, 0.004), _shared_mats["book_pages"])
	_add_box(b_node, Vector3(size.x * 0.98, size.y, 0.012), Vector3(0.0, 0.0, size.z * 0.5), mat_cover)
	_add_box(b_node, Vector3(0.010, size.y * 0.92, 0.016), Vector3(-size.x * 0.30, 0.0, size.z * 0.5), _shared_mats["aged_brass"])
	_add_box(b_node, Vector3(0.010, size.y * 0.92, 0.016), Vector3(size.x * 0.30, 0.0, size.z * 0.5), _shared_mats["aged_brass"])
	return b_node



func _build_back_bookcase_and_sign(parent: Node3D) -> void:
	var bc: Node3D = Node3D.new()
	bc.name = "BackBookcase3D"
	bc.position = Vector3(0.0, 0.0, -2.42)
	parent.add_child(bc)

	var mat_walnut_pol: Material = _shared_mats["walnut_polished"]
	var mat_walnut_mid: Material = _shared_mats["walnut_mid"]
	var mat_walnut_dark: Material = _shared_mats["walnut_dark"]
	var mat_brass: Material = _shared_mats["brass"]
	var mat_aged_brass: Material = _shared_mats["aged_brass"]
	var mat_alcove: Material = _shared_mats["plaster_alcove"]
	var mat_trim: Material = _shared_mats["cream_plaster"]

	# Arched plaster alcove recess behind the bookshelf
	_add_box(bc, Vector3(1.90, 1.98, 0.02), Vector3(0.0, 0.21, -0.125), mat_alcove)
	_add_cyl(bc, 0.95, 0.95, 0.02, Vector3(0.0, 1.20, -0.125), mat_alcove, Vector3(90.0, 0.0, 0.0), 20)
	for a_i: int in range(27):
		var at: float = float(a_i) / 26.0
		var aang: float = PI * at
		var ax: float = cos(aang) * 0.97
		var ay: float = 1.20 + sin(aang) * 0.97
		_add_box(bc, Vector3(0.14, 0.05, 0.06), Vector3(ax, ay, -0.095), mat_trim, Vector3(0.0, 0.0, rad_to_deg(aang) + 90.0))

	# Built-in walnut bookshelf (2 bays, 3 book shelves, lower cabinet)
	var shelf_depth: float = 0.30
	var shelf_w: float = 1.80
	var shelf_top: float = 1.02
	var shelf_bottom: float = ROOM_FLOOR_Y
	var shelf_h: float = shelf_top - shelf_bottom
	var shelf_cy: float = (shelf_top + shelf_bottom) * 0.5

	_add_box(bc, Vector3(shelf_w, shelf_h, 0.03), Vector3(0.0, shelf_cy, -0.135), mat_walnut_dark)
	for side_s: float in [-1.0, 1.0]:
		_add_box(bc, Vector3(0.06, shelf_h, shelf_depth), Vector3(side_s * 0.87, shelf_cy, 0.0), mat_walnut_mid)
	_add_box(bc, Vector3(0.05, shelf_h, shelf_depth - 0.02), Vector3(0.0, shelf_cy, 0.0), mat_walnut_mid)
	_add_box(bc, Vector3(1.92, 0.07, 0.34), Vector3(0.0, shelf_top + 0.035, 0.0), mat_walnut_pol)
	_add_box(bc, Vector3(1.98, 0.035, 0.38), Vector3(0.0, shelf_top + 0.085, 0.0), mat_walnut_pol)
	_add_box(bc, Vector3(1.90, 0.08, 0.33), Vector3(0.0, shelf_bottom + 0.04, 0.0), mat_walnut_dark)

	var shelf_ys: Array[float] = [-0.30, 0.14, 0.58, 1.02]
	for sy: float in shelf_ys:
		_add_box(bc, Vector3(1.74, 0.035, shelf_depth - 0.01), Vector3(0.0, sy, 0.0), mat_walnut_pol)

	# Lower cabinet doors with recessed panels and brass knobs
	var cab_top: float = -0.30
	var cab_bot: float = shelf_bottom + 0.08
	var cab_cy: float = (cab_top + cab_bot) * 0.5
	var cab_h: float = cab_top - cab_bot
	_add_box(bc, Vector3(1.74, 0.05, 0.03), Vector3(0.0, cab_top - 0.025, 0.145), mat_walnut_mid)
	_add_box(bc, Vector3(1.74, 0.05, 0.03), Vector3(0.0, cab_bot + 0.025, 0.145), mat_walnut_mid)
	for stile_x: float in [-0.85, -0.425, 0.0, 0.425, 0.85]:
		_add_box(bc, Vector3(0.05, cab_h, 0.03), Vector3(stile_x, cab_cy, 0.145), mat_walnut_mid)
	for door_cx: float in [-0.6375, -0.2125, 0.2125, 0.6375]:
		_add_box(bc, Vector3(0.34, cab_h - 0.10, 0.02), Vector3(door_cx, cab_cy, 0.148), mat_walnut_mid)
		_add_box(bc, Vector3(0.25, cab_h - 0.20, 0.014), Vector3(door_cx, cab_cy, 0.158), mat_walnut_dark)
		var knob_x: float = door_cx + (0.12 if door_cx < 0.0 else -0.12)
		_add_sphere(bc, 0.018, 0.020, Vector3(knob_x, cab_cy, 0.175), mat_brass, Vector3.ZERO, 8)

	# Books on the three shelves
	var book_shelf_ys: Array[float] = [-0.2825, 0.1575, 0.5975]
	var row_specs: Array[Dictionary] = [
		{"shelf": 0, "x0": -0.82, "x1": -0.07, "count": 8},
		{"shelf": 0, "x0": 0.07, "x1": 0.82, "count": 8},
		{"shelf": 1, "x0": -0.82, "x1": -0.07, "count": 8},
		{"shelf": 1, "x0": 0.42, "x1": 0.82, "count": 5},
		{"shelf": 2, "x0": -0.82, "x1": -0.42, "count": 5},
		{"shelf": 2, "x0": 0.07, "x1": 0.82, "count": 8}
	]
	for spec: Dictionary in row_specs:
		var sy: float = book_shelf_ys[int(spec["shelf"])]
		_populate_book_row(bc, float(spec["x0"]), float(spec["x1"]), sy, 0.02, int(spec["count"]), 0.26, 0.34)

	var stack_mats: Array[Material] = _pick_random_book_cover_mats(4)
	_build_horizontal_book(bc, Vector3(-0.22, book_shelf_ys[2] + 0.022, 0.03), Vector3(0.26, 0.042, 0.18), stack_mats[0], 2.0)
	_build_horizontal_book(bc, Vector3(-0.22, book_shelf_ys[2] + 0.062, 0.03), Vector3(0.23, 0.038, 0.16), stack_mats[1], -3.0)

	# Interactive hero book on the middle-right shelf (tap to pull out)
	_hero_book_pivot = _build_horizontal_book(bc, Vector3(0.22, book_shelf_ys[1] + 0.022, 0.02), Vector3(0.24, 0.042, 0.17), stack_mats[2], 1.5)
	if _hero_book_pivot:
		_hero_book_pivot.name = "HeroEstanteBookPivot"
		_bake_interactive_prop_branch(_hero_book_pivot, "BakedHeroEstanteBookMesh")
		_register_interactive_prop("estante_books", _hero_book_pivot, Vector3.ZERO, 0.19)

	# Ornate brass plaque above the bookshelf
	var plaque: Node3D = Node3D.new()
	plaque.name = "BrassPlaque"
	plaque.position = Vector3(0.0, 1.56, -0.10)
	bc.add_child(plaque)
	_add_box(plaque, Vector3(0.66, 0.38, 0.025), Vector3(0.0, 0.0, 0.0), mat_aged_brass)
	_add_box(plaque, Vector3(0.60, 0.32, 0.030), Vector3(0.0, 0.0, 0.004), mat_brass)
	_add_box(plaque, Vector3(0.52, 0.24, 0.034), Vector3(0.0, 0.0, 0.006), mat_aged_brass)
	_add_box(plaque, Vector3(0.48, 0.20, 0.038), Vector3(0.0, 0.0, 0.008), mat_brass)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			_add_box(plaque, Vector3(0.05, 0.05, 0.042), Vector3(sx * 0.285, sy * 0.155, 0.008), mat_aged_brass, Vector3(0.0, 0.0, 45.0))
			_add_sphere(plaque, 0.014, 0.014, Vector3(sx * 0.25, sy * 0.12, 0.012), mat_brass, Vector3.ZERO, 8)
	var font_fa: FontFile = null
	if ResourceLoader.exists("res://assets/fonts/hekayat.ttf"):
		font_fa = load("res://assets/fonts/hekayat.ttf") as FontFile
	var lbl: Label3D = Label3D.new()
	lbl.text = "کافه فکر"
	if font_fa:
		lbl.font = font_fa
	lbl.font_size = 96
	lbl.pixel_size = 0.0016
	lbl.modulate = Color(0.24, 0.15, 0.05, 1.0)
	lbl.outline_size = 0
	lbl.position = Vector3(0.0, 0.0, 0.03)
	plaque.add_child(lbl)
	_bake_interactive_prop_branch(plaque, "BakedBrassPlaqueMesh")
	_register_interactive_prop("estante_sign", plaque, Vector3(0.0, 0.0, 0.03), 0.34)

	var baked_bc: MeshInstance3D = _bake_static_branch_to_merged_mesh(bc, "BakedBookcaseMesh")
	if baked_bc:
		baked_bc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _build_left_stained_glass_window(parent: Node3D) -> void:
	var win_root: Node3D = Node3D.new()
	win_root.name = "LeftOrosiWindow"
	win_root.position = Vector3(-ROOM_INNER_HALF_W, 1.075, -1.45)
	win_root.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	win_root.scale = Vector3(1.15, 1.15, 1.0)
	parent.add_child(win_root)

	var mat_walnut_pol: Material = _shared_mats["walnut_polished"]
	var mat_walnut_mid: Material = _shared_mats["walnut_mid"]
	var mat_walnut_dark: Material = _shared_mats["walnut_dark"]
	var mat_brass: Material = _shared_mats["brass"]
	var mat_glass: Material = _shared_mats["stained_glass"]

	var frame_root: Node3D = Node3D.new()
	frame_root.name = "WindowFrame"
	win_root.add_child(frame_root)

	for side_s: float in [-1.0, 1.0]:
		_add_box(frame_root, Vector3(0.09, 1.78, 0.16), Vector3(side_s * 0.455, 0.0, 0.02), mat_walnut_mid)
		_add_box(frame_root, Vector3(0.035, 1.70, 0.18), Vector3(side_s * 0.415, 0.0, 0.03), mat_walnut_pol)
	_add_box(frame_root, Vector3(1.0, 0.09, 0.16), Vector3(0.0, 0.845, 0.02), mat_walnut_mid)
	_add_box(frame_root, Vector3(1.0, 0.07, 0.24), Vector3(0.0, -0.845, 0.06), mat_walnut_pol)
	_add_box(frame_root, Vector3(1.06, 0.035, 0.28), Vector3(0.0, -0.885, 0.08), mat_walnut_mid)
	_add_box(frame_root, Vector3(0.055, 1.66, 0.11), Vector3(0.0, 0.0, 0.03), mat_walnut_dark)
	_add_box(frame_root, Vector3(0.86, 0.055, 0.11), Vector3(0.0, 0.235, 0.03), mat_walnut_dark)
	_add_plane(frame_root, Vector2(0.84, 0.56), Vector3(0.0, 0.535, 0.02), mat_glass, Vector3(90.0, 0.0, 0.0))
	_add_box(frame_root, Vector3(0.028, 0.56, 0.03), Vector3(0.0, 0.535, 0.035), mat_walnut_dark)
	_add_box(frame_root, Vector3(0.84, 0.028, 0.03), Vector3(0.0, 0.535, 0.035), mat_walnut_dark)
	for sx: float in [-1.0, 1.0]:
		_add_sphere(frame_root, 0.018, 0.018, Vector3(sx * 0.40, 0.80, 0.09), mat_brass, Vector3.ZERO, 8)

	var baked_frame: MeshInstance3D = _bake_static_branch_to_merged_mesh(frame_root, "BakedWindowFrameMesh")
	if baked_frame:
		baked_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# Bright sunlit garden vista behind the opening (visible when casement doors swing open)
	var vista: MeshInstance3D = _add_plane(win_root, Vector2(0.92, 1.72), Vector3(0.0, 0.0, -0.075), _shared_mats["window_twilight_view"], Vector3(90.0, 0.0, 0.0))
	vista.set_meta("skip_bake", true)
	vista.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_window_door_left = _build_stained_glass_casement_door(win_root, true)
	_window_door_right = _build_stained_glass_casement_door(win_root, false)
	_register_interactive_prop("window_doors", win_root, Vector3(0.0, -0.30, 0.10), 0.55)


func _build_stained_glass_casement_door(win_root: Node3D, is_left: bool) -> Node3D:
	var dir: float = 1.0 if is_left else -1.0
	var door_piv: Node3D = Node3D.new()
	door_piv.name = "LeftWindowDoorPivot" if is_left else "RightWindowDoorPivot"
	door_piv.position = Vector3(-0.405 if is_left else 0.405, -0.30, 0.07)
	win_root.add_child(door_piv)

	var mat_walnut_pol: Material = _shared_mats["walnut_polished"]
	var mat_walnut_dark: Material = _shared_mats["walnut_dark"]
	var mat_glass: Material = _shared_mats["stained_glass"]
	var mat_brass: Material = _shared_mats["brass"]
	var mat_aged: Material = _shared_mats["aged_brass"]

	var w: float = 0.40
	var h: float = 1.02
	var cx: float = dir * (w * 0.5)

	_add_box(door_piv, Vector3(0.045, h, 0.035), Vector3(dir * 0.0225, 0.0, 0.0), mat_walnut_pol)
	_add_box(door_piv, Vector3(0.040, h, 0.035), Vector3(dir * (w - 0.02), 0.0, 0.0), mat_walnut_pol)
	_add_box(door_piv, Vector3(w, 0.045, 0.035), Vector3(cx, h * 0.5 - 0.0225, 0.0), mat_walnut_pol)
	_add_box(door_piv, Vector3(w, 0.060, 0.035), Vector3(cx, -h * 0.5 + 0.03, 0.0), mat_walnut_pol)
	_add_box(door_piv, Vector3(w - 0.07, 0.022, 0.022), Vector3(cx, 0.17, 0.0), mat_walnut_dark)
	_add_box(door_piv, Vector3(w - 0.07, 0.022, 0.022), Vector3(cx, -0.17, 0.0), mat_walnut_dark)
	_add_plane(door_piv, Vector2(w - 0.075, h - 0.09), Vector3(cx, 0.005, 0.0), mat_glass, Vector3(90.0, 0.0, 0.0))

	for hy: float in [-0.36, 0.36]:
		_add_cyl(door_piv, 0.010, 0.010, 0.06, Vector3(0.0, hy, 0.02), mat_brass, Vector3.ZERO, 8)
	var hx: float = dir * (w - 0.028)
	_add_box(door_piv, Vector3(0.018, 0.10, 0.010), Vector3(hx, -0.04, 0.022), mat_aged)
	_add_cyl(door_piv, 0.008, 0.008, 0.028, Vector3(hx, -0.03, 0.034), mat_brass, Vector3(90.0, 0.0, 0.0), 8)

	_bake_interactive_prop_branch(door_piv, "BakedLeftWindowDoorMesh" if is_left else "BakedRightWindowDoorMesh")
	return door_piv


func _build_right_curtain_and_side_table(parent: Node3D) -> void:
	var right_area: Node3D = Node3D.new()
	right_area.name = "RightLoungeArea3D"
	parent.add_child(right_area)

	var mat_brass: Material = _shared_mats["brass"]
	var mat_aged: Material = _shared_mats["aged_brass"]
	var mat_tea: Material = _shared_mats["tea_amber"]
	var mat_velvet: Material = _shared_mats["velvet_curtain"]

	# Red paisley curtain on the right wall, gathered with a brass tieback
	var curtain_root: Node3D = Node3D.new()
	curtain_root.name = "RightCrimsonCurtain"
	curtain_root.position = Vector3(ROOM_INNER_HALF_W - 0.02, 2.16, -1.15)
	right_area.add_child(curtain_root)

	var drape_mesh: ArrayMesh = _build_curtain_drape_mesh(0.98, 0.24, 0.34, 2.92, 4, 0.085)
	var drape_mi: MeshInstance3D = MeshInstance3D.new()
	drape_mi.name = "CurtainDrapeMesh"
	drape_mi.mesh = drape_mesh
	drape_mi.material_override = mat_velvet
	drape_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drape_mi.set_meta("skip_bake", true)
	curtain_root.add_child(drape_mi)

	_add_cyl(right_area, 0.018, 0.018, 1.22, Vector3(ROOM_INNER_HALF_W - 0.06, 2.17, -1.15), mat_brass, Vector3(90.0, 0.0, 0.0), 10)
	for rod_z: float in [-1.76, -0.54]:
		_add_sphere(right_area, 0.035, 0.045, Vector3(ROOM_INNER_HALF_W - 0.06, 2.17, rod_z), mat_brass, Vector3.ZERO, 10)
	_add_torus(right_area, 0.105, 0.135, Vector3(ROOM_INNER_HALF_W - 0.10, 0.055, -1.15), mat_brass, Vector3.ZERO, 14)
	_add_cyl(right_area, 0.02, 0.02, 0.08, Vector3(ROOM_INNER_HALF_W - 0.04, 0.055, -1.15), mat_aged, Vector3(0.0, 0.0, 90.0), 8)

	# Round brass side table with samovar & tea glass
	var side_tbl: Node3D = Node3D.new()
	side_tbl.name = "RightBrassSideTable"
	side_tbl.position = Vector3(1.42, 0.0, -1.05)
	right_area.add_child(side_tbl)

	var top_y: float = 0.14
	_add_cyl(side_tbl, 0.29, 0.29, 0.03, Vector3(0.0, top_y, 0.0), mat_brass, Vector3.ZERO, 20)
	_add_torus(side_tbl, 0.275, 0.30, Vector3(0.0, top_y - 0.012, 0.0), mat_aged, Vector3.ZERO, 20)
	_add_cyl(side_tbl, 0.25, 0.25, 0.025, Vector3(0.0, top_y - 0.035, 0.0), mat_aged, Vector3.ZERO, 18)
	for leg_i: int in range(3):
		var ang: float = deg_to_rad(90.0 + float(leg_i) * 120.0)
		var lx: float = cos(ang) * 0.21
		var lz: float = sin(ang) * 0.21
		_add_cyl(side_tbl, 0.022, 0.018, 0.86, Vector3(lx, -0.29, lz), mat_aged, Vector3.ZERO, 10)
		_add_sphere(side_tbl, 0.036, 0.05, Vector3(lx, 0.06, lz), mat_brass, Vector3.ZERO, 10)
		_add_sphere(side_tbl, 0.032, 0.045, Vector3(lx, -0.24, lz), mat_brass, Vector3.ZERO, 10)
		_add_sphere(side_tbl, 0.028, 0.04, Vector3(lx, -0.66, lz), mat_brass, Vector3.ZERO, 10)
	_add_torus(side_tbl, 0.195, 0.225, Vector3(0.0, -0.42, 0.0), mat_aged, Vector3.ZERO, 18)

	# Tea glass on a brass saucer
	var glass_pos: Vector3 = Vector3(-0.14, top_y + 0.015, 0.09)
	_add_cyl(side_tbl, 0.062, 0.062, 0.008, glass_pos, mat_brass, Vector3.ZERO, 14)
	_add_torus(side_tbl, 0.058, 0.066, glass_pos + Vector3(0.0, 0.004, 0.0), mat_aged, Vector3.ZERO, 14)
	_add_cyl(side_tbl, 0.036, 0.030, 0.095, glass_pos + Vector3(0.0, 0.052, 0.0), mat_tea, Vector3.ZERO, 12)
	_add_torus(side_tbl, 0.034, 0.039, glass_pos + Vector3(0.0, 0.099, 0.0), mat_aged, Vector3.ZERO, 12)

	# Samovar (interactive: tap to rattle the crown teapot & puff steam)
	var sam: Node3D = Node3D.new()
	sam.name = "PersianSamovar"
	sam.position = Vector3(1.42, top_y + 0.015, -1.05)
	sam.scale = Vector3(1.12, 1.12, 1.12)
	right_area.add_child(sam)
	_build_samovar_model(sam)
	_bake_interactive_prop_branch(sam, "BakedPersianSamovarMesh")
	_register_interactive_prop("estante_samovar", sam, Vector3(0.0, 0.26, 0.0), 0.24)

	var baked_right: MeshInstance3D = _bake_static_branch_to_merged_mesh(right_area, "BakedRightLoungeMesh")
	if baked_right:
		baked_right.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# Animated rising steam wisps above the tea glass
	var steam_root: Node3D = Node3D.new()
	steam_root.name = "TeacupSteamRoot"
	steam_root.position = Vector3(1.42 - 0.14, top_y + 0.015 + 0.115, -1.05 + 0.09)
	_lounge_root.add_child(steam_root)
	var mat_steam: Material = _shared_mats["steam"]
	for s_i: int in range(4):
		var phase: float = float(s_i) / 4.0
		var base_pos: Vector3 = Vector3((float(s_i % 2) - 0.5) * 0.012, 0.008 + float(s_i) * 0.016, 0.0)
		var wisp: MeshInstance3D = _add_sphere(steam_root, 0.016, 0.038, base_pos, mat_steam, Vector3.ZERO, 8)
		wisp.set_meta("skip_bake", true)
		_steam_wisps.append(wisp)
		_steam_base_positions.append(base_pos)
		_steam_phases.append(phase)


func _build_samovar_model(sam: Node3D) -> void:
	var mat_brass: Material = _shared_mats["brass"]
	var mat_aged: Material = _shared_mats["aged_brass"]
	var mat_porcelain: Material = _shared_mats["porcelain"]

	_add_cyl(sam, 0.105, 0.125, 0.035, Vector3(0.0, 0.018, 0.0), mat_aged, Vector3.ZERO, 14)
	_add_cyl(sam, 0.055, 0.085, 0.055, Vector3(0.0, 0.062, 0.0), mat_brass, Vector3.ZERO, 14)
	_add_sphere(sam, 0.145, 0.30, Vector3(0.0, 0.225, 0.0), mat_brass, Vector3.ZERO, 16)
	_add_cyl(sam, 0.095, 0.125, 0.075, Vector3(0.0, 0.395, 0.0), mat_brass, Vector3.ZERO, 14)
	_add_torus(sam, 0.095, 0.115, Vector3(0.0, 0.435, 0.0), mat_aged, Vector3.ZERO, 14)
	_add_cyl(sam, 0.055, 0.09, 0.05, Vector3(0.0, 0.465, 0.0), mat_brass, Vector3.ZERO, 14)
	_add_sphere(sam, 0.022, 0.03, Vector3(0.0, 0.505, 0.0), mat_aged, Vector3.ZERO, 10)
	for hs: float in [-1.0, 1.0]:
		_add_torus(sam, 0.026, 0.042, Vector3(hs * 0.155, 0.27, 0.0), mat_brass, Vector3(90.0, 0.0, 0.0), 10)
		_add_sphere(sam, 0.018, 0.022, Vector3(hs * 0.175, 0.27, 0.0), mat_aged, Vector3.ZERO, 8)
	_add_cyl(sam, 0.012, 0.012, 0.085, Vector3(0.0, 0.20, 0.155), mat_aged, Vector3(90.0, 0.0, 0.0), 8)
	_add_cyl(sam, 0.008, 0.008, 0.05, Vector3(0.0, 0.175, 0.20), mat_brass, Vector3.ZERO, 8)
	_add_sphere(sam, 0.016, 0.02, Vector3(0.0, 0.225, 0.20), mat_brass, Vector3.ZERO, 8)

	var teapot_piv: Node3D = Node3D.new()
	teapot_piv.name = "SamovarTeapotPivot"
	teapot_piv.position = Vector3(0.0, 0.50, 0.0)
	sam.add_child(teapot_piv)
	_samovar_teapot_pivot = teapot_piv
	_add_sphere(teapot_piv, 0.048, 0.065, Vector3(0.0, 0.025, 0.0), mat_porcelain, Vector3.ZERO, 12)
	_add_sphere(teapot_piv, 0.014, 0.018, Vector3(0.0, 0.062, 0.0), mat_brass, Vector3.ZERO, 8)
	_add_cyl(teapot_piv, 0.007, 0.011, 0.045, Vector3(0.048, 0.032, 0.0), mat_porcelain, Vector3(0.0, 0.0, -42.0), 8)
	_add_torus(teapot_piv, 0.016, 0.026, Vector3(-0.05, 0.03, 0.0), mat_brass, Vector3(90.0, 0.0, 0.0), 8)
	_bake_interactive_prop_branch(teapot_piv, "BakedSamovarTeapotMesh")


func _build_curtain_drape_mesh(width_top: float, width_tie: float, width_bottom: float, height: float, folds: int, fold_depth: float) -> ArrayMesh:
	var cols: int = 28
	var rows: int = 18
	var tie_v: float = 0.72
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()

	var width_at := func(v: float) -> float:
		if v < tie_v:
			var t: float = v / tie_v
			return lerpf(width_top, width_tie, pow(t, 1.7))
		var t2: float = (v - tie_v) / (1.0 - tie_v)
		return lerpf(width_tie, width_bottom, pow(t2, 0.75))

	var pos_at := func(u: float, v: float) -> Vector3:
		var w: float = width_at.call(v)
		var amp: float = fold_depth * (0.30 + 0.70 * (1.0 - v * 0.45))
		var fold: float = sin(u * PI * float(folds) * 2.0) * amp
		var px: float = -0.05 - absf(fold) * 1.15
		var pz: float = (u - 0.5) * w
		return Vector3(px, -v * height, pz)

	for r: int in range(rows + 1):
		var v: float = float(r) / float(rows)
		for c: int in range(cols + 1):
			var u: float = float(c) / float(cols)
			var p: Vector3 = pos_at.call(u, v)
			var eps: float = 0.01
			var u_hi: float = minf(u + eps, 1.0)
			var u_lo: float = maxf(u - eps, 0.0)
			var du: Vector3 = (pos_at.call(u_hi, v) - pos_at.call(u_lo, v)) / maxf(0.0001, u_hi - u_lo)
			var n: Vector3 = Vector3(-du.z, 0.0, du.x).normalized()
			if n.x > 0.0:
				n = -n
			verts.append(p)
			norms.append(n)
			uvs.append(Vector2(u * 1.7, v * 2.9))

	for r: int in range(rows):
		for c: int in range(cols):
			var i0: int = r * (cols + 1) + c
			var i1: int = i0 + 1
			var i2: int = i0 + (cols + 1)
			var i3: int = i2 + 1
			indices.append(i0)
			indices.append(i2)
			indices.append(i1)
			indices.append(i1)
			indices.append(i2)
			indices.append(i3)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_hanging_lantern(parent: Node3D) -> void:
	var lantern: Node3D = Node3D.new()
	lantern.name = "HangingBrassLantern"
	lantern.position = Vector3(0.0, 2.02, -0.55)
	if _ceiling_root != null:
		_ceiling_root.add_child(lantern)
	else:
		parent.add_child(lantern)

	var mat_brass: Material = _shared_mats["brass"]
	var mat_aged: Material = _shared_mats["aged_brass"]
	var mat_glow: Material = _shared_mats["right_lantern_glow"]

	var chain_top: float = ROOM_WALL_TOP
	var chain_len: float = chain_top - (lantern.position.y + 0.30)
	_add_cyl(lantern, 0.008, 0.008, chain_len, Vector3(0.0, 0.30 + chain_len * 0.5, 0.0), mat_aged, Vector3.ZERO, 6)
	_add_cyl(lantern, 0.055, 0.07, 0.03, Vector3(0.0, chain_top - lantern.position.y - 0.015, 0.0), mat_aged, Vector3.ZERO, 10)
	_add_cyl(lantern, 0.035, 0.165, 0.13, Vector3(0.0, 0.235, 0.0), mat_brass, Vector3.ZERO, 12)
	_add_torus(lantern, 0.155, 0.175, Vector3(0.0, 0.165, 0.0), mat_aged, Vector3.ZERO, 14)
	_add_sphere(lantern, 0.028, 0.04, Vector3(0.0, 0.315, 0.0), mat_brass, Vector3.ZERO, 10)
	_add_cyl(lantern, 0.135, 0.105, 0.30, Vector3(0.0, 0.0, 0.0), mat_glow, Vector3.ZERO, 8)
	for rib_i: int in range(8):
		var ang: float = float(rib_i) * PI * 0.25
		var rx: float = cos(ang) * 0.13
		var rz: float = sin(ang) * 0.13
		_add_box(lantern, Vector3(0.016, 0.31, 0.016), Vector3(rx, 0.0, rz), mat_brass, Vector3(0.0, -rad_to_deg(ang), 0.0))
	_add_torus(lantern, 0.128, 0.145, Vector3(0.0, 0.15, 0.0), mat_brass, Vector3.ZERO, 16)
	_add_torus(lantern, 0.10, 0.118, Vector3(0.0, -0.15, 0.0), mat_brass, Vector3.ZERO, 16)
	_add_cyl(lantern, 0.105, 0.045, 0.08, Vector3(0.0, -0.19, 0.0), mat_brass, Vector3.ZERO, 12)
	_add_sphere(lantern, 0.026, 0.036, Vector3(0.0, -0.25, 0.0), mat_aged, Vector3.ZERO, 10)

	_bake_interactive_prop_branch(lantern, "BakedHangingLanternMesh")
	_register_interactive_prop("right_table_lantern", lantern, Vector3(0.0, 0.0, 0.0), 0.30)
