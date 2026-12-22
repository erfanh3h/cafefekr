class_name APIClient
extends Node

# REST API Client for kafehfekrserver (Port 5001)
signal request_completed(endpoint: String, success: bool, data: Variant)

var base_url: String = "http://127.0.0.1:5001" if OS.is_debug_build() else "http://85.133.205.107:5001"
var auth_token: String = ""

func set_base_url(url: String) -> void:
	base_url = url.rstrip("/")

func set_token(token: String) -> void:
	auth_token = token

# --- AUTH ENDPOINTS ---

func send_phone_code(phone: String, callback: Callable) -> void:
	var body = "phone=" + phone.uri_encode()
	_post_form("/enter", body, [], callback)

func verify_code(phone: String, code: String, device_id: String, callback: Callable) -> void:
	var body = "phone=%s&code=%s&device_id=%s" % [
		phone.uri_encode(),
		code.uri_encode(),
		device_id.uri_encode()
	]
	_post_form("/code", body, [], callback)

func complete_registration(username: String, rep_id: String = "", phone: String = "", callback: Callable = Callable()) -> void:
	var body = "username=" + username.uri_encode()
	if not rep_id.is_empty():
		body += "&rep_id=" + rep_id.uri_encode()
	if not phone.is_empty():
		body += "&phone=" + phone.uri_encode()
	_post_form("/complete-data", body, _get_auth_headers(), callback)

# --- USER ENDPOINTS ---

func get_my_data(callback: Callable) -> void:
	_http_get("/my-data", _get_auth_headers(), callback)

func update_username(new_username: String, callback: Callable) -> void:
	var body = "username=" + new_username.uri_encode()
	_post_form("/update-username", body, _get_auth_headers(), callback)

func update_avatar(image_id: int, callback: Callable) -> void:
	var body = "image=" + str(image_id)
	_post_form("/update-image", body, _get_auth_headers(), callback)

func update_frame(frame_id: int, callback: Callable) -> void:
	var body = "frame=" + str(clampi(frame_id, 1, 20))
	_post_form("/update-frame", body, _get_auth_headers(), callback)

func get_ranking_by_score(callback: Callable) -> void:
	_http_get("/ranking-by-score", PackedStringArray(), callback)

func get_ranking_by_win(callback: Callable) -> void:
	_http_get("/ranking-by-win", PackedStringArray(), callback)

func get_config(callback: Callable) -> void:
	_http_get("/config", PackedStringArray(), callback)

func get_my_history(callback: Callable) -> void:
	_http_get("/my-history", _get_auth_headers(), callback)

func get_my_game_history(callback: Callable) -> void:
	_http_get("/my-game-history", _get_auth_headers(), callback)

func get_user_data(user_id: String, callback: Callable) -> void:
	_http_get("/user-data/%s" % user_id, PackedStringArray(), callback)

func claim_free_coin(callback: Callable) -> void:
	_http_get("/get-free-coin", _get_auth_headers(), callback)

# --- INTERNAL HELPERS ---

func _get_auth_headers() -> PackedStringArray:
	var headers = PackedStringArray()
	var t = auth_token
	if t.is_empty() and is_instance_valid(GameManager) and not GameManager.token.is_empty():
		t = GameManager.token
		auth_token = t
	if not t.is_empty():
		headers.append("Authorization: " + t)
	return headers

func _handle_unauthorized_if_needed(response_code: int, custom_headers: PackedStringArray) -> void:
	if response_code != 401:
		return
	if custom_headers.is_empty():
		return
	var had_auth := false
	for h in custom_headers:
		if h.begins_with("Authorization:"):
			had_auth = true
			break
	if had_auth and is_instance_valid(GameManager) and GameManager.is_logged_in:
		auth_token = ""
		if GameManager.last_auth_error.is_empty():
			GameManager.last_auth_error = "نشست کاربری شما منقضی شده است. لطفاً دوباره وارد شوید."
		GameManager.logout()

const REQUEST_TIMEOUT_SEC: float = 12.0
var _http_pool: Array[HTTPRequest] = []

func _acquire_http_request() -> HTTPRequest:
	while not _http_pool.is_empty():
		var cached: HTTPRequest = _http_pool.pop_back()
		if is_instance_valid(cached):
			cached.timeout = REQUEST_TIMEOUT_SEC
			return cached
	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT_SEC
	add_child(http)
	return http

func _release_http_request(http: HTTPRequest) -> void:
	if not is_instance_valid(http):
		return
	if _http_pool.size() < 6:
		_http_pool.append(http)
	else:
		http.queue_free()

