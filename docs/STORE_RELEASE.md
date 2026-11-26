# 스토어 출시 체크리스트

## 빌드 / 검증
- Flutter SDK: 프로젝트의 Dart >= 3.10.8 및 Flutter >= 3.38.4 조건을 동시에 만족하는 버전. `flutter --version` 확인.
- `flutter pub get`, `dart format lib test tool`, `flutter analyze`, `flutter test`.
- `dart tool/verify_engine.dart 100`: 각 난이도 100개 품질 표본 반복 확인.
- Android: `flutter build apk --debug`. Gradle wrapper가 없으면 Flutter의 Android 빌드에서 생성되는지 확인. 서명용 JDK 17 사용.
- iOS/macOS: `flutter build ios --no-codesign`, `flutter build ios --simulator`. Xcode에서 Simulator runtime 설치 및 Runner target 서명 설정.
- release lockfiles: pubspec.lock, ios/Podfile.lock 갱신 후 diff 검토하고 커밋.

## Android 출시 서명
- android/key.properties (커밋 금지):
  - storeFile=/absolute/path/to/upload-keystore.jks
  - storePassword=YOUR_PASSWORD
  - keyPassword=YOUR_PASSWORD
  - keyAlias=YOUR_ALIAS
- 직접 생성한 업로드 키와 Play App Signing 사용. 디버그 서명으로 배포 금지.
- `flutter build appbundle --release` 실행 후 내부 테스트 트랙에서 확인.

## 광고
- 기본값: Google 공식 테스트 애플리케이션/광고 단위 ID. 광고가 없거나 거절되더라도 오프라인 게임 가능.
- AdMob Console에서 플랫폼별 App ID, banner, rewarded unit 및 동의 메시지 등록.
- Android: 빌드 시 환경변수 ORG_GRADLE_PROJECT_ADMOB_APP_ID=실제 Android App ID 설정.
- iOS: ios/Flutter/AdsRelease.local.xcconfig에 ADMOB_APP_ID = 실제 iOS App ID 입력. 파일은 gitignore 적용. 실제 릴리스에만 사용.
- Dart 릴리스 플래그: --dart-define=ADMOB_ANDROID_BANNER=... --dart-define=ADMOB_ANDROID_REWARD=... --dart-define=ADMOB_IOS_BANNER=... --dart-define=ADMOB_IOS_REWARD=...
- iOS SKAdNetwork 식별자 목록 및 개인정보 표시 필요 여부는 실제 채택 SDK와 광고 설정을 검토 후 적용.
- UMP에서 동의 필요 지역 / 거부 / 수정 / 오프라인 / 폼 실패 / 이미 동의한 경우 확인.
- 보상형 광고는 힌트 2회 소진 후 사용자 선택으로만 실행. 보상 콜백을 수신한 경우에만 1회 추가.
- 앱 수익화 정책과 사용 연령층에 적합한 광고 설정을 운영자 확인.

## 후원 IAP (소비성)
- com.dailygrid.sudoku.support.small
- com.dailygrid.sudoku.support.medium
- com.dailygrid.sudoku.support.large
- App Store Connect와 Google Play Console에 동일한 상품 ID, 현지화 제목/설명 및 가격 등록.
- Sandbox / License testing: 성공 / 취소 / 결제 대기 / 네트워크 오류 / 상품 없음 / 앱 재실행.
- 지급되는 유료 게임 혜택은 없음. 유료 권한을 향후 추가할 때 구매 영수증 검증·복원 설계를 별도로 추가.

## 실기기 수락 테스트 (미실행)
- iPhone SE급 작은 화면, iPhone 대화면, iPad, Android 소형/대형, 세로/가로.
- 시스템 글꼴 100%/200%, VoiceOver/TalkBack, 라이트·다크 모드, 색각 대체 팔레트.
- 퍼즐 생성, 오답 제한, 자동 메모, 힌트, Undo/Redo, 일시정지, 백그라운드/종료 후 복구.
- 결과 직후 다음 게임 타이머, 기록 중복 없음, SQLite 업그레이드.
- UTC 자정 전후 데일리 승리 기록과 streak, 과거 기록에 dailyDate가 없으면 추정하지 않음.
- QR 스캔/카메라 거부 및 손상 코드, 리플레이/타임머신 상태 복원.
- 9개 언어 길이와 원어민 문구 검수. 현재 지원 언어는 모두 LTR; RTL 언어를 추가할 때 별도 시험.
- 광고·결제 테스트와 장애 상황에서 게임 진행 가능 여부.
- Privacy policy URL, Data safety, App Privacy, 연령 등급, 스토어 심사 제출.
- 실제 앱 아이콘, 기기별 실제 스크린샷, 운영자 연락처, 스토어 지역/가격은 출시 전 준비.

## 스토어 문구 초안
| 언어 | 앱 이름 | 짧은 설명 |
| --- | --- | --- |
| 한국어 | 매일 스도쿠 | 매일 새로운 숫자 퍼즐과 논리 힌트, 오프라인 스도쿠 |
| 日本語 | Daily Sudoku - 毎日数独 | 毎日の数独、論理ヒント、オフラインで楽しめるパズル |
| English | Daily Sudoku | Daily puzzles, logical hints and offline number challenges |

### 한국어 상세 설명
매일 새로운 퍼즐을 풀고 나만의 실력을 확인해 보세요. 4단계 난이도, 숫자 메모, 논리 힌트, 되돌리기와 리플레이를 지원합니다. UTC 데일리 챌린지와 기록 통계, QR 퍼즐 코드로 친구와 같은 문제를 풀 수 있습니다. 계정 없이 오프라인으로 게임을 즐길 수 있으며 광고와 선택형 후원은 인터넷 연결이 필요합니다.

### English
Enjoy a new Sudoku challenge every day. Choose from four difficulty levels, use notes and logical hints, review your moves in replay, and follow your progress. Share a puzzle code or QR with friends. Play offline without an account; ads and optional support purchases require an internet connection.

### 日本語
毎日新しい数独に挑戦。4段階の難易度、メモ、論理ヒント、リプレイで自分のペースで楽しめます。デイリーチャレンジや記録を確認し、QRコードで同じ問題を共有できます。アカウントなしでオフラインプレイが可能。広告や任意の支援購入にはネット接続が必要です。
