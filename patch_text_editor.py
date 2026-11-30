#!/usr/bin/env python3
"""Daily Sudoku: Android AdMob 배너 연결 (Python 3, Git 필요).

프로젝트 루트에서 실행. 이전 iOS 광고 패치 적용 여부와 무관하게 동작.
기존 iOS 광고 ID, 게임 데이터, 서명 설정은 유지합니다.
--dry-run: 변경 미리보기, --verify: 적용 상태 확인, --project: 프로젝트 경로.
Git commit, push, 빌드, 광고 호출은 실행하지 않습니다.
"""
import argparse
import difflib
import json
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

APP_ID = "ca-app-pub-9712392194582442~3057957803"
BANNER_ID = "ca-app-pub-9712392194582442/3166923960"
TEST_PUBLISHER = "ca-app-pub-3940256099942544"
TEST_APP = TEST_PUBLISHER + "~3347511713"
TEST_BANNER = TEST_PUBLISHER + "/6300978111"
TEST_REWARD = TEST_PUBLISHER + "/5224354917"

CONFIG = """  // Initialize when at least one ad format is available.
  // Never request sample ad units in a release build.
  static bool get configured => bannerConfigured || rewardConfigured;

  static bool get bannerConfigured =>
      supported && isUnitUsable(bannerId, release: kReleaseMode);

  static bool get rewardConfigured =>
      supported && isUnitUsable(rewardId, release: kReleaseMode);

  @visibleForTesting
  static bool isUnitUsable(String id, {required bool release}) =>
      RegExp(r'^ca-app-pub-[0-9]+/[0-9]+$').hasMatch(id) &&
      (!release || !id.startsWith('ca-app-pub-3940256099942544/'));
"""

CHECK_OLD = '''        if not valid_ad_id(units.get(key), "/"):
            errors.append(f"{key}: 실제 광고 단위 ID 필요")'''
CHECK_IOS = '''        value = units.get(key)
        # iOS can ship with the registered banner alone. A missing rewarded
        # ID means the optional extra-hint ad is disabled.
        if args.platform == "ios" and kind == "REWARD" and value in (None, ""):
            continue
        if not valid_ad_id(value, "/"):
            errors.append(f"{key}: 실제 광고 단위 ID 필요")'''
CHECK_NEW = '''        value = units.get(key)
        # Banner-only releases are supported on either mobile platform.
        if kind == "REWARD" and value in (None, ""):
            continue
        if not valid_ad_id(value, "/"):
            errors.append(f"{key}: 실제 광고 단위 ID 필요")'''
APP_CHECK_OLD = '''        app_id = os.environ.get("ORG_GRADLE_PROJECT_ADMOB_APP_ID", "")'''
APP_CHECK_NEW = r'''        # Honor the build override; otherwise read the release App ID
        # from Gradle so this checker and the built manifest agree.
        app_id = os.environ.get("ORG_GRADLE_PROJECT_ADMOB_APP_ID")
        if app_id is None:
            try:
                gradle = (ROOT / "android/app/build.gradle.kts").read_text(encoding="utf-8")
                match = re.search(
                    r'providers\.gradleProperty\("ADMOB_APP_ID"\)\.orElse\("([^"]+)"\)',
                    gradle,
                )
                app_id = match.group(1) if match else ""
            except OSError:
                app_id = ""'''

TEST = """import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android production banner is usable without rewarded ID', () {
    expect(
      AdService.isUnitUsable(
        'ca-app-pub-9712392194582442/3166923960',
        release: true,
      ),
      isTrue,
    );
    expect(AdService.isUnitUsable('', release: true), isFalse);
  });

  test('Android test ad units cannot run in release', () {
    for (final id in [
      'ca-app-pub-3940256099942544/6300978111',
      'ca-app-pub-3940256099942544/5224354917',
    ]) {
      expect(AdService.isUnitUsable(id, release: true), isFalse);
      expect(AdService.isUnitUsable(id, release: false), isTrue);
    }
  });

  test('An AdMob App ID is not an ad unit ID', () {
    expect(
      AdService.isUnitUsable(
        'ca-app-pub-9712392194582442~3057957803',
        release: true,
      ),
      isFalse,
    );
  });
}
"""

