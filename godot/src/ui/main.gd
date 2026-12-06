extends Node
## 조립 루트.
##
## 화면 부품을 만들어 붙이고, 포트 구현을 주입하고, 뒤로가기 우선순위를 가진다.
## 게임 규칙은 src/core/ 가, SDK 호출은 src/platform/ 이 가진다. 여기에 쌓지 않는다.

const HAS_PLAYED_KEY := "has_played"
const ANALYTICS_CONSENT_KEY := "analytics_consent"

## 안전영역을 다시 읽는 주기(초).
##
## 앱인토스 래퍼는 SDK 구독과 CSS env() 로 값을 늦게 갱신한다. 그런데 그때 창 크기는
## 그대로라 `size_changed` 가 오지 않는다. 한 번만 읽으면 0 인 채로 굳어서 게임이
## 상태 표시줄과 제스처 바 밑까지 그려진다.
const SAFE_AREA_POLL_SECONDS := 1.0

var _library := MpSymbolLibrary.new()
var _analytics: MpAnalyticsPort
var _ads: MpInterstitialAdPort
var _leaderboard: MpLeaderboardPort
var _share: MpSharePort
var _safe_area_root: MarginContainer
## 마지막으로 적용한 안전영역. 초당 한 번 도는 확인이 값이 그대로일 때 theme
## override 를 헛돌리지 않게 한다. 처음에는 실제 값이 될 수 없는 음수를 넣어
## 첫 적용이 반드시 돌게 한다.
var _applied_insets := Vector4(-1.0, -1.0, -1.0, -1.0)
var _game_screen: MpGameScreen
var _title: MpTitleScreen
var _result_popup: MpResultPopup
var _tutorial: MpTutorialOverlay
var _quit_confirm: MpQuitConfirm
var _settings: MpSettingsPopup


func _ready() -> void:
	# 어댑터를 가장 먼저 세운다. 세이브를 읽거나 화면을 만들면서 나가는 이벤트가
	# 보낼 곳이 없어 조용히 사라지는 일을 막는다.
	_install_adapters()
	_analytics.set_collection_enabled(_analytics_enabled())

	var loaded := _library.load_all()
	if loaded < MpRules.SYMBOL_POOL_SIZE:
		push_warning("심볼 텍스처가 %d장만 올라왔다. 기대 %d장." % [loaded, MpRules.SYMBOL_POOL_SIZE])

	_build_background()
	_build_game_layer()
	_build_overlays()

	var window := get_window()
	if window != null:
		window.size_changed.connect(_apply_safe_area)
	_apply_safe_area()

	# 창 크기가 그대로여도 안전영역은 뒤늦게 올라온다. 값이 바뀔 때만 실제로 적용되므로
	# 평소에는 읽기만 하고 끝난다.
	var safe_area_timer := Timer.new()
	safe_area_timer.wait_time = SAFE_AREA_POLL_SECONDS
	safe_area_timer.timeout.connect(_apply_safe_area)
	add_child(safe_area_timer)
	safe_area_timer.start()

	if OS.is_debug_build():
		print("[ui] ", MpSafeArea.describe(window))

	var has_played := bool(Save.get_value(HAS_PLAYED_KEY, false))
	var best := float(Save.get_value(MpBestRecord.BEST_KEY, MpBestRecord.NO_RECORD))
	_analytics.log_event(MpAnalyticsEvents.GAME_OPEN, {
		"has_played": has_played,
		"has_best": MpBestRecord.has_record(best),
	})

	# 타이틀에서 시작을 눌러야 판이 돈다. 원본은 곧장 시작했지만, 겨룰 기록을 한 번
	# 보고 들어가는 편이 기록 게임답다. 설명은 원본대로 최초 1회만 그 뒤에 끼어든다.
	_title.show_title(best, int(Save.get_value(MpBestRecord.CLEAR_COUNT_KEY, 0)))

	# 앱인토스에서는 하드웨어 백이 래퍼를 거쳐 들어온다.
	Platform.set_ait_back_handler(go_back)
	# 첫 화면이 섰으니 래퍼의 로딩 덮개를 걷는다.
	Platform.notify_ait_ready()


