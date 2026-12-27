class_name UNOTutorialLesson
extends GameTutorialLesson

## Interactive UNO (اونو) tutorial for the Library tab.
## Matches the redesigned UNO UI:
## 1. Goal & matching rule (color / number / symbol)
## 2. Table & HUD tour (top compass pill, 3D table, hand fan, sort, draw/pass, UNO FAB)
## 3. Playing a matching number card
## 4. Playing EACH special card one by one (Skip, Reverse, +2, Wild, Wild +4)
## 5. Drawing when no card is playable, then passing the turn
## 6. Calling UNO! with the FAB or the 3D table bell

const BOARD_SCENE: PackedScene = preload("res://scenes/games/uno/tutorial_uno_3d.tscn")
const TOTAL_DISPLAY_STEPS: int = 14

var _phase: String = "" # "match" | "skip" | "reverse" | "draw2" | "wild" | "wild_draw4" | "draw_pass" | "draw_pass_wait_pass" | "uno_btn" | "done"


func get_game_type() -> String:
	return GameTypes.UNO


func get_tutorial_board_scene() -> PackedScene:
	return BOARD_SCENE


func get_total_display_steps(_default_total: int) -> int:
	return TOTAL_DISPLAY_STEPS


func get_display_step_index(raw_index: int) -> int:
	# Dynamic steps inserted after wild (raw 6), wild4 (raw 7) and draw_pass (raw 8):
	# pick_color (display 7), pick_color (display 9), pass_turn (display 11).
	if raw_index >= 9:
		return raw_index + 3
	if raw_index >= 8:
		return raw_index + 2
	if raw_index >= 7:
		return raw_index + 1
	return raw_index


func on_board_ready(board: Node, coordinator: Node) -> void:
	super.on_board_ready(board, coordinator)
	var uno := board as TutorialUNO3D
	if not is_instance_valid(uno):
		return
	uno.tutorial_input_enabled = false
	uno.tutorial_card_played.connect(_on_card_played)
	uno.tutorial_card_drawn.connect(_on_card_drawn)
	uno.tutorial_turn_passed.connect(_on_turn_passed)
	uno.tutorial_uno_called.connect(_on_uno_called)
	uno.tutorial_wild_picker_opened.connect(_on_wild_picker_opened)