def need(condition, message):
    if not condition:
        raise ValueError(message)

def replace_one(text, old, new, label):
    if new in text:
        need(text.count(new) == 1, f"{label}: 중복 코드 발견")
        return text
    need(text.count(old) == 1, f"{label}: 예상 코드가 달라 자동 수정 중단")
    return text.replace(old, new, 1)

def patch_service(text):
    # Replace only the configuration block, not consent or ad lifecycle logic.
    start = text.index("  static bool get configured =>")
    end = text.index("  static bool get supported =>", start)
    previous = text[start:end]
    need(
        "bannerId" in previous and ("rewardId" in previous),
        "AdService 광고 구성 코드 확인 필요",
    )
    # Strip only the immediately preceding comment describing old gating.
    lines = text[:start].splitlines(keepends=True)
    while lines and lines[-1].lstrip().startswith("//"):
        lines.pop()
    text = "".join(lines) + CONFIG + text[end:]

    def unit(text, key, target, official_test):
        pattern = r"('" + key + r"',\s*defaultValue:\s*')([^']*)(')"
        matches = list(re.finditer(pattern, text))
        need(len(matches) == 1, f"{key}: 예상 Dart 정의 없음")
        # Existing real reward ID is preserved, since the user supplied no new
        # rewarded ID. Never retain the old Google sample as release fallback.
        old = matches[0].group(2)
        if key.endswith("_REWARD") and is_live_unit(old):
            target = old
        need(
            old in (target, official_test, "", "REPLACE_ME") or
            (key.endswith("_BANNER") and is_live_unit(old)),
            f"{key}: 기존 설정 확인 필요",
        )
        return re.sub(pattern, lambda m: m[1] + target + m[3], text, count=1)

    text = unit(text, "ADMOB_ANDROID_BANNER", BANNER_ID, TEST_BANNER)
    text = unit(text, "ADMOB_ANDROID_REWARD", "", TEST_REWARD)
    text = replace_one(text, "    if (!ready || _rewardBusy) return false;",
                       "    if (!ready || !rewardConfigured || _rewardBusy) return false;",
                       "reward()")
    old_retry = "    if (!mounted || !widget.service.ready || _retry != null) return;"
    new_retry = """    if (!mounted ||
        !widget.service.ready ||
        !AdService.bannerConfigured ||
        _retry != null) {
      return;
    }"""
    # Prior iOS patch may use a trailing unbraced return.
    if "    if (!mounted || !widget.service.ready || _retry != null) return;" not in text:
        pattern = r"    if \(!mounted\s*\|\|\s*!widget\.service\.ready\s*\|\|\s*!AdService\.bannerConfigured\s*\|\|\s*_retry != null\)\s*(?:\{\s*return;\s*\}|return;)"
        text, n = re.subn(pattern, lambda _: new_retry, text)
        need(n == 1, "배너 재시도 조건 확인 필요")
    else:
        text = replace_one(text, old_retry, new_retry, "banner retry")
    text = replace_one(text, "    if (!widget.service.ready) {",
                       "    if (!widget.service.ready || !AdService.bannerConfigured) {",
                       "banner update")
    for test in (TEST_BANNER, TEST_REWARD):
        need(test in text, "Android 개발용 테스트 ID 누락")
    return text

