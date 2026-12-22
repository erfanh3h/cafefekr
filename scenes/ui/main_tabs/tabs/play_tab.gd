extends Control

## Cafe Fekr — Play Tab (Core Gaming Arena)
## Authentic antique framed buttons (1v1 Ranked, Multi-Rank, Classic, Lobby)
## and top bar controls: Watch Live (left) + History, Friends, Notifications, Exit (right).

signal ranked_pressed()
signal multi_rank_pressed()
signal classic_rank_pressed()
signal lobby_pressed()
signal watch_live_requested()
signal sound_settings_requested()
signal exit_requested()
signal history_page_requested()
signal friends_page_requested()
signal notifications_page_requested()

@onready var btn_watch_live: Button = $Scroll/Content/TopBarRow/HBox/BtnWatchLive
@onready var btn_history: Button = $Scroll/Content/TopBarRow/HBox/RightActions/BtnHistory
@onready var btn_friends: Button = $Scroll/Content/TopBarRow/HBox/RightActions/BtnFriends
@onready var btn_notifications: Button = $Scroll/Content/TopBarRow/HBox/RightActions/BtnNotifications
@onready var btn_exit: Button = $Scroll/Content/TopBarRow/HBox/RightActions/BtnExit

@onready var badge_friends: PanelContainer = $Scroll/Content/TopBarRow/HBox/RightActions/BtnFriends/Badge
@onready var lbl_badge_friends: Label = $Scroll/Content/TopBarRow/HBox/RightActions/BtnFriends/Badge/LblCount
@onready var badge_notifications: PanelContainer = $Scroll/Content/TopBarRow/HBox/RightActions/BtnNotifications/Badge
@onready var lbl_badge_notifications: Label = $Scroll/Content/TopBarRow/HBox/RightActions/BtnNotifications/Badge/LblCount

const MYKET_URL: String = "https://myket.ir/app/kafeh.fekr.classic"
const BAZAAR_URL: String = "https://cafebazaar.ir/app/kafeh.fekr.classic"

@onready var btn_ranked: Button = $Scroll/Content/CardsContainer/BtnRanked
@onready var btn_multi: Button = $Scroll/Content/CardsContainer/BtnMultiRank
@onready var btn_classic: Button = $Scroll/Content/CardsContainer/BtnClassicRank
@onready var btn_lobby: Button = $Scroll/Content/CardsContainer/BtnLobby

@onready var platform_links_frame: PanelContainer = $PlatformLinksFrame
@onready var btn_bazaar: Button = $PlatformLinksFrame/HBox/BtnBazaar
@onready var btn_myket: Button = $PlatformLinksFrame/HBox/BtnMyket
@onready var btn_windows: Button = $PlatformLinksFrame/HBox/BtnWindows
@onready var lbl_version: Label = $LblVersion


