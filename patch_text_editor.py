#!/usr/bin/env python3
"""Daily Sudoku: Release 빌드의 명시적 테스트 광고 모드.

프로젝트 루트: python3 ~/Downloads/sudoku_release_test_ads_patch.py
--project PATH: 프로젝트 위치
--dry-run: 적용 가능 여부만 검사
--verify: 패치 적용 상태 확인 (실기기 확인과 별도)
이전 개발용 테스트 광고 패치가 없어도 적용 가능합니다.
테스트: flutter run --release --dart-define=ADMOB_TEST_MODE=true
스토어 제출: 테스트 플래그 생략 또는 ADMOB_TEST_MODE=false
Release 기본 실제 광고 ID, UMP, 네이티브 App ID 및 서명 설정 유지.
"""
import argparse
import difflib
import re
import subprocess
import sys
from pathlib import Path

DEMO = "ca-app-pub-3940256099942544"
DEMO_IDS = (
    DEMO + "/6300978111", DEMO + "/2934735716",
    DEMO + "/5224354917", DEMO + "/1712485313",
)
LIVE_IDS = (
    "ca-app-pub-9712392194582442/3166923960",
    "ca-app-pub-9712392194582442/9445090537",
    "ca-app-pub-9712392194582442/6691236005",
    "ca-app-pub-9712392194582442/7899220943",
)

DEMO_INIT = """  // Sample ad units are independent of the publisher's AdMob account.
  // This path is for local development only, never production traffic.
  Future<void> _startTestAds() async {
    if (!testMode ||
        !supported ||
        !bannerId.startsWith('ca-app-pub-3940256099942544/') ||
        !rewardId.startsWith('ca-app-pub-3940256099942544/')) {
      return;
    }
    _lastConsentAttempt = DateTime.now();
    privacyRequired = false;
    try {
      if (!_initialized) {
        await MobileAds.instance.initialize();
        _initialized = true;
      }
      ready = true;
      debugPrint('[AdMob TEST] SDK initialized. Sample IDs only.');
    } catch (error) {
      ready = false;
      debugPrint('[AdMob TEST] SDK initialization failed: $error');
    }
    notifyListeners();
  }

"""

PANEL = """import 'package:flutter/material.dart';
import '../services/ads/ad_service.dart';

/// Local developer diagnostics. This never modifies a puzzle or hint balance.
class AdTestPanel extends StatefulWidget {
  const AdTestPanel({required this.service, super.key});

  final AdService service;

  @override
  State<AdTestPanel> createState() => _AdTestPanelState();
}

class _AdTestPanelState extends State<AdTestPanel> {
  bool _busy = false;
  String? _result;

  Future<void> _run({required bool reward}) async {
    if (!AdService.testMode || _busy) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    String result;
    try {
      if (reward) {
        final earned = await widget.service.reward();
        result = earned
            ? '보상 콜백 수신 성공 (실제 게임 보상 없음)'
            : '보상 없음: 광고 로딩 실패 또는 시청 미완료';
      } else {
        await widget.service.start();
        result = widget.service.ready
            ? '테스트 광고 SDK 연결 완료'
            : 'SDK 연결 실패: 네트워크 및 실행 로그 확인';
      }
    } catch (_) {
      result = '테스트 광고 오류: 실행 로그 확인';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!AdService.testMode) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: widget.service,
      builder: (context, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.bug_report_outlined, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '광고 테스트 (개발용)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.service.ready
                    ? 'SDK 연결 완료 · Google 테스트 광고'
                    : 'SDK 연결 대기 중',
              ),
              const SizedBox(height: 4),
              const Text('배너: 화면 하단의 Test Ad 표시를 확인하세요.'),
              const Text('보상형: 아래 버튼으로 즉시 확인할 수 있습니다.'),
              const SizedBox(height: 12),
              if (_busy) const LinearProgressIndicator(),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: _busy || widget.service.ready
                        ? null
                        : () => _run(reward: false),
                    child: const Text('SDK 다시 연결'),
                  ),
                  FilledButton.tonal(
                    onPressed: _busy || !widget.service.ready
                        ? null
                        : () => _run(reward: true),
                    child: const Text('보상형 광고 테스트'),
                  ),
                ],
              ),
              if (_result != null) ...[
                const SizedBox(height: 8),
                Semantics(liveRegion: true, child: Text(_result!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
"""

