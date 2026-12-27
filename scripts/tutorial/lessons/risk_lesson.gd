class_name RiskTutorialLesson
extends GameTutorialLesson

## Senior-player interactive Risk Strike (ریسک استرایک) tutorial for the Library tab.
## Covers the redesigned 3-phase UI and official rulebook:
## 1. Board & compact command dock tour (phase ribbon, phase stepper, hand tray, 3D decks)
## 2. Draw phase (locked hand cards, 3 draw packs, golden deck beacons)
## 3. All 8 Strategy cards & playing one interactively (Backup)
## 4. Complete Attack flow: Declare Attack -> AttackerArmy (compact army stepper / Canon / max 3 dice) -> Attack (Reroll / Stop / Conquer)
## 5. Complete Defense flow: DefenderArmy (max 2 dice, ties to defender, compact army stepper / Canon) -> Mid-battle Cancel Attack
## 6. Pass Turn (+1 free Strategy bonus) & Domination Coin victory
## 7. New 3D battle result animations: captured cards fly defender bay -> attacker bay; attacker's lost cards return to deck

const BOARD_SCENE: PackedScene = preload("res://scenes/games/risk/tutorial_risk_3d.tscn")

var _phase: String = "" # "draw" | "tactic" | "attack_declare" | "atk_commit" | "atk_reroll" | "def_commit" | "def_react" | "pass" | "done"


func get_game_type() -> String:
	return GameTypes.RISK


func get_tutorial_board_scene() -> PackedScene:
	return BOARD_SCENE


func on_board_ready(board: Node, coordinator: Node) -> void:
	super.on_board_ready(board, coordinator)
	var rsk := board as TutorialRisk3D
	if not is_instance_valid(rsk):
		return
	rsk.tutorial_input_enabled = false
	rsk.tutorial_cards_drawn.connect(_on_cards_drawn)
	rsk.tutorial_strategy_used.connect(_on_strategy_used)
	rsk.tutorial_attack_declared.connect(_on_attack_declared)
	rsk.tutorial_attacker_committed.connect(_on_attacker_committed)
	rsk.tutorial_battle_resolved.connect(_on_battle_resolved)
	rsk.tutorial_defender_committed.connect(_on_defender_committed)
	rsk.tutorial_defense_stopped.connect(_on_defense_stopped)
	rsk.tutorial_turn_passed.connect(_on_turn_passed)