def patch_gradle(text):
    pattern = r'(providers\.gradleProperty\("ADMOB_APP_ID"\)\.orElse\(")([^"]+)("\)\.get\(\))'
    text, count = re.subn(pattern, lambda m: m[1] + APP_ID + m[3], text)
    need(count == 1, "Gradle: 예상 앱 ID 설정 없음")
    # Verify that both development build types still explicitly override it.
    for typ in (
        r'debug\s*\{[^}]*',
        r'matching\s*\{\s*it\.name\s*==\s*"profile"\s*\}\s*\.configureEach\s*\{[^}]*',
    ):
        need(re.search(typ + re.escape('"' + TEST_APP + '"'), text, re.S),
             "Gradle Debug/Profile 테스트 App ID 확인 필요")
    return text

def patch_checker(text):
    if CHECK_NEW not in text:
        old = CHECK_IOS if CHECK_IOS in text else CHECK_OLD
        text = replace_one(text, old, CHECK_NEW, "출시 검사: 광고 단위")
    return replace_one(text, APP_CHECK_OLD, APP_CHECK_NEW, "출시 검사: Android App ID")

def is_live_unit(value):
    return (
        isinstance(value, str)
        and not value.startswith(TEST_PUBLISHER + "/")
        and re.fullmatch(r"ca-app-pub-[0-9]+/[0-9]+", value) is not None
    )

def patch_json(text):
    obj = json.loads(text)
    need(isinstance(obj, dict), "광고 JSON은 객체여야 함")
    old_reward = obj.get("ADMOB_ANDROID_REWARD")
    obj["ADMOB_ANDROID_BANNER"] = BANNER_ID
    if not is_live_unit(old_reward):
        need(old_reward in (None, "", "REPLACE_ME", TEST_REWARD),
             "Android 보상형 광고 단위가 예상 형식이 아님")
        obj["ADMOB_ANDROID_REWARD"] = ""
    return json.dumps(obj, indent=2, ensure_ascii=False) + "\n"

def patch_docs(text):
    lines = text.splitlines(keepends=True)
    for i, line in enumerate(lines):
        if line.startswith("- Debug/Profile: Google 공식 테스트"):
            lines[i] = ("- Debug/Profile: Google 공식 테스트 App/광고 단위 ID. "
                        "Release: 실제 ID가 있는 광고 형식만 요청. "
                        "광고가 없거나 거절되어도 오프라인 게임 가능.\n")
        elif line.startswith("- AdMob Console에서 플랫폼별 App ID,"):
            lines[i] = ("- AdMob Console에서 플랫폼별 App ID, banner 및 동의 메시지 등록. "
                        "rewarded unit은 보상형 광고가 필요한 경우 추가.\n")
        elif line.startswith("- Android: 빌드 시 환경변수") or line.startswith("- Android: 실제 앱 ID"):
            lines[i] = ("- Android: 실제 앱 ID는 android/app/build.gradle.kts, 실제 배너 ID는 "
                        "AdService의 Release 기본값에 반영. "
                        "ORG_GRADLE_PROJECT_ADMOB_APP_ID로 앱 ID를 덮어쓸 수 있음.\n")
        elif line.startswith("1. cp tool/admob.release.example.json"):
            lines[i] = ("1. cp tool/admob.release.example.json admob.release.json 후 "
                        "출시 플랫폼의 배너 ID 확인. 보상형 ID가 없으면 빈 문자열로 유지.\n")
        elif line.startswith("2. Android: ORG_GRADLE_PROJECT_ADMOB_APP_ID"):
            lines[i] = ("2. Android: build.gradle.kts의 실제 App ID 확인 및 "
                        "android/key.properties 작성. Debug/Profile은 테스트 ID 유지.\n")
    result = "".join(lines)
    need("실제 앱 ID는 android/app/build.gradle.kts" in result, "출시 문서 Android 광고 항목 확인 필요")
    return result

def unified(path, old, new):
    before = [] if old is None else old.splitlines(keepends=True)
    after = new.splitlines(keepends=True)
    raw = difflib.unified_diff(
        before, after, fromfile="/dev/null" if old is None else f"a/{path}",
        tofile=f"b/{path}", n=3,
    )
    result = []
    for line in raw:
        if line.endswith("\n"):
            result.append(line)
        else:
            result.extend([line + "\n", "\\ No newline at end of file\n"])
    return "".join(result)

