extends Node

# NetworkManager Autoload (Singleton)
signal game_match_found(game_id: String)
signal game_data_received(data: Dictionary)
signal game_play_data_received(data: Dictionary)
signal game_play_time_received(time: int)
signal game_play_navigate_received(data: Dictionary)
signal turn_changed(turn: int)
signal turn_data_received(payload: Dictionary)
signal roll_result_received(payload: Dictionary)
signal out_of_move_received(payload: Dictionary)
signal win_happened_received(payload: Dictionary)
signal piece_selected(user_id: int, target_peace: int, extra: Dictionary)
signal piece_swapped(data: Dictionary)
signal piece_removed(data: Dictionary)
signal select_remove_peace_received(remover_id: int)
signal round_finished(winner_id: Variant)
signal new_turn_round_received()
signal finish_turn_round_received(data: Dictionary)
signal new_round_started(round_num: int)
signal game_finished(data: Dictionary)
signal reaction_received(reaction_data: Variant)
signal player_surrendered(gamer_id: int)
signal user_disconnected(user_id: String, wait_time: int)
signal user_reconnected(user_id: String, remaining_time: int)
signal reconnect_data_received(data: Dictionary)
signal finish_reconnect_time_received(user_id: String)
signal connection_status_changed(connected: bool)
signal namespace_connect_error(ns: String, reason: String)
signal game_command_send_failed(command_id: String)
signal not_played_turns_received(gamer_id: int, count: int)
signal wait_time_received(time: int)
signal start_game_received()
signal start_game_data_received(payload: Dictionary)
signal wrong_solve_received()
signal select_peace_result_received(payload: Dictionary)
signal mine_selected_received(payload: Dictionary)
signal select_mine_correct_received(payload: Dictionary)
signal select_mine_wrong_received(payload: Dictionary)
signal player_score_received(payload: Dictionary)
signal risk_event_received(cmd_id: String, payload: Dictionary)
signal coup_event_received(cmd_id: String, payload: Dictionary)
signal monopoly_event_received(cmd_id: String, payload: Dictionary)
signal user_data_received(payload: Dictionary)
signal classic_rank_match_ready(game_id: String, game_type: String)
signal multi_rank_match_ready(game_id: String, game_type: String)
signal multi_rank_queue_status(queuers_count: int, required_count: int, game_type: String, queuers: Array)
signal queue_accept_game_received()
signal pre_game_started(pre_game_id: String, queuers: Array)
signal system_banned_games_received(banned_games: Array)
signal select_game_turn(active_user_id: String)
signal selected_game_received(active_index: int, game_type: String)
signal queue_game_canceled()
signal queue_game_finished()
signal queue_reconnect_data_received(data: Dictionary)
signal queue_start_game_received(game_id: String)
signal queue_user_disconnected(user_id: String, wait_time: int)
signal queue_user_reconnected(user_id: String, remaining_time: int)
signal ranked_locked_received(data: Dictionary)
signal social_init_received(payload: Dictionary)
signal social_presence_changed(payload: Dictionary)
signal social_dm_received(payload: Dictionary)
signal social_dm_read_received(payload: Dictionary)
signal social_clan_chat_received(payload: Dictionary)
signal social_clan_chat_deleted(payload: Dictionary)
signal social_clan_event_received(payload: Dictionary)
signal social_notification_received(payload: Dictionary)
signal social_game_invite_received(payload: Dictionary)
signal social_game_invite_result(payload: Dictionary)
signal social_spectate_data_received(payload: Dictionary)
signal spectate_accepted(payload: Dictionary)
signal spectate_rejected(payload: Dictionary)
signal spectator_game_state_received(payload: Dictionary)
signal spectator_game_ended(payload: Dictionary)
signal spectator_count_updated(game_id: String, spectator_count: int)
signal live_games_list_received(payload: Dictionary)
signal rematch_offered(payload: Dictionary)
signal rematch_state_changed(payload: Dictionary)
signal rematch_accepted(payload: Dictionary)
signal rematch_declined(payload: Dictionary)
signal switch_game_offered(payload: Dictionary)
signal switch_game_state_changed(payload: Dictionary)
signal switch_game_accepted(payload: Dictionary)
signal switch_game_declined(payload: Dictionary)
signal social_error_received(message: String)
signal social_badges_changed()

var unread_notifications_count: int = 0
var unread_dms_count: int = 0
var incoming_friend_requests_count: int = 0

func notify_social_badges_changed() -> void:
	social_badges_changed.emit()

var is_in_multi_rank_queue: bool = false
var current_multi_rank_game_type: String = ""
var silent_quiz_sync_pending: bool = false

func consume_silent_quiz_sync() -> bool:
	var val: bool = silent_quiz_sync_pending
	silent_quiz_sync_pending = false
	return val

var api: APIClient
var socket: SocketIOClient
var game_port: int = 5000
var api_port: int = 5001

var _reconnect_timer: Timer
var _presence_heartbeat_timer: Timer
const RECONNECT_BACKOFF_SEC: Array[float] = [2.0, 4.0, 8.0, 15.0]
var _reconnect_attempt: int = 0
var _should_auto_reconnect: bool = false
var _app_paused: bool = false
var _cached_server_host: String = ""
var _use_ssl: bool = false

# Cached server host loaded once from user://server.cfg to avoid repeated disk reads
var server_host: String:
	get:
		if _cached_server_host.is_empty():
			_cached_server_host = _load_server_host()
		return _cached_server_host

var use_ssl: bool:
	get:
		if _cached_server_host.is_empty():
			_cached_server_host = _load_server_host()
		return _use_ssl

func _load_server_host() -> String:
	var config = ConfigFile.new()
	if config.load("user://server.cfg") == OK:
		if config.has_section_key("network", "use_ssl"):
			_use_ssl = bool(config.get_value("network", "use_ssl", false))
		else:
			_use_ssl = false
		if config.has_section_key("network", "host"):
			return str(config.get_value("network", "host"))
	_use_ssl = false
	return "127.0.0.1" if OS.is_debug_build() else "85.133.205.107"

func refresh_server_host() -> void:
	_cached_server_host = _load_server_host()
	var scheme: String = "https" if _use_ssl else "http"
	if is_instance_valid(api):
		api.set_base_url("%s://%s:%d" % [scheme, server_host, api_port])

var is_online: bool:
	get:
		return socket != null and socket.is_connected_to_server

var is_social_connected: bool:
	get:
		return is_online and socket.connected_namespaces.has("/social")

