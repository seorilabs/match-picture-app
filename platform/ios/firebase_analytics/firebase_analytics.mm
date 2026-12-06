#include "core/config/engine.h"
#include "core/object/class_db.h"
#import <Foundation/Foundation.h>

// FirebaseAnalyticsCore is linked by the exported Xcode target. The Godot
// static bridge is compiled first, before Xcode resolves the Swift package.
@interface FIRApp : NSObject
+ (FIRApp *)defaultApp;
+ (void)configure;
@end

@interface FIRAnalytics : NSObject
+ (void)setAnalyticsCollectionEnabled:(BOOL)enabled;
+ (void)logEventWithName:(NSString *)name parameters:(NSDictionary *)parameters;
@end

static NSString *to_ns_string(const String &value) {
	return [NSString stringWithUTF8String:value.utf8().get_data()];
}

class MatchFirebaseAnalytics : public Object {
	GDCLASS(MatchFirebaseAnalytics, Object);

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("set_collection_enabled", "enabled"), &MatchFirebaseAnalytics::set_collection_enabled);
		ClassDB::bind_method(D_METHOD("log_event", "event_name", "params_json"), &MatchFirebaseAnalytics::log_event);
	}

public:
	void set_collection_enabled(bool enabled) {
		dispatch_async(dispatch_get_main_queue(), ^{
			if (enabled && !FIRApp.defaultApp &&
					[NSBundle.mainBundle URLForResource:@"GoogleService-Info" withExtension:@"plist"]) {
				[FIRApp configure];
			}
			if (FIRApp.defaultApp) {
				[FIRAnalytics setAnalyticsCollectionEnabled:enabled];
			}
		});
	}

	void log_event(const String &event_name, const String &params_json) {
		NSString *name = to_ns_string(event_name);
		NSData *encoded = [to_ns_string(params_json) dataUsingEncoding:NSUTF8StringEncoding];
		if (!encoded) {
			return;
		}
		id decoded = [NSJSONSerialization JSONObjectWithData:encoded options:0 error:nullptr];
		if (![decoded isKindOfClass:NSDictionary.class]) {
			return;
		}
		dispatch_async(dispatch_get_main_queue(), ^{
			if (FIRApp.defaultApp) {
				[FIRAnalytics logEventWithName:name parameters:decoded];
			}
		});
	}
};

static MatchFirebaseAnalytics *analytics = nullptr;

void initialize_match_firebase_analytics() {
	ClassDB::register_class<MatchFirebaseAnalytics>();
	analytics = memnew(MatchFirebaseAnalytics);
	Engine::get_singleton()->add_singleton(Engine::Singleton("MatchFirebaseAnalytics", analytics));
}

void deinitialize_match_firebase_analytics() {
	Engine::get_singleton()->remove_singleton("MatchFirebaseAnalytics");
	memdelete(analytics);
	analytics = nullptr;
}