## 표면이 지원하지 않는 기능은 포트 기본 구현(no-op)이 그대로 맡는다.
## 화면 쪽은 is_available() 만 보고 버튼을 그릴지 정한다.
func _install_adapters() -> void:
	if _analytics != null:
		return
	_analytics = MpIosFirebaseAnalytics.new() if Platform.surface() == Platform.Surface.IOS else MpGa4Analytics.new(self)
	if Platform.is_ait():
		_ads = MpAitInterstitialAds.new()
		_leaderboard = MpAitLeaderboard.new()
		_share = MpAitShare.new()
		return
	if Platform.surface() == Platform.Surface.ANDROID:
		_leaderboard = MpGooglePlayLeaderboard.new()
	elif Platform.surface() == Platform.Surface.IOS:
		_leaderboard = MpGameCenterLeaderboard.new()
	else:
		_leaderboard = MpLeaderboardPort.new()
	_share = MpSharePort.new()
	# Google Play 와 App Store 빌드는 원본과 같이 AdMob 을 쓴다. 어댑터를 만드는 순간
	# UMP 동의부터 시작하므로, SDK 가 없는 데스크톱·헤드리스에서는 꽂지 않는다.
	_ads = MpAdMobInterstitialAds.new() if Platform.is_mobile() else MpInterstitialAdPort.new()


func use_ports(analytics: MpAnalyticsPort, ads: MpInterstitialAdPort, leaderboard: MpLeaderboardPort, share: MpSharePort) -> void:
	assert(not is_inside_tree())
	_analytics = analytics
	_ads = ads
	_leaderboard = leaderboard
	_share = share


func _build_background() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)

	var background := TextureRect.new()
	background.texture = MpUiKit.background_texture()
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(background)


func _build_game_layer() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	# HUD 는 위 노치에, 내 카드는 아래 제스처 바에 걸린다. 게임 화면만 여백 안으로 넣는다.
	_safe_area_root = MarginContainer.new()
	_safe_area_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe_area_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_safe_area_root)

	_game_screen = MpGameScreen.new(_library)
	_game_screen.finished.connect(_on_game_finished)
	_safe_area_root.add_child(_game_screen)


func _build_overlays() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)

	# 타이틀을 가장 먼저 붙여 설정·종료 확인 같은 팝업이 그 위에 뜨게 한다.
	_title = MpTitleScreen.new()
	_title.start_pressed.connect(_on_title_start)
	_title.settings_pressed.connect(_on_open_settings)
	layer.add_child(_title)

	_result_popup = MpResultPopup.new()
	_result_popup.retry_pressed.connect(_on_retry)
	_result_popup.settings_pressed.connect(_on_open_settings)
	_result_popup.share_pressed.connect(_on_share)
	_result_popup.leaderboard_pressed.connect(_on_open_leaderboard)
	_result_popup.exit_pressed.connect(_on_request_quit)
	layer.add_child(_result_popup)

	# 안내는 실제 카드와 같은 자리에 예시 카드를 깔아야 해서 무대 rect 를 따라간다.
	_tutorial = MpTutorialOverlay.new(_library)
	_tutorial.closed.connect(_on_tutorial_closed)
	layer.add_child(_tutorial)
	_game_screen.stage_rect_changed.connect(_tutorial.set_stage_rect)
	_tutorial.set_stage_rect(_game_screen.stage_rect())

	_settings = MpSettingsPopup.new()
	_settings.privacy_pressed.connect(_on_privacy_pressed)
	_settings.analytics_pressed.connect(_on_analytics_pressed)
	var analytics_available := _analytics.supports_collection_control()
	_settings.configure_analytics(analytics_available, _analytics_enabled())
	_settings.show_privacy_policy_link(Platform.surface() == Platform.Surface.IOS or analytics_available)
	_ads.privacy_options_changed.connect(_refresh_privacy_options)
	_ads.privacy_options_finished.connect(_settings.finish_privacy_options)
	layer.add_child(_settings)

	_quit_confirm = MpQuitConfirm.new()
	_quit_confirm.confirmed.connect(_on_quit_confirmed)
	layer.add_child(_quit_confirm)


