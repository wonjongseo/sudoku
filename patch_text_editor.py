#!/usr/bin/env python3
"""Daily Sudoku - Android/iOS AdMob 배너 + 보상형 광고 연결.

최신 main (이전 iOS/Android 배너 패치 적용본) 기준.
프로젝트 루트에서 실행: python3 ~/Downloads/sudoku_admob_rewarded_patch.py
--project PATH: 프로젝트 루트 지정
--dry-run: 실제로 변경하지 않고 적용 가능 여부 확인
--verify: 광고 설정 적용 상태 확인 (Flutter 실기기 테스트와는 별도)
Git 커밋/푸시, 앱 빌드·배포, 광고 호출, 서명 변경은 수행하지 않습니다.
"""
import argparse
import difflib
import json
import os
import plistlib
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ANDROID_APP = "ca-app-pub-9712392194582442~3057957803"
IOS_APP = "ca-app-pub-9712392194582442~1758172208"
UNITS = {
    "ADMOB_ANDROID_BANNER": "ca-app-pub-9712392194582442/3166923960",
    "ADMOB_ANDROID_REWARD": "ca-app-pub-9712392194582442/6691236005",
    "ADMOB_IOS_BANNER": "ca-app-pub-9712392194582442/9445090537",
    "ADMOB_IOS_REWARD": "ca-app-pub-9712392194582442/7899220943",
}
TEST_PUBLISHER = "ca-app-pub-3940256099942544"
DEMO_UNITS = {
    "ADMOB_ANDROID_BANNER": TEST_PUBLISHER + "/6300978111",
    "ADMOB_ANDROID_REWARD": TEST_PUBLISHER + "/5224354917",
    "ADMOB_IOS_BANNER": TEST_PUBLISHER + "/2934735716",
    "ADMOB_IOS_REWARD": TEST_PUBLISHER + "/1712485313",
}
DEMO_ANDROID = TEST_PUBLISHER + "~3347511713"
DEMO_IOS = TEST_PUBLISHER + "~1458002511"

TEST = """import 'package:daily_sudoku/app/services/ads/ad_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('registered Android and iOS rewarded units are valid in release', () {
    for (final id in [
      'ca-app-pub-9712392194582442/6691236005',
      'ca-app-pub-9712392194582442/7899220943',
    ]) {
      expect(AdService.isUnitUsable(id, release: true), isTrue);
    }
  });

  test('rewarded mock units are valid only outside release', () {
    for (final id in [
      'ca-app-pub-3940256099942544/5224354917',
      'ca-app-pub-3940256099942544/1712485313',
    ]) {
      expect(AdService.isUnitUsable(id, release: false), isTrue);
      expect(AdService.isUnitUsable(id, release: true), isFalse);
    }
    expect(AdService.isUnitUsable('', release: true), isFalse);
  });
}
"""

DOC_REPLACEMENTS = (
    (
        "- Android: 실제 앱 ID는 android/app/build.gradle.kts, 실제 배너 ID는 AdService의 Release 기본값에 반영. ORG_GRADLE_PROJECT_ADMOB_APP_ID로 앱 ID를 덮어쓸 수 있음.",
        "- Android: 실제 앱 ID는 android/app/build.gradle.kts, 배너/보상형 ID는 AdService의 Release 기본값에 반영. ORG_GRADLE_PROJECT_ADMOB_APP_ID로 앱 ID를 덮어쓸 수 있음.",
    ),
    (
        "- iOS: 실제 앱 ID는 ios/Flutter/Release.xcconfig, 실제 배너 ID는 AdService의 Release 기본값에 반영. 기존 AdsRelease.local.xcconfig로 앱 ID를 덮어쓸 수 있음. Xcode 기본 Run은 Debug.",
        "- iOS: 실제 앱 ID는 ios/Flutter/Release.xcconfig, 배너/보상형 ID는 AdService의 Release 기본값에 반영. 기존 AdsRelease.local.xcconfig로 앱 ID를 덮어쓸 수 있음. Xcode 기본 Run은 Debug.",
    ),
    (
        "- iOS 보상형 광고 ID는 아직 미등록. 배너는 별도로 작동하며 실제 보상형 ID 등록 전에는 추가 힌트 광고 비활성.",
        "- Android/iOS 배너 및 보상형 광고 ID 4개 등록 완료. 보상형은 광고 시청 보상 콜백 성공 시 힌트 1회 지급. 광고가 준비되지 않으면 보상 없음.",
    ),
    (
        "- iOS 배너 기본값만 사용할 때는 flutter build ipa --release로 빌드 가능. JSON 기반 --dart-define-from-file 전달 시에는 실제 ID 또는 비어 있는 보상형 키를 사용.",
        "- 등록된 광고 ID 기본값을 사용할 때 Android는 flutter build appbundle --release, iOS는 flutter build ipa --release로 빌드 가능. JSON 기반 --dart-define-from-file 사용 시 실제 ID가 반영된 최신 파일 사용.",
    ),
    (
        "1. cp tool/admob.release.example.json admob.release.json 후 출시 플랫폼의 배너 ID 확인. 보상형 ID가 없으면 빈 문자열로 유지.",
        "1. cp tool/admob.release.example.json admob.release.json 후 출시 플랫폼의 배너/보상형 ID 확인. 보상형을 의도적으로 끄려는 경우에만 보상형 키를 빈 문자열로 설정.",
    ),
)