OLD_TEST = """import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:daily_sudoku/app/ui/ad_test_panel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdService extends AdService {
  _FakeAdService({required this.earned}) {
    ready = true;
  }

  final bool earned;
  int calls = 0;

  @override
  Future<bool> reward() async {
    calls++;
    return earned;
  }
}

void main() {
  test('demo initialization is confined to development builds', () {
    expect(AdService.testMode, !kReleaseMode);
  });

  testWidgets('test reward callback reports success', (tester) async {
    final service = _FakeAdService(earned: true);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: AdTestPanel(service: service))),
    );
    await tester.tap(find.text('보상형 광고 테스트'));
    await tester.pumpAndSettle();
    expect(service.calls, 1);
    expect(find.text('보상 콜백 수신 성공 (실제 게임 보상 없음)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    service.dispose();
  });

  testWidgets('failed or incomplete ad reports no reward', (tester) async {
    final service = _FakeAdService(earned: false);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: AdTestPanel(service: service))),
    );
    await tester.tap(find.text('보상형 광고 테스트'));
    await tester.pumpAndSettle();
    expect(service.calls, 1);
    expect(
      find.text('보상 없음: 광고 로딩 실패 또는 시청 미완료'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    service.dispose();
  });
}
"""

OLD_README_SECTION = """## 광고 테스트 (앱 스토어 등록 전)

- 개발용: `flutter run --debug` 또는 실기기 `flutter run --profile`.
- Debug/Profile은 Google 공식 샘플 앱/배너/보상형 ID만 사용합니다.
- 개발용 SDK는 샘플 광고 전용 경로로 초기화합니다.
- 하단 배너에서 Test Ad 표시를 확인하고, 설정 > 광고 테스트 (개발용) > 보상형 광고 테스트에서 보상 콜백을 확인합니다.
- 테스트 버튼은 실제 게임 힌트/기록을 변경하지 않습니다. 실제 게임에서도 힌트 2회 소진 후 보상형 테스트 광고를 확인할 수 있습니다.
- 실패 시 Flutter/Xcode/Logcat의 `[AdMob TEST]` 로그와 네트워크 연결을 확인합니다.
- Release에서는 테스트 패널과 테스트 초기화 경로가 비활성화되며, 기존 실제 광고 ID 및 UMP 동의 처리가 유지됩니다. 배포용 빌드는 테스트 광고가 아닌 실제 광고 설정을 사용합니다.

"""

OLD_MODE_TEST = """  test('demo initialization is confined to development builds', () {
    expect(AdService.testMode, !kReleaseMode);
  });"""
NEW_MODE_TEST = """  test('demo mode honors an explicit release opt-in', () {
    const requested = bool.fromEnvironment('ADMOB_TEST_MODE');
    expect(AdService.forceTestAds, requested);
    expect(AdService.testMode, !kReleaseMode || requested);
    if (AdService.testMode) {
      expect(
        AdService.bannerId.startsWith('ca-app-pub-3940256099942544/'),
        isTrue,
      );
      expect(
        AdService.rewardId.startsWith('ca-app-pub-3940256099942544/'),
        isTrue,
      );
    }
  });"""
TEST = OLD_TEST.replace(OLD_MODE_TEST, NEW_MODE_TEST)

README_SECTION = """## 광고 테스트 (앱 스토어 등록 전)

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

"""

def need(condition, message):
    if not condition:
        raise ValueError(message)

def replace(text, old, new, label):
    if new in text:
        need(text.count(new) == 1, label + ": 중복 코드 발견")
        return text
    need(text.count(old) == 1, label + ": 예상 코드가 달라 중단합니다.")
    return text.replace(old, new, 1)

