#!/usr/bin/env python3
"""Godot export가 생성한 InfoPlist.strings에 ATT 문구를 넣고 archive 포함을 검증한다."""
import argparse
import hashlib
import json
import plistlib
from pathlib import Path
import re
import subprocess

import ios_firebase_analytics

STRINGS = {
    "ko": "광고 효과를 측정하기 위해 다른 회사의 앱과 웹사이트에서의 활동과 연결할 수 있도록 허용을 요청합니다.",
    "en": "Allow linking your activity across other companies' apps and websites to measure advertising effectiveness.",
}
KEY = "NSUserTrackingUsageDescription"
TRACKING_DOMAINS = ("googleads.g.doubleclick.net", "pagead2.googlesyndication.com")
ROOT_COLLECTION = [
    {"NSPrivacyCollectedDataType": kind,
     "NSPrivacyCollectedDataTypeLinked": True,
     "NSPrivacyCollectedDataTypeTracking": False,
     "NSPrivacyCollectedDataTypePurposes": ["NSPrivacyCollectedDataTypePurposeAnalytics"]}
    for kind in ("NSPrivacyCollectedDataTypeDeviceID", "NSPrivacyCollectedDataTypeProductInteraction")
]


# Godot4.7.2의 API 접근 기본 선언을 실제 project-only export와 대조했다.
# 엔진/접근 사유 변경은 검토 원문도 함께 갱신해야 한다.
ROOT_MANIFEST = {
    "NSPrivacyTracking": True,
    "NSPrivacyTrackingDomains": list(TRACKING_DOMAINS),
    "NSPrivacyCollectedDataTypes": ROOT_COLLECTION,
    "NSPrivacyAccessedAPITypes": [
        {"NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryFileTimestamp", "NSPrivacyAccessedAPITypeReasons": ["DDA9.1", "C617.1"]},
        {"NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategorySystemBootTime", "NSPrivacyAccessedAPITypeReasons": ["35F9.1"]},
        {"NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryDiskSpace", "NSPrivacyAccessedAPITypeReasons": ["E174.1", "85F4.1"]},
    ],
}


def check_strings(path, locale):
    value = subprocess.check_output(["plutil", "-convert", "json", "-o", "-", str(path)], text=True)
    import json
    if json.loads(value).get(KEY) != STRINGS[locale]:
        raise RuntimeError(f"ATT 지역화가 다르다: {locale}")


