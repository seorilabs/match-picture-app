"""Connect and verify the Firebase Analytics Core dependency in Godot's iOS project."""
import argparse
import plistlib
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[1]
VERSION = "13.2.0"
PRODUCT = "FirebaseAnalyticsCore"
DEPENDENCY = f'        .package(url: "https://github.com/firebase/firebase-ios-sdk.git", exact: "{VERSION}"),'
PRODUCT_ENTRY = f'                .product(name: "{PRODUCT}", package: "firebase-ios-sdk"),'
FLAGS = (
    "FIREBASE_ANALYTICS_COLLECTION_ENABLED",
    "GOOGLE_ANALYTICS_IDFV_COLLECTION_ENABLED",
    "GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_STORAGE",
    "GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_USER_DATA",
    "GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS",
    "GOOGLE_ADS_ON_DEVICE_CONVERSION_EVENT_DATA_ENABLED",
)


def connect_project(project):
    settings = (project / "project.pbxproj").read_text()
    for expected in ("libmatch_firebase_analytics", "GoogleService-Info.plist"):
        if expected not in settings:
            raise RuntimeError(f"iOS Firebase export resource missing: {expected}")
    manifest = project.parent / "admob_spm/Package.swift"
    source = manifest.read_text()
    if "firebase-ios-sdk" in source:
        if not source.count(DEPENDENCY) == source.count(PRODUCT_ENTRY) == 1:
            raise RuntimeError("An unexpected Firebase dependency already exists")
    else:
        for anchor, entry in (
            ("\n    dependencies: [\n", DEPENDENCY),
            ("\n            dependencies: [\n", PRODUCT_ENTRY),
        ):
            if source.count(anchor) != 1:
                raise RuntimeError("The generated iOS Swift package structure changed")
            source = source.replace(anchor, anchor + entry + "\n", 1)
        manifest.write_text(source)
    lock = project / "project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    lock.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / "app-store/Package.resolved", lock)
    print(f"[ios-analytics] {PRODUCT} {VERSION} linked in the exported project")


def check_app(app, info, binary):
    for flag in FLAGS:
        if info.get(flag) is not False:
            raise RuntimeError(f"iOS Analytics configuration mismatch: {flag}")
    if info.get("MinimumOSVersion") != "15.0":
        raise RuntimeError("iOS deployment target mismatch")
    config = (app / "GoogleService-Info.plist").read_bytes()
    if plistlib.loads(config) != plistlib.loads((ROOT / "godot/GoogleService-Info.plist").read_bytes()):
        raise RuntimeError("The archive Firebase configuration differs from the game configuration")
    for name in (b"MatchFirebaseAnalytics", b"FIRAnalytics", b"GoogleService-Info"):
        if name not in binary:
            raise RuntimeError(f"iOS Analytics bridge or SDK missing: {name.decode()}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--project", required=True, type=Path)
    connect_project(parser.parse_args().project)
