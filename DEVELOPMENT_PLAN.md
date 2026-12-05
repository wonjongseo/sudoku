# 개발 계획 — 1.1.1 안정화

[x] 코드 또는 문서 반영. [ ] 실제 환경/운영 검증 필요.
순수 Dart 검증은 Dart 3.10.8에서 실제 수행. Flutter SDK 전체 의존성 준비가
실행 환경의 보안 제한으로 중단되어 Flutter 테스트, Android/iOS 빌드는 미실행.

## Phase 1 — 기본 스도쿠 MVP

- [x] 기존 Flutter Android/iOS / GetX 기반 기능 유지
- [x] SQLite v2 비파괴 인덱스 업그레이드 및 SharedPreferences 1차 마이그레이션
- [x] 쓰기 순서 직렬화, 타이머, 자동 저장, 일시정지, 선택 칸/메모 복구
- [x] Undo/Redo에서 보드만 복원; 오답, 힌트, 광고 보상, 경과 시간은 반환하지 않음
- [x] 유일 해답 검증, 비트마스크 탐색, 엄격한 일반/데일리 난이도, 검증된 오프라인 fallback
- [x] 난이도별 100개(총 400개) 목표 점수/단서 수/유일 해답 및 추가 96개 제한 생성 검증
- [ ] 전체 Flutter analyze/test 및 실제 모바일 SQLite 업그레이드 확인
- [ ] 원어민 및 기기 화면 검수

## Phase 2 — 차별화 기능

- [x] Locked Candidates, Naked Pair, Hidden Pair 실제 후보 제거와 점수 반영
- [x] 타임머신, 결과 기록 리플레이, 이전 기록의 손상된 리플레이 방어
- [x] 승률, 최근 10개 성공 시간 추세, 난이도별 그래프 및 더 보기
- [x] UTC 데일리 달력(월 이동), 연속 성공 일수, 데일리 오답 제한
- [x] 유일 해답 검증을 거친 퍼즐 코드·QR 가져오기/내보내기
- [x] 반응형 세로/가로 게임판, 숫자+잔여 수 키패드, 접근성 라벨, 다크 모드, 색약 팔레트, RGB 배경색
- [x] 앱 진입점/테마/번역/게임 화면 파일 분리, 새 문구 9개 언어
- [ ] 접근성·카메라 QR 실제 기기 확인 및 네이티브 번역 검수

## Phase 3 — 수익화

- [x] 후원 소비성 결제 및 구매 취소/대기/실패 처리, 구매 이벤트 순서 보강
- [x] AdMob 배너 재시도, 보상형 광고, UMP 동의/재시도 및 개인정보 설정
- [x] 힌트 공개 전에 차감/저장; 취소·Undo로 환불되지 않음, 광고 보상 1회당 추가 1회
- [x] Debug/Profile 테스트 ID, Release 실제 ID 분리; 실제 광고 단위 미지정 시 운영 광고 비활성
- [ ] 스토어 상품/광고 단위 등록, 동의 메시지 설정 및 SDK 실기기 시험

## Phase 4 — 출시 준비

- [x] Android 릴리스 서명 구분, iOS 광고·카메라 및 Profile 설정
- [x] 앱 아이콘, 개인정보 안내/정책 초안, 스토어 설명 초안, 출시 체크리스트
- [x] 출시 입력 검사 스크립트 및 GitHub Actions 품질/Android 빌드, 선택 iOS 빌드
- [x] 추가 단위/위젯 테스트 코드 작성
- [ ] CI 실행, 실제 Flutter 컴파일·Android/iOS 빌드 및 시뮬레이터 실행 검증
- [ ] 실기기·다양한 화면·접근성 검증
- [ ] Android/iOS 스토어 상품 등록, 테스트 결제, 심사
- [ ] 개인정보 처리방침 운영자 정보/URL 확정, 원어민 검수

자세한 체크리스트: docs/STORE_RELEASE.md

## Phase 5~8 — 차기 제품 로드맵 (일부 구현, 검증 대기)