func _ready() -> void:
	ActionVFXManager.apply_button_juice(btn_watch_live, "tap_button")
	ActionVFXManager.apply_button_juice(btn_history, "tap_button")
	ActionVFXManager.apply_button_juice(btn_friends, "tap_button")
	ActionVFXManager.apply_button_juice(btn_notifications, "tap_button")
	ActionVFXManager.apply_button_juice(btn_exit, "tap_button")
	ActionVFXManager.apply_button_juice(btn_ranked, "tap_button")
	ActionVFXManager.apply_button_juice(btn_multi, "tap_button")
	ActionVFXManager.apply_button_juice(btn_classic, "tap_button")
	ActionVFXManager.apply_button_juice(btn_lobby, "tap_button")
	ActionVFXManager.apply_button_juice(btn_bazaar, "tap_button")
	ActionVFXManager.apply_button_juice(btn_myket, "tap_button")
	ActionVFXManager.apply_button_juice(btn_windows, "tap_button")

	btn_watch_live.pressed.connect(func():
		AudioManager.sfx_tap()
		watch_live_requested.emit()
	)

	# Quick 1-tap Sound Settings button beside Watch Live (opens SoundSettingsPopup)
	var watch_hbox: HBoxContainer = btn_watch_live.get_parent() as HBoxContainer
	if is_instance_valid(watch_hbox):
		var btn_sound_quick: Button = Button.new()
		btn_sound_quick.name = "BtnSoundQuick"
		btn_sound_quick.text = "🔊"
		btn_sound_quick.tooltip_text = "تنظیمات صدا"
		btn_sound_quick.custom_minimum_size = Vector2(52, 52)
		btn_sound_quick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn_sound_quick.focus_mode = Control.FOCUS_NONE
		btn_sound_quick.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var sq_sb: StyleBoxFlat = StyleBoxFlat.new()
		sq_sb.bg_color = Color(0.14, 0.08, 0.04, 0.92)
		sq_sb.border_color = Color(0.92, 0.74, 0.3, 0.92)
		sq_sb.set_border_width_all(2)
		sq_sb.set_corner_radius_all(26)
		btn_sound_quick.add_theme_stylebox_override("normal", sq_sb)
		btn_sound_quick.add_theme_stylebox_override("hover", sq_sb)
		btn_sound_quick.add_theme_stylebox_override("pressed", sq_sb)
		btn_sound_quick.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		ActionVFXManager.apply_button_juice(btn_sound_quick, "tap_button")
		btn_sound_quick.pressed.connect(func():
			AudioManager.sfx_tap()
			sound_settings_requested.emit()
		)
		watch_hbox.add_child(btn_sound_quick)
		watch_hbox.move_child(btn_sound_quick, btn_watch_live.get_index() + 1)

	btn_history.pressed.connect(func():
		AudioManager.sfx_tap()
		history_page_requested.emit()
	)

	btn_friends.pressed.connect(func():
		AudioManager.sfx_tap()
		friends_page_requested.emit()
	)

	btn_notifications.pressed.connect(func():
		AudioManager.sfx_tap()
		notifications_page_requested.emit()
	)

	btn_exit.pressed.connect(func():
		AudioManager.sfx_button()
		exit_requested.emit()
	)

	btn_ranked.pressed.connect(func():
		AudioManager.sfx_button()
		ranked_pressed.emit()
	)

	btn_multi.pressed.connect(func():
		AudioManager.sfx_button()
		multi_rank_pressed.emit()
	)

	btn_classic.pressed.connect(func():
		AudioManager.sfx_button()
		classic_rank_pressed.emit()
	)

	btn_lobby.pressed.connect(func():
		AudioManager.sfx_button()
		lobby_pressed.emit()
	)

	btn_bazaar.pressed.connect(func():
		AudioManager.sfx_tap()
		OS.shell_open(BAZAAR_URL)
	)

	btn_myket.pressed.connect(func():
		AudioManager.sfx_tap()
		OS.shell_open(MYKET_URL)
	)

	btn_windows.pressed.connect(func():
		AudioManager.sfx_tap()
		if not GameManager.windows_link.is_empty():
			OS.shell_open(GameManager.windows_link)
		else:
			NetworkManager.fetch_server_config(func(success: bool, _cfg: Dictionary):
				if success and not GameManager.windows_link.is_empty():
					OS.shell_open(GameManager.windows_link)
			)
	)

	NetworkManager.social_badges_changed.connect(update_top_badges)
	NetworkManager.social_init_received.connect(func(_p: Dictionary): update_top_badges())
	NetworkManager.social_dm_received.connect(func(_p: Dictionary): update_top_badges())
	NetworkManager.social_notification_received.connect(func(_p: Dictionary): update_top_badges())
	GameManager.server_config_updated.connect(func(_cfg: Dictionary): _update_platform_links_visibility())

	_ensure_social_connected()
	update_top_badges()
	_update_platform_links_visibility()
	_update_version_label()
	if ResponsiveUI != null and not ResponsiveUI.layout_changed.is_connected(_on_responsive_layout_changed):
		ResponsiveUI.layout_changed.connect(_on_responsive_layout_changed)
	resized.connect(_sync_responsive_layout)
	call_deferred("_sync_responsive_layout")


func _on_responsive_layout_changed(_metrics: Dictionary) -> void:
	_sync_responsive_layout()