func build_steps(_coordinator: Node) -> Array[TutorialStep]:
	var s: Array[TutorialStep] = []

	var st_welcome := TutorialStep.create(
		"risk_welcome",
		"آموزش حرفه‌ای ریسک استرایک (Risk Strike)",
		"هدف بازی گرفتن ۲ «سکه تسلط» (یا حذف رقبا) است! با جمع کردن کارت‌های هم‌قاره (آسیا ۸، آمریکای شمالی ۶، اروپا ۵، آفریقا ۴، آمریکای جنوبی ۳، اقیانوسیه ۳) سکه اون قاره رو تصاحب می‌کنی.\nهر نوبت ۳ فاز داره: ۱) کشیدن کارت ۲) عملیات و بازی کارت استراتژی ۳) نبرد و تاس. توی این آموزش قدم‌به‌قدم با میز و نوار فرماندهی جدید آشنا می‌شی!"
	)
	st_welcome.with_badge("آشنایی با بازی")
	st_welcome.with_cta("شروع نوبت")
	st_welcome.with_placement("center")
	st_welcome.with_scrim_alpha(0.82)
	s.append(st_welcome)

	# 0. Non-interactive tour of the redesigned board & compact command dock
	var st_tour := TutorialStep.create(
		"risk_board_tour",
		"آشنایی با میز و نوار فرماندهی جدید",
		"بالای صفحه نوار تاکتیکی (👑 سکه‌ها، 🗺️ دسته قاره، ⚡ دسته استراتژی) و روبان فاز روی میز قرار داره.\nپایین صفحه «نوار فرماندهی» فشرده‌ست: استپر ۳ فازی (کشیدن کارت ← عملیات ← نبرد)، سینی کارت‌ها و دکمه‌های اقدام. توی نبرد، صحنه میز نبرد با گودال تاس و دو خلیج ارتش باز می‌شه."
	)
	st_tour.with_badge("تور میز و رابط کاربری")
	st_tour.with_cta("فهمیدم، شروع تمرین!")
	st_tour.with_target(func(): return _get_board_rect(), 8.0, 18.0)
	st_tour.with_avoid_rect(func(): return _get_board_rect())
	st_tour.with_scrim_alpha(0.80)
	st_tour.with_placement("auto")
	s.append(st_tour)

	# 1. Interactive: Draw cards from 3 options (Draw phase lock)
	var st_draw := TutorialStep.create(
		"risk_draw",
		"۱. کشیدن کارت در شروع نوبت (فاز ۱)",
		"الان فاز ۱ (کشیدن کارت) فعاله؛ در این فاز کارت‌های دستت قفل و کم‌نور هستن و فقط باید از دسته‌ها کارت بکشی!\nاز نوار پایین یکی از ۳ گزینه رو بزن: «۲ کارت قاره»، «۱ قاره + ۱ استراتژی» (پیشنهادی) یا «۲ کارت استراتژی». می‌تونی روی دسته‌های طلایی روی میز هم بزنی (اول یکی، بعد دومی)."
	)
	st_draw.with_badge("تمرین ۱ از ۸")
	st_draw.with_hint("یکی از ۳ دکمه کشیدن کارت (یا دسته‌های روی میز) رو بزن")
	st_draw.with_target(func(): return _get_action_row_ctrl(), 8.0, 14.0)
	st_draw.with_scrim_alpha(0.68)
	st_draw.with_interactive(true, false)
	st_draw.with_placement("top")
	st_draw.with_hooks(func(): _enter_phase("draw"))
	s.append(st_draw)

	# 2. Interactive: Strategy cards overview & playing one (Operations phase)
	var st_tactic := TutorialStep.create(
		"risk_tactic",
		"۲. کارت‌های استراتژی (۸ کارت تاکتیک)",
		"حالا فاز ۲ (عملیات) باز شده! ۸ کارت استراتژی داری: ⚔️ ارتش کمکی، 📦 پشتیبانی لجستیک، 🧭 پیشروی سریع، 💣 بمباران تاکتیکی، 💥 تخریب پایگاه، 🕵️ جاسوس نفوذی، 🎯 توپخانه سنگین و 🛡️ لغو تهاجم.\nکارت‌های روشن همین حالا قابل بازی‌ان؛ کارت‌های کم‌نور زمان‌بندی خاص دارن (مثلاً توپخانه و لغو تهاجم فقط هنگام نبرد). روی کارت «📦 پشتیبانی لجستیک» توی نوار دستت بزن و بعد دکمه «اجرای» رو لمس کن تا ۲ کارت قاره بگیری!"
	)
	st_tactic.with_badge("تمرین ۲ از ۸")
	st_tactic.with_hint("کارت «پشتیبانی لجستیک» (📦) رو بزن و «اجرای» رو لمس کن")
	st_tactic.with_target(func(): return _get_dock_ctrl(), 8.0, 14.0)
	st_tactic.with_scrim_alpha(0.60)
	st_tactic.with_interactive(true, false)
	st_tactic.with_placement("top")
	st_tactic.with_hooks(func(): _enter_phase("tactic"))
	s.append(st_tactic)

	# 3. Interactive Attack Part 1: Declare Attack (green source -> red target)
	var st_atk := TutorialStep.create(
		"risk_attack",
		"۳. شروع حمله: انتخاب مبدأ سبز و هدف قرمز",
		"در فاز عملیات، روی قاره سبز خودت (مثلاً آسیا) روی نقشه یا کارت دستت بزن؛ بعد روی قاره قرمز همسایه حریف (اروپا / آمریکای شمالی / اقیانوسیه) بزن.\nنشانگر طلایی بالای قاره‌ها مبدأ و هدف رو نشون می‌ده. اگه فقط یک هدف معتبر باشه خودکار انتخاب می‌شه؛ با لمس دوباره همون قاره یا دکمه «شروع حمله به «...»» حمله شروع می‌شه."
	)
	st_atk.with_badge("تمرین ۳ از ۸ — حمله (۱)")
	st_atk.with_hint("قاره مبدأ سبز و سپس قاره هدف قرمز رو روی نقشه لمس کن")
	st_atk.with_target(func(): return _get_board_and_dock_rect(), 8.0, 14.0)
	st_atk.with_scrim_alpha(0.55)
	st_atk.with_interactive(true, false)
	st_atk.with_placement("top")
	st_atk.with_hooks(func(): _enter_phase("attack_declare"))
	s.append(st_atk)

	# 4. Interactive Attack Part 2: Commit Army & Canon (AttackerArmy)
	var st_atk_commit := TutorialStep.create(
		"risk_atk_commit",
		"۴. تقویت تهاجم: استپر ارتش کمکی (⚔️) و توپخانه (🎯)",
		"حالا در فاز نبرد (AttackerArmy) هستی؛ سقف تاس حمله ۳ تاست. با استپر فشرده «− / + / همه» کارت «ارتش کمکی» رو اضافه کن؛ ارتش هم به رسیدن به ۳ تاس کمک می‌کنه و هم مثل سپر اول تلفات رو می‌گیره تا کارت قاره‌ات نسوزه!\n«توپخانه (+۱)» هم +۱ به بالاترین تاست می‌ده. توی میز نبرد، کارت‌های ارتش به‌صورت داینامیک کنار هم می‌چینن (۱ تا ۶+ کارت). آماده شدی «شروع نبرد (۳ تاس)» رو بزن!"
	)
	st_atk_commit.with_badge("تمرین ۴ از ۸ — حمله (۲)")
	st_atk_commit.with_hint("ارتش/توپخانه رو تنظیم کن و «شروع نبرد» رو بزن")
	st_atk_commit.with_target(func(): return _get_dock_ctrl(), 8.0, 14.0)
	st_atk_commit.with_scrim_alpha(0.60)
	st_atk_commit.with_interactive(true, false)
	st_atk_commit.with_placement("top")
	st_atk_commit.with_hooks(func(): _enter_phase("atk_commit"))
	s.append(st_atk_commit)

	# 5. Interactive Attack Part 3: Multi-round Attack Reroll / Stop (Attack)
	var st_atk_reroll := TutorialStep.create(
		"risk_atk_reroll",
		"۵. موج دوم نبرد: غنیمت، برگشت کارت و ریسک تاس!",
		"تاس دور اول توی گودال تاس ریخته شد: با تساوی ۶ به ۶، ۱ کارت قاره‌ات سوخت و به مرکز میز/دسته برگشت (نشان «تسلیم شد!»)، ولی با ۵ به ۲، ۱ کارت قاره از حریف غنیمت گرفتی (کارت سه‌بعدی از خلیج مدافع به خلیج تو پرواز کرد با نشان «غنیمت!»).\nنکته قانون: کارت قاره‌ای که در همین نبرد غنیمت گرفته بشه در همان نبرد فعال حساب نمی‌شه. حالا «پرتاب مجدد» رو بزن تا آخرین کارت قاره اروپا رو هم پاکسازی کنی!"
	)
	st_atk_reroll.with_badge("تمرین ۵ از ۸ — حمله (۳)")
	st_atk_reroll.with_hint("«پرتاب مجدد» (یا توقف حمله) رو بزن")
	st_atk_reroll.with_target(func(): return _get_dock_ctrl(), 8.0, 14.0)
	st_atk_reroll.with_scrim_alpha(0.60)
	st_atk_reroll.with_interactive(true, false)
	st_atk_reroll.with_placement("top")
	st_atk_reroll.with_hooks(func(): _enter_phase("atk_reroll"))
	s.append(st_atk_reroll)

	# 6. Interactive Defense Part 1: DefenderArmy
	var st_def_commit := TutorialStep.create(
		"risk_def_commit",
		"۶. نوبت دفاع تو! (سقف ۲ تاس + تساوی به نفع مدافع)",
		"حالا حریف از آمریکای شمالی به آسیای تو حمله کرده! سقف تاس دفاع ۲ تاست و در عدد مساوی همیشه «مدافع» برنده‌ست.\nبا استپر فشرده «ارتش دفاعی» اضافه کن، «توپخانه (+۱)» رو فعال کن یا با کارت «لغو تهاجم» فوری حمله رو متوقف کن. اگه تاس رو ببازی، کارت‌های قاره‌ات به مهاجم منتقل می‌شن؛ ولی کارت‌های قاره‌ای که مهاجم می‌بازه به دسته برمی‌گردن. دکمه «دفاع (۲ تاس)» رو بزن."
	)
	st_def_commit.with_badge("تمرین ۶ از ۸ — دفاع (۱)")
	st_def_commit.with_hint("ارتش/توپخانه دفاعی بگذار و «دفاع» رو بزن")
	st_def_commit.with_target(func(): return _get_dock_ctrl(), 8.0, 14.0)
	st_def_commit.with_scrim_alpha(0.60)
	st_def_commit.with_interactive(true, false)
	st_def_commit.with_placement("top")
	st_def_commit.with_hooks(func(): _enter_phase("def_commit"))
	s.append(st_def_commit)

	# 7. Interactive Defense Part 2: Mid-battle Cancel Attack!
	var st_def_react := TutorialStep.create(
		"risk_def_react",
		"۷. دفاع حرفه‌ای وسط نبرد: کارت لغو تهاجم (🛡️)",
		"موج اول رو با تساوی ۵ به ۵ و ۴ به ۴ بردی و ۲ کارت قاره مهاجم به دسته برگشت! حریف هنوز می‌خواد حمله رو ادامه بده؛ به‌عنوان مدافع می‌تونی همین وسط نبرد کارت «🛡️ لغو تهاجم» رو از دستت یا دکمه «لغو حمله» بزنی تا حمله فوری و بدون تلفات متوقف بشه.\nنکته قانون: حتی اگه حمله لغو بشه، مهاجم دیگه جایزه «پایان نوبت بدون حمله» رو نمی‌گیره."
	)
	st_def_react.with_badge("تمرین ۷ از ۸ — دفاع (۲)")
	st_def_react.with_hint("دکمه «لغو حمله» (یا کارت لغو) رو بزن")
	st_def_react.with_target(func(): return _get_dock_ctrl(), 8.0, 14.0)
	st_def_react.with_scrim_alpha(0.60)
	st_def_react.with_interactive(true, false)
	st_def_react.with_placement("top")
	st_def_react.with_hooks(func(): _enter_phase("def_react"))
	s.append(st_def_react)

	# 8. Interactive Pass Turn
	var st_pass := TutorialStep.create(
		"risk_pass",
		"۸. پایان نوبت و جایزه استراتژی +۱",
		"نکته حرفه‌ای: اگه توی نوبتت حمله نکنی و «پایان نوبت (+۱ کارت)» رو بزنی، ۱ کارت استراتژی رایگان جایزه می‌گیری! اگه حمله کرده باشی، دکمه فقط «پایان نوبت» می‌شه و جایزه‌ای نیست. دکمه «پایان نوبت» رو امتحان کن."
	)
	st_pass.with_badge("تمرین ۸ از ۸")
	st_pass.with_hint("دکمه «پایان نوبت» رو لمس کن")
	st_pass.with_target(func(): return _get_action_row_ctrl(), 8.0, 14.0)
	st_pass.with_scrim_alpha(0.62)
	st_pass.with_interactive(true, false)
	st_pass.with_placement("top")
	st_pass.with_hooks(func(): _enter_phase("pass"))
	s.append(st_pass)

	# 9. Finish Dialog
	var st_done := TutorialStep.create(
		"risk_done",
		"پایان آموزش ریسک استرایک",
		"آفرین فرمانده! حالا فاز ۳گانه (کشیدن کارت ← عملیات ← نبرد)، قفل کارت‌ها در فاز کشیدن، ۸ کارت استراتژی، حمله چندمرحله‌ای با استپر فشرده ارتش و توپخانه، دفاع حرفه‌ای با قانون تساوی و لغو حمله، و قانون جدید انتقال کارت‌های قاره (غنیمت مدافع برای مهاجم / برگشت کارت‌های مهاجم به دسته) رو کاملاً بلدی. اولین نفر با ۲ سکه تسلط برنده‌ست!"
	)
	st_done.with_badge("پایان آموزش")
	st_done.with_cta("بازگشت به راهنما")
	st_done.with_placement("center")
	st_done.with_scrim_alpha(0.78)
	s.append(st_done)

	return s