상세 사양·우선순위·플랫폼별 수락 조건은 [SPEC.md](SPEC.md)의 §13 및 §19를 기준으로 한다. 아래는 승인 전 제안 체크리스트이며 기존 Phase 1~4의 검증을 생략하지 않는다.

- [ ] Phase 5: RET-01~05, NAT-01 외부 진입 라우팅/상태 스냅샷, NAT-02 iOS/Android 홈 위젯·앱 단축어. 기본 대화면 검증.
- [ ] Phase 6: 논리 풀이 교실, 기술별 연습, Quick Sudoku, NAT-03 독립적인 한 칸 미니 퀴즈 위젯.
- [ ] Phase 7: 월간 성취/통계/공유 카드/백업, NAT-04 외부 공유 메뉴 수신 및 검증.
- [ ] Phase 8: NAT-05 잠금화면·빠른 제어, NAT-06 watchOS/Wear OS, NAT-07 대화면 확장, 필요 시 NAT-08 선택형 게임 세션 상태. NAT-09~10은 추가 승인 필요.
- [ ] 각 구현별 실제 OS/기기 가용성, 서명, 네이티브 테스트 및 Flutter 회귀 테스트. 코드·개발 단계 변경과 같은 브랜치에서 SPEC.md 갱신.


### 네이티브 성장 묶음 — 코드 반영 내역

- [x] SQLite v3 일반/UTC 날짜별 데일리 저장 슬롯, 비파괴 이관 코드.
- [x] Flutter 공통 외부 진입 경로 및 최소 상태 스냅샷.
- [x] iOS WidgetKit + App Shortcuts + 잠금화면 accessory widgets, Android RemoteViews + launcher shortcuts.
- [x] 학습 화면과 하루 한 칸 4×4 미니 문제, 지원 위젯 직접 답 선택.
- [x] iOS 공유 확장 및 Android 공유 수신, SDK1/QR 및 OCR 텍스트 편집/검증.
- [x] watchOS 선택 타깃 / Wear OS 별도 모듈과 미니 결과 전달 코드.
- [x] 넓은 화면의 외장 키보드 조작.
- [ ] Flutter analyze/test 및 iOS/Android/Wear 실제 SDK 빌드·서명·실기기 실행; watchOS Runner embed/배포 검증.
- [x] 선택형 데일리 알림, 별도 빠른 스도쿠, 월간/주간 목표와 업적, 기록 필터 및 결과 이미지 공유 코드.
- [ ] 기술별 학습/추천, 온보딩 전체, 고급 통계/백업, 재도전 즐겨찾기, OCR 격자 복원, Control Widget·워치 Tile/Complication 등 나머지 요구사항. 실험용 기능은 사양 승인 범위대로 보류.

정확한 현재 범위, 설정, 데이터 계약, 검증 명령은 `SPEC.md` §21을 참조한다. 위 체크는 소스 적용 여부이지 테스트 통과가 아니다.

### 다국어 지원 및 Android 호환성 (2026-12-02, SPEC.md §23)

- [x] 기존 9개 언어에 신규 Flutter/네이티브/테스트 광고 문구 81개 추가 및 지역별 언어 해석.
- [x] Android 앱/Wear 리소스 및 iOS Runner/Widget/Share/Watch의 현지화 연결, 앱 설정과 동적 네이티브 표시의 언어 동기화.
- [x] API 23 호환 날짜/알림 조회, Wear 릴리스 서명 설정 공유, MethodChannel 정리.
- [x] 번역 생성·정적 검사 및 언어 해석 회귀 테스트 코드 추가. 생성 리소스 검사 통과.
- [ ] Flutter analyze/test, Android phone/Wear 및 iOS 타깃 컴파일, 실기기 언어/화면 검수 및 실제 서명/광고 테스트. 현 작업 환경에서 모바일 SDK 사용 불가.

### 버그 신고 및 문의 (2026-12-03, SPEC.md §24)