func _execute_http_request(endpoint: String, method: HTTPClient.Method, headers: PackedStringArray, auth_headers: PackedStringArray, body_str: String, callback: Callable) -> void:
	var http: HTTPRequest = _acquire_http_request()
	var on_completed: Callable
	on_completed = func(_result: int, response_code: int, _resp_headers: PackedStringArray, body: PackedByteArray) -> void:
		var success: bool = (response_code >= 200 and response_code < 300)
		var parsed_data = null
		var json := JSON.new()
		if json.parse(body.get_string_from_utf8()) == OK:
			parsed_data = json.data
		_handle_unauthorized_if_needed(response_code, auth_headers)
		_release_http_request(http)
		if callback.is_valid():
			callback.call(success, response_code, parsed_data)
	http.request_completed.connect(on_completed, CONNECT_ONE_SHOT)
	var err: Error = http.request(base_url + endpoint, headers, method, body_str)
	if err != OK:
		if http.request_completed.is_connected(on_completed):
			http.request_completed.disconnect(on_completed)
		_release_http_request(http)
		if callback.is_valid():
			callback.call(false, 0, null)

func _http_get(endpoint: String, custom_headers: PackedStringArray, callback: Callable) -> void:
	_execute_http_request(endpoint, HTTPClient.METHOD_GET, custom_headers, custom_headers, "", callback)

func _post_form(endpoint: String, body_str: String, custom_headers: PackedStringArray, callback: Callable) -> void:
	var headers := custom_headers.duplicate()
	headers.append("Content-Type: application/x-www-form-urlencoded")
	_execute_http_request(endpoint, HTTPClient.METHOD_POST, headers, custom_headers, body_str, callback)

# --- SOCIAL, FRIENDS, PROFILES, CLANS, MESSAGES & NOTIFICATIONS ENDPOINTS ---

func _post_json(endpoint: String, payload: Dictionary, custom_headers: PackedStringArray, callback: Callable) -> void:
	var headers := custom_headers.duplicate()
	headers.append("Content-Type: application/json")
	_execute_http_request(endpoint, HTTPClient.METHOD_POST, headers, custom_headers, JSON.stringify(payload), callback)

# Friends & Search
func search_social_players(query: String, callback: Callable) -> void:
	_http_get("/social/players/search?q=" + query.uri_encode(), _get_auth_headers(), callback)

func get_friends_list(callback: Callable) -> void:
	_http_get("/social/friends", _get_auth_headers(), callback)

func get_friend_requests(callback: Callable) -> void:
	_http_get("/social/friends/requests", _get_auth_headers(), callback)

func send_friend_request(to_user_id: String, message: String = "", callback: Callable = Callable()) -> void:
	_post_json("/social/friends/request", {"to_user_id": to_user_id, "message": message}, _get_auth_headers(), callback)

func respond_friend_request(request_id: String, action: String, callback: Callable = Callable()) -> void:
	_post_json("/social/friends/respond", {"request_id": request_id, "action": action}, _get_auth_headers(), callback)

func remove_friend(friend_id: String, callback: Callable = Callable()) -> void:
	_post_json("/social/friends/remove", {"friend_id": friend_id}, _get_auth_headers(), callback)

func get_social_discover(callback: Callable) -> void:
	_http_get("/social/friends/discover", _get_auth_headers(), callback)

# Public Profiles & Customization
func get_public_profile(user_id: String, callback: Callable) -> void:
	_http_get("/social/profile/" + user_id.uri_encode(), _get_auth_headers(), callback)

func get_rivalry(opponent_user_id: String, callback: Callable) -> void:
	_http_get("/social/rivalry/" + opponent_user_id.uri_encode(), _get_auth_headers(), callback)

func customize_my_profile(payload: Dictionary, callback: Callable = Callable()) -> void:
	_post_json("/social/profile/customize", payload, _get_auth_headers(), callback)

# Moderation (Block & Report)
func get_blocked_players(callback: Callable) -> void:
	_http_get("/social/blocks", _get_auth_headers(), callback)

func block_player(target_user_id: String, reason: String = "", callback: Callable = Callable()) -> void:
	_post_json("/social/block", {"target_user_id": target_user_id, "reason": reason}, _get_auth_headers(), callback)

func unblock_player(target_user_id: String, callback: Callable = Callable()) -> void:
	_post_json("/social/unblock", {"target_user_id": target_user_id}, _get_auth_headers(), callback)