func _ready() -> void:
	# Initialize REST API Client
	api = APIClient.new()
	var scheme: String = "https" if use_ssl else "http"
	api.set_base_url("%s://%s:%d" % [scheme, server_host, api_port])
	add_child(api)
	
	# Initialize Socket.IO Client
	socket = SocketIOClient.new()
	add_child(socket)
	
	socket.connected_to_server.connect(_on_socket_connected)
	socket.disconnected_from_server.connect(_on_socket_disconnected)
	socket.namespace_connected.connect(_on_namespace_connected)
	socket.namespace_connect_error.connect(_on_namespace_connect_error)
	socket.emit_failed.connect(_on_socket_emit_failed)
	socket.event_received.connect(_on_socket_event)
	
	GameManager.user_logged_in.connect(func(_user_data):
		api.set_token(GameManager.token)
		if is_online:
			connect_social_namespace()
	)
	
	# Background reconnection timer (uses exponential backoff in _schedule_next_reconnect)
	_reconnect_timer = Timer.new()
	_reconnect_timer.wait_time = RECONNECT_BACKOFF_SEC[0]
	_reconnect_timer.one_shot = true
	_reconnect_timer.autostart = false
	add_child(_reconnect_timer)
	_reconnect_timer.timeout.connect(_on_reconnect_timeout)

	# Lightweight presence heartbeat timer (120s interval; backend TTL is 15 min and no-op heartbeats skip peer broadcasts)
	_presence_heartbeat_timer = Timer.new()
	_presence_heartbeat_timer.wait_time = 120.0
	_presence_heartbeat_timer.one_shot = false
	_presence_heartbeat_timer.autostart = true
	add_child(_presence_heartbeat_timer)
	_presence_heartbeat_timer.timeout.connect(_on_presence_heartbeat)

func restore_session(callback: Callable) -> void:
	var saved_token = GameManager.load_saved_token()
	if saved_token.is_empty():
		if not is_online:
			callback.call(false, "OFFLINE")
		else:
			callback.call(false, "No saved session")
		return
	
	if GameManager.is_guest or saved_token.begins_with("guest_"):
		GameManager.logout()
		callback.call(false, "Guest session disabled")
		return

	api.set_token(saved_token)
	api.get_my_data(func(success: bool, response_code: int, data: Variant):
		if success and typeof(data) == TYPE_DICTIONARY and (data.has("result") or data.has("user_data")):
			var user_data = data.get("result", data.get("user_data", {}))
			GameManager.set_session(saved_token, user_data, true)
			if OS.is_debug_build():
				print("[NetworkManager] Session restored successfully for %s" % GameManager.get_username())
			callback.call(true, "Restored")
		elif response_code == 401:
			if OS.is_debug_build():
				print("[NetworkManager] Saved token invalid or expired (401).")
			GameManager.logout()
			callback.call(false, "Invalid token")
		elif response_code == 403:
			if OS.is_debug_build():
				print("[NetworkManager] Account banned (403).")
			GameManager.last_auth_error = "حساب کاربری شما توسط مدیریت مسدود شده است."
			GameManager.logout()
			callback.call(false, "BANNED")
		else:
			if OS.is_debug_build():
				print("[NetworkManager] Server unreachable or network error (%d). Preserving local session." % response_code)
			var cached_data = GameManager.load_saved_user_data()
			if not cached_data.is_empty():
				GameManager.token = saved_token
				GameManager.user_data = cached_data
				GameManager.is_logged_in = true
				if is_online:
					connect_social_namespace()
				callback.call(true, "Restored from local cache")
			else:
				callback.call(false, "OFFLINE")
	)

func fetch_server_config(callback: Callable = Callable()) -> void:
	api.get_config(func(success: bool, _response_code: int, data: Variant):
		if success and typeof(data) == TYPE_DICTIONARY:
			var cfg = data.get("result", data)
			if typeof(cfg) == TYPE_DICTIONARY:
				GameManager.server_config = cfg
				GameManager.is_queue_open = bool(cfg.get("is_queue_open", true))
				GameManager.latest_version = str(cfg.get("latest_version", ""))
				GameManager.allowed_version = str(cfg.get("allowed_version", ""))
				GameManager.update_download_url = str(cfg.get("download_url", cfg.get("update_url", "")))
				GameManager.windows_link = str(cfg.get("windows_link", "")).strip_edges()
				GameManager.server_config_updated.emit(cfg)
				var app_ver = GameManager.get_app_version()
				if not GameManager.is_version_ok(app_ver, GameManager.allowed_version):
					GameManager.is_force_update_required = true
					GameManager.is_optional_update_available = false
					if OS.is_debug_build():
						print("[NetworkManager] App version %s is outdated! Allowed version is %s. Force update required." % [app_ver, GameManager.allowed_version])
				else:
					GameManager.is_force_update_required = false
					if not GameManager.latest_version.is_empty() and not GameManager.is_version_ok(app_ver, GameManager.latest_version):
						GameManager.is_optional_update_available = true
						if OS.is_debug_build():
							print("[NetworkManager] Optional update available: %s -> %s" % [app_ver, GameManager.latest_version])
					else:
						GameManager.is_optional_update_available = false
					if OS.is_debug_build():
						print("[NetworkManager] Server config loaded. Queue open: %s, Allowed ver: %s, Latest ver: %s" % [GameManager.is_queue_open, GameManager.allowed_version, GameManager.latest_version])
		if callback.is_valid():
			callback.call(success, GameManager.server_config)
	)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_app_paused = true
		if is_instance_valid(_reconnect_timer):
			_reconnect_timer.stop()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_app_paused = false
		if _should_auto_reconnect and not is_online:
			_reconnect_attempt = 0
			_schedule_next_reconnect(0.5)

func connect_to_game_server() -> void:
	_should_auto_reconnect = true
	socket.connect_to_host(server_host, game_port, use_ssl)
	if not is_online:
		_schedule_next_reconnect()

func disconnect_from_game_server() -> void:
	_should_auto_reconnect = false
	_reconnect_attempt = 0
	if is_instance_valid(_reconnect_timer):
		_reconnect_timer.stop()
	socket.disconnect_from_host()

func _schedule_next_reconnect(override_delay: float = -1.0) -> void:
	if _app_paused or not _should_auto_reconnect or not is_instance_valid(_reconnect_timer):
		return
	var delay: float = override_delay
	if delay < 0.0:
		var idx: int = mini(_reconnect_attempt, RECONNECT_BACKOFF_SEC.size() - 1)
		delay = RECONNECT_BACKOFF_SEC[idx]
		_reconnect_attempt = mini(_reconnect_attempt + 1, RECONNECT_BACKOFF_SEC.size())
	_reconnect_timer.wait_time = delay
	_reconnect_timer.start()

func _on_reconnect_timeout() -> void:
	if not is_online and _should_auto_reconnect and not _app_paused:
		if OS.is_debug_build():
			print("[NetworkManager] Attempting to reconnect to game backend (%s:%d)..." % [server_host, game_port])
		socket.connect_to_host(server_host, game_port, use_ssl)
		_schedule_next_reconnect()

func _on_namespace_connect_error(ns: String, reason: String) -> void:
	namespace_connect_error.emit(ns, reason)
	if ns == "/game":
		connection_status_changed.emit(false)

func _on_socket_emit_failed(ns: String, event_name: String, data: Variant) -> void:
	if ns == "/game" and event_name == "user_command" and typeof(data) == TYPE_DICTIONARY:
		game_command_send_failed.emit(str(data.get("id", "")))