func _enter_phase(p: String) -> void:
	_phase = p
	var rsk := _board as TutorialRisk3D
	if not is_instance_valid(rsk):
		return
	rsk.tutorial_input_enabled = (p != "tactics_view" and p != "done")
	rsk.tutorial_block_attack = (p == "tactic")
	if p in ["tactics_view", "tactic"]:
		rsk.ensure_tactic_cards_visible()
	elif p == "attack_declare":
		rsk.prepare_attack_scenario()
	elif p == "def_commit":
		rsk.start_enemy_attack_scenario()
	elif p == "pass":
		rsk.prepare_pass_turn_state()


func _advance_after_delay(delay_sec: float = 0.9) -> void:
	var rsk := _board as TutorialRisk3D
	if is_instance_valid(rsk):
		rsk.tutorial_input_enabled = false
	if not is_instance_valid(_coordinator):
		return
	_coordinator.hide_overlay_temporarily()
	_coordinator.get_tree().create_timer(delay_sec).timeout.connect(func():
		if is_instance_valid(_coordinator):
			_coordinator.advance_lesson_step()
	)


func _on_cards_drawn(_dt: int) -> void:
	if is_instance_valid(_coordinator) and _phase == "draw":
		_phase = "wait"
		_coordinator.show_hud_toast("کارت‌ها به دستت اضافه شدن! حالا فاز عملیات باز شد.")
		_coordinator.advance_lesson_step()


