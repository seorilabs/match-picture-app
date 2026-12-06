class_name MpIosFirebaseAnalytics
extends MpAnalyticsPort
## Firebase의 iOS 스트림으로 제품 이벤트를 보내는 어댑터다.

const PLUGIN_NAME := "MatchFirebaseAnalytics"

var _native: Object
var _collection_enabled := false


func _init(native: Object = null) -> void:
	if native == null and Engine.has_singleton(PLUGIN_NAME):
		native = Engine.get_singleton(PLUGIN_NAME)
	if native != null and native.has_method("set_collection_enabled") and native.has_method("log_event"):
		_native = native


func supports_collection_control() -> bool:
	return _native != null


func set_collection_enabled(enabled: bool) -> void:
	_collection_enabled = enabled and _native != null
	if _native != null:
		_native.set_collection_enabled(enabled)


func log_event(event_name: String, params: Dictionary) -> void:
	if _collection_enabled and MpAnalyticsEvents.is_known(event_name):
		_native.log_event(event_name, JSON.stringify(MpAnalyticsEvents.sanitize(event_name, params)))