- [x] 설정의 버그 신고/문의하기 메뉴 및 9개 언어 양식, 메일 앱 연결과 복사 대체 경로 구현.
- [x] 고정 문의 수신자, 사용자 직접 발송 및 개인정보 자동 수집 없음, 기존 네이티브 채널 사용.
- [x] 메일 URI와 번역 키 회귀 테스트 코드 추가.
- [ ] Flutter analyze/test 및 iOS/Android 실기기 메일 작성·취소·실패·복사 검증.

### 잔여 기능 대응 1차 (SPEC.md §25)

- [x] 첫 실행 가이드, 기술별 예제 탐색 및 기록 기반 난이도 추천 코드.
- [x] 기간 필터, 누적 시간, 월간 완주, 재도전 및 즐겨찾기 코드.
- [x] 3종 숫자 스타일, OS 효과음, 4×4/6×6 독립 연습 코드.
- [ ] Flutter analyze/test, 기존 기능 전체 회귀, 성능, 실기기 검증.
- [ ] 공유 확장, 사진 격자 OCR, 나머지 네이티브 타깃 확장 및 기타 선택 기능 (SPEC.md §25.4).
- [x] 게임 데이터 파일 내보내기/병합 복원, 위젯 진행률/주간 완료, Android 빠른 설정 타일 코드.
- [ ] 백업·네이티브 신규 코드 빌드/단위/파일 선택 실기기 검증; 나머지 네이티브 확장 및 사양 §25의 잔여 범위.
- [x] Swordfish 및 학습 숫자 직접 선택 코드, 후보 패턴 테스트 추가.
- [ ] 기존 난이도 회귀 및 추가 논리 기법 실제 퍼즐 검증.

- [x] 9×9 대각선 연습 및 iOS 18+ Control Widget 코드, 첫 실행 가이드 등장 효과.
- [ ] 변형 퍼즐·제어센터 빌드 및 검증, 나머지 미구현 범위 SPEC.md §25.4 참조.


## 추가 승인 범위 — 성장 및 플랫폼 확장 (SPEC §26)

- [x] 무한 도전·타임어택 독립 슬롯과 결과 분류, 추천 난이도 진입.
- [x] 주간·월간 목표, 12~1월 시즌 목표 일부, 퍼즐 제작 및 친구 코드 공유.
- [x] 숫자 우선, 완료 숫자 비활성 설정, 집중 모드, 손 배치, 격자선, 개인 최고 기록 연출, 개별 이벤트 효과음.
- [x] 오답 셀 히트맵, 단계별 힌트, 월간 달력 PNG 공유.
- [x] 배너 제거 비소모성 IAP 코드와 구매 복원, 로컬 권한 캐시 (실제 상품 등록·검증은 미완료).
- [x] 정렬된 사진 OCR 셀 매핑 및 81칸 편집·유일해 검증 경로 (원근·회전 보정은 미완료).
- [x] 동일 Wi-Fi 방 코드 기반 1:1 대전 코드 (Bluetooth 및 실제 네트워크 검증은 미완료).
- [x] Live Activity, Apple Watch 내장 및 Complication, Wear OS Tile 소스와 프로젝트/Gradle 설정.
- [x] 신규 35문구 9개 언어 및 iOS 로컬 네트워크 권한 번역.
- [ ] 전체 Flutter analyze/test 및 Android/iOS/Wear/Watch 빌드, 성능 및 회귀 검증.
- [ ] OCR 원근/회전 보정과 인식 정확도, 세부 성장 그래프·기술별 약점, 시즌 테마와 영구 업적, 추가 스마트 난이도 로직.
- [ ] iPad/폴더블/Mac/Chromebook 전용 최적화 및 Bluetooth 대전. App Clip/iMessage는 2026-12-05 타깃·빌드 항목을 아래 최신 절에서 갱신.
- [ ] 앱 스토어 링크, Watch 아이콘·서명·App Group, 상품 등록 및 결제/복원·환불 정책 검증.

[x]는 코드 반영만 뜻하며 새 기능 전체의 정상 작동 보장이 아니다. SPEC §26의 제한과 미구현 범위를 우선한다.