func _on_strategy_used(strat_name: String) -> void:
	if is_instance_valid(_coordinator) and _phase == "tactic":
		_phase = "wait"
		var sm: Dictionary = Risk3DFactory.STRATEGY_META.get(strat_name, {})
		var fa: String = str(sm.get("fa", strat_name))
		_coordinator.show_hud_toast("آفرین! کارت «%s» اجرا شد!" % fa)
		_advance_after_delay(0.9)


func _on_attack_declared() -> void:
	if is_instance_valid(_coordinator) and _phase == "attack_declare":
		_phase = "wait"
		_coordinator.show_hud_toast("حمله اعلام شد! حالا ارتش کمکی و توپخانه رو آماده کن.")
		_coordinator.advance_lesson_step()


func _on_attacker_committed(_count: int) -> void:
	if is_instance_valid(_coordinator) and _phase == "atk_commit":
		_phase = "wait"
		_coordinator.show_hud_toast("🎲 تاس موج اول ریخته شد: ۱ کارت قاره‌ات به دسته برگشت و ۱ کارت قاره از حریف غنیمت گرفتی!")
		_advance_after_delay(1.6)


func _on_battle_resolved(conquered: bool) -> void:
	if is_instance_valid(_coordinator) and _phase == "atk_reroll":
		_phase = "wait"
		_coordinator.show_hud_toast("🏆 قاره حریف پاکسازی شد و کارت قاره‌اش رو غنیمت گرفتی!" if conquered else "⏹️ حمله را با احتیاط متوقف کردی!")
		_advance_after_delay(1.5)


