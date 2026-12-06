# App Store 1.1.9 자료

- [5개 언어 등록 문구 초안](metadata.draft.json)과 [iPad·iPhone 첫 스크린샷](screenshots/)은 저장소에서 검토하는 자료다. 태국어·인도네시아어·아랍어 상품 페이지는 영어 게임 화면을 사용하며 소개에 실제 지원 언어를 명시한다.
- [SDK 개인정보 매니페스트](sdk-privacy-manifests.json)는 Firebase 및 광고 SDK의 고정 버전으로 조립한 iOS 앱과 SDK 원본을 대조했다. 공개 전 App Privacy와 개인정보 처리방침에서 앱 사용 통계 선택과 실제 수집 범위를 다시 확인한다.
- 정비 범위와 인수조건은 [승인 설계](../../../docs/design/2026-12-06-ios-maintenance/design.md)에 있다.

## 스크린샷 재현

```bash
npm run capture:store
python tools/compose_ios_store_screens.py --captures godot/build/store --metadata app-store/releases/1.1.9/metadata.draft.json
```

두 번째 명령은 Playwright와 Chromium을 설치한 Python 환경에서 실행한다. Godot이 기록한 공통 그림 좌표를 사용해 첫 장에 표시를 얹는다. iPad 13인치는 2064×2752, iPhone Dynamic Island 중간 슬롯은 1206×2622다.