def validate_tracking_information(manifest, location):
    tracking_present = "NSPrivacyTracking" in manifest
    domains_present = "NSPrivacyTrackingDomains" in manifest
    if not tracking_present:
        if domains_present:
            raise RuntimeError(f"추적 도메인에는 Boolean 추적 선언이 필요하다: {location}")
        return
    tracking = manifest["NSPrivacyTracking"]
    if type(tracking) is not bool:
        raise RuntimeError(f"추적 선언은 Boolean이어야 한다: {location}")
    if not tracking:
        if domains_present and manifest["NSPrivacyTrackingDomains"] != []:
            raise RuntimeError(f"비추적 선언에 추적 도메인이 있다: {location}")
        return
    domains = manifest.get("NSPrivacyTrackingDomains")
    if not isinstance(domains, list) or not domains:
        raise RuntimeError(f"추적 선언에는 비어 있지 않은 도메인 배열이 필요하다: {location}")
    for domain in domains:
        if not isinstance(domain, str) or len(domain) > 253 or "." not in domain:
            raise RuntimeError(f"추적 도메인 형식이 유효하지 않다: {location}")
        labels = domain.split(".")
        if not all(re.fullmatch(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?", label) for label in labels) or not re.search(r"[A-Za-z]", labels[-1]):
            raise RuntimeError(f"추적 도메인은 경로 없는 호스트 이름이어야 한다: {location}")
    if len(set(domains)) != len(domains):
        raise RuntimeError(f"추적 도메인이 중복된다: {location}")


def check_manifests(app, expected):
    manifests = list(app.rglob("PrivacyInfo.xcprivacy"))
    root = app / "PrivacyInfo.xcprivacy"
    if root not in manifests:
        raise RuntimeError("signed 앱의 root privacy manifest 누락")
    root_manifest = plistlib.loads(root.read_bytes())
    validate_tracking_information(root_manifest, "PrivacyInfo.xcprivacy")
    if root_manifest.get("NSPrivacyTracking") is not True:
        raise RuntimeError("signed 앱의 root 추적 공개 누락")
    collection = sorted(root_manifest.get("NSPrivacyCollectedDataTypes", []), key=lambda item: item["NSPrivacyCollectedDataType"])
    normalized = {**root_manifest, "NSPrivacyCollectedDataTypes": collection}
    if json.dumps(normalized, sort_keys=True) != json.dumps(ROOT_MANIFEST, sort_keys=True):
        raise RuntimeError("signed 앱의 root 전체 선언이 검토한 설정과 다르다")
    matched = set()
    for path in manifests:
        if path == root:
            continue
        declaration = plistlib.loads(path.read_bytes())
        validate_tracking_information(declaration, str(path.relative_to(app)))
        matches = [sdk for sdk in expected["manifests"]
                   if path.parent.name == Path(sdk["manifestPath"]).parent.name
                   and json.dumps(declaration, sort_keys=True) == json.dumps(sdk["declaration"], sort_keys=True)]
        if len(matches) != 1 or matches[0]["sdk"] in matched:
            raise RuntimeError(f"예상 밖 SDK privacy manifest: {path.relative_to(app)}")
        matched.add(matches[0]["sdk"])
    if matched != {sdk["sdk"] for sdk in expected["manifests"]}:
        raise RuntimeError("signed 앱의 SDK privacy manifest 누락")
    return len(manifests)


def main():
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--project", type=Path)
    group.add_argument("--archive", type=Path)
    args = parser.parse_args()
    if args.project:
        parent = args.project.parent
        pbx = args.project / "project.pbxproj"
        content = pbx.read_text()
        if "libmatch_ad_privacy" not in content or "AppTrackingTransparency.framework" not in content:
            raise RuntimeError("export 프로젝트의 native bridge/ATT framework 누락")
        sources = list(parent.rglob("*.cpp"))
        if not any("initialize_match_ad_privacy" in p.read_text() for p in sources):
            raise RuntimeError("native bridge 초기화 연결 누락")
        for locale, text in STRINGS.items():
            matches = list(parent.glob(f"*/{locale}.lproj/InfoPlist.strings"))
            if len(matches) != 1 or f"{locale}.lproj/InfoPlist.strings" not in content:
                raise RuntimeError(f"export 지역화 리소스 연결이 없다: {locale}")
            path = matches[0]
            original = path.read_text()
            original = re.sub(r'NSUserTrackingUsageDescription\s*=\s*"(?:[^"\\]|\\.)*"\s*;', "", original)
            path.write_text(original.rstrip() + f'\n{KEY} = "{text}";\n')
            check_strings(path, locale)
        ios_firebase_analytics.connect_project(args.project)
        print("[ios-privacy] export bridge/framework/ko·en 목적 문구 확인")
    else:
        apps = list((args.archive / "Products/Applications").glob("*.app"))
        if len(apps) != 1:
            raise RuntimeError("archive 앱을 하나로 확인할 수 없다")
        app = apps[0]
        info = plistlib.loads((app / "Info.plist").read_bytes())
        if info.get(KEY) != STRINGS["en"]:
            raise RuntimeError("signed 앱의 ATT 기본 목적 문구 누락")
        for locale in STRINGS:
            check_strings(app / f"{locale}.lproj/InfoPlist.strings", locale)
        binary = app / info["CFBundleExecutable"]
        linked = subprocess.check_output(["otool", "-L", str(binary)], text=True)
        if "AppTrackingTransparency.framework" not in linked:
            raise RuntimeError("signed 앱의 ATT framework 연결 누락")
        # release의 stripped symbol 여부에 의존하지 않고 등록 singleton/method 문자열을 검사한다.
        data = binary.read_bytes()
        ios_firebase_analytics.check_app(app, info, data)
        for name in (b"MatchAdPrivacy", b"tracking_status", b"request_tracking_authorization", b"can_request_ads", b"authorization_finished"):
            if name not in data:
                raise RuntimeError(f"signed 앱의 native bridge 누락: {name.decode()}")
        expected = json.loads((Path(__file__).resolve().parents[1] / "app-store/releases/1.1.9/sdk-privacy-manifests.json").read_text())
        count = check_manifests(app, expected)
        print(f"[ios-privacy] signed 앱 bridge/ATT/ko·en/SDK manifest {count}개 확인")
        evidence = [{"path": str(path.relative_to(app)),
                     "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                     "declaration": plistlib.loads(path.read_bytes())}
                    for path in sorted(app.rglob("PrivacyInfo.xcprivacy"))]
        print("[ios-privacy-manifests] " + json.dumps(evidence, ensure_ascii=False, sort_keys=True))


if __name__ == "__main__":
    main()
