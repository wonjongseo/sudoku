# Daily Sudoku

Flutter/GetX 기반 Android·iOS 스도쿠 앱. 서버와 계정 없이 퍼즐 플레이, 기기 내 저장, 4단계 난이도, 논리 힌트, 타임머신, 리플레이, UTC 데일리, 통계, QR 퍼즐 공유 및 9개 언어를 지원합니다.

## 실행

```sh
flutter --version
flutter pub get
flutter run
```

프로젝트 Dart SDK 조건은 ^3.10.8입니다. Flutter SDK의 내장 Dart 버전도 조건을 만족해야 합니다. Google 광고는 기본 테스트 ID, 후원 상품은 기존 제품 ID를 사용합니다. Android/iOS 실제 광고 단위 및 결제 상품 등록은 별도 진행해야 합니다.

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

순수 Dart 코드의 분석 및 난이도별 100개 표본(총 400개) 검증은 통과했으며, Flutter 전체 analyze/test 및 네이티브 빌드·실기기 시험은 별도 환경에서 실행해야 합니다. 변경된 의존성의 lockfiles는 pub get / pod install로 갱신하세요.

## 출시 준비
- [개발 계획](DEVELOPMENT_PLAN.md)
- [출시 절차](docs/STORE_RELEASE.md)
- [개인정보 처리방침 초안](docs/PRIVACY_POLICY_DRAFT.md)

기존 SharedPreferences 데이터는 SQLite에 복사되며 원본은 복구용으로 보존됩니다. 기존 일반 기록을 데일리 기록으로 추정하지 않습니다. 새 데일리 기록부터 UTC 일자를 기록합니다.
