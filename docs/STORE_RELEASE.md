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
- Debug/Profile: Google 공식 테스트 App/광고 단위 ID. Release 기본값: 실제 광고 단위 및 UMP 동의 처리. 광고가 없거나 거절되어도 오프라인 게임 가능.
- Release 테스트: flutter run --release --dart-define=ADMOB_TEST_MODE=true. 배너/보상형은 공식 샘플 광고 단위, 설정의 개발용 광고 테스트 메뉴 표시. 네이티브 App ID는 기존 Release ID 유지. 스토어 제출 빌드에는 테스트 플래그를 생략하거나 false 사용.
- AdMob Console에서 플랫폼별 App ID, banner 및 동의 메시지 등록. rewarded unit은 보상형 광고가 필요한 경우 추가.
- Android: 실제 앱 ID는 android/app/build.gradle.kts, 배너/보상형 ID는 AdService의 Release 기본값에 반영. ORG_GRADLE_PROJECT_ADMOB_APP_ID로 앱 ID를 덮어쓸 수 있음.
- iOS: 실제 앱 ID는 ios/Flutter/Release.xcconfig, 배너/보상형 ID는 AdService의 Release 기본값에 반영. 기존 AdsRelease.local.xcconfig로 앱 ID를 덮어쓸 수 있음. Xcode 기본 Run은 Debug.
- Dart 릴리스 플래그: --dart-define=ADMOB_ANDROID_BANNER=... --dart-define=ADMOB_ANDROID_REWARD=... --dart-define=ADMOB_IOS_BANNER=... --dart-define=ADMOB_IOS_REWARD=...
- iOS Info.plist에는 Google 공식 가이드의 SKAdNetwork 식별자 50개 포함. 광고·개인정보 표시 및 향후 SDK 변경 시 목록 갱신 필요.
- Android/iOS 배너 및 보상형 광고 ID 4개 등록 완료. 보상형은 광고 시청 보상 콜백 성공 시 힌트 1회 지급. 광고가 준비되지 않으면 보상 없음.
- 등록된 광고 ID 기본값을 사용할 때 Android는 flutter build appbundle --release, iOS는 flutter build ipa --release로 빌드 가능. JSON 기반 --dart-define-from-file 사용 시 실제 ID가 반영된 최신 파일 사용.
- UMP에서 동의 필요 지역 / 거부 / 수정 / 오프라인 / 폼 실패 / 이미 동의한 경우 확인.
- 보상형 광고는 힌트 2회 소진 후 사용자 선택으로만 실행. 보상 콜백을 수신한 경우에만 1회 추가. 공개한 힌트는 취소 또는 Undo를 해도 차감 유지. 광고 동의나 보상을 받은 실제 기기 동작은 미검증.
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
- 새 앱 아이콘이 포함되어 있습니다. 기기별 실제 스크린샷, 운영자 연락처, 스토어 지역/가격은 출시 전 준비.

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

## 출시 전 입력 검사 (필수 수락 테스트 별도)

- GitHub Actions: main push/PR에서 품질 검사 및 Android 디버그 빌드.
  iOS는 workflow_dispatch에서 ios_build 선택 시 macOS 빌드(사용량 확인).
  CI는 서명/업로드/배포하지 않습니다.
- Flutter 3.38.9 (Dart 3.10.8) 또는 호환 버전을 사용합니다.

1. cp tool/admob.release.example.json admob.release.json 후 출시 플랫폼의 배너/보상형 ID 확인. 보상형을 의도적으로 끄려는 경우에만 보상형 키를 빈 문자열로 설정.
2. Android: build.gradle.kts의 실제 App ID 확인 및 android/key.properties 작성. Debug/Profile은 테스트 ID 유지.
3. iOS: Release.xcconfig의 실제 App ID를 확인. AdsRelease.local.xcconfig가 있으면 이 파일이 우선. Debug/Profile은 테스트 ID 유지.
4. 개인정보 정책의 운영자/문의처/시행일을 확정하고 HTTPS 공개 URL 준비.
5. python3 tool/check_release.py --platform android --ads-config admob.release.json --privacy-url YOUR_HTTPS_URL (iOS는 --platform ios) 실행.
6. Android: flutter build appbundle --release --dart-define-from-file=admob.release.json
   iOS: flutter build ipa --release --dart-define-from-file=admob.release.json
7. 실제 AdMob 동의/광고, 스토어 상품, 서명, 심사 수락 테스트를 별도로 수행.

입력 검사기는 형식·파일·미확정 값만 검증하며 광고 ID 소유권, 정책 문서 법적 준수,
URL 실제 공개 여부, 결제 상품 등록, 서명 성공 및 심사 통과를 보장하지 않습니다.
개인 서명 파일과 광고 로컬 설정은 커밋하지 않습니다.

### 게임 정책 수락 테스트 (신규)

- 힌트 요청 사전 확인 취소는 무료; 힌트 공개 후 취소 및 앱 재실행은 차감 유지.
- Undo/Redo/타임머신으로 오답, 사용 힌트, 광고 보상 수, 시간은 환불되지 않음.
- 연습 모드는 다음 일반 게임만 적용하며 데일리 오답 3회 제한 유지.
- SQLite v1 DB 업그레이드에서 기존 설정/진행/기록 유지, 저장 실패 시 사용자 안내와 결과 재저장.
- 동일 시드 재현성, 각 난이도 단서/점수 엄격 확인, 제한 생성 fallback.
- 320px 소형, 가로, 태블릿, 확대 글꼴(위젯 테스트와 실제 기기 모두 필요).
