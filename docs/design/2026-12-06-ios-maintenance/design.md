# iOS 플레이 계측과 App Store 첫 화면

- 설계 v1. 2026-12-06 사용자 응답 「설계대로 TestFlight까지 승인」으로 원본 `6cdeb963c0d8b8931c801661cf32a04dcdaf1886`과 함께 승인됐다. 공개 기준은 v1.1.8, 빌드 1001008이다.
- 1.1.9는 App Store Connect의 빌드 미연결 초안이다. 실행 이슈는 [#81](https://github.com/seorilabs/match-picture-app/issues/81)과 [#43](https://github.com/seorilabs/match-picture-app/issues/43)을 연결한다. 공개 버전 기록 정정은 [#121](https://github.com/seorilabs/match-picture-app/pull/121)에서 처리한다.

## 사용자 흐름과 근거

| 흐름 | 확인한 상태 | 검토할 개선 |
|---|---|---|
| 검색 → 다운로드 | 11월 최초 다운로드 149건 중 검색 140건, iPad 88건 | iPad 첫 스크린샷에 두 카드의 공통 그림을 표시하고 열 번 맞히는 시간 경쟁을 설명한다 |
| 앱 실행 → 첫 판 시작 → 클리어 | 11월 2~29일 Apple 사용 데이터 공유 표본에서 1.1.8 세션 162건. GA4는 10월 15일~12월 3일 이벤트 보고서가 비어 있고 BigQuery 이벤트 테이블도 없다 | iOS 앱 스트림에서 출시 버전과 기기 유형별로 첫 판의 각 단계를 측정한다 |
| 설정 → 사용 통계 끄기 → 앱 재실행 | 공개 빌드의 계측 어댑터는 웹 Measurement Protocol 설정을 읽는다. 현재 저장소·App Store 환경에 해당 설정 Secret이 없고, 과거 아카이브에서 실제 주입 여부를 확인할 수 없다 | 설정에서 수집을 끌 수 있고 해당 선택을 재실행 후 적용한다. SDK나 통신이 초기화되지 않아도 바로 게임을 시작할 수 있다 |

11월 최초 다운로드 상위 스토어는 사우디아라비아 33건, 태국 31건, 인도네시아 27건이다. 스토어 초안에는 영어·한국어의 새 첫 장과 태국어·인도네시아어·아랍어의 소개, 부제, 키워드, 스크린샷 문구를 준비한다. 소개에는 게임의 지원 언어인 영어와 한국어를 적는다. 13인치 iPad용 실제 실행 캡처로 스크린샷을 만들며, 로케일 추가에 필요한 iPhone 슬롯도 App Store Connect에서 확인한다. 한국어의 '틀린그림찾기' 키워드는 실제로 분류되는 게임과 맞는 후보로 바꾼다.

## 구조와 수집 범위

- iOS는 기존 `MpAnalyticsPort` 뒤에서 Firebase Apple 13.2.0의 `FirebaseAnalyticsCore`를 실행한다. Firebase 공식 설정 파일의 대상은 기존 프로젝트 `match-picture-app`과 번들 `com.github.magicsih.MatchSymbol`이다. 스피릿게이트의 Godot iOS 플러그인이 초기화와 이벤트 전달을 분리한 구조를 참고하고, 의존성과 라이선스는 실제로 가져오는 파일만 검토한다.
- 시작·튜토리얼·완료 이벤트 이름과 허용 파라미터는 코어 계약을 재사용한다. 출시 버전과 기기 분류는 Firebase 수집 필드로 확인한다. 광고 식별자와 공급업체 식별자 수집, 광고 개인화 신호 및 광고 사용자 데이터 공유는 분석 경로에서 끈다. Apple 추적 요청과 광고 SDK의 기존 동의 경로는 분석 SDK 초기화와 분리한다.
- iOS 앱 번들에는 Measurement Protocol API 비밀값을 넣지 않는다. 이 경로는 같은 키를 공개 앱에 배포해야 하고, 웹 스트림으로 들어온 데이터에서 iOS 앱 버전과 기기 유형을 추적하기 어렵다. SDK 호출이 실패하면 의도한 게임 흐름을 계속하며, iOS 이벤트를 웹 어댑터로 다시 전송하지 않는다.
- 플러그인, export 및 CI 변경은 iOS 계측 경로와 공통 E2E 실행에 한정한다. 게임 규칙은 단일 타임어택, 10번 매칭, 완료 시간 기록을 기준으로 검증한다. 개인정보 공개와 정책 페이지의 기존 문구가 신규 SDK의 실제 동작을 설명하는지 비교하고, 공개 변경이 필요한 항목은 최종 출시 계획에 적는다.

## 인수조건과 테스트

| 조건 | 통과 기준 | 환경과 근거 |
|---|---|---|
| AC-1 | 실제 시작 장면에서 타이틀, 최초 안내, 오답·힌트, 10회 정답, 기록, 재시도, 종료·복원을 좌표 입력으로 검증한다. 저장·광고·순위표·공유·분석 등 13개 기능을 여정에 연결한다 | 격리 저장·시드·시계. 기존 스모크가 직접 호출한 입력을 좌표 입력으로 바꾸고 `journey.json`을 CI에서 수집한다. 기능 목록을 v2로 올린다 |
| AC-2 | 새로 시작한 iOS 실행에서 `game_open`, `level_start`, 성공한 `level_end`가 순서대로 한 번씩 기존 iOS 스트림에 수신된다. 재시도는 별도 판으로 기록한다 | 대역 SDK를 붙인 headless에서 이벤트 계약을 검증하고, 같은 후보의 실제 iOS Simulator SDK 실행에서 DebugView 수신을 별도로 확인한다. BigQuery 일별 적재를 별도로 조회하고 디버그 이벤트가 일반 집계에 포함됐다고 판단하지 않는다 |
| AC-3 | 통계 끄기와 재실행 뒤 전송하지 않으며, SDK 없음·초기화 실패·오프라인 상태에서 첫 판 진입과 기록 저장이 된다. 아카이브에서 번들 ID, iOS 15 하한, 분석 SDK 설정과 개인정보 매니페스트를 확인한다 | 변경 조건별 실패 테스트부터 시작한다. SDK·서명·서버 수신은 대역으로 통과 처리하지 않는다 |
| AC-4 | iPad 첫 장에서 실제 공통 그림 한 쌍이 보이고, 활성 5개 언어의 복사본에 사실과 일치하는 설명이 실린다. 등록용 이미지는 13인치 해상도와 슬롯을 확인한다 | 실제 렌더와 썸네일 검수. 아랍어 방향, 태국어 줄바꿈, 이미지 내 게임 언어 표시를 본다. [Apple 스크린샷 규격](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) |

테스트는 L3다. headless 회귀는 동일 후보의 CI가 실행한다. 실제 iOS Simulator SDK의 초기화·서버 수신은 구현자와 다른 에이전트가 확인한다. 앱 내부 화면 변경은 기존 설정에 수집 선택 한 줄을 추가하는 범위다. 스토어 첫 장 시안은 별도 로컬 HTML에서 비교한다. 실제 SDK 실행으로 확인할 수 없는 필수 항목이 구체적으로 남으면 시뮬레이터 검증 후 별도 기기 승인을 요청한다.

SDK 검수 지문은 아래 JSON을 줄바꿈 없이 UTF-8로 직렬화한 SHA-256이다. 기존 `godot/GoogleService-Info.plist`와 실제 export 설정에서 각 값을 다시 확인한다. 추가 SDK의 광고·프로파일 링크 변경이 필요하면 기존 동의 경로를 별도로 검수한다. [Firebase SDK 제품 및 플랫폼 정의](https://github.com/firebase/firebase-ios-sdk/blob/13.2.0/Package.swift) · [Firebase 분석 데이터 수집 설정](https://firebase.google.com/docs/analytics/ios/configure-data-collection)

```json
{"adPersonalization":false,"adUserData":false,"adsOnDeviceConversionEventData":false,"analyticsEnabledByDefault":true,"dependency":"FirebaseAnalyticsCore@13.2.0","firebasePlistSha256":"d95e8a49a5affbf2c44a8333c105f011ff9ed4a3f5e1cd9c0caec128f668c59e","idfa":false,"idfv":false,"minIos":"15.0","supportedLanguages":["en","ko"]}
```

## 적용과 복구

1. 기존 여정을 바탕으로 중앙 E2E 기준과 CI 실행을 먼저 맞춘다. 그 기준으로 iOS 이벤트 경로를 추가하고 Apple 공개 1.1.8의 게임 동작과 대조한다.
2. 이벤트 수신과 iOS 아카이브를 확인하고 동일 후보를 TestFlight 내부 그룹까지 배포한다. 스크린샷과 문구는 저장소에서 검토용 자산으로 완성한다.
3. 심사 제출과 공개는 이 테스트 계획의 끝 지점 밖이다. Apple 노출·다운로드와 GA4 플레이 지표는 각각의 공급자 기준으로 비교한다. 1.1.9 테스트에서 문제가 생기면 기존 공개 1.1.8을 기준으로 수정 후보를 검증한다.