func _apply_safe_area() -> void:
	if _safe_area_root == null:
		return
	var insets := MpSafeArea.insets(get_window())
	if insets.is_equal_approx(_applied_insets):
		return
	_applied_insets = insets
	_safe_area_root.add_theme_constant_override("margin_left", int(insets.x))
	_safe_area_root.add_theme_constant_override("margin_top", int(insets.y))
	_safe_area_root.add_theme_constant_override("margin_right", int(insets.z))
	_safe_area_root.add_theme_constant_override("margin_bottom", int(insets.w))


## 원본 Update() 의 뒤로가기 우선순위를 그대로 옮겼다. 설정은 나중에 생긴 화면이라
## 가장 위에 둔다. project.godot 의 quit_on_go_back 을 꺼 둬야 여기로 들어온다.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and has_node("StudioLayer/StudioSplash"):
		return
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	go_back()


## 앱인토스 래퍼도 안드로이드 하드웨어 백을 받아 이 함수를 부른다.
func go_back() -> void:
	if _settings != null and _settings.visible:
		_settings.dismiss()
		return
	if _quit_confirm != null and _quit_confirm.visible:
		_quit_confirm.dismiss()
		return
	if _tutorial != null and _tutorial.visible:
		_tutorial.visible = false
		_on_tutorial_closed()
		return
	# 타이틀에서 뒤로가기는 앱을 끄는 것과 같다. 최상위와 같은 처리로 흘려보낸다.
	_quit_confirm.show_confirm()


## 타이틀에서 시작을 눌렀을 때. 최초 실행이면 설명을 한 번 거친다.
func _on_title_start() -> void:
	_title.hide_title()
	if bool(Save.get_value(HAS_PLAYED_KEY, false)):
		_start_game(false)
		return
	_analytics.log_event(MpAnalyticsEvents.TUTORIAL_BEGIN, {})
	_tutorial.show_overlay()


func _on_tutorial_closed() -> void:
	Save.set_value(HAS_PLAYED_KEY, true)
	_analytics.log_event(MpAnalyticsEvents.TUTORIAL_COMPLETE, {})
	_start_game(false)


func _start_game(is_retry: bool) -> void:
	_analytics.log_event(MpAnalyticsEvents.LEVEL_START, {
		"deck_size": MpRules.TOTAL_CARDS,
		"is_retry": is_retry,
	})
	# 겨룰 기록을 먼저 넣어야 첫 프레임부터 HUD 에 보인다.
	_game_screen.set_best_record(
		float(Save.get_value(MpBestRecord.BEST_KEY, MpBestRecord.NO_RECORD)),
		MpBestRecord.splits_from(Save.snapshot()))
	_game_screen.start_new_game()


func _on_game_finished(seconds: float) -> void:
	var best := float(Save.get_value(MpBestRecord.BEST_KEY, MpBestRecord.NO_RECORD))
	var is_new_best := MpBestRecord.is_new_best(seconds, best)

	_analytics.log_event(MpAnalyticsEvents.LEVEL_END, {
		"success": true,
		"seconds": int(seconds),
		"wrong_count": _game_screen.wrong_count(),
	})

	var splits := _game_screen.splits()
	var merged := MpBestRecord.merge(Save.snapshot(), seconds, splits)
	var record_saved := Save.set_values({
		MpBestRecord.BEST_KEY: merged[MpBestRecord.BEST_KEY],
		MpBestRecord.BEST_SPLITS_KEY: merged[MpBestRecord.BEST_SPLITS_KEY],
		MpBestRecord.CLEAR_COUNT_KEY: merged[MpBestRecord.CLEAR_COUNT_KEY],
	})

	if is_new_best and record_saved:
		_analytics.log_event(MpAnalyticsEvents.NEW_BEST_RECORD, {
			"seconds": int(seconds),
			"previous_seconds": int(best),
		})

	_submit_score(seconds)
	_ads.prepare()
	# 네이티브 인증은 비동기다. 결과를 연 순간의 사용 가능 여부를 고정해 두어, 인증이
	# 나중에 끝나도 이미 떠 있는 팝업에 새 행동을 끼워 넣지 않는다. 다음 판 결과에서는
	# 최신 인증 상태를 다시 읽는다.
	_result_popup.show_result(
		seconds, best, is_new_best,
		_leaderboard.is_available(), _share.is_available(), splits, record_saved)