func report_social_target(target_type: String, target_id: String, reason: String, details: String = "", callback: Callable = Callable()) -> void:
	_post_json("/social/report", {"target_type": target_type, "target_id": target_id, "reason": reason, "details": details}, _get_auth_headers(), callback)

# Game Invitations
func get_game_invitations(callback: Callable) -> void:
	_http_get("/social/invitations", _get_auth_headers(), callback)

func send_game_invitation_rest(to_user_id: String, game_type: String = "Ludo", invite_mode: String = "direct_match", lobby_id: String = "", player_count: int = 2, callback: Callable = Callable()) -> void:
	_post_json("/social/invitations/send", {
		"to_user_id": to_user_id,
		"game_type": game_type,
		"invite_mode": invite_mode,
		"lobby_id": lobby_id,
		"player_count": player_count
	}, _get_auth_headers(), callback)

func respond_game_invitation_rest(invite_id: String, action: String, callback: Callable = Callable()) -> void:
	_post_json("/social/invitations/respond", {"invite_id": invite_id, "action": action}, _get_auth_headers(), callback)

# Social & Clan Leaderboards
func get_social_leaderboard(board_type: String = "global_score", game_type: String = "", clan_id: String = "", callback: Callable = Callable()) -> void:
	var q = "/social/leaderboards?board_type=" + board_type.uri_encode()
	if not game_type.is_empty():
		q += "&game_type=" + game_type.uri_encode()
	if not clan_id.is_empty():
		q += "&clan_id=" + clan_id.uri_encode()
	_http_get(q, _get_auth_headers(), callback)

# Clans / Guilds
func get_my_clan(callback: Callable) -> void:
	_http_get("/clans/my", _get_auth_headers(), callback)

func search_clans(query: String = "", join_type: String = "", sort_by: String = "clan_score", callback: Callable = Callable()) -> void:
	var q = "/clans/search?q=" + query.uri_encode() + "&join_type=" + join_type.uri_encode() + "&sort_by=" + sort_by.uri_encode()
	_http_get(q, _get_auth_headers(), callback)

func get_clan_details(clan_id: String, callback: Callable) -> void:
	_http_get("/clans/" + clan_id.uri_encode(), _get_auth_headers(), callback)

func create_clan(payload: Dictionary, callback: Callable) -> void:
	_post_json("/clans/create", payload, _get_auth_headers(), callback)

func join_or_request_clan(clan_id: String, message: String = "", callback: Callable = Callable()) -> void:
	_post_json("/clans/join", {"clan_id": clan_id, "message": message}, _get_auth_headers(), callback)

func respond_clan_join_request(request_id: String, action: String, callback: Callable = Callable()) -> void:
	_post_json("/clans/requests/respond", {"request_id": request_id, "action": action}, _get_auth_headers(), callback)

func invite_to_clan(target_user_id: String, callback: Callable = Callable()) -> void:
	_post_json("/clans/invite", {"target_user_id": target_user_id}, _get_auth_headers(), callback)

func respond_clan_invitation(invite_id: String, action: String, callback: Callable = Callable()) -> void:
	_post_json("/clans/invitations/respond", {"invite_id": invite_id, "action": action}, _get_auth_headers(), callback)

func leave_clan(callback: Callable = Callable()) -> void:
	_post_json("/clans/leave", {}, _get_auth_headers(), callback)

func kick_clan_member(target_user_id: String, callback: Callable = Callable()) -> void:
	_post_json("/clans/kick", {"target_user_id": target_user_id}, _get_auth_headers(), callback)

func change_clan_member_role(target_user_id: String, new_role: String, callback: Callable = Callable()) -> void:
	_post_json("/clans/role", {"target_user_id": target_user_id, "new_role": new_role}, _get_auth_headers(), callback)

func transfer_clan_leadership(new_leader_id: String, callback: Callable = Callable()) -> void:
	_post_json("/clans/transfer-leadership", {"new_leader_id": new_leader_id}, _get_auth_headers(), callback)

func disband_clan(callback: Callable = Callable()) -> void:
	_post_json("/clans/disband", {}, _get_auth_headers(), callback)

func update_clan_settings(payload: Dictionary, callback: Callable = Callable()) -> void:
	_post_json("/clans/settings", payload, _get_auth_headers(), callback)

func create_clan_friendly_challenge(game_type: String = "Ludo", player_count: int = 2, callback: Callable = Callable()) -> void:
	_post_json("/clans/friendly-challenge", {"game_type": game_type, "player_count": player_count}, _get_auth_headers(), callback)

func join_clan_friendly_challenge(challenge_id: String, callback: Callable = Callable()) -> void:
	_post_json("/clans/friendly-challenge/join", {"challenge_id": challenge_id}, _get_auth_headers(), callback)

