# Daily Sudoku

Flutter/GetX 기반 Android·iOS 스도쿠 앱. 서버와 계정 없이 퍼즐 플레이, 기기 내 저장, 4단계 난이도, 논리 힌트, 타임머신, 리플레이, UTC 데일리, 통계, QR 퍼즐 공유 및 9개 언어를 지원합니다.

## 실행

```sh
flutter --version
flutter pub get
flutter run
```

프로젝트 Dart SDK 조건은 ^3.10.8입니다. Flutter SDK의 내장 Dart 버전도 조건을 만족해야 합니다. Debug/Profile 광고는 테스트 ID, Release는 실제 배너·보상형 ID를 지정하지 않으면 광고 요청을 하지 않습니다. 후원 상품은 기존 제품 ID를 사용합니다. Android/iOS 실제 광고 단위 및 결제 상품 등록은 별도 진행해야 합니다.

## 광고 테스트 (앱 스토어 등록 전)

- Debug/Profile은 항상 Google 공식 샘플 앱/배너/보상형 ID를 사용합니다.
- Release도 명시적으로 테스트 광고를 활성화할 수 있습니다.

```sh
flutter run --release --dart-define=ADMOB_TEST_MODE=true
flutter build apk --release --dart-define=ADMOB_TEST_MODE=true
```

- 이 플래그를 지정하면 배너/보상형 모두 Google 공식 샘플 광고 단위로 요청하며, 기존 Release 네이티브 AdMob App ID는 유지합니다. 플래그가 없는 Release는 항상 실제 광고 단위를 사용합니다.
- 설정 > 광고 테스트 (개발용) > 보상형 광고 테스트에서 콜백 확인. 하단 배너에서 Test Ad 표시 확인.
- 테스트 메뉴에서 광고를 봐도 게임의 힌트/기록은 변경되지 않습니다. 실제 게임의 힌트 보상 로직은 유지됩니다.
- 실패 시 Flutter/Xcode/Logcat의 `[AdMob TEST]` 로그를 확인합니다.
- 스토어 제출용 Release에서는 **반드시** 테스트 플래그를 생략하거나 `ADMOB_TEST_MODE=false`로 빌드합니다.
- 실제 광고의 UMP 동의 처리는 일반 Release에서 그대로 사용됩니다.

## 검증

```sh
dart format lib test tool
flutter analyze
flutter test
dart tool/verify_engine.dart 100
flutter build apk --debug
flutter build ios --no-codesign
flutter build ios --simulator
```

Dart 3.10.8에서 순수 Dart 엔진/모델 분석(오류 없음), 난이도별 100개 표본(총 400개)의 단서 수·유일 해답·목표 점수와 제한 생성 96개 검증, 힌트/오답 보존 검증을 실행했습니다. Flutter 전체 analyze/test 및 실제 모바일 빌드는 아직 실행하지 못했습니다. 패치에 GitHub Actions 품질 검사 및 Android 디버그 APK 빌드, 수동 iOS 빌드가 포함됩니다. 변경된 lockfiles는 pub get / pod install로 갱신하세요.

## 제품 사양 및 출시 준비
- [제품 사양서 (SPEC.md)](SPEC.md) — 기능·정책·네이티브 확장 로드맵의 단일 기준
- [개발 계획](DEVELOPMENT_PLAN.md)
- [출시 절차](docs/STORE_RELEASE.md)
- [개인정보 처리방침 초안](docs/PRIVACY_POLICY_DRAFT.md)

기존 SharedPreferences 데이터는 SQLite에 복사되며 원본은 복구용으로 보존됩니다. 기존 일반 기록을 데일리 기록으로 추정하지 않습니다. 새 데일리 기록부터 UTC 일자를 기록합니다.

- 1.1.1부터 힌트 공개 시 사용 횟수가 차감되고 Undo/타임머신으로 환불되지 않습니다.
- 연습 모드는 다음 일반 게임에 적용되며 데일리 게임은 항상 3회 오답 제한을 유지합니다.
- 데일리 생성에 엄격한 난이도 범위를 적용했습니다. 과거 앱 버전과 같은 UTC 날짜의 퍼즐이 다를 수 있지만 저장된 진행/기록은 변경하지 않습니다.
