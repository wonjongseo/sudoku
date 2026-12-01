#!/usr/bin/env python3
"""Validate release inputs without printing passwords or publishing anything."""
import argparse
import json
import os
import re
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
TEST_PUBLISHER = "ca-app-pub-3940256099942544"


def valid_ad_id(value, separator):
    return isinstance(value, str) and not value.startswith(TEST_PUBLISHER) and bool(
        re.fullmatch(r"ca-app-pub-\d+" + re.escape(separator) + r"\d+", value)
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--platform", choices=["android", "ios"], required=True)
    parser.add_argument("--ads-config", type=Path, required=True)
    parser.add_argument("--privacy-url", required=True)
    parser.add_argument("--privacy-policy", type=Path,
                        default=ROOT / "docs/PRIVACY_POLICY_DRAFT.md")
    args = parser.parse_args()
    errors = []
    try:
        units = json.loads(args.ads_config.read_text(encoding="utf-8"))
        if not isinstance(units, dict):
            raise ValueError("not a map")
    except (ValueError, OSError):
        units = {}
        errors.append("광고 JSON 파일을 읽을 수 없습니다.")
    if units.get("ADMOB_TEST_MODE") not in (None, False, "false"):
        errors.append("ADMOB_TEST_MODE: 스토어 제출용 광고 설정은 false 또는 키 생략")
    platform = args.platform.upper()
    for kind in ["BANNER", "REWARD"]:
        key = f"ADMOB_{platform}_{kind}"
        value = units.get(key)
        # Banner-only releases are supported on either mobile platform.
        if kind == "REWARD" and value in (None, ""):
            continue
        if not valid_ad_id(value, "/"):
            errors.append(f"{key}: 실제 광고 단위 ID 필요")
    if args.platform == "android":
        # Honor the build override; otherwise read the release App ID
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
                app_id = ""
        props_path = ROOT / "android/key.properties"
        try:
            props = dict(
                line.split("=", 1) for line in props_path.read_text().splitlines()
                if "=" in line and not line.lstrip().startswith("#")
            )
            if not all(props.get(k, "").strip() for k in
                       ["storeFile", "storePassword", "keyPassword", "keyAlias"]):
                errors.append("android/key.properties 항목 누락")
            elif not (ROOT / "android" / props["storeFile"].strip()).is_file():
                errors.append("서명용 storeFile을 찾을 수 없음")
        except (OSError, ValueError):
            errors.append("android/key.properties 필요")
    else:
        app_id = ""
        # Same precedence as Release.xcconfig: tracked default, local override.
        for config in ["Release.xcconfig", "AdsRelease.local.xcconfig"]:
            path = ROOT / "ios/Flutter" / config
            try:
                matches = re.findall(r"^[ \t]*ADMOB_APP_ID[ \t]*=[ \t]*([^\s/]*)(?:[ \t]*//[^\r\n]*)?[ \t]*$",
                                     path.read_text(), re.MULTILINE)
                if matches:
                    app_id = matches[-1]
            except OSError:
                pass
    if not valid_ad_id(app_id, "~"):
        errors.append(f"{platform}: 실제 AdMob 앱 ID 필요")
    url = urlparse(args.privacy_url)
    if url.scheme != "https" or not url.hostname or url.hostname.endswith("example.com"):
        errors.append("실제 공개 HTTPS 개인정보 처리방침 URL 필요")
    try:
        policy = args.privacy_policy.read_text(encoding="utf-8")
        if any(x in policy for x in ["[운영자명]", "[이메일]", "[email]", "[YYYY-MM-DD]", "[メールアドレス]"]):
            errors.append("개인정보 처리방침의 운영자/문의처/시행일 미확정")
    except OSError:
        errors.append("개인정보 처리방침 파일 필요")
    if errors:
        for error in errors:
            print("FAIL:", error)
        return 1
    print("PASS: 입력 형식 확인 완료. 스토어 상품, 광고 동의, 서명, 실기기 및 심사는 별도 검증.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