def read_file(root, path):
    p = root / path
    need(not p.is_symlink(), f"심볼릭 링크 파일은 수정하지 않음: {path}")
    return p.read_bytes().decode("utf-8")

def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--dry-run", action="store_true")
    modes.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    root = args.project.resolve()
    need((root / "pubspec.yaml").is_file(), "Flutter 프로젝트 루트에서 실행해 주세요.")
    need(re.search(r"^name:\s*daily_sudoku\s*$",
                   read_file(root, "pubspec.yaml"), re.M),
         "Daily Sudoku 프로젝트가 아닙니다.")
    manifest = ET.fromstring(read_file(root, "android/app/src/main/AndroidManifest.xml"))
    attr = "{http://schemas.android.com/apk/res/android}"
    need(any(e.get(attr+"name") == "com.google.android.gms.ads.APPLICATION_ID"
             and e.get(attr+"value") == "${adMobAppId}"
             for e in manifest.findall("application/meta-data")),
         "AndroidManifest.xml AdMob placeholder 확인 필요")
    need(any(e.get(attr+"name") == "android.permission.INTERNET"
             for e in manifest.findall("uses-permission")),
         "AndroidManifest.xml INTERNET 권한 확인 필요")

    pending = {}
    transforms = {
        "android/app/build.gradle.kts": patch_gradle,
        "lib/app/services/ads/ad_service.dart": patch_service,
        "tool/check_release.py": patch_checker,
        "tool/admob.release.example.json": patch_json,
        "docs/STORE_RELEASE.md": patch_docs,
    }
    for path in ("admob.release.json", "tool/admob.release.local.json"):
        if (root / path).exists():
            transforms[path] = patch_json
    for path, fn in transforms.items():
        old = read_file(root, path)
        # Preserve CRLF source files as-is in the generated diff.
        if "\r\n" in old:
            updated = fn(old.replace("\r\n", "\n")).replace("\n", "\r\n")
        else:
            updated = fn(old)
        if old != updated:
            pending[path] = (old, updated)

    path = "test/unit/ad_service_android_config_test.dart"
    if not (root / path).exists():
        pending[path] = (None, TEST)
    else:
        need(read_file(root, path).replace("\r\n", "\n") == TEST,
             f"기존 {path} 파일이 다릅니다. 덮어쓰지 않습니다.")

    if not pending:
        print("OK: Android 광고 패치 적용 완료 상태입니다.")
        return 0
    print("변경 대상:")
    for path in pending:
        print(" -", path, "(신규)" if pending[path][0] is None else "")
    if args.verify:
        print("FAIL: 아직 적용되지 않은 변경이 있습니다.")
        return 1
    patch = "".join(unified(path, old, new) for path, (old, new) in pending.items())
    # git apply --check validates the entire changeset before applying any file.
    for check in (True, False):
        if not check and args.dry_run:
            print("OK: dry-run 완료. 파일은 수정되지 않았습니다.")
            return 0
        cmd = ["git", "apply", "--whitespace=nowarn"]
        if check:
            cmd.append("--check")
        result = subprocess.run(cmd + ["-"], input=patch.encode("utf-8"),
                                cwd=root, capture_output=True)
        need(result.returncode == 0, result.stderr.decode("utf-8", errors="replace"))
    print("OK: Android 배너 광고 연결 완료. iOS 및 서명 설정 유지.")
    print("다음: flutter pub get / flutter analyze / flutter test")
    print("개발 빌드: flutter run")
    print("출시 빌드: flutter build appbundle --release")
    return 0

if __name__ == "__main__":
    try:
        sys.exit(run())
    except (OSError, ValueError, KeyError, ET.ParseError) as error:
        print("FAIL:", error, file=sys.stderr)
        sys.exit(1)
