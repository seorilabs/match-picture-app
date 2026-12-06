extends Node
## 실제 시작 장면을 iPad 논리 화면에서 구동하고, 좌표 입력으로 한 판과 복원을 확인한다.

const APP := preload("res://studio_startup.tscn")
const REPORT_PATH := "res://../build/e2e/journey.json"
const TEST_SEED := 1701

class AnalyticsSpy extends MpAnalyticsPort:
	var names: Array[String] = []
	var collection_enabled := false

	func log_event(event_name: String, _params: Dictionary) -> void:
		if collection_enabled:
			names.append(event_name)

	func supports_collection_control() -> bool:
		return true

	func set_collection_enabled(enabled: bool) -> void:
		collection_enabled = enabled


class AdSpy extends MpInterstitialAdPort:
	var prepares := 0
	var shows := 0

	func prepare() -> void:
		prepares += 1

	func is_available() -> bool:
		return true

	func show() -> bool:
		shows += 1
		return false

	func is_privacy_options_required() -> bool:
		return true


class LeaderboardSpy extends MpLeaderboardPort:
	var scores := 0
	var opens := 0

	func is_available() -> bool:
		return true

	func submit_score(_score: int) -> Result:
		scores += 1
		return Result.SUCCESS

	func open_board() -> Result:
		opens += 1
		return Result.ERROR


class ShareSpy extends MpSharePort:
	var message := ""

	func is_available() -> bool:
		return true

	func share_record(content: String) -> Result:
		message = content
		return Result.SUCCESS


var _failures: Array[String] = []
var _coverage: Dictionary = {}
var _steps: Dictionary = {}
var _viewport: SubViewport
var _app: Node
var _analytics := AnalyticsSpy.new()
var _ads := AdSpy.new()
var _leaderboard := LeaderboardSpy.new()
var _share := ShareSpy.new()
var _save_path: String


func _ready() -> void:
	_save_path = OS.get_temp_dir().path_join("mp-e2e-%d.save" % OS.get_process_id())
	_check("record-persistence", not FileAccess.file_exists(_save_path), "격리 저장 경로가 비어 있다")
	if not _failures.is_empty():
		_finish()
		return
	Save.use_storage(MpFileStorage.new(_save_path))
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1080, 1440)
	_viewport.disable_3d = true
	if OS.get_cmdline_user_args().has("--capture"):
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	await _launch()
	_check("analytics", not _analytics.collection_enabled and _analytics.names.is_empty(), "기본값은 사용 통계를 끄고 실행 이벤트를 보내지 않는다")
	_check("analytics", Save.set_value("analytics_enabled", true), "TestFlight의 과거 설정을 재현한다")
	_app.queue_free()
	await get_tree().process_frame
	Save.use_storage(MpFileStorage.new(_save_path))
	await _launch()
	_check("analytics", not _analytics.collection_enabled and _analytics.names.is_empty(), "과거 설정을 동의로 간주하지 않는다")
	var title := _app.get("_title") as Control
	var settings := _app.get("_settings") as Control
	await _tap_button(title, "SETTINGS_TITLE")
	_check("analytics", _find_button(settings, "SETTINGS_ANALYTICS_ENABLE") != null, "설정에서 사용 통계를 직접 켤 수 있다")
	var policy := settings.get("_policy_link") as LinkButton
	_check("language-and-sound-settings", policy != null and policy.visible and policy.uri.ends_with("/apps/match-picture/privacy/"), "설정에서 앱 개인정보 처리방침을 열 수 있다")
	await _tap_button(settings, "SETTINGS_ANALYTICS_ENABLE")
	_check("analytics", _analytics.collection_enabled and Save.get_value("analytics_consent", false) == true
		and _analytics.names.is_empty(), "동의 시점을 저장하고 이전 이벤트는 보내지 않는다")
	await _tap_button(settings, "SETTINGS_CLOSE")
	await _play_first_game()
	await _relaunch()
	await _settings_and_exit()
	for suffix in ["", MpFileStorage.TMP_SUFFIX, MpFileStorage.BAK_SUFFIX]:
		if FileAccess.file_exists(_save_path + suffix):
			DirAccess.remove_absolute(_save_path + suffix)
	_viewport.queue_free()
	await get_tree().process_frame
	_finish()


func _launch() -> void:
	_app = APP.instantiate()
	_app.use_ports(_analytics, _ads, _leaderboard, _share)
	_viewport.add_child(_app)
	var deadline := Time.get_ticks_msec() + 4000
	while _app.has_node("StudioLayer/StudioSplash") and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	await get_tree().process_frame
	var title := _app.get("_title") as Control
	_check("title", title.visible and not _app.has_node("StudioLayer/StudioSplash"), "시작 화면과 타이틀 전환")
	var stage := _app.get("_safe_area_root") as Control
	var screen := _app.get("_game_screen") as MpGameScreen
	screen._rng.seed = TEST_SEED
	_check("safe-area-and-awake", stage.get_global_rect().has_area()
		and _viewport.get_visible_rect().encloses(stage.get_global_rect()), "카드 영역이 논리 화면 안에 있다")
	_check("safe-area-and-awake", Platform.market_for(Platform.Surface.IOS) == "app_store"
		and Platform.ad_provider_for("app_store") == "admob", "iOS 표면을 올바르게 분류한다")