func close_clan_friendly_challenge(challenge_id: String, callback: Callable = Callable()) -> void:
	_post_json("/clans/friendly-challenge/close", {"challenge_id": challenge_id}, _get_auth_headers(), callback)

# Direct Messages & Clan Chat
func get_conversations_list(callback: Callable) -> void:
	_http_get("/messages/conversations", _get_auth_headers(), callback)

func get_direct_messages(partner_id: String, skip_or_cb: Variant = 0, limit: int = 30, before: String = "", callback: Callable = Callable()) -> void:
	var actual_skip := 0
	var actual_cb := callback
	if skip_or_cb is Callable:
		actual_cb = skip_or_cb
	elif typeof(skip_or_cb) in [TYPE_INT, TYPE_FLOAT]:
		actual_skip = int(skip_or_cb)

	var q = "/messages/direct/" + partner_id.uri_encode() + "?limit=" + str(limit)
	if actual_skip > 0:
		q += "&skip=" + str(actual_skip)
	if not before.is_empty():
		q += "&before=" + before.uri_encode()
	_http_get(q, _get_auth_headers(), actual_cb)

func send_direct_message_rest(to_user_id: String, text: String, callback: Callable = Callable()) -> void:
	_post_json("/messages/direct/send", {"to_user_id": to_user_id, "text": text}, _get_auth_headers(), callback)

func get_clan_chat_history(clan_id: String = "", skip_or_cb: Variant = 0, limit: int = 30, before: String = "", callback: Callable = Callable()) -> void:
	var actual_skip := 0
	var actual_cb := callback
	if skip_or_cb is Callable:
		actual_cb = skip_or_cb
	elif typeof(skip_or_cb) in [TYPE_INT, TYPE_FLOAT]:
		actual_skip = int(skip_or_cb)

	var q = "/messages/clan?limit=" + str(limit)
	if actual_skip > 0:
		q += "&skip=" + str(actual_skip)
	if not clan_id.is_empty():
		q += "&clan_id=" + clan_id.uri_encode()
	if not before.is_empty():
		q += "&before=" + before.uri_encode()
	_http_get(q, _get_auth_headers(), actual_cb)

func send_clan_chat_rest(text: String, callback: Callable = Callable()) -> void:
	_post_json("/messages/clan/send", {"text": text}, _get_auth_headers(), callback)

func delete_clan_chat_message(message_id: String, callback: Callable = Callable()) -> void:
	_post_json("/messages/clan/delete", {"message_id": message_id}, _get_auth_headers(), callback)

# Social Notifications
func get_notifications_list(unread_only: bool = false, callback: Callable = Callable()) -> void:
	var q = "/notifications/list?unread_only=" + ("true" if unread_only else "false")
	_http_get(q, _get_auth_headers(), callback)

func mark_notification_read(notification_id: String, callback: Callable = Callable()) -> void:
	_post_json("/notifications/read", {"notification_id": notification_id}, _get_auth_headers(), callback)

func mark_all_notifications_read(callback: Callable = Callable()) -> void:
	_post_json("/notifications/read-all", {}, _get_auth_headers(), callback)

func delete_notification(notification_id: String, callback: Callable = Callable()) -> void:
	_post_json("/notifications/delete", {"notification_id": notification_id}, _get_auth_headers(), callback)


func update_notification_preferences(prefs: Dictionary, callback: Callable = Callable()) -> void:
	_post_json("/notifications/preferences", prefs, _get_auth_headers(), callback)

# Live Spectator Discovery
func get_live_spectator_games(
	visibility_filter: String = "all",
	game_type: String = "",
	player_id: String = "",
	clan_id: String = "",
	page: int = 1,
	limit: int = 20,
	callback: Callable = Callable(),
	game_mode: String = ""
) -> void:
	var params: Array[String] = []
	params.append("visibility=" + visibility_filter.uri_encode())
	if not game_type.is_empty():
		params.append("game_type=" + game_type.uri_encode())
	if not game_mode.is_empty():
		params.append("game_mode=" + game_mode.uri_encode())
	if not player_id.is_empty():
		params.append("player_id=" + player_id.uri_encode())
	if not clan_id.is_empty():
		params.append("clan_id=" + clan_id.uri_encode())
	params.append("page=" + str(max(1, page)))
	params.append("limit=" + str(clampi(limit, 1, 50)))
	var endpoint: String = "/spectator/live-games?" + "&".join(params)
	_http_get(endpoint, _get_auth_headers(), callback)
