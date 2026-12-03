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


### 앱 아이콘 전체 영역 활용 (2026-12-03, SPEC.md §24)

- [x] 기존 브랜드 색상·기호 유지, iOS/iPadOS 및 Android 런처 아이콘의 스도쿠 보드 확대.
- [x] Android API 26+ 적응형 아이콘 및 웹/PWA 아이콘 적용, 편집용 SVG 원본 유지.
- [x] 아이콘 PNG 크기·불투명 여부·리소스 참조 정적 검사.
- [ ] 실제 iPhone/iPad/Android 런처 마스크 및 스토어 빌드 검증.