## 기록은 끝날 때마다 올린다. 게임센터가 더 좋은 기록만 남긴다.
func _submit_score(seconds: float) -> void:
	if not _leaderboard.is_available():
		return
	var score := MpBestRecord.to_leaderboard_score(seconds)
	var result := _leaderboard.submit_score(score)
	var market := Platform.market_id()
	if result == MpLeaderboardPort.Result.SUCCESS and not market.is_empty():
		_analytics.log_event(MpAnalyticsEvents.POST_SCORE, {"score": score, "market": market})


## tests/capture_screens.gd 가 결과 화면을 같은 비율에서 찍기 위해 쓴다.
## 실제 판을 끝까지 돌리지 않고 팝업만 띄운다.
func show_result_for_capture(seconds: float, best_seconds: float, is_new_best: bool) -> void:
	# 구간 막대까지 보이게 표본 구간을 넣는다. 실제 판에서는 코어가 잰 값이 온다.
	var sample: Array[float] = [2.4, 4.8, 1.9, 3.1, 2.2, 5.6, 2.0, 3.4, 2.7]
	_result_popup.show_result(seconds, best_seconds, is_new_best, false, false, sample)


## tests/capture_screens.gd 가 게임 화면을 찍으려면 타이틀을 먼저 지나야 한다.
func start_game_for_capture() -> void:
	_title.hide_title()
	_start_game(false)


func show_overlay_for_capture(name: String) -> void:
	# 오버레이를 하나씩 깨끗한 상태에서 찍기 위해 결과 화면을 먼저 내린다.
	_result_popup.hide_result()
	match name:
		"tutorial":
			_tutorial.show_overlay()
		"settings":
			_settings.show_settings()
		"quit":
			_quit_confirm.show_confirm()


## 원본은 RETRY 를 눌렀을 때만 전면광고를 띄웠다. 빈도 캡은 두지 않는다.
func _on_retry() -> void:
	_result_popup.hide_result()
	var provider := Platform.ad_provider_id()
	var requested := _ads.show() if _ads.is_available() else false
	if not provider.is_empty():
		_analytics.log_event(MpAnalyticsEvents.INTERSTITIAL_AD_IMPRESSION, {
			"ad_platform": provider,
			"result": "REQUESTED" if requested else "SKIPPED",
		})
	_start_game(true)


func _on_share() -> void:
	var seconds := _game_screen.last_seconds()
	var message := tr("SHARE_MESSAGE").format([MpRules.format_seconds(seconds)])
	var result := _share.share_record(message)
	_analytics.log_event(MpAnalyticsEvents.SHARE, {
		"method": "text",
		"result": MpSharePort.Result.keys()[result],
	})


func _on_open_leaderboard() -> void:
	var result := _leaderboard.open_board()
	_analytics.log_event(MpAnalyticsEvents.LEADERBOARD_OPEN, {
		"result": MpLeaderboardPort.Result.keys()[result],
	})


func _on_open_settings() -> void:
	_refresh_privacy_options()
	_settings.show_settings()


func _refresh_privacy_options() -> void:
	if _settings != null:
		_settings.configure_privacy_options(
			_ads.is_privacy_options_required(), _ads.is_privacy_options_busy(),
			_ads.is_privacy_options_opening())


func _on_privacy_pressed() -> void:
	if not _ads.show_privacy_options():
		_refresh_privacy_options()
		_settings.finish_privacy_options(false)


func _analytics_enabled() -> bool:
	var consent: Variant = Save.get_value(ANALYTICS_CONSENT_KEY, false)
	return consent is bool and consent


func _on_analytics_pressed() -> void:
	var enabled := not _analytics_enabled()
	if Save.set_value(ANALYTICS_CONSENT_KEY, enabled):
		_analytics.set_collection_enabled(enabled)
		_settings.configure_analytics(true, enabled)


func _on_request_quit() -> void:
	_quit_confirm.show_confirm()


func _on_quit_confirmed() -> void:
	get_tree().quit()