def base_service_patch(text):
    # Confirm both development fallback IDs and production IDs are present.
    for ident in DEMO_IDS + LIVE_IDS:
        need(ident in text, "AdService 광고 ID 확인 필요: " + ident)
    text = replace(
        text,
        "  static bool get configured => bannerConfigured || rewardConfigured;",
        "  static const bool testMode = !kReleaseMode;\n\n"
        "  static bool get configured => bannerConfigured || rewardConfigured;",
        "testMode",
    )
    text = replace(
        text,
        "    if (!configured || _consentResolved) return;",
        "    if (!configured || (testMode ? ready : _consentResolved)) return;",
        "start readiness",
    )
    text = replace(
        text,
        "    final task = _startConsent();",
        "    final task = testMode ? _startTestAds() : _startConsent();",
        "test initialization",
    )
    text = replace(
        text, "  Future<void> _startConsent() async {",
        DEMO_INIT + "  Future<void> _startConsent() async {", "demo SDK",
    )
    text = replace(
        text, "    if (!configured || _starting != null) return;",
        "    if (testMode || !configured || _starting != null) return;",
        "privacy options",
    )
    text = replace(
        text,
        "          onAdFailedToLoad: (_) => finish(false),",
        """          onAdFailedToLoad: (error) {
            if (testMode) {
              debugPrint(
                '[AdMob TEST] Reward load failed: ${error.code} ${error.message}',
              );
            }
            finish(false);
          },""",
        "reward log",
    )
    text = replace(
        text,
        "            _failures = 0;\n            setState(() => _loaded = true);",
        """            _failures = 0;
            if (AdService.testMode) {
              debugPrint('[AdMob TEST] Banner loaded.');
            }
            setState(() => _loaded = true);""",
        "banner loaded log",
    )
    text = replace(
        text,
        "        onAdFailedToLoad: (ad, error) => _onLoadFailure(ad),",
        """        onAdFailedToLoad: (ad, error) {
          if (AdService.testMode) {
            debugPrint(
              '[AdMob TEST] Banner load failed: ${error.code} ${error.message}',
            );
          }
          _onLoadFailure(ad);
        },""",
        "banner failure log",
    )
    # Fail closed if any important release rule is absent.
    for token in (
        "(!release || !id.startsWith('ca-app-pub-3940256099942544/'))",
        "ConsentInformation.instance.canRequestAds()",
        "ConsentInformation.instance.requestConsentInfoUpdate(",
        "if (!ready || !rewardConfigured || _rewardBusy) return false;",
        "onUserEarnedReward:",
        "finish(earned)",
        "nonPersonalizedAds: true",
    ):
        need(token in text, "기존 광고 동의/보상 정책 확인 필요: " + token)
    return text

def service_patch(text):
    # Base main or the earlier Debug/Profile-only patch.
    if "  static const bool testMode =" not in text:
        text = base_service_patch(text)
    for ident in DEMO_IDS + LIVE_IDS:
        need(ident in text, "AdService 광고 ID 확인 필요: " + ident)
    text = replace(
        text,
        "  static const bool testMode = !kReleaseMode;",
        "  static const bool forceTestAds = bool.fromEnvironment(\n"
        "    'ADMOB_TEST_MODE',\n"
        "    defaultValue: false,\n"
        "  );\n"
        "  static const bool testMode = !kReleaseMode || forceTestAds;",
        "Release opt-in",
    )
    text = replace(
        text,
        "  // Never request sample ad units in a release build.",
        "  // Only explicit test builds may request sample ad units in release.",
        "release comment",
    )

    # A forced test Release must select test units, even when other
    # ADMOB_* dart-defines contain production units.
    old_config = "release: kReleaseMode"
    new_config = "release: !testMode"
    if old_config in text:
        need(text.count(old_config) == 2 and new_config not in text,
             "배너/보상형 광고 준비 조건 확인 필요")
        text = text.replace(old_config, new_config)
    need(text.count(new_config) == 2, "테스트 광고 허용 설정 확인 필요")

    old_selector = r"\(\s*kReleaseMode(?=\s*\?)"
    new_selector = r"\(\s*!testMode(?=\s*\?)"
    if re.search(old_selector, text):
        text, count = re.subn(old_selector, "(!testMode", text)
        need(count == 4, "4개 광고 ID 선택 조건 확인 필요")
    need(len(re.findall(new_selector, text)) == 4,
         "4개 테스트 광고 ID 선택 조건 확인 필요")

    # Verify every selected branch still has the expected pair, preventing
    # an accidental real ad request in the explicit test mode.
    for key, live, demo in (
        ("ADMOB_ANDROID_BANNER", LIVE_IDS[0], DEMO_IDS[0]),
        ("ADMOB_IOS_BANNER", LIVE_IDS[1], DEMO_IDS[1]),
        ("ADMOB_ANDROID_REWARD", LIVE_IDS[2], DEMO_IDS[2]),
        ("ADMOB_IOS_REWARD", LIVE_IDS[3], DEMO_IDS[3]),
    ):
        pattern = (
            r"\(\s*!testMode\s*\?\s*const String\.fromEnvironment\(\s*'"
            + key + r"',\s*defaultValue:\s*'" + re.escape(live)
            + r"',\s*\)\s*:\s*'" + re.escape(demo) + r"'\)"
        )
        need(re.search(pattern, text), key + ": 실제/샘플 ID 선택 검증 실패")
    for token in (
        "testMode ? _startTestAds() : _startConsent()",
        "if (!testMode ||",
        "!bannerId.startsWith('ca-app-pub-3940256099942544/')",
        "!rewardId.startsWith('ca-app-pub-3940256099942544/')",
        "(!release || !id.startsWith('ca-app-pub-3940256099942544/'))",
        "ConsentInformation.instance.canRequestAds()",
        "ConsentInformation.instance.requestConsentInfoUpdate(",
        "if (!ready || !rewardConfigured || _rewardBusy) return false;",
        "onUserEarnedReward:",
        "finish(earned)",
        "nonPersonalizedAds: true",
    ):
        need(token in text, "기존 광고 동의/보상 정책 확인 필요: " + token)
    return text