def require(condition, message):
    if not condition:
        raise ValueError(message)

def patch_service(text):
    # The previous banner patch already separates banner/reward readiness.
    # Do not alter consent, reward callbacks, hint state or banner placement.
    for token in (
        "bannerConfigured || rewardConfigured",
        "(!release || !id.startsWith('ca-app-pub-3940256099942544/'))",
        "if (!ready || !rewardConfigured || _rewardBusy) return false;",
        "RewardedAd.load(",
        "adUnitId: rewardId",
        "onUserEarnedReward:",
        "finish(earned)",
        "!AdService.bannerConfigured",
    ):
        require(token in text, "AdService: 기존 배너 패치/보상 로직 확인 필요: " + token)
    for key, expected in UNITS.items():
        # Match the release-only environment default AND its untouched
        # development fallback; refuse changes to an unrecognized layout.
        pattern = (
            r"(kReleaseMode\s*\?\s*const String\.fromEnvironment\(\s*'"
            + re.escape(key)
            + r"',\s*defaultValue:\s*')([^']*)"
            + r"(',\s*\)\s*:\s*'"
            + re.escape(DEMO_UNITS[key])
            + r"')"
        )
        text, count = re.subn(pattern, lambda m: m[1] + expected + m[3], text)
        require(count == 1, f"{key}: Release/개발 ID 정의가 예상과 다릅니다.")
    return text

def patch_gradle(text):
    pattern = r'(providers\.gradleProperty\("ADMOB_APP_ID"\)\.orElse\(")([^"]+)("\)\.get\(\))'
    updated, count = re.subn(pattern, lambda m: m[1] + ANDROID_APP + m[3], text)
    require(count == 1, "Android Gradle App ID 설정 확인 필요")
    for build in (
        r'debug\s*\{[^}]*',
        r'matching\s*\{\s*it\.name\s*==\s*"profile"\s*\}\s*\.configureEach\s*\{[^}]*',
    ):
        require(re.search(build + re.escape('"' + DEMO_ANDROID + '"'), updated, re.S),
                "Android Debug/Profile App ID가 테스트용인지 확인 필요")
    return updated

def patch_android_properties(text):
    # Only synchronize an existing project-level override, never add one.
    return re.sub(r"^([ \t]*ADMOB_APP_ID[ \t]*[=:][ \t]*).*$",
                  lambda m: m[1] + ANDROID_APP, text, flags=re.M)

def patch_xcconfig(text, required=True):
    pattern = r"^([ \t]*ADMOB_APP_ID[ \t]*=[ \t]*)([^\r\n]*?)([ \t]*(?://.*)?)$"
    updated, count = re.subn(pattern, lambda m: m[1] + IOS_APP + m[3],
                             text, flags=re.M)
    require(count > 0 or not required, "iOS Release App ID 설정 확인 필요")
    return updated

def patch_json(text):
    obj = json.loads(text)
    require(isinstance(obj, dict), "광고 JSON은 객체여야 합니다.")
    if all(obj.get(k) == v for k, v in UNITS.items()):
        return text
    # Synchronize all four IDs, including ignored local files which may
    # otherwise override the new release defaults with old empty values.
    obj.update(UNITS)
    return json.dumps(obj, ensure_ascii=False, indent=2) + "\n"

def patch_docs(text):
    for old, new in DOC_REPLACEMENTS:
        if new in text:
            continue
        require(text.count(old) == 1, "출시 문서 기존 광고 설정 문구 확인 필요")
        text = text.replace(old, new, 1)
    return text

def read(root, name):
    p = root / name
    require(not p.is_symlink() and p.resolve().is_relative_to(root),
            "심볼릭 링크/외부 경로는 수정하지 않음: " + name)
    return p.read_bytes().decode("utf-8")

def diff(name, old, new):
    before = [] if old is None else old.splitlines(keepends=True)
    after = new.splitlines(keepends=True)
    lines = difflib.unified_diff(
        before, after, fromfile="/dev/null" if old is None else "a/" + name,
        tofile="b/" + name,
    )
    return "".join(
        line if line.endswith("\n") else line + "\n\\ No newline at end of file\n"
        for line in lines
    )