func _on_presence_heartbeat() -> void:
	if not is_online or not GameManager.is_logged_in or GameManager.token.is_empty():
		return
	if not is_social_connected:
		if not socket.connecting_namespaces.has("/social"):
			connect_social_namespace()
		return
	var st := "in_game" if GameManager.is_game_active else "online"
	var gt := GameManager.current_game_type if GameManager.is_game_active else ""
	var gid := GameManager.active_game_id if GameManager.is_game_active else ""
	update_social_presence(st, gt, gid, "")

# --- QUEUE & MATCHMAKING ---

func join_matchmaking_queue(pre_game_id: Variant = null) -> void:
	var auth = {
		"token": GameManager.token,
		"pre_game_id": pre_game_id,
		"version": GameManager.get_app_version()
	}
	socket.connect_namespace("/queue", auth)

func leave_matchmaking_queue() -> void:
	socket.disconnect_namespace("/queue")

func send_queue_command(command_id: String, data: Variant = null) -> void:
	var payload = {
		"id": command_id,
		"data": data
	}
	socket.emit_event("/queue", "user_command", payload)

func send_queue_accept() -> void:
	var payload = {
		"id": Commands.Accept,
		"user_id": GameManager.get_user_id()
	}
	if OS.is_debug_build():
		print("[NetworkManager] Sending Accept to /queue: %s" % str(payload))
	socket.emit_event("/queue", "user_command", payload)

func send_queue_reject() -> void:
	var payload = {
		"id": Commands.Reject,
		"user_id": GameManager.get_user_id()
	}
	if OS.is_debug_build():
		print("[NetworkManager] Sending Reject to /queue: %s" % str(payload))
	socket.emit_event("/queue", "user_command", payload)

func send_pre_game_select(pre_game_id: String, game_type: String) -> void:
	var payload = {
		"pre_game_id": pre_game_id,
		"id": Commands.Select_Game,
		"game_type": game_type
	}
	if OS.is_debug_build():
		print("[NetworkManager] Sending Select_Game to /queue: %s" % str(payload))
	socket.emit_event("/queue", "user_command", payload)

# --- FRIENDLY LOBBY ---

func join_lobby(auth_data: Dictionary = {}) -> void:
	var auth = auth_data.duplicate()
	if not auth.has("token"):
		auth["token"] = GameManager.token
	if not auth.has("version"):
		auth["version"] = GameManager.get_app_version()
	socket.connect_namespace("/lobby", auth)

func leave_lobby() -> void:
	socket.disconnect_namespace("/lobby")

func send_lobby_command(command_id: String, data: Variant = null) -> void:
	var payload = {
		"id": command_id,
		"data": data
	}
	socket.emit_event("/lobby", "user_command", payload)

# --- CLASSIC RANK MATCHMAKING ---

func start_classic_rank(game_type: String, ai_level: int = GameRegistry.DEFAULT_CLASSIC_AI_LEVEL) -> void:
	var normalized_lvl: int = GameRegistry.normalize_classic_ai_level(ai_level)
	var auth = {
		"token": GameManager.token,
		"game_type": game_type,
		"ai_level": normalized_lvl,
		"username": GameManager.get_username(),
		"user_image": GameManager.get_avatar_id(),
		"version": GameManager.get_app_version()
	}
	if OS.is_debug_build():
		print("[NetworkManager] Requesting Classic Rank match for %s (AI Level %d)..." % [game_type, normalized_lvl])
	socket.connect_namespace("/classic-rank", auth)

# --- MULTIPLAYER RANK MATCHMAKING (4-PLAYER LUDO / RISK) ---

func join_multi_rank_queue(game_type: String) -> void:
	is_in_multi_rank_queue = true
	current_multi_rank_game_type = game_type
	var auth = {
		"token": GameManager.token,
		"game_type": game_type,
		"version": GameManager.get_app_version()
	}
	if OS.is_debug_build():
		print("[NetworkManager] Joining 4-player Multi-Rank queue (/multi-queue) for %s..." % game_type)
	socket.connect_namespace("/multi-queue", auth)

func leave_multi_rank_queue() -> void:
	if is_in_multi_rank_queue:
		socket.emit_event("/multi-queue", "user_command", {"id": "Leave_Queue"})
	is_in_multi_rank_queue = false
	socket.disconnect_namespace("/multi-queue")

# --- IN-GAME SESSION ---

func join_active_game(game_id: String) -> void:
	GameManager.set_active_game(game_id)
	var auth = {
		"token": GameManager.token,
		"game_id": game_id,
		"version": GameManager.get_app_version()
	}
	socket.connect_namespace("/game", auth)

func leave_game() -> void:
	leave_active_game()

func leave_active_game() -> void:
	silent_quiz_sync_pending = false
	GameManager.set_active_game("")
	socket.disconnect_namespace("/game")

func send_surrender() -> void:
	if OS.is_debug_build():
		print("[NetworkManager] Sending Surrender command to server...")
	send_game_command(Commands.Surrender, {})

func send_save_board(board_data: Variant) -> void:
	if OS.is_debug_build():
		print("[NetworkManager] Sending Save_Board: %s" % str(board_data))
	send_game_command(Commands.Save_Board, board_data)

func send_select_peace(piece_data: Variant) -> void:
	if OS.is_debug_build():
		print("[NetworkManager] Sending Select_Peace: %s" % str(piece_data))
	send_game_command(Commands.Select_Peace, piece_data)

func send_select_mine(piece_data: Variant) -> void:
	if OS.is_debug_build():
		print("[NetworkManager] Sending Select_Mine: %s" % str(piece_data))
	send_game_command(Commands.Select_Mine, piece_data)

func send_game_command(command_id: String, data: Variant = null) -> void:
	if GameManager.is_spectating or GameManager.is_tutorial_mode:
		if OS.is_debug_build():
			print("[NetworkManager] Blocked outbound game command (%s) while in spectator/tutorial mode." % command_id)
		return
	var payload = {
		"id": command_id,
		"data": data
	}
	socket.emit_event("/game", "user_command", payload)

func send_game_reaction(reaction_id: Variant) -> void:
	if GameManager.is_spectating or GameManager.is_tutorial_mode:
		return
	socket.emit_event("/game", "user_reaction", reaction_id)

# --- SOCKET EVENT DISPATCHER ---

# --- SOCIAL & COMMUNITY REAL-TIME (/social namespace) ---

func connect_social_namespace() -> void:
	if GameManager.token.is_empty():
		return
	var auth = {
		"token": GameManager.token,
		"version": GameManager.get_app_version()
	}
	socket.connect_namespace("/social", auth)

func disconnect_social_namespace() -> void:
	socket.disconnect_namespace("/social")

func send_social_command(command_id: String, data: Variant = {}) -> void:
	if is_online and not is_social_connected and not GameManager.token.is_empty():
		connect_social_namespace()
	var payload = {"id": command_id, "data": data}
	socket.emit_event("/social", "user_command", payload)