def test_patch(text):
    return replace(text, OLD_MODE_TEST, NEW_MODE_TEST, "광고 모드 테스트")

def shell_patch(text):
    text = replace(text,
                   "import 'game_over_view.dart';",
                   "import 'ad_test_panel.dart';\nimport 'game_over_view.dart';",
                   "test panel import")
    text = replace(
        text,
        "      if (ads.privacyRequired)\n",
        "      if (AdService.testMode && AdService.supported)\n"
        "        AdTestPanel(service: ads),\n"
        "      if (ads.privacyRequired)\n",
        "settings test panel",
    )
    need("SudokuBanner(service: ads)" in text, "기존 하단 배너 확인 필요")
    need("active.grantRewardHint();" in text and "final earned = await ads.reward();" in text,
         "기존 게임 보상 처리 확인 필요")
    return text

def readme_patch(text):
    if README_SECTION in text:
        return text
    if OLD_README_SECTION in text:
        return text.replace(OLD_README_SECTION, README_SECTION, 1)
    need("## 광고 테스트 (앱 스토어 등록 전)" not in text,
         "README에 다른 광고 테스트 섹션이 있습니다.")
    return replace(text, "## 검증\n", README_SECTION + "## 검증\n", "README 광고 테스트")


def docs_patch(text):
    old = "- Debug/Profile: Google 공식 테스트 App/광고 단위 ID. Release: 실제 ID가 있는 광고 형식만 요청. 광고가 없거나 거절되어도 오프라인 게임 가능.\n"
    previous = (
        "- 앱 등록 전: flutter run --debug 또는 실기기 flutter run --profile. "
        "설정의 광고 테스트 (개발용)에서 보상형을 즉시 확인. "
        "SDK 초기화 오류/배너 로딩 실패는 [AdMob TEST] 로그 확인. "
        "Release는 기존 UMP 동의 처리 및 실제 광고만 사용하며 테스트 메뉴는 숨김.\n"
    )
    new = (
        "- Debug/Profile: Google 공식 테스트 App/광고 단위 ID. Release 기본값: 실제 광고 단위 및 UMP 동의 처리. "
        "광고가 없거나 거절되어도 오프라인 게임 가능.\n"
        "- Release 테스트: flutter run --release --dart-define=ADMOB_TEST_MODE=true. "
        "배너/보상형은 공식 샘플 광고 단위, 설정의 개발용 광고 테스트 메뉴 표시. "
        "네이티브 App ID는 기존 Release ID 유지. 스토어 제출 빌드에는 테스트 플래그를 생략하거나 false 사용.\n"
    )
    if new in text:
        return text
    if old + previous in text:
        return text.replace(old + previous, new, 1)
    return replace(text, old, new, "출시 문서")


def release_check_patch(text):
    # Reject an enabled/ambiguous test flag in a store-release JSON file.
    # The checker is not run for local test Release builds.
    return replace(
        text, "    platform = args.platform.upper()",
        """    if units.get("ADMOB_TEST_MODE") not in (None, False, "false"):
        errors.append("ADMOB_TEST_MODE: 스토어 제출용 광고 설정은 false 또는 키 생략")
    platform = args.platform.upper()""",
        "출시용 테스트 플래그 검사",
    )

def read(root, name):
    p = root / name
    need(not p.is_symlink() and p.resolve().is_relative_to(root),
         "심볼릭 링크 또는 외부 경로 수정 금지: " + name)
    return p.read_bytes().decode("utf-8")