func build_steps(_coordinator: Node) -> Array[TutorialStep]:
	var s: Array[TutorialStep] = []

	var st_welcome := TutorialStep.create(
		"uno_welcome",
		"آموزش اونو (UNO)",
		"هدف اونو اینه که زودتر از بقیه کارت‌های دستت رو خالی کنی! هر کارتی که بازی می‌کنی باید هم‌رنگ رنگ فعال میز یا هم‌عدد/هم‌نماد کارت رویی وسط میز باشه. کارت‌های سیاه (تغییر رنگ و +۴) روی هر رنگی بازی می‌شن.\nاگه کارت قابل بازی نداشتی، ۱ کارت از دسته می‌کشی؛ اگه قابل بازی بود می‌تونی همون لحظه بازیش کنی، وگرنه نوبت رو رد می‌کنی. وقتی ۱ یا ۲ کارت برات موند، دکمه/زنگ «UNO!» رو بزن تا جریمه نشی!"
	)
	st_welcome.with_badge("آشنایی با بازی")
	st_welcome.with_cta("بزن کارت‌ها رو امتحان کنیم!")
	st_welcome.with_placement("center")
	st_welcome.with_scrim_alpha(0.82)
	s.append(st_welcome)

	# 0. Non-interactive tour of the redesigned UNO table & HUD
	var st_tour := TutorialStep.create(
		"uno_table_tour",
		"آشنایی با میز و نوار وضعیت جدید",
		"روی میز سه‌بعدی، کارت رویی، رنگ فعال («رنگ: قرمز»)، فلش جهت نوبت («↻ ساعتگرد / ↺ پادساعتگرد») و تعداد کارت‌های دسته رو می‌بینی؛ بادبزن کارت حریف‌ها و زنگ طلایی UNO! هم روی میزه. بالای صفحه هم نوار بازیکنان تعداد کارت‌ها و هشدار «🔥 اونو!» رو نشون می‌ده.\nپایین صفحه نوار دست توئه: «⇅ رنگ/عدد» برای مرتب‌سازی، شمارنده کارت‌ها، «🃏 کشیدن کارت»، «⏭️ رد نوبت»، «🔥 UNO!» و بادبزن کارت‌ها. روی کارت معمولی ۱ بار بزن؛ کارت سیاه یا بادبزن شلوغ با لمس دوم یا کشیدن به بالا بازی می‌شه."
	)
	st_tour.with_badge("تور میز و رابط کاربری")
	st_tour.with_cta("فهمیدم، بریم!")
	st_tour.with_target(func(): return _get_board_rect(), 8.0, 18.0)
	st_tour.with_avoid_rect(func(): return _get_board_rect())
	st_tour.with_scrim_alpha(0.80)
	st_tour.with_placement("auto")
	s.append(st_tour)

	# 1. Matching rule: play the red 7 on the red 5
	var st_match := TutorialStep.create(
		"uno_match",
		"۱. بازی کارت هم‌رنگ/هم‌عدد",
		"کارت رویی میز قرمز ۵ هست. کارت قرمز ۷ توی دستت هم‌رنگ میزه، پس قابل بازیه! روی کارت قرمز ۷ توی بادبزن دستت بزن تا بازی بشه."
	)
	st_match.with_badge("تمرین ۱ از ۸")
	st_match.with_hint("روی کارت قرمز ۷ توی دستت لمس کن")
	st_match.with_target(func(): return _get_hand_ctrl(), 8.0, 14.0)
	st_match.with_scrim_alpha(0.70)
	st_match.with_interactive(true, false)
	st_match.with_placement("top")
	st_match.with_hooks(func(): _enter_phase("match"))
	s.append(st_match)

	# 2. Skip
	var st_skip := TutorialStep.create(
		"uno_skip",
		"۲. کارت توقف (🚫 Skip)",
		"این کارت نوبت بازیکن بعدی رو می‌سوزونه! روی کارت قرمز «🚫 توقف» توی دستت بزن تا بازی بشه."
	)
	st_skip.with_badge("کارت ویژه ۱ از ۵")
	st_skip.with_hint("روی کارت قرمز توقف (🚫) لمس کن")
	st_skip.with_target(func(): return _get_hand_ctrl(), 8.0, 14.0)
	st_skip.with_scrim_alpha(0.70)
	st_skip.with_interactive(true, false)
	st_skip.with_placement("top")
	st_skip.with_hooks(func(): _enter_phase("skip"))
	s.append(st_skip)

	# 3. Reverse
	var st_rev := TutorialStep.create(
		"uno_reverse",
		"۳. کارت تغییر جهت (🔄 Reverse)",
		"جهت چرخش بازی رو برعکس می‌کنه (در بازی ۲ نفره مثل توقف نوبت حریف رو رد می‌کنه و دوباره نوبت خودت می‌شه!). روی کارت «🔄 تغییر جهت» بزن."
	)
	st_rev.with_badge("کارت ویژه ۲ از ۵")
	st_rev.with_hint("روی کارت تغییر جهت (🔄) لمس کن")
	st_rev.with_target(func(): return _get_hand_ctrl(), 8.0, 14.0)
	st_rev.with_scrim_alpha(0.70)
	st_rev.with_interactive(true, false)
	st_rev.with_placement("top")
	st_rev.with_hooks(func(): _enter_phase("reverse"))
	s.append(st_rev)

	# 4. Draw +2
	var st_d2 := TutorialStep.create(
		"uno_draw2",
		"۴. کارت +۲ (Draw Two)",
		"نفر بعدی مجبوره ۲ کارت از دسته بکشه و نوبتش هم می‌سوزه! روی کارت «+۲» بزن."
	)
	st_d2.with_badge("کارت ویژه ۳ از ۵")
	st_d2.with_hint("روی کارت +۲ لمس کن")
	st_d2.with_target(func(): return _get_hand_ctrl(), 8.0, 14.0)
	st_d2.with_scrim_alpha(0.70)
	st_d2.with_interactive(true, false)
	st_d2.with_placement("top")
	st_d2.with_hooks(func(): _enter_phase("draw2"))
	s.append(st_d2)

	# 5. Wild
	var st_wild := TutorialStep.create(
		"uno_wild",
		"۵. کارت تغییر رنگ (🌈 Wild)",
		"این کارت روی هر رنگی قابل بازیه و رنگ فعال میز رو عوض می‌کنه! روی کارت تغییر رنگ (🌈) بزن؛ بعد از باز شدن چرخ رنگ، یکی از ۴ رنگ (قرمز، آبی، سبز، زرد) رو انتخاب کن."
	)
	st_wild.with_badge("کارت ویژه ۴ از ۵")
	st_wild.with_hint("روی کارت تغییر رنگ (🌈) لمس کن")
	st_wild.with_target(func(): return _get_hand_ctrl(), 8.0, 14.0)
	st_wild.with_scrim_alpha(0.70)
	st_wild.with_interactive(true, false)
	st_wild.with_placement("top")
	st_wild.with_hooks(func(): _enter_phase("wild"))
	s.append(st_wild)

	# 6. Wild +4
	var st_w4 := TutorialStep.create(
		"uno_wild4",
		"۶. کارت جوکر +۴ (Wild Draw 4)",
		"قوی‌ترین کارت اونو! هم رنگ رو عوض می‌کنه، هم نفر بعدی ۴ کارت جریمه می‌کشه و نوبتش می‌سوزه. روی کارت «+۴» بزن و رنگ جدید رو انتخاب کن!"
	)
	st_w4.with_badge("کارت ویژه ۵ از ۵")
	st_w4.with_hint("روی کارت +۴ لمس کن")
	st_w4.with_target(func(): return _get_hand_ctrl(), 8.0, 14.0)
	st_w4.with_scrim_alpha(0.70)
	st_w4.with_interactive(true, false)
	st_w4.with_placement("top")
	st_w4.with_hooks(func(): _enter_phase("wild_draw4"))
	s.append(st_w4)

	# 7. Draw when no playable card, then pass
	var st_draw_pass := TutorialStep.create(
		"uno_draw_pass",
		"۷. وقتی کارت قابل بازی نداری: کشیدن کارت",
		"حالا کارت‌های دستت با رنگ/عدد میز همخوانی ندارن! در این حالت دکمه آبی «🃏 کشیدن کارت» رو بزن تا ۱ کارت از دسته بکشی. اگه کارت کشیده‌شده قابل بازی باشه می‌تونی همون لحظه بازیش کنی؛ وگرنه دکمه نارنجی «⏭️ رد نوبت» ظاهر می‌شه و نوبت رو رد می‌کنی."
	)
	st_draw_pass.with_badge("تمرین ۷ از ۸")
	st_draw_pass.with_hint("دکمه آبی «🃏 کشیدن کارت» رو لمس کن")
	st_draw_pass.with_target(func(): return _get_draw_btn(), 8.0, 18.0)
	st_draw_pass.with_scrim_alpha(0.60)
	st_draw_pass.with_interactive(true, false)
	st_draw_pass.with_placement("bottom")
	st_draw_pass.with_hooks(func(): _enter_phase("draw_pass"))
	s.append(st_draw_pass)

	# 8. UNO! Bell on the 3D Board / FAB
	var st_uno := TutorialStep.create(
		"uno_call",
		"فقط ۱ کارت موند — زنگ UNO! روی میز رو بزن",
		"هر وقت فقط ۱ یا ۲ کارت توی دستت باقی موند، دکمه قرمز «🔥 UNO!» یا زنگ طلایی روی میز فعال می‌شه؛ سریع بزنش تا جریمه نشی!"
	)
	st_uno.with_badge("قانون طلایی اونو")
	st_uno.with_hint("روی دکمه «🔥 UNO!» یا زنگ روی میز لمس کن")
	st_uno.with_target(func(): return _get_uno_bell_target(), 10.0, 18.0)
	st_uno.with_scrim_alpha(0.70)
	st_uno.with_interactive(true, false)
	st_uno.with_placement("top")
	st_uno.with_hooks(func(): _enter_phase("uno_btn"))
	s.append(st_uno)

	# 9. Finish Dialog
	var st_done := TutorialStep.create(
		"uno_done",
		"پایان آموزش اونو",
		"آفرین! حالا هدف بازی، تطبیق رنگ/عدد، کارت‌های ویژه (توقف، تغییر جهت، +۲، تغییر رنگ، جوکر +۴)، کشیدن کارت و رد نوبت، مرتب‌سازی دست، رنگ/جهت/دسته روی میز و دکمه UNO! رو کاملاً بلدی و آماده‌ای برای بازی واقعی!"
	)
	st_done.with_badge("پایان آموزش")
	st_done.with_cta("بازگشت به راهنما")
	st_done.with_placement("center")
	st_done.with_scrim_alpha(0.78)
	s.append(st_done)

	return s