## 2026-12-03 — 전문 스도쿠 승인 범위 (§27)

- [x] Killer/Jigsaw/Samurai/16×16 생성 및 유일해 검사, 독립 플레이·저장·메모·Undo·키보드·접근성·선택형 오답 규칙 코드
- [x] 맞춤/계절 퍼즐, 개인 난이도 추천 보강, 실패 기록 필터/재도전, 성장 통계/행동 분석, 계절 업적 및 테마 보관 코드
- [x] iOS/Android 사진 원근 보정/회전 후보 및 수동 검수 경로
- [x] 로컬 방 발견/인증 암호화, 플랫폼 구매 권한 재확인 코드
- [x] 선택적 iCloud 병합 경로/entitlement 템플릿, 대화면 안전 영역, Watch 아이콘 자산, 신규 46키 9개 언어
- [x] 신규 전문 엔진 및 학습 로직 테스트 작성
- [ ] P0: 실제 Flutter analyze/test, Android/iOS/Watch/Wear 컴파일 및 전체 회귀/성능 측정, 난이도·유일해 대규모 표본, OCR 정확도 검증
- [ ] iCloud 컨테이너 등록/서명 후 동기화 시험, 구매 등록 및 실제 환불·복원 확인, Wi-Fi 실기기/보안 검증
- [ ] Bluetooth 직접 대전, 전용 macOS 타깃, iPad/폴더블/Chromebook 레이아웃 완성 및 접근성 실기기 검증
- [ ] App Clip, iMessage, Game Center, Google Play Games 실제 기능·타깃 및 외부 설정
- [ ] 전문 모드 난이도 분류, 기록/백업 통합, 상세 풀이 능력 평가 검증

이번 브랜치에서는 실행 환경의 SDK 부재로 신규 테스트를 실행하지 못했다. 체크 항목은 소스 반영 여부에 한정한다. 미구현 항목은 승인된 범위에서 삭제하지 않는다.


## 2026-12-04 — 컴파일/Bundle ID 정정 (§28)

- [x] `local_store.dart`의 백업 즐겨찾기 검증 정규식 파싱 오류 및 중복 코드 제거 (CI 로그 확인).
- [x] iOS 본체/확장/Watch Bundle ID와 App Group/iCloud 참조를 `com.wonjongseo.sudoku` 기준으로 정정. Android applicationId 및 기존 광고·상품 ID 유지.
- [ ] 전체 Dart 포맷/분석/테스트 및 iOS·Android·Watch·Wear 빌드, Apple Developer capability/서명 재확인.

## 잔여 기능 보완 (§29)
- [x] 미니 변형별 저장/복원, 대전 상대 이동 검증 및 로컬 결과 기록, iCloud foreground 자동 병합 설정.
- [ ] 실제 빌드 및 신규 기능 회귀 검증, 플랫폼 미구현 항목 SPEC §29 참조.

## 2026-12-05 — 한국어 하드코딩 정리 (§30)
- [x] 직접 조회한 런타임 소스 검사, 난이도 한국어 getter 제거, 언어 이름 카탈로그 통합.
- [x] 9개 언어 카탈로그 및 현지화 단위 테스트, 추적 파일 한국어 검사 도구와 독립 CI 추가.
- [x] 전체 추적 파일 CI 검사 성공 (47480160847): 94개/13,993줄, 한국어 하드코딩 0건, 번역 생성물 58개 일치.
- [ ] Flutter analyze/test 및 실제 9개 언어 화면 전환 검증.


## 2026-12-05 — 계정 없는 체험·메시지 공유 및 통합 검증

