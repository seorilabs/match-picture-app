class_name MpSettingsPopup
extends Control
## 언어와 소리.
##
## 원본에는 없던 화면이다. 한국어와 영어를 넣었으니 기기 설정과 다르게 고를 수단이
## 있어야 하고, 소리는 조용한 곳에서 끌 수 있어야 한다. 네이티브 개인정보 선택도 여기서 연다.

signal closed()
signal privacy_pressed()
signal analytics_pressed()

const PRIVACY_POLICY_URL := "https://www.seorilabs.com%s/apps/match-picture/privacy/"
const LANGUAGE_KEYS := {"auto": "LANG_AUTO", "ko": "LANG_KO", "en": "LANG_EN"}

var _language_buttons: Dictionary = {}
var _sound_button: Button
var _analytics_button: Button
var _analytics_purpose: Label
var _policy_link: LinkButton
var _privacy_button: Button
var _privacy_error: Label


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MpUiKit.panel_style())
	panel.custom_minimum_size = Vector2(440.0, 0.0)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)

	var title := MpUiKit.make_word_label("SETTINGS_TITLE", MpUiKit.FONT_BUTTON)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	column.add_child(MpUiKit.make_word_label("SETTINGS_LANGUAGE", MpUiKit.FONT_BODY))
	for language in Locale.OPTIONS:
		var button := MpUiKit.make_button(LANGUAGE_KEYS[language], MpUiKit.PANEL_BORDER)
		button.add_theme_color_override("font_color", MpUiKit.TEXT_LIGHT)
		button.pressed.connect(_on_language_pressed.bind(language))
		column.add_child(button)
		_language_buttons[language] = button

	column.add_child(MpUiKit.make_word_label("SETTINGS_SOUND", MpUiKit.FONT_BODY))
	_sound_button = MpUiKit.make_button("", MpUiKit.PANEL_BORDER)
	_sound_button.add_theme_color_override("font_color", MpUiKit.TEXT_LIGHT)
	_sound_button.pressed.connect(_on_sound_pressed)
	column.add_child(_sound_button)

	_analytics_purpose = MpUiKit.make_word_label("SETTINGS_ANALYTICS_PURPOSE", MpUiKit.FONT_HUD_SUB)
	_analytics_purpose.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_analytics_purpose.visible = false
	column.add_child(_analytics_purpose)
	_analytics_button = MpUiKit.make_button("SETTINGS_ANALYTICS_ENABLE", MpUiKit.PANEL_BORDER)
	_analytics_button.add_theme_color_override("font_color", MpUiKit.TEXT_LIGHT)
	_analytics_button.visible = false
	_analytics_button.pressed.connect(func() -> void: analytics_pressed.emit())
	column.add_child(_analytics_button)

	_privacy_button = MpUiKit.make_button("SETTINGS_AD_PRIVACY", MpUiKit.PANEL_BORDER)
	_privacy_button.add_theme_color_override("font_color", MpUiKit.TEXT_LIGHT)
	_privacy_button.visible = false
	_privacy_button.pressed.connect(func() -> void: privacy_pressed.emit())
	column.add_child(_privacy_button)
	_privacy_error = MpUiKit.make_word_label("SETTINGS_AD_PRIVACY_FAILED", MpUiKit.FONT_BODY, MpUiKit.WRONG)
	_privacy_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_privacy_error.visible = false
	column.add_child(_privacy_error)

	_policy_link = LinkButton.new()
	_policy_link.text = "SETTINGS_PRIVACY_POLICY"
	_policy_link.custom_minimum_size.y = 48.0
	_policy_link.add_theme_font_size_override("font_size", MpUiKit.FONT_HUD_SUB)
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		_policy_link.add_theme_color_override(key, MpUiKit.TEXT_DARK)
	_policy_link.visible = false
	column.add_child(_policy_link)

	var close := MpUiKit.make_button("SETTINGS_CLOSE")
	close.pressed.connect(_on_close)
	column.add_child(close)


func show_settings() -> void:
	_privacy_error.visible = false
	_refresh()
	visible = true


func dismiss() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## 고른 항목을 눌러 둔 것처럼 보이게 한다. 라디오 버튼 부품을 따로 쓰지 않는다.
func _refresh() -> void:
	var selected := Locale.selected_language()
	for language in _language_buttons:
		var button: Button = _language_buttons[language]
		var active: bool = language == selected
		button.add_theme_stylebox_override(
			"normal", MpUiKit.button_style(MpUiKit.BUTTON if active else MpUiKit.PANEL_BORDER)
		)
		button.add_theme_color_override(
			"font_color", MpUiKit.BUTTON_TEXT if active else MpUiKit.TEXT_LIGHT
		)
	_sound_button.text = "SETTINGS_SOUND_OFF" if Audio.is_muted() else "SETTINGS_SOUND_ON"
	_policy_link.uri = PRIVACY_POLICY_URL % ("" if Locale.current_locale() == "ko" else "/en")


func _on_language_pressed(language: String) -> void:
	Locale.set_language(language)
	_refresh()


func _on_sound_pressed() -> void:
	Audio.set_muted(not Audio.is_muted())
	_refresh()


func _on_close() -> void:
	dismiss()


func configure_analytics(available: bool, enabled: bool) -> void:
	_analytics_purpose.visible = available
	_analytics_button.visible = available
	_analytics_button.text = "SETTINGS_ANALYTICS_DISABLE" if enabled else "SETTINGS_ANALYTICS_ENABLE"


func show_privacy_policy_link(available: bool) -> void:
	_policy_link.visible = available


func configure_privacy_options(required: bool, busy: bool = false, opening: bool = false) -> void:
	_privacy_button.visible = required
	_privacy_button.disabled = busy
	_privacy_button.text = "SETTINGS_AD_PRIVACY_OPENING" if opening else "SETTINGS_AD_PRIVACY"


func finish_privacy_options(success: bool) -> void:
	_privacy_error.visible = not success
