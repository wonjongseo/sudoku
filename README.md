# Sudoku

Flutter/Dart로 만든 Android·iOS 스도쿠 앱입니다. 서버나 계정 없이 게임을 할 수 있으며, 진행 상태와 기록은 현재 기기에 저장합니다.

## 들어간 기능

- 9×9 게임 보드, 4단계 난이도, 시드 기반 퍼즐 생성과 유일 해답 검사
- 숫자 강조, 행·열·박스 강조, 남은 숫자 개수
- 숫자 입력, 수동 메모, 자동 메모, 지우기, Undo/Redo
- 오답 3회 제한과 연습 모드, 기본 힌트 2회
- Naked/Hidden Single, Locked Candidates, Naked/Hidden Pair 기반 논리 힌트
- 논리 기법 가중치를 이용한 퍼즐 난이도 점수
- 타이머, 일시정지, 자동 저장과 이어하기, 플레이 결과 기록
- 결과 텍스트 공유, UTC 날짜 시드 데일리 퍼즐
- 라이트/다크/시스템 테마, 색약 친화 팔레트, 보드 배경색 선택
- 영어, 한국어, 일본어, 중국어 간체·번체, 스페인어, 프랑스어, 독일어, 브라질 포르투갈어 문자열
- 선택형 일회 후원 소비성 인앱 결제 코드

게임 화면은 상단 도구막대(Undo/Redo, 지우기, 메모, 자동 메모, 힌트) → 숫자 1~9 → 각 숫자의 남은 개수 순으로 배치했습니다. 후원은 게임상 혜택을 주지 않습니다.

## 출시 전 연결할 항목

- 현재 하단 광고는 자리표시자입니다. AdMob 배너, 보상형 광고와 개인정보 동의 흐름은 아직 연결하지 않았습니다.
- 후원 코드에는 `com.dailygrid.sudoku.support.small`, `.medium`, `.large` 상품 ID가 설정돼 있습니다. App Store Connect와 Google Play Console에 동일 ID의 소비성 상품을 등록하고 테스트 계정으로 구매를 확인해야 합니다.
- SQLite 전환은 아직 하지 않았고 `shared_preferences` JSON을 사용합니다.
- 번역 키는 9개 언어에서 누락되지 않도록 넣었지만, 출시 전 현지 원어민 검수와 화면별 길이 검토가 필요합니다.
- 난이도 점수는 지원하는 논리 패턴 가중치에 기반한 초기 평가값입니다. 대규모 퍼즐 표본으로 난이도 경계와 생성 적합도를 보정해야 합니다.
- Android 디버그 APK와 서명 없는 iOS 기기 빌드는 성공했습니다. 현재 Xcode 환경에서 시뮬레이터 대상이 제공되지 않아 시뮬레이터 빌드/실행은 확인하지 못했습니다.

## 실행

```sh
flutter pub get
flutter run
```

## 검증

```sh
dart format lib test
flutter analyze
flutter test
flutter build apk --debug
flutter build ios --no-codesign
```

개발 단계는 [DEVELOPMENT_PLAN.md](DEVELOPMENT_PLAN.md)에 정리했습니다.
# sudoku