def check_native(root):
    android = read(root, "android/app/build.gradle.kts")
    test_app = DEMO + "~3347511713"
    for pattern in (
        r'debug\s*\{[^}]*',
        r'matching\s*\{\s*it\.name\s*==\s*"profile"\s*\}\s*\.configureEach\s*\{[^}]*',
    ):
        need(re.search(pattern + re.escape('"' + test_app + '"'), android, re.S),
             "Android Debug/Profile 테스트 App ID 확인 필요")
    need("ca-app-pub-9712392194582442~3057957803" in android,
         "Android 실제 App ID 확인 필요")
    for mode in ("Debug", "Profile"):
        s = read(root, f"ios/Flutter/{mode}.xcconfig")
        need(re.findall(r"^[ \t]*ADMOB_APP_ID[ \t]*=[ \t]*(\S+)", s, re.M)
             == [DEMO + "~1458002511"], f"iOS {mode} 테스트 App ID 확인 필요")
    need("ca-app-pub-9712392194582442~1758172208" in
         read(root, "ios/Flutter/Release.xcconfig"), "iOS Release App ID 확인 필요")

def diff(path, old, new):
    before = [] if old is None else old.splitlines(keepends=True)
    after = new.splitlines(keepends=True)
    raw = difflib.unified_diff(before, after,
        fromfile="/dev/null" if old is None else "a/" + path,
        tofile="b/" + path)
    return "".join(line if line.endswith("\n") else
                   line + "\n\\ No newline at end of file\n" for line in raw)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--dry-run", action="store_true")
    group.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    root = args.project.resolve()
    need(re.search(r"^name:\s*daily_sudoku\s*$", read(root, "pubspec.yaml"), re.M),
         "Daily Sudoku 프로젝트 루트에서 실행해 주세요.")
    check_native(root)
    transforms = {
        "lib/app/services/ads/ad_service.dart": service_patch,
        "lib/app/ui/app_shell.dart": shell_patch,
        "README.md": readme_patch,
        "docs/STORE_RELEASE.md": docs_patch,
        "tool/check_release.py": release_check_patch,
    }
    changes = {}
    for path, fn in transforms.items():
        old = read(root, path)
        if "\r\n" in old:
            new = fn(old.replace("\r\n", "\n")).replace("\n", "\r\n")
        else:
            new = fn(old)
        if old != new:
            changes[path] = (old, new)
    panel_path = "lib/app/ui/ad_test_panel.dart"
    if (root / panel_path).exists():
        panel = read(root, panel_path)
        for token in ("class AdTestPanel ", "AdService.testMode", "widget.service.reward()"):
            need(token in panel, "기존 광고 시험 메뉴 확인 필요: " + token)
    else:
        changes[panel_path] = (None, PANEL)

    test_path = "test/widget/ad_test_panel_test.dart"
    if (root / test_path).exists():
        old = read(root, test_path)
        new = test_patch(old.replace("\r\n", "\n"))
        if "\r\n" in old:
            new = new.replace("\n", "\r\n")
        if old != new:
            changes[test_path] = (old, new)
    else:
        changes[test_path] = (None, TEST)
    if not changes:
        print("OK: Release 테스트 광고 패치 적용 완료 상태.")
        return 0
    print("변경 대상:")
    for path in changes:
        print(" -", path)
    if args.verify:
        print("FAIL: 추가 적용 필요.")
        return 1
    patch = "".join(diff(path, old, new) for path, (old, new) in changes.items())
    cmd = ["git", "apply", "--whitespace=nowarn"]
    for dry in (True, False):
        if not dry and args.dry_run:
            print("OK: dry-run 완료. 파일 변경 없음.")
            return 0
        res = subprocess.run(cmd + (["--check"] if dry else []) + ["-"],
                             input=patch.encode("utf-8"), cwd=root, capture_output=True)
        need(res.returncode == 0, res.stderr.decode("utf-8", errors="replace"))
    print("OK: Release에서도 명시적 테스트 광고 플래그 지원 완료.")
    print("실행: flutter run --release --dart-define=ADMOB_TEST_MODE=true")
    print("설정 > 광고 테스트 (개발용) > 보상형 광고 테스트")
    print("검증: flutter analyze / flutter test test/widget/ad_test_panel_test.dart")
    print("스토어 제출: 테스트 플래그 생략 또는 false. 기본 실제 광고·UMP 설정 유지.")
    return 0

if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, AttributeError) as error:
        print("FAIL:", error, file=sys.stderr)
        sys.exit(1)