func update_social_presence(status: String, game_type: String = "", game_id: String = "", lobby_id: String = "") -> void:
	var p: Dictionary = {"status": status}
	if status == "in_game":
		if not game_type.is_empty():
			p["current_game_type"] = game_type
		if not game_id.is_empty():
			p["current_game_id"] = game_id
	elif status == "in_lobby" and not lobby_id.is_empty():
		p["current_lobby_id"] = lobby_id
	send_social_command(Commands.Social_Presence_Update, p)

func send_dm_realtime(to_user_id: String, msg_text: String) -> void:
	send_social_command(Commands.Social_DM_Send, {"to_user_id": to_user_id, "text": msg_text})

func mark_dm_read_realtime(partner_id: String) -> void:
	send_social_command(Commands.Social_DM_Read, {"partner_id": partner_id})

func send_clan_chat_realtime(msg_text: String) -> void:
	send_social_command(Commands.Social_Clan_Chat_Send, {"text": msg_text})

func join_clan_room_realtime(clan_id: String) -> void:
	send_social_command(Commands.Social_Clan_Room_Join, {"clan_id": clan_id})

func leave_clan_room_realtime(clan_id: String) -> void:
	send_social_command(Commands.Social_Clan_Room_Leave, {"clan_id": clan_id})

func send_game_invite_realtime(to_user_id: String, game_type: String, invite_mode: String = "direct_match", lobby_id: String = "", player_count: int = 2) -> void:
	send_social_command(Commands.Social_Game_Invite_Send, {
		"to_user_id": to_user_id,
		"game_type": game_type,
		"invite_mode": invite_mode,
		"lobby_id": lobby_id,
		"player_count": player_count
	})

func respond_game_invite_realtime(invite_id: String, action: String) -> void:
	send_social_command(Commands.Social_Game_Invite_Respond, {
		"invite_id": invite_id,
		"action": action
	})

func start_clan_challenge_realtime(challenge_id: String) -> void:
	send_social_command(Commands.Social_Clan_Challenge_Start, {"challenge_id": challenge_id})

func request_spectate_game(game_id: String, player_id: String = "") -> void:
	var req_payload: Dictionary = {"game_id": game_id}
	if not player_id.is_empty():
		req_payload["player_id"] = player_id
	send_social_command(Commands.RequestSpectate, req_payload)

func leave_spectate_game(game_id: String = "") -> void:
	var gid: String = game_id if not game_id.is_empty() else GameManager.spectated_game_id
	send_social_command(Commands.LeaveSpectate, {"game_id": gid})

func request_spectator_state(game_id: String = "") -> void:
	var gid: String = game_id if not game_id.is_empty() else GameManager.spectated_game_id
	if not gid.is_empty():
		send_social_command(Commands.RequestSpectatorState, {"game_id": gid})

func request_live_games_realtime(scope: String = "all", game_type: String = "", game_mode: String = "") -> void:
	send_social_command(Commands.RequestLiveGames, {"scope": scope, "game_type": game_type, "game_mode": game_mode})

func send_rematch_request(game_id: String) -> void:
	if game_id.is_empty():
		return
	send_social_command(Commands.Rematch_Request, {"game_id": game_id})

func send_rematch_respond(game_id: String, action: String) -> void:
	if game_id.is_empty():
		return
	send_social_command(Commands.Rematch_Respond, {"game_id": game_id, "action": action})

func send_switch_game_request(game_id: String, target_game_type: String, open_lobby: bool = false) -> void:
	if game_id.is_empty() or target_game_type.is_empty():
		return
	send_social_command(Commands.Switch_Game_Request, {
		"game_id": game_id,
		"target_game_type": target_game_type,
		"open_lobby": open_lobby
	})

func send_switch_game_respond(game_id: String, action: String) -> void:
	if game_id.is_empty():
		return
	send_social_command(Commands.Switch_Game_Respond, {"game_id": game_id, "action": action})

func send_post_match_leave(game_id: String) -> void:
	if game_id.is_empty():
		return
	send_social_command(Commands.PostMatch_Leave, {"game_id": game_id})

func _on_socket_connected() -> void:
	if OS.is_debug_build():
		print("[NetworkManager] Connected to game backend!")
	_reconnect_attempt = 0
	if is_instance_valid(_reconnect_timer):
		_reconnect_timer.stop()
	connection_status_changed.emit(true)
	if GameManager.is_logged_in and not GameManager.token.is_empty():
		connect_social_namespace()
	if GameManager.is_spectating and not GameManager.spectated_game_id.is_empty():
		if OS.is_debug_build():
			print("[NetworkManager] Reconnected while spectating (%s). Requesting spectator state..." % GameManager.spectated_game_id)
		get_tree().create_timer(0.35).timeout.connect(func():
			if GameManager.is_spectating and not GameManager.spectated_game_id.is_empty():
				request_spectator_state(GameManager.spectated_game_id)
		)
		return
	# Auto-rejoin active game namespace if socket reconnected during ongoing match (takes priority!)
	var open_gid = GameManager.get_open_game_id()
	var act_gid = GameManager.active_game_id
	var target_game_id = act_gid if not act_gid.is_empty() else open_gid
	
	if GameManager.is_game_active or not target_game_id.is_empty():
		if OS.is_debug_build():
			print("[NetworkManager] Game is already started (%s). Rejoining /game namespace..." % target_game_id)
		GameManager.clear_open_pre_game_id()
		join_active_game(target_game_id)
		return

	# Only rejoin /queue if we are truly still in pre-game draft!
	var open_pre_id = GameManager.get_open_pre_game_id()
	if not open_pre_id.is_empty():
		if OS.is_debug_build():
			print("[NetworkManager] Socket reconnected during active pre-game draft (%s). Rejoining /queue..." % open_pre_id)
		join_matchmaking_queue(open_pre_id)

func _on_socket_disconnected() -> void:
	if OS.is_debug_build():
		print("[NetworkManager] Disconnected from game backend.")
	connection_status_changed.emit(false)
	if _should_auto_reconnect and not _app_paused:
		_schedule_next_reconnect()

func _on_namespace_connected(ns: String) -> void:
	if OS.is_debug_build():
		print("[NetworkManager] Namespace %s ready." % ns)
	if ns == "/game" and GameManager.is_game_active:
		if OS.is_debug_build():
			print("[NetworkManager] Active game session detected upon /game connection. Actively requesting Reconnect_Data...")
		send_game_command("RequestReconnectData", {})

func _on_socket_event(ns: String, event_name: String, data: Variant) -> void:
	if event_name == "command" and typeof(data) == TYPE_DICTIONARY:
		var cmd_id = data.get("id", "")
		var payload = data.get("data", {})
		_handle_server_command(ns, cmd_id, payload)
	elif event_name == "reaction":
		if OS.is_debug_build():
			print("[NetworkManager] Reaction received: %s" % str(data))
		reaction_received.emit(data)