- 오프라인 App Clip 체험 타깃 `com.wonjongseo.sudoku.SudokuClip` 추가: 매일 한 칸 4×4, 저장된 하루 완료, 로그인·광고·결제·서버 불필요. Apple 기본 App Clip 링크/스토어 연결 및 개발자 계정 capability/프로비저닝 설정은 App Store Connect에서 완료해야 한다.
- iMessage 공유 확장 추가: SQLite 스냅샷에 공개 가능한 SDK1 퍼즐 코드를 싣고, 사용자가 메시지 입력창에 삽입한 뒤 직접 전송한다. 수신자는 코드 문자열을 앱에서 가져와 재사용 가능. 사용자 퍼즐 판독·리플레이형 메시지 미구현.
- 전문 변형 및 4×4/6×6/대각선 연습 저장을 SQLite 원본에 이전. 백업 v2에는 허용된 연습 슬롯과 퍼즐 데이터를 포함하며 v1 읽기 호환, 검증 후 원자 병합, 구매 권한 제외. 손상된 로컬 연습 저장은 그대로 보존하고 내보내기에서는 제외한다.
- Wear OS Tile의 Guava 의존성 보완. 전문가 퍼즐 4종 유일해/제약 검증기와 CI 단계 추가. 난이도 4×100, 전문가 4×100, 엔진 4×100 표본을 실행한다.
- 검증: Flutter analyze 통과, Flutter 자동 테스트 92개 통과, Android phone+Wear APK 및 debug AAB 빌드 통과, 9개 언어 및 하드코딩 검사 통과. App Clip/iMessage는 generic iOS device SDK 개별 빌드 통과. Runner 통합 로컬 빌드는 Watch asset compile에 필요한 watchOS Simulator runtime이 현재 Xcode 환경에 없어 실패했다(대상 산출물 중복/cycle 오류는 해결). macOS Flutter 앱 debug 빌드 통과. IAP/광고/리마인더의 macOS 제공은 없음. Apple 확장 서명·스토어 및 OS 실기기 배포 검증은 별도.
- Game Center/Play Games 기능은 승인 범위에 포함. 보유 계정이나 서버 비용은 차단 요인이 아니다. 기존 스토어 등록 앱의 서비스 활성화, 업적·리더보드 정의, Play Games 게임 서비스/OAuth 연결값은 콘솔에서 확인이 필요하다. 계정 콘솔에 접근할 수 없는 현재 환경에서 설정/ID/순위 기준을 읽지 못해 임의로 만들지 않고 연결 전제조건으로 남긴다. App Clip 기본 경험과 호출 도메인 또한 App Store Connect 설정/실서명이 필요하며 새 호스팅을 전제하지 않는다.

### 계정 없는 Apple 체험·공유 통합 (2026-12-05)

- [x] App Clip 오프라인 일일 미니 퍼즐 앱 타깃과 직접 실행 scheme
- [x] iMessage 퍼즐 코드 작성 확장, 앱 snapshot 기반, 사용자가 직접 전송
- [x] 전문/미니 변형 SQLite 저장 이관 및 검증된 v2 백업, v1 가져오기 호환
- [x] Wear OS Guava 의존성, 전문 퍼즐 400 표본 검증 도구, CI 실행 연결
- [ ] 기존 Apple/Google 개발자 콘솔에서 서비스 활성화, 업적/리더보드·순위 정의, Play Games/OAuth 연결값 확인 후 코드 연결
- [ ] App Store Connect App Clip 기본 경험/호출 URL·기존 보유 도메인/프로비저닝 및 메시지 확장 배포 검수
- [ ] Play Console의 기존 앱/게임 프로젝트에 Play Games 서비스 및 OAuth 클라이언트 연결 후 검증
- [x] iOS Runner에 App Clip/Message 타깃 내장, Widget/Share/Watch 기존 embed 유지, generic iOS device SDK 개별 컴파일 (2026-12-05 재검증; 통합 Runner 로컬 빌드는 watchOS Simulator runtime 부재로 미확인)
- [ ] Apple 확장 실기기 서명·아카이브 및 App Store Connect 호출 도메인/기본 경험 설정
- [x] Mac debug 앱 컴파일, Android debug APK·debug AAB 빌드
- [ ] Watch/Wear 실기기, OS 공유 흐름, 스토어 샌드박스 검증