func _enter_phase(p: String) -> void:
	_phase = p
	var uno := _board as TutorialUNO3D
	if not is_instance_valid(uno):
		return
	uno.tutorial_input_enabled = true
	if p == "draw_pass":
		uno.prepare_draw_pass_scenario()
	elif p == "uno_btn":
		uno.prepare_uno_scenario()


func _on_wild_picker_opened() -> void:
	if not is_instance_valid(_coordinator):
		return
	var step_idx: int = 7 if _phase == "wild" else 9
	var st_pick := TutorialStep.create(
		"uno_pick_color",
		"انتخاب رنگ جدید!",
		"حالا یکی از ۴ رنگ (قرمز، آبی، سبز یا زرد) رو روی چرخ رنگ انتخاب کن تا رنگ فعال میز عوض بشه!"
	)
	st_pick.with_badge("انتخاب رنگ")
	st_pick.with_hint("روی یکی از ۴ رنگ لمس کن")
	st_pick.with_target(func(): return _get_wild_modal_ctrl(), 8.0, 18.0)
	st_pick.with_scrim_alpha(0.60)
	st_pick.with_interactive(true, false)
	st_pick.with_placement("bottom")
	_coordinator.show_custom_step(st_pick, step_idx, TOTAL_DISPLAY_STEPS)