func _play_first_game() -> void:
	var title := _app.get("_title") as Control
	var tutorial := _app.get("_tutorial") as MpTutorialOverlay
	await _tap_button(title, "TITLE_START")
	_check("first-run-tutorial", tutorial.visible, "최초 실행은 설명부터 시작한다")
	await _tap(tutorial)
	_check("first-run-tutorial", tutorial.get("_step") == MpTutorialOverlay.Step.MATCH, "한 번 탭하면 한 단계만 이동한다")
	await _tap(tutorial)
	_check("first-run-tutorial", tutorial.get("_step") == MpTutorialOverlay.Step.TAP, "마지막 설명 단계가 열린다")
	await _tap_button(tutorial, "TITLE_START")
	_check("first-run-tutorial", not tutorial.visible and bool(Save.get_value("has_played")), "안내 완료를 저장한다")
	var screen := _app.get("_game_screen") as MpGameScreen
	var game: MpGameState = screen.get("_game")
	var card := screen.get("_mine_card") as MpCardView
	_check("matching-game", game != null and card != null, "플레이에 진입한다")
	if game == null or card == null:
		return

	var round := game.current_round()
	var wrong := ""
	for candidate in round.mine:
		if candidate != round.hint:
			wrong = candidate
			break
	await _tap(card.find_symbol(wrong))
	_check("wrong-answer-and-hint", game.state() == MpGameState.State.PENALTY, "오답 뒤 입력이 잠긴다")
	await _tap(card.find_symbol(round.hint))
	_check("wrong-answer-and-hint", game.correct_count() == 0, "잠금 중 맞는 그림을 눌러도 진행하지 않는다")
	await get_tree().create_timer(MpRules.WRONG_PENALTY_SECONDS + 0.2).timeout
	_check("wrong-answer-and-hint", game.accepts_input() and game.current_round() == round, "잠금이 풀리면 같은 카드에서 다시 할 수 있다")
	await get_tree().create_timer(MpRules.HINT_DELAY_SECONDS + 0.2).timeout
	_check("wrong-answer-and-hint", game.hint_active(), "정답 힌트가 켜진다")

	for index in range(MpRules.TOTAL_CARDS):
		var current := game.current_round()
		if current == null:
			break
		await _tap(card.find_symbol(current.hint))
		await get_tree().create_timer(MpRules.CORRECT_PULSE_SECONDS + MpGameScreen.SLIDE_IN_SECONDS + 0.07).timeout
		if game.correct_count() != index + 1:
			_failures.append("%d번째 정답 좌표 입력이 반영되지 않았다" % (index + 1))
			break

	var result := _app.get("_result_popup") as Control
	_check("matching-game", result.visible and game.correct_count() == MpRules.TOTAL_CARDS, "그림 10개가 결과 화면으로 이어진다")
	_check("timing-and-splits", game.elapsed_seconds() > 0.0 and game.splits().size() == MpRules.TOTAL_CARDS - 1, "경과 시간과 구간 기록")
	_check("record-persistence", int(Save.get_value(MpBestRecord.CLEAR_COUNT_KEY, 0)) == 1
		and MpBestRecord.has_record(float(Save.get_value(MpBestRecord.BEST_KEY, 0.0))), "한 판 기록을 파일에 저장한다")
	_check("analytics", _analytics.names.slice(0, 4) == [
		MpAnalyticsEvents.TUTORIAL_BEGIN,
		MpAnalyticsEvents.TUTORIAL_COMPLETE, MpAnalyticsEvents.LEVEL_START,
		MpAnalyticsEvents.LEVEL_END,
	], "동의 이후 안내·첫 판 시작·완료 이벤트가 순서대로 온다")

	await _tap_button(result, "RESULT_LEADERBOARD")
	_check("native-leaderboards", _leaderboard.scores == 1 and _leaderboard.opens == 1 and result.visible, "순위표 열기 실패 뒤 결과가 보인다")
	await _tap_button(result, "RESULT_SHARE")
	_check("ait-share", not _share.message.is_empty(), "기록 공유 포트에 문구가 전달된다")
	await _tap_button(result, "RESULT_RETRY")
	_check("interstitial-and-privacy", _ads.prepares == 1 and _ads.shows == 1 and not result.visible, "광고 표시 실패 뒤에도 새 판이 열린다")
	_check("analytics", _analytics.names.count(MpAnalyticsEvents.LEVEL_START) == 2
		and _analytics.names.count(MpAnalyticsEvents.LEVEL_END) == 1, "재시도 시작이 첫 완료와 중복되지 않는다")


