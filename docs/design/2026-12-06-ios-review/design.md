# iOS 1.1.10 사용 통계 선택과 심사 제출

2026-12-06 사용자 지시 「1.1.10 새 후보로 심사 제출」에 따른 통합 후보 설계다. 1.1.9는 기존 TestFlight 태그를 그대로 보존한다. 이 계획은 1.1.9의 시작 로고와 첫 판 계측 설계를 포함하며, 1.1.10의 적용 범위를 App Store 수동 공개 설정과 심사 접수까지로 정한다. 게임 규칙, 저장된 기록, 광고 동의 및 순위표를 현재 빌드와 대조한다. 사용자는 이 설계와 테스트 계획에 대해 「설정에서 동의 후 수집하고 심사 제출」로 승인했다.

Apple 5.1.1(ii)는 사용 데이터 수집 전 동의를 요구한다. 1.1.9의 기본 켬을 iOS 설정의 명시 선택으로 바꾼다. 처음 실행할 때 기본값은 꺼짐이다. 기존 1.1.9 저장에서 동의 여부를 추정하지 않는다. 설정에는 플레이 진행과 기록을 분석에 쓰는 목적, 변경 버튼과 처리방침 링크를 같은 위치에 표시한다. 설정에서 사용자가 켠 뒤에만 Firebase SDK를 초기화하고 이후 게임 이벤트만 전송한다. 끄면 수집을 중지하고 재실행에도 선택을 적용한다. 플레이를 시작하는 데 통계 동의가 필요하지 않다. [Apple 5.1.1(ii)](https://developer.apple.com/app-store/review/guidelines/#data-collection-and-storage)

| 인수조건 | 검증 |
|---|---|
| AC-1. 처음 앱을 열거나 기존 1.1.9 저장을 읽으면 통계가 꺼져 있고 첫 판과 기록 저장이 된다 | 동의 전·후·철회·재실행을 Godot 전체 여정에서 검사한다. 최종 후보의 CI가 독립 실행한다 |
| AC-2. 설정에서 직접 켜면 이후 실제 SDK 이벤트가 수신되고, 끄면 다음 실행에서도 수집이 꺼져 있다 | 실제 Firebase SDK의 iOS Simulator 파생 빌드에서 독립 검수한다. 초기 꺼짐, 한 판에 대한 실제 서버 수신, 철회 뒤 재실행을 검증한다. 광고와 Game Center 실기기 기록과 구분한다 |
| AC-3. 1.1.9의 시작 로고와 기존 기능, 기존 광고 SDK·ATT/UMP·Game Center 권한이 유지된다 | Godot 전체 회귀와 서명 아카이브 검사를 실행한다. 광고·순위표 실기기 하한 조정의 대상과 사유를 테스트 계획에 적는다 |
| AC-4. 영어·한국어·태국어·인도네시아어·아랍어 스토어 초안, 실제 iOS 사용 통계 고지와 App Privacy가 일치한다 | 저장된 문구, 첫 스크린샷, 심사 메모, 공식 사이트, App Privacy를 읽어 대조한다 |
| AC-5. 선택된 1.1.10이 App Store 심사에 접수되고 수동 공개가 설정된다 | 중앙 출시 검증 통과 후 App Store Connect에서 버전·빌드·제출 항목과 상태를 확인한다 |

## 설정 지문

아래 JSON의 줄바꿈 없는 UTF-8 SHA-256을 실제 SDK 검수 기록에서 다시 확인한다.

```json
{"adPersonalization":false,"adUserData":false,"adsOnDeviceConversionEventData":false,"analyticsEnabledByDefault":false,"dependency":"FirebaseAnalyticsCore@13.2.0","firebasePlistSha256":"d95e8a49a5affbf2c44a8333c105f011ff9ed4a3f5e1cd9c0caec128f668c59e","idfa":false,"idfv":false,"initializesOnlyAfterOptIn":true,"minIos":"15.0","supportedLanguages":["en","ko"]}
```