def check_native(root):
    manifest = ET.fromstring(read(root, "android/app/src/main/AndroidManifest.xml"))
    ns = "{http://schemas.android.com/apk/res/android}"
    require(any(item.get(ns+"name") == "com.google.android.gms.ads.APPLICATION_ID"
                and item.get(ns+"value") == "${adMobAppId}"
                for item in manifest.findall("application/meta-data")),
            "AndroidManifest.xml에 AdMob placeholder가 없음")
    require(any(item.get(ns+"name") == "android.permission.INTERNET"
                for item in manifest.findall("uses-permission")),
            "Android INTERNET 권한 없음")
    for mode in ("Debug", "Profile"):
        content = read(root, f"ios/Flutter/{mode}.xcconfig")
        ids = re.findall(r"^[ \t]*ADMOB_APP_ID[ \t]*=[ \t]*(\S+)", content, re.M)
        require(ids == [DEMO_IOS], f"iOS {mode} App ID는 테스트용이어야 합니다.")
    plist_file = root / "ios/Runner/Info.plist"
    plist = plistlib.loads(plist_file.read_bytes())
    require(plist.get("GADApplicationIdentifier") == "$(ADMOB_APP_ID)",
            "iOS Info.plist AdMob placeholder 확인 필요")
    scheme = ET.fromstring(read(
        root, "ios/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme"))
    require(scheme.find("LaunchAction").get("buildConfiguration") == "Debug",
            "Xcode Run은 Debug로 설정해야 합니다.")
    require(scheme.find("ArchiveAction").get("buildConfiguration") == "Release",
            "Xcode Archive는 Release로 설정해야 합니다.")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--dry-run", action="store_true")
    group.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    root = args.project.resolve()
    require(re.search(r"^name:[ \t]*daily_sudoku[ \t]*$", read(root, "pubspec.yaml"), re.M),
            "Daily Sudoku Flutter 프로젝트 루트에서 실행해 주세요.")
    require("google_mobile_ads:" in read(root, "pubspec.yaml"), "google_mobile_ads 패키지 없음")
    check_native(root)

    transforms = {
        "lib/app/services/ads/ad_service.dart": patch_service,
        "android/app/build.gradle.kts": patch_gradle,
        "ios/Flutter/Release.xcconfig": patch_xcconfig,
        "tool/admob.release.example.json": patch_json,
        "docs/STORE_RELEASE.md": patch_docs,
    }

    for path in ("admob.release.json", "tool/admob.release.local.json"):
        if (root / path).exists():
            transforms[path] = patch_json
    if (root / "ios/Flutter/AdsRelease.local.xcconfig").exists():
        transforms["ios/Flutter/AdsRelease.local.xcconfig"] = lambda s: patch_xcconfig(s, False)
    if (root / "android/gradle.properties").exists():
        transforms["android/gradle.properties"] = patch_android_properties

    pending = {}
    for path, transform in transforms.items():
        old = read(root, path)
        if "\r\n" in old:
            new = transform(old.replace("\r\n", "\n")).replace("\n", "\r\n")
        else:
            new = transform(old)
        if new != old:
            pending[path] = (old, new)

    # Add dedicated regression tests without overwriting existing banner tests.
    test_path = "test/unit/ad_service_rewarded_config_test.dart"
    if (root / test_path).exists():
        require(read(root, test_path).replace("\r\n", "\n") == TEST,
                f"기존 {test_path}가 다릅니다. 덮어쓰지 않습니다.")
    else:
        pending[test_path] = (None, TEST)

    override = os.environ.get("ORG_GRADLE_PROJECT_ADMOB_APP_ID")
    if override is not None and override != ANDROID_APP:
        print("주의: 현재 ORG_GRADLE_PROJECT_ADMOB_APP_ID가 다른 값입니다.")
        print("실제 빌드 전에 환경변수와 사용자 Gradle 설정을 확인하세요.")
    if not pending:
        print("OK: Android/iOS 앱·배너·보상형 ID 적용 완료 상태입니다.")
        return 0
    print("변경 파일:")
    for name, (old, _) in pending.items():
        print(" -", name, "(신규)" if old is None else "")
    if args.verify:
        print("FAIL: 아직 적용되지 않은 설정이 있습니다.")
        return 1

    patch = "".join(diff(name, old, new) for name, (old, new) in pending.items())
    git = ["git", "apply", "--whitespace=nowarn"]
    result = subprocess.run(git + ["--check", "-"], input=patch.encode(),
                            capture_output=True, cwd=root)
    require(result.returncode == 0, result.stderr.decode(errors="replace"))
    if args.dry_run:
        print("OK: dry-run 완료. 파일은 수정하지 않았습니다.")
        return 0
    result = subprocess.run(git + ["-"], input=patch.encode(),
                            capture_output=True, cwd=root)
    require(result.returncode == 0, result.stderr.decode(errors="replace"))
    print("OK: Android/iOS 배너 + 보상형 광고 ID 연결 완료.")
    print("Debug/Profile은 테스트 광고 유지. 서명·게임 데이터 변경 없음.")
    print("검증: dart format lib/app/services/ads/ad_service.dart test/unit/ad_service_rewarded_config_test.dart")
    print("      flutter analyze && flutter test")
    return 0

if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, ET.ParseError, AttributeError) as error:
        print("FAIL:", error, file=sys.stderr)
        sys.exit(1)