func _handle_server_command(ns: String, cmd_id: String, payload: Variant) -> void:
	if OS.is_debug_build():
		print("[NetworkManager] Command from %s: %s -> %s" % [ns, cmd_id, str(payload)])
	
	if ns == "/multi-queue" and cmd_id in ["Queue_Status", "QueueStatus"]:
		if typeof(payload) == TYPE_DICTIONARY:
			var q_cnt = int(payload.get("queuers_count", 1))
			var req_cnt = int(payload.get("required_count", 4))
			var g_type = str(payload.get("game_type", current_multi_rank_game_type))
			var q_arr = payload.get("queuers", []) as Array
			multi_rank_queue_status.emit(q_cnt, req_cnt, g_type, q_arr)
		return

	match cmd_id:
		Commands.Start_Game:
			if ns == "/multi-queue":
				if typeof(payload) == TYPE_DICTIONARY and payload.has("game_id"):
					var m_gid = str(payload["game_id"])
					var m_gtype = str(payload.get("game_type", current_multi_rank_game_type))
					if m_gtype.is_empty():
						m_gtype = current_multi_rank_game_type if not current_multi_rank_game_type.is_empty() else GameTypes.LUDO
					if payload.has("queuers") and typeof(payload["queuers"]) == TYPE_ARRAY and not (payload["queuers"] as Array).is_empty():
						GameManager.set_match_gamers(payload["queuers"])
					is_in_multi_rank_queue = false
					socket.disconnect_namespace("/multi-queue")
					if OS.is_debug_build():
						print("[NetworkManager] 4-Player Multi-Rank match found: %s (%s)" % [m_gid, m_gtype])
					multi_rank_match_ready.emit(m_gid, m_gtype)
				return
			if ns == "/classic-rank":
				if typeof(payload) == TYPE_DICTIONARY and payload.has("game_id"):
					var c_gid = str(payload["game_id"])
					var c_gtype = str(payload.get("game_type", ""))
					if payload.has("ai_level") and payload["ai_level"] != null:
						GameManager.current_classic_ai_level = GameRegistry.normalize_classic_ai_level(payload["ai_level"])
					socket.disconnect_namespace("/classic-rank")
					if OS.is_debug_build():
						print("[NetworkManager] Classic Rank match found: %s (%s, AI Lvl %d)" % [c_gid, c_gtype, GameManager.current_classic_ai_level])
					classic_rank_match_ready.emit(c_gid, c_gtype)
				return
			if ns == "/queue":
				var g_id = ""
				if typeof(payload) == TYPE_DICTIONARY and payload.has("game_id"):
					g_id = str(payload["game_id"])
				if OS.is_debug_build():
					print("[NetworkManager] Start_Game received on /queue with game_id: %s" % g_id)
				leave_matchmaking_queue()
				if not g_id.is_empty():
					GameManager.set_active_game(g_id)
				queue_start_game_received.emit(g_id)
				return
			if typeof(payload) == TYPE_DICTIONARY and payload.has("game_id"):
				var game_id = payload["game_id"]
				game_match_found.emit(game_id)
				leave_matchmaking_queue()
				join_active_game(game_id)
			else:
				if OS.is_debug_build():
					print("[NetworkManager] Start_Game command received inside game session.")
				if typeof(payload) == TYPE_DICTIONARY:
					start_game_data_received.emit(payload)
				start_game_received.emit()

		Commands.Wait_Time:
			var w_time = int(payload) if typeof(payload) != TYPE_DICTIONARY else int(payload.get("time", 5))
			if OS.is_debug_build():
				print("[NetworkManager] Wait_Time received: %d sec" % w_time)
			wait_time_received.emit(w_time)

		Commands.AcceptGame:
			if OS.is_debug_build():
				print("[NetworkManager] Match Found! AcceptGame received on /queue.")
			queue_accept_game_received.emit()

		Commands.Start_Pre_Game:
			var pre_id = payload.get("id", "") if typeof(payload) == TYPE_DICTIONARY else ""
			var queuers = payload.get("queuers", []) if typeof(payload) == TYPE_DICTIONARY else []
			if OS.is_debug_build():
				print("[NetworkManager] PreGame started: %s with %d players" % [pre_id, queuers.size()])
			pre_game_started.emit(pre_id, queuers)

		Commands.System_Banned_Games:
			var b_games = payload if typeof(payload) == TYPE_ARRAY else []
			if OS.is_debug_build():
				print("[NetworkManager] System Banned Games: %s" % str(b_games))
			system_banned_games_received.emit(b_games)

		Commands.Select_Game:
			var active_uid = str(payload)
			if OS.is_debug_build():
				print("[NetworkManager] PreGame Select_Game Turn for user: %s" % active_uid)
			select_game_turn.emit(active_uid)

		Commands.Selected_Game:
			var s_idx = int(payload.get("active_index", 0)) if typeof(payload) == TYPE_DICTIONARY else 0
			var s_gtype = str(payload.get("game_type", "")) if typeof(payload) == TYPE_DICTIONARY else ""
			if OS.is_debug_build():
				print("[NetworkManager] PreGame Selected_Game: Turn %d -> %s" % [s_idx, s_gtype])
			selected_game_received.emit(s_idx, s_gtype)

		Commands.Game_Canceled:
			if OS.is_debug_build():
				print("[NetworkManager] PreGame Game_Canceled received.")
			queue_game_canceled.emit()

		Commands.Game_Play_Data:
			if typeof(payload) == TYPE_DICTIONARY:
				if payload.has("gamers") and typeof(payload["gamers"]) == TYPE_ARRAY:
					GameManager.set_match_gamers(payload["gamers"])
				if payload.has("spectator_count"):
					var gp_spec: int = maxi(0, int(payload.get("spectator_count", 0)))
					GameManager.spectator_count = gp_spec
					spectator_count_updated.emit(GameManager.active_game_id, gp_spec)
				game_play_data_received.emit(payload)

		Commands.Game_Play_Time:
			var t_val = int(payload) if typeof(payload) != TYPE_DICTIONARY else int(payload.get("time", 5))
			game_play_time_received.emit(t_val)

		Commands.Game_Play_Navigate:
			game_play_navigate_received.emit(payload if typeof(payload) == TYPE_DICTIONARY else {})

		Commands.Game_Data:
			silent_quiz_sync_pending = false
			if typeof(payload) == TYPE_DICTIONARY:
				if payload.has("gamers") and typeof(payload["gamers"]) == TYPE_ARRAY:
					GameManager.set_match_gamers(payload["gamers"])
				game_data_received.emit(payload)

		Commands.Current_Turn:
			var turn = 1
			if typeof(payload) == TYPE_DICTIONARY:
				if payload.has("current_round"):
					turn = int(payload["current_round"])
					GameManager.current_round = turn
				elif payload.has("current_turn"):
					turn = int(payload["current_turn"])
					GameManager.current_round = turn
				else:
					turn = int(payload.get("turn", 1))
			else:
				turn = int(payload)
			GameManager.current_turn = turn
			if OS.is_debug_build():
				print("[NetworkManager] Current Turn/Round: %d | My Player Index: %d | Is My Turn: %s" % [turn, GameManager.my_player_index, str(GameManager.is_my_turn)])
			if typeof(payload) == TYPE_DICTIONARY:
				turn_data_received.emit(payload)
			turn_changed.emit(turn)

		Commands.User_Data:
			if typeof(payload) == TYPE_DICTIONARY:
				if payload.has("index") and payload["index"] != null and not payload.has("board"):
					var p_idx = int(payload["index"]) if typeof(payload["index"]) in [TYPE_INT, TYPE_FLOAT] else str(payload["index"]).to_int()
					if p_idx > 0:
						GameManager.my_player_index = p_idx
				user_data_received.emit(payload)
				risk_event_received.emit(cmd_id, payload)
		Commands.Draw_Card:
			if typeof(payload) == TYPE_DICTIONARY:
				if payload.has("turn") and payload["turn"] != null:
					var d_turn = int(payload["turn"]) if typeof(payload["turn"]) in [TYPE_INT, TYPE_FLOAT] else str(payload["turn"]).to_int()
					GameManager.current_turn = d_turn
					turn_changed.emit(d_turn)
				risk_event_received.emit(cmd_id, payload)
		Commands.Draw_Result, Commands.Draw_Result_Private, Commands.Declare_Attack, \
		Commands.AttackerArmy, Commands.DefenderArmy, Commands.QuestArmy, \
		Commands.Attack, Commands.Pass_Turn, Commands.Strategy_Result, Commands.Cancel_Attack, \
		Commands.Card_Played, Commands.Uno_Called:
			var r_payload: Dictionary = payload if typeof(payload) == TYPE_DICTIONARY else {"value": payload}
			if cmd_id in [Commands.Declare_Attack, Commands.Attack, Commands.Pass_Turn, Commands.Strategy_Result, Commands.Cancel_Attack] and r_payload.has("turn") and r_payload["turn"] != null:
				var next_t = int(r_payload["turn"]) if typeof(r_payload["turn"]) in [TYPE_INT, TYPE_FLOAT] else str(r_payload["turn"]).to_int()
				if next_t > 0 and next_t != GameManager.current_turn:
					GameManager.current_turn = next_t
					turn_changed.emit(next_t)
			risk_event_received.emit(cmd_id, r_payload)
		Commands.Coup_State, Commands.Coup_Event:
			var c_payload: Dictionary = payload if typeof(payload) == TYPE_DICTIONARY else {}
			var c_state: Dictionary = c_payload.get("state", c_payload) if (cmd_id == Commands.Coup_Event and typeof(c_payload.get("state")) == TYPE_DICTIONARY) else c_payload
			if str(c_state.get("phase", "")) == "action" and c_state.has("current_turn") and c_state["current_turn"] != null:
				var c_turn = int(c_state["current_turn"])
				if c_turn > 0 and c_turn != GameManager.current_turn:
					GameManager.current_turn = c_turn
					turn_changed.emit(c_turn)
			coup_event_received.emit(cmd_id, c_payload)
		Commands.Monopoly_State, Commands.Monopoly_Event:
			var m_payload: Dictionary = payload if typeof(payload) == TYPE_DICTIONARY else {}
			var m_state: Dictionary = m_payload.get("state", m_payload) if (cmd_id == Commands.Monopoly_Event and typeof(m_payload.get("state")) == TYPE_DICTIONARY) else m_payload
			if m_state.has("current_turn") and m_state["current_turn"] != null:
				var m_turn = int(m_state["current_turn"])
				if m_turn > 0 and m_turn != GameManager.current_turn:
					GameManager.current_turn = m_turn
					turn_changed.emit(m_turn)
			monopoly_event_received.emit(cmd_id, m_payload)
		Commands.Roll_Result:
			roll_result_received.emit(payload if typeof(payload) == TYPE_DICTIONARY else {})

		Commands.Out_Of_Move:
			out_of_move_received.emit(payload if typeof(payload) == TYPE_DICTIONARY else {})

		Commands.Win_Happened:
			win_happened_received.emit(payload if typeof(payload) == TYPE_DICTIONARY else {"Winner": payload})

		Commands.Peace_Selected:
			if typeof(payload) == TYPE_DICTIONARY:
				if payload.has("player1_score") and payload.has("player2_score"):
					GameManager.p1_score = int(payload["player1_score"])
					GameManager.p2_score = int(payload["player2_score"])
				var user_id = int(payload.get("gamer_id", payload.get("user", 0)))
				var target_peace = int(payload.get("target_peace", payload.get("selected_index", payload.get("index", 0))))
				var extra: Dictionary = payload.duplicate()
				if payload.has("select_data") and typeof(payload["select_data"]) == TYPE_DICTIONARY:
					var sdata = payload["select_data"]
					user_id = int(sdata.get("gamer_id", user_id))
					if sdata.has("index"):
						target_peace = int(sdata.get("index", target_peace))
					for k in sdata.keys():
						extra[k] = sdata[k]
					var tc = int(sdata.get("t_c_index", -1))
					var tr = int(sdata.get("t_r_index", -1))
					if tc != -1 and tr != -1:
						target_peace = tc * 8 + tr
					elif sdata.has("c_index") and sdata.has("r_index"):
						var ci = int(sdata.get("c_index", -1))
						var ri = int(sdata.get("r_index", -1))
						if ci != -1 and ri != -1:
							target_peace = ci * 8 + ri
				piece_selected.emit(user_id, target_peace, extra)

		Commands.Peace_Swaped:
			if typeof(payload) == TYPE_DICTIONARY:
				piece_swapped.emit(payload)

		Commands.Peace_Removed:
			if typeof(payload) == TYPE_DICTIONARY:
				piece_removed.emit(payload)

		Commands.Select_Remove_Peace:
			var rem_id = int(payload) if typeof(payload) != TYPE_DICTIONARY else int(payload.get("remover_id", payload.get("user", 1)))
			select_remove_peace_received.emit(rem_id)

		Commands.New_Turn_Round:
			if OS.is_debug_build():
				print("[NetworkManager] New Turn-Round started")
			new_turn_round_received.emit()

		Commands.Finish_Turn_Round:
			if OS.is_debug_build():
				print("[NetworkManager] Finish Turn-Round: %s" % str(payload))
			finish_turn_round_received.emit(payload if typeof(payload) == TYPE_DICTIONARY else {})

		Commands.Finish_Round:
			round_finished.emit(payload)

		Commands.New_Round:
			var r_num = int(payload) if typeof(payload) != TYPE_DICTIONARY else int(payload.get("round", 1))
			new_round_started.emit(r_num)

		Commands.Surrender:
			var g_id = int(payload.get("gamer_id", 0)) if typeof(payload) == TYPE_DICTIONARY else int(payload)
			if OS.is_debug_build():
				print("[NetworkManager] Player surrendered: %d" % g_id)
			player_surrendered.emit(g_id)

		Commands.Not_played_Turns:
			var g_id = int(payload.get("gamer_id", 0)) if typeof(payload) == TYPE_DICTIONARY else 0
			var cnt = int(payload.get("count", 0)) if typeof(payload) == TYPE_DICTIONARY else int(payload)
			if OS.is_debug_build():
				print("[NetworkManager] Player %d missed turn (Count: %d/2)" % [g_id, cnt])
			not_played_turns_received.emit(g_id, cnt)

		Commands.Finish_Game:
			silent_quiz_sync_pending = false
			game_finished.emit(payload if typeof(payload) == TYPE_DICTIONARY else {"winner": payload})

		Commands.Game_Finished:
			silent_quiz_sync_pending = false
			if ns == "/queue":
				if OS.is_debug_build():
					print("[NetworkManager] Game_Finished received on /queue namespace.")
				queue_game_finished.emit()
			game_finished.emit(payload if typeof(payload) == TYPE_DICTIONARY else {"winner": payload})

		Commands.User_Disconnected:
			var u_id = str(payload.get("user_id", "")) if typeof(payload) == TYPE_DICTIONARY else str(payload)
			if ns == "/queue":
				var w_time_q = int(payload.get("time", 60)) if typeof(payload) == TYPE_DICTIONARY else 60
				if OS.is_debug_build():
					print("[NetworkManager] PreGame User_Disconnected: %s (Wait Time: %d)" % [u_id, w_time_q])
				queue_user_disconnected.emit(u_id, w_time_q)
				return
			var w_time = int(payload.get("time", 60)) if typeof(payload) == TYPE_DICTIONARY else 60
			if OS.is_debug_build():
				print("[NetworkManager] User disconnected: %s (Wait Time: %d)" % [u_id, w_time])
			user_disconnected.emit(u_id, w_time)

		Commands.User_Reconnected:
			var u_id = str(payload.get("user_id", "")) if typeof(payload) == TYPE_DICTIONARY else str(payload)
			if ns == "/queue":
				var r_time_q = int(payload.get("time", 20)) if typeof(payload) == TYPE_DICTIONARY else 20
				if OS.is_debug_build():
					print("[NetworkManager] PreGame User_Reconnected: %s (Resume Time: %d)" % [u_id, r_time_q])
				queue_user_reconnected.emit(u_id, r_time_q)
				return
			var r_time = int(payload.get("time", 10)) if typeof(payload) == TYPE_DICTIONARY else 10
			if OS.is_debug_build():
				print("[NetworkManager] User reconnected: %s (Resume Time: %d)" % [u_id, r_time])
			user_reconnected.emit(u_id, r_time)

		Commands.Reconnect_Data:
			if ns == "/queue":
				if OS.is_debug_build():
					print("[NetworkManager] PreGame Reconnect_Data received: %s" % str(payload))
				if typeof(payload) == TYPE_DICTIONARY:
					queue_reconnect_data_received.emit(payload)
				return
			if OS.is_debug_build():
				print("[NetworkManager] Received Reconnect_Data: %s" % str(payload))
			if typeof(payload) == TYPE_DICTIONARY:
				GameManager.is_game_active = true
				if payload.has("gamers") and typeof(payload["gamers"]) == TYPE_ARRAY:
					GameManager.set_match_gamers(payload["gamers"])
				var g_data = payload.get("game_data", {})
				if typeof(g_data) == TYPE_DICTIONARY and not g_data.is_empty():
					if g_data.has("scores") and typeof(g_data["scores"]) == TYPE_ARRAY and (g_data["scores"] as Array).size() >= 2:
						GameManager.p1_score = int(g_data["scores"][0])
						GameManager.p2_score = int(g_data["scores"][1])
					if g_data.has("current_turn"):
						var turn = int(g_data["current_turn"])
						if g_data.has("is_play_phase") and not bool(g_data["is_play_phase"]):
							turn = 0
						GameManager.current_turn = turn
						if OS.is_debug_build():
							print("[NetworkManager] Reconnect Current Turn: %d | My Index: %d | Is My Turn: %s" % [turn, GameManager.my_player_index, str(GameManager.is_my_turn)])
						turn_changed.emit(turn)
					elif g_data.has("turn"):
						var t_num = int(g_data["turn"])
						GameManager.current_turn = max(1, t_num)
						turn_changed.emit(GameManager.current_turn)
					elif g_data.has("current_round"):
						var r_num = int(g_data["current_round"])
						GameManager.current_round = max(1, r_num)
						GameManager.current_turn = max(1, r_num)
				elif str(payload.get("game_type", "")).to_lower() == "quiz" or payload.has("current_question"):
					# QuizGameSession.send_reconnect_data emits get_game_data() directly at top level without "game_data" wrapper
					var q_scores = payload.get("scores", {})
					if typeof(q_scores) == TYPE_DICTIONARY:
						GameManager.p1_score = int(q_scores.get(1, q_scores.get("1", GameManager.p1_score)))
						GameManager.p2_score = int(q_scores.get(2, q_scores.get("2", GameManager.p2_score)))
					if payload.has("current_turn"):
						var q_turn = max(1, int(payload.get("current_turn", 1)))
						GameManager.current_round = q_turn
						GameManager.current_turn = q_turn
						turn_changed.emit(q_turn)
				reconnect_data_received.emit(payload)

		Commands.Finish_Reconnect_Time:
			var u_id = payload.get("user_id", "") if typeof(payload) == TYPE_DICTIONARY else str(payload)
			if OS.is_debug_build():
				print("[NetworkManager] Opponent reconnect time expired: %s" % u_id)
			finish_reconnect_time_received.emit(u_id)

		Commands.Reaction:
			reaction_received.emit(payload)

		Commands.Wrong_Solve:
			if OS.is_debug_build():
				print("[NetworkManager] Wrong_Solve received!")
			wrong_solve_received.emit()
		Commands.Select_Peace_Result:
			select_peace_result_received.emit(payload if typeof(payload) == TYPE_DICTIONARY else {})
		Commands.Mine_Selected:
			mine_selected_received.emit(payload if typeof(payload) == TYPE_DICTIONARY else {})
		Commands.Select_Mine_Correct:
			select_mine_correct_received.emit(payload if typeof(payload) == TYPE_DICTIONARY else {})
		Commands.Select_Mine_Wrong:
			select_mine_wrong_received.emit(payload if typeof(payload) == TYPE_DICTIONARY else {})
		Commands.Player_Score:
			if typeof(payload) == TYPE_DICTIONARY:
				var g_id = int(payload.get("gamer_id", 0))
				var s_val = int(payload.get("value", 0))
				if g_id == 1:
					GameManager.p1_score = s_val
				elif g_id == 2:
					GameManager.p2_score = s_val
				player_score_received.emit(payload)
		Commands.Rank_Locked:
			if OS.is_debug_build():
				print("[NetworkManager] Rank_Locked received from server!")
			var r_data = payload if typeof(payload) == TYPE_DICTIONARY else {}
			ranked_locked_received.emit(r_data)
		Commands.Social_Init:
			if typeof(payload) == TYPE_DICTIONARY:
				unread_notifications_count = int(payload.get("unread_notifications", 0))
				unread_dms_count = int(payload.get("unread_dms", 0))
				incoming_friend_requests_count = int(payload.get("incoming_friend_requests", 0))
				social_init_received.emit(payload)
				social_badges_changed.emit()
				if GameManager.is_spectating and not GameManager.spectated_game_id.is_empty():
					request_spectator_state(GameManager.spectated_game_id)
		Commands.Social_Presence_Changed:
			if typeof(payload) == TYPE_DICTIONARY:
				social_presence_changed.emit(payload)
		Commands.Social_DM_Received:
			if typeof(payload) == TYPE_DICTIONARY:
				if str(payload.get("from_user_id", "")) != str(GameManager.get_user_id()):
					unread_dms_count += 1
					social_badges_changed.emit()
				social_dm_received.emit(payload)
		Commands.Social_DM_Read:
			if typeof(payload) == TYPE_DICTIONARY:
				if payload.has("total_unread_dms") and str(payload.get("reader_id", "")) == str(GameManager.get_user_id()):
					unread_dms_count = max(0, int(payload.get("total_unread_dms", 0)))
					social_badges_changed.emit()
				social_dm_read_received.emit(payload)
		Commands.Social_Clan_Chat_Received:
			if typeof(payload) == TYPE_DICTIONARY:
				social_clan_chat_received.emit(payload)
		Commands.Social_Clan_Chat_Deleted, "SocialClanChatDelete":
			if typeof(payload) == TYPE_DICTIONARY:
				social_clan_chat_deleted.emit(payload)
		Commands.Social_Clan_Event:
			if typeof(payload) == TYPE_DICTIONARY:
				social_clan_event_received.emit(payload)
		Commands.Social_Notification_Received:
			if typeof(payload) == TYPE_DICTIONARY:
				var ntype: String = str(payload.get("type", ""))
				if ntype == "friend_request_received":
					incoming_friend_requests_count += 1
					social_badges_changed.emit()
				if not ntype in ["friend_request_updated", "friend_removed"]:
					unread_notifications_count += 1
					social_badges_changed.emit()
				social_notification_received.emit(payload)
		Commands.Social_Game_Invite_Received:
			if typeof(payload) == TYPE_DICTIONARY:
				social_game_invite_received.emit(payload)
		Commands.Social_Game_Invite_Result:
			if typeof(payload) == TYPE_DICTIONARY:
				social_game_invite_result.emit(payload)
		Commands.Social_Spectate_Data:
			if typeof(payload) == TYPE_DICTIONARY:
				social_spectate_data_received.emit(payload)
		Commands.SpectateAccepted:
			if typeof(payload) == TYPE_DICTIONARY:
				GameManager.spectator_count = int(payload.get("spectator_count", GameManager.spectator_count))
				spectate_accepted.emit(payload)
		Commands.SpectateRejected:
			var rej_dict: Dictionary = payload if typeof(payload) == TYPE_DICTIONARY else {"message": str(payload)}
			spectate_rejected.emit(rej_dict)
			var rej_msg: String = str(rej_dict.get("message", "امکان تماشای این مسابقه وجود ندارد."))
			social_error_received.emit(rej_msg)
		Commands.SpectatorCountUpdated:
			if typeof(payload) == TYPE_DICTIONARY:
				var c_gid: String = str(payload.get("game_id", ""))
				var c_val: int = maxi(0, int(payload.get("spectator_count", 0)))
				if c_gid.is_empty() or c_gid == GameManager.spectated_game_id or c_gid == GameManager.active_game_id or c_gid == GameManager.get_open_game_id():
					GameManager.spectator_count = c_val
				spectator_count_updated.emit(c_gid, c_val)
		Commands.SpectatorGameState:
			if typeof(payload) == TYPE_DICTIONARY:
				if payload.has("spectator_count"):
					GameManager.spectator_count = int(payload.get("spectator_count", GameManager.spectator_count))
				spectator_game_state_received.emit(payload)
				if GameManager.is_spectating:
					var ev_type: String = str(payload.get("event_type", ""))
					if ev_type == "game_command" and typeof(payload.get("event_command")) == TYPE_DICTIONARY:
						var inner_cmd: Dictionary = payload["event_command"]
						var inner_id: String = str(inner_cmd.get("id", inner_cmd.get("command_id", "")))
						var inner_data: Variant = inner_cmd.get("data", null)
						if not inner_id.is_empty() and inner_id != Commands.Finish_Game:
							_handle_server_command("/game", inner_id, inner_data)
					elif ev_type == "reaction" and typeof(payload.get("reaction")) == TYPE_DICTIONARY:
						var r_obj: Dictionary = payload["reaction"]
						reaction_received.emit({
							"playerId": int(r_obj.get("player_id", 1)),
							"reactionId": int(r_obj.get("reaction_id", 0))
						})
		Commands.SpectatorGameEnded:
			if typeof(payload) == TYPE_DICTIONARY:
				spectator_game_ended.emit(payload)
		Commands.LiveGamesList:
			if typeof(payload) == TYPE_DICTIONARY:
				live_games_list_received.emit(payload)
		Commands.Rematch_Offered:
			if typeof(payload) == TYPE_DICTIONARY:
				rematch_offered.emit(payload)
		Commands.Rematch_State:
			if typeof(payload) == TYPE_DICTIONARY:
				rematch_state_changed.emit(payload)
		Commands.Rematch_Accepted:
			if typeof(payload) == TYPE_DICTIONARY:
				rematch_accepted.emit(payload)
		Commands.Rematch_Declined:
			if typeof(payload) == TYPE_DICTIONARY:
				rematch_declined.emit(payload)
		Commands.Switch_Game_Offered:
			if typeof(payload) == TYPE_DICTIONARY:
				switch_game_offered.emit(payload)
		Commands.Switch_Game_State:
			if typeof(payload) == TYPE_DICTIONARY:
				switch_game_state_changed.emit(payload)
		Commands.Switch_Game_Accepted:
			if typeof(payload) == TYPE_DICTIONARY:
				switch_game_accepted.emit(payload)
		Commands.Switch_Game_Declined:
			if typeof(payload) == TYPE_DICTIONARY:
				switch_game_declined.emit(payload)
		Commands.Social_Error:
			var err_msg = str(payload.get("message", "خطای اجتماعی")) if typeof(payload) == TYPE_DICTIONARY else str(payload)
			social_error_received.emit(err_msg)
		Commands.Logout:
			silent_quiz_sync_pending = false
			if socket != null:
				for ns_to_dc in ["/social", "/lobby", "/queue", "/multi-queue", "/classic-rank", "/game"]:
					socket.disconnect_namespace(ns_to_dc)
			if api != null:
				api.set_token("")
			var logout_reason: String = ""
			var logout_msg: String = ""
			if typeof(payload) == TYPE_DICTIONARY:
				logout_reason = str(payload.get("reason", ""))
				logout_msg = str(payload.get("message", ""))
			if logout_reason == "banned" or logout_msg.contains("مسدود"):
				if OS.is_debug_build():
					print("[NetworkManager] Account banned by administrator. Forcing logout.")
				GameManager.last_auth_error = "حساب کاربری شما توسط مدیریت مسدود شده است."
			elif logout_reason == "force_update":
				GameManager.last_auth_error = logout_msg if not logout_msg.is_empty() else "نسخه بازی شما قدیمی است."
			if GameManager.is_logged_in:
				GameManager.logout()