func _sync_responsive_layout() -> void:
	if not is_inside_tree():
		return
	var lbl_watch: Label = get_node_or_null("Scroll/Content/TopBarRow/HBox/BtnWatchLive/WatchRow/LblWatch") as Label
	if is_instance_valid(lbl_watch):
		ResponsiveUI.apply_text(lbl_watch, UITypography.Role.BUTTON_MD, {"min_px": 18, "max_px": 26})
	if is_instance_valid(lbl_badge_friends):
		ResponsiveUI.apply_text(lbl_badge_friends, UITypography.Role.CAPTION, {"min_px": 14, "max_px": 18})
	if is_instance_valid(lbl_badge_notifications):
		ResponsiveUI.apply_text(lbl_badge_notifications, UITypography.Role.CAPTION, {"min_px": 14, "max_px": 18})
	if is_instance_valid(lbl_version):
		ResponsiveUI.apply_text(lbl_version, UITypography.Role.TITLE_SM, {"min_px": 18, "max_px": 28})

	var card_specs: Array[Dictionary] = [
		{"btn": btn_ranked, "title_role": UITypography.Role.TITLE_LG, "base_h": 160.0},
		{"btn": btn_multi, "title_role": UITypography.Role.TITLE, "base_h": 134.0},
		{"btn": btn_classic, "title_role": UITypography.Role.TITLE, "base_h": 134.0},
		{"btn": btn_lobby, "title_role": UITypography.Role.TITLE, "base_h": 134.0},
	]
	for spec in card_specs:
		var card_btn: Button = spec["btn"] as Button
		if not is_instance_valid(card_btn):
			continue
		var t_lbl: Label = card_btn.get_node_or_null("Margin/HBox/TextBacking/TextCol/CardTitle") as Label
		var s_lbl: Label = card_btn.get_node_or_null("Margin/HBox/TextBacking/TextCol/CardSubtitle") as Label
		var t_col: Control = card_btn.get_node_or_null("Margin/HBox/TextBacking/TextCol") as Control
		if is_instance_valid(t_lbl):
			ResponsiveUI.apply_text(t_lbl, int(spec["title_role"]), {"min_px": 22, "max_px": 34})
		if is_instance_valid(s_lbl):
			ResponsiveUI.apply_text(s_lbl, UITypography.Role.SUBTITLE, {"min_px": 16, "max_px": 23, "wrap": true})
		if is_instance_valid(t_col):
			var min_content_h: float = t_col.get_combined_minimum_size().y + 44.0
			card_btn.custom_minimum_size.y = maxf(float(spec["base_h"]), min_content_h)


func _update_version_label() -> void:
	if is_instance_valid(lbl_version):
		lbl_version.text = "نسخه " + GameManager.to_fa_num(GameManager.get_app_version())


func _update_platform_links_visibility() -> void:
	if not is_instance_valid(platform_links_frame):
		return
	var os_name: String = OS.get_name()
	if os_name == "Android":
		platform_links_frame.visible = false
		btn_windows.visible = false
		btn_bazaar.visible = false
		btn_myket.visible = false
	elif os_name == "Windows":
		platform_links_frame.visible = true
		btn_windows.visible = false
		btn_bazaar.visible = true
		btn_myket.visible = true
	else:
		platform_links_frame.visible = false


func _ensure_social_connected() -> void:
	if NetworkManager.is_online and not NetworkManager.is_social_connected and GameManager.is_logged_in and not GameManager.token.is_empty():
		NetworkManager.connect_social_namespace()


func update_top_badges() -> void:
	if is_instance_valid(badge_friends) and is_instance_valid(lbl_badge_friends):
		var friends_total: int = NetworkManager.unread_dms_count + NetworkManager.incoming_friend_requests_count
		if friends_total > 0:
			badge_friends.visible = true
			lbl_badge_friends.text = "۹۹+" if friends_total > 99 else GameManager.to_fa_num(friends_total)
		else:
			badge_friends.visible = false

	if is_instance_valid(badge_notifications) and is_instance_valid(lbl_badge_notifications):
		var notif_total: int = NetworkManager.unread_notifications_count
		if notif_total > 0:
			badge_notifications.visible = true
			lbl_badge_notifications.text = "۹۹+" if notif_total > 99 else GameManager.to_fa_num(notif_total)
		else:
			badge_notifications.visible = false


func update_ranked_state() -> void:
	_ensure_social_connected()
	update_top_badges()