func _on_defender_committed(_count: int, canceled: bool) -> void:
	if not is_instance_valid(_coordinator) or _phase != "def_commit":
		return
	_phase = "wait"
	if canceled:
		# Player used Cancel immediately in DefenderArmy -> skip mid-battle cancel step cleanly
		_coordinator.show_hud_toast("🛡️ حمله دشمن را همان ابتدا با «لغو تهاجم» خنثی کردی!")
		var rsk := _board as TutorialRisk3D
		if is_instance_valid(rsk):
			rsk.tutorial_input_enabled = false
		_coordinator.hide_overlay_temporarily()
		_coordinator.get_tree().create_timer(1.1).timeout.connect(func():
			if is_instance_valid(_coordinator):
				_coordinator.advance_lesson_step()
				_coordinator.advance_lesson_step()
		)
	else:
		_coordinator.show_hud_toast("🛡️ با تساوی و دفاع قدرتمند موج اول را دفع کردی! ۲ کارت قاره مهاجم به دسته برگشت.")
		_advance_after_delay(1.6)


func _on_defense_stopped() -> void:
	if is_instance_valid(_coordinator) and _phase == "def_react":
		_phase = "wait"
		_coordinator.show_hud_toast("🛡️ عالی! حمله دشمن وسط نبرد بدون تلفات لغو شد!")
		_advance_after_delay(1.1)


func _on_turn_passed() -> void:
	if is_instance_valid(_coordinator) and _phase == "pass":
		_phase = "wait"
		_coordinator.show_hud_toast("⏭️ نوبت پایان یافت (+۱ کارت استراتژی جایزه)!")
		_advance_after_delay(0.9)


func _get_hand_ctrl() -> Control:
	var rsk := _board as TutorialRisk3D
	if is_instance_valid(rsk):
		return rsk.get_hand_strip_control()
	return null


func _get_action_row_ctrl() -> Control:
	var rsk := _board as TutorialRisk3D
	if is_instance_valid(rsk):
		return rsk.get_action_row_control()
	return null


func _get_dock_ctrl() -> Control:
	var rsk := _board as TutorialRisk3D
	if is_instance_valid(rsk):
		return rsk.get_hud_dock_control()
	return null


func _get_board_rect() -> Rect2:
	var rsk := _board as TutorialRisk3D
	if is_instance_valid(rsk):
		return rsk.get_board_screen_rect()
	return Rect2()


func _get_board_and_dock_rect() -> Variant:
	var rsk := _board as TutorialRisk3D
	if not is_instance_valid(rsk):
		return null
	var dock: Control = rsk.get_hud_dock_control()
	var board_r: Rect2 = rsk.get_board_screen_rect()
	if is_instance_valid(dock):
		var dock_r: Rect2 = dock.get_global_rect()
		if board_r.size.x > 0.0 and dock_r.size.x > 0.0:
			return board_r.merge(dock_r)
		return dock
	return board_r