func _relaunch() -> void:
	var saved := float(Save.get_value(MpBestRecord.BEST_KEY, 0.0))
	_app.queue_free()
	await get_tree().process_frame
	Save.use_storage(MpFileStorage.new(_save_path))
	await _launch()
	var title := _app.get("_title") as Control
	var best := title.get("_best_label") as Label
	_check("record-persistence", saved > 0.0 and is_equal_approx(float(Save.get_value(MpBestRecord.BEST_KEY, 0.0)), saved)
		and not best.text.is_empty(), "다시 실행하면 파일과 타이틀에 최고 기록이 복원된다")


func _settings_and_exit() -> void:
	var title := _app.get("_title") as Control
	var settings := _app.get("_settings") as Control
	var quit_confirm := _app.get("_quit_confirm") as Control
	await _tap_button(title, "SETTINGS_TITLE")
	var privacy := settings.get("_privacy_button") as Button
	_check("interstitial-and-privacy", privacy.visible and not privacy.disabled, "광고 개인정보 선택이 있을 때 설정에 표시한다")
	if OS.get_cmdline_user_args().has("--capture") and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var capture := ProjectSettings.globalize_path(REPORT_PATH).get_base_dir().path_join("settings.png")
		_check("language-and-sound-settings", _viewport.get_texture().get_image().save_png(capture) == OK, "설정 실행 화면 저장")
	await _tap_button(settings, "SETTINGS_AD_PRIVACY")
	_check("interstitial-and-privacy", settings.get("_privacy_error").visible, "개인정보 창 실패 상태를 표시한다")
	await _tap_button(settings, "LANG_EN")
	_check("language-and-sound-settings", Locale.selected_language() == "en", "언어 설정을 변경한다")
	var sound := settings.get("_sound_button") as Button
	var before := Audio.is_muted()
	await _tap(sound)
	_check("language-and-sound-settings", Audio.is_muted() != before, "소리 설정을 변경한다")
	_check("analytics", _analytics.names.count(MpAnalyticsEvents.GAME_OPEN) == 1, "동의한 상태로 다시 열면 실행 이벤트를 보낸다")
	await _tap_button(settings, "SETTINGS_ANALYTICS_DISABLE")
	_check("analytics", Save.get_value("analytics_consent", true) == false, "철회를 저장한다")
	var event_count := _analytics.names.size()
	await _tap_button(settings, "SETTINGS_CLOSE")
	await _tap_button(title, "TITLE_START")
	var tutorial := _app.get("_tutorial") as Control
	_check("first-run-tutorial", not tutorial.visible, "재실행 사용자는 안내 없이 판에 들어간다")
	_app.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await get_tree().process_frame
	_check("back-and-exit", quit_confirm.visible, "플랫폼 뒤로가기 알림에서 종료 확인을 표시한다")
	await _tap_button(quit_confirm, "QUIT_NO")
	_check("back-and-exit", not quit_confirm.visible, "종료를 취소하면 판으로 돌아간다")
	await _relaunch()
	_check("analytics", _analytics.names.size() == event_count and not _analytics.collection_enabled,
		"동의를 끈 상태에서 새 판과 재실행 이벤트를 보내지 않는다")


func _tap_button(branch: Node, label: String) -> void:
	var button := _find_button(branch, label)
	if button == null:
		_failures.append("표시된 버튼이 없다: " + label)
		return
	await _tap(button)


func _find_button(branch: Node, label: String) -> Button:
	if branch is Button and branch.is_visible_in_tree() and branch.text == label:
		return branch
	for child in branch.get_children():
		var found := _find_button(child, label)
		if found != null:
			return found
	return null


func _tap(control: Control) -> void:
	if control == null:
		_failures.append("입력 좌표를 읽을 컨트롤이 없다")
		return
	var center := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = center
		event.global_position = center
		_viewport.push_input(event, true)
		await get_tree().process_frame


func _check(feature: String, condition: bool, label: String) -> void:
	_coverage[feature] = _coverage.get(feature, true) and condition
	if not _steps.has(feature):
		_steps[feature] = []
	_steps[feature].append({"name": label, "ok": condition})
	if not condition:
		_failures.append(label)


func _finish() -> void:
	var directory := ProjectSettings.globalize_path(REPORT_PATH).get_base_dir()
	DirAccess.make_dir_recursive_absolute(directory)
	var file := FileAccess.open(directory.path_join("journey.json"), FileAccess.WRITE)
	if file == null:
		_failures.append("journey.json을 열 수 없다")
	else:
		var scenarios := []
		for feature: String in _coverage:
			scenarios.append({"id": feature, "featureIds": [feature],
				"status": "passed" if _coverage[feature] else "failed", "steps": _steps[feature]})
		file.store_string(JSON.stringify({"schemaVersion": 1, "mode": "headless",
			"godotVersion": Engine.get_version_info().string, "sourceSha": OS.get_environment("GITHUB_SHA"),
			"viewport": [1080, 1440], "seed": TEST_SEED, "scenarios": scenarios, "failures": _failures}, "\t") + "\n")
		file.close()
	for failure in _failures:
		printerr("[play] 실패: " + failure)
	print("[play] 기능 %d개, 실패 %d건" % [_coverage.size(), _failures.size()])
	get_tree().quit(0 if _failures.is_empty() else 1)