func _on_card_played(card: Dictionary) -> void:
	if not is_instance_valid(_coordinator):
		return
	if _phase in ["match", "skip", "reverse", "draw2", "wild", "wild_draw4"]:
		_coordinator.show_hud_toast("عالی! کارت «%s» بازی شد!" % _card_name_fa(card))
		_coordinator.advance_lesson_step()


func _on_card_drawn() -> void:
	if not is_instance_valid(_coordinator) or _phase != "draw_pass":
		return
	_phase = "draw_pass_wait_pass"
	_coordinator.show_hud_toast("کارت کشیده شد! چون قابل بازی نیست، «⏭️ رد نوبت» رو بزن.")
	var st_pass := TutorialStep.create(
		"uno_pass_turn",
		"حالا نوبت رو رد کن!",
		"کارت کشیده‌شده با رنگ/عدد میز همخوانی نداره، پس نمی‌تونی بازیش کنی. دکمه نارنجی «⏭️ رد نوبت» رو بزن تا نوبت به حریف برسه."
	)
	st_pass.with_badge("رد نوبت")
	st_pass.with_hint("دکمه «⏭️ رد نوبت» رو لمس کن")
	st_pass.with_target(func(): return _get_pass_btn(), 8.0, 18.0)
	st_pass.with_scrim_alpha(0.60)
	st_pass.with_interactive(true, false)
	st_pass.with_placement("bottom")
	_coordinator.show_custom_step(st_pass, 11, TOTAL_DISPLAY_STEPS)


func _on_turn_passed() -> void:
	if is_instance_valid(_coordinator) and _phase in ["draw_pass", "draw_pass_wait_pass"]:
		_phase = "wait"
		_coordinator.show_hud_toast("⏭️ نوبت رد شد!")
		_coordinator.advance_lesson_step()


func _on_uno_called() -> void:
	if is_instance_valid(_coordinator) and _phase == "uno_btn":
		_phase = "wait"
		_coordinator.show_hud_toast("UNO! آفرین!")
		_coordinator.advance_lesson_step()


func _card_name_fa(card: Dictionary) -> String:
	var val: String = str(card.get("value", ""))
	match val:
		"skip":
			return "توقف"
		"reverse":
			return "تغییر جهت"
		"draw2":
			return "+۲"
		"wild":
			return "تغییر رنگ"
		"wild_draw4":
			return "جوکر +۴"
		_:
			return UnoCardWidget.to_fa_digits(val)


func _get_hand_ctrl() -> Control:
	var uno := _board as TutorialUNO3D
	if is_instance_valid(uno):
		return uno.get_hand_container()
	return null


func _get_wild_modal_ctrl() -> Control:
	var uno := _board as TutorialUNO3D
	if is_instance_valid(uno):
		return uno.get_wild_modal_control()
	return null


func _get_uno_btn() -> Control:
	var uno := _board as TutorialUNO3D
	if is_instance_valid(uno):
		return uno.get_uno_button()
	return null


func _get_draw_btn() -> Control:
	var uno := _board as TutorialUNO3D
	if is_instance_valid(uno):
		return uno.get_draw_button()
	return null


func _get_pass_btn() -> Control:
	var uno := _board as TutorialUNO3D
	if is_instance_valid(uno):
		return uno.get_pass_button()
	return null


func _get_board_rect() -> Rect2:
	var uno := _board as TutorialUNO3D
	if is_instance_valid(uno):
		return uno.get_board_screen_rect()
	return Rect2()


func _get_uno_bell_target() -> Variant:
	var uno := _board as TutorialUNO3D
	if is_instance_valid(uno):
		var r: Rect2 = uno.get_uno_bell_rect()
		if r.size.x > 0.0:
			return r
		return uno.get_uno_button()
	return null
