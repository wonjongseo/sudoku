"""Reject Korean literals outside localization data in tracked runtime files."""
import re
import subprocess
import sys
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
RUNTIME_ROOTS = {
    "lib", "ios", "android", "macos", "web", "linux", "windows", "assets",
}
SUFFIXES = {
    ".dart", ".swift", ".kt", ".kts", ".java", ".m", ".mm", ".h", ".c",
    ".cc", ".cpp", ".xml", ".plist", ".storyboard", ".xib", ".strings",
    ".stringsdict", ".xcstrings", ".arb", ".json", ".js", ".ts", ".html",
    ".css", ".yaml", ".yml", ".xcconfig", ".pbxproj", ".gradle", ".properties",
    ".txt", ".entitlements", ".xcprivacy", ".xcscheme", ".rc",
}
CATALOGS = {
    "lib/app/core/app_translations.dart",
    "lib/app/core/surface_translations.dart",
}
HANGUL = re.compile(
    r"[\u1100-\u11ff\u3130-\u318f\ua960-\ua97f\uac00-\ud7ff\uffa0-\uffdc]"
)
ESCAPED = re.compile(
    r"\\u\{([0-9a-fA-F]{1,6})\}|\\u([0-9a-fA-F]{4})|"
    r"\\U([0-9a-fA-F]{8})|&#x([0-9a-fA-F]{1,6});|&#([0-9]{1,7});"
)


def localized(path):
    """Allow explicit localization tables, never a base/default UI resource."""
    p = PurePosixPath(path)
    if path in CATALOGS or p.suffix in {".arb", ".xcstrings"}:
        return True
    if p.suffix in {".strings", ".stringsdict"}:
        return any(x.endswith(".lproj") and x != "Base.lproj" for x in p.parts)
    if p.parts[0] == "android" and p.suffix == ".xml":
        return (
            any(x.startswith("values-") and re.match(r"values-(?:[a-z]{2}(?:-|$)|b\+)", x)
                for x in p.parts)
            and p.name in {"strings.xml", "sudoku_strings.xml", "plurals.xml"}
        )
    return False


def candidate(path):
    p = PurePosixPath(path)
    return (
        len(p.parts) > 1
        and p.parts[0] in RUNTIME_ROOTS
        and p.suffix.lower() in SUFFIXES
        and not localized(path)
        and not any(x in {"test", "tests", "fixtures", "androidTest", "Pods", "build",
                          ".dart_tool", "node_modules", ".symlinks"}
                    for x in p.parts[1:])
    )


def comment_only(line):
    s = line.strip()
    return (
        s.startswith("//")
        or s.startswith("# ")
        or s.startswith("* ")
        or (s.startswith("/*") and s.endswith("*/") and s.count("*/") == 1)
        or (s.startswith("<!--") and s.endswith("-->") and s.count("-->") == 1)
    )


def contains_korean(line):
    if HANGUL.search(line):
        return True
    for match in ESCAPED.finditer(line):
        index = next(i for i, value in enumerate(match.groups()) if value is not None)
        codepoint = int(match.groups()[index], 10 if index == 4 else 16)
        if codepoint <= 0x10FFFF and HANGUL.fullmatch(chr(codepoint)):
            return True
    return False


def violations(data):
    return [
        n for n, line in enumerate(data.splitlines(), 1)
        if not comment_only(line) and contains_korean(line)
    ]


def self_test():
    korean = chr(0xD55C) + chr(0xAD6D)
    assert violations("Text('" + korean + "')") == [1]
    assert violations(r"Text('\uD55C')") == [1]
    assert violations(r"Text('\u{D55C}')") == [1]
    assert violations("<label>&#xD55C;</label>") == [1]
    assert violations("<label>&#54620;</label>") == [1]
    assert violations("// " + korean + "\nText('title'.tr)") == []
    assert violations("Text('" + korean + "') // comment") == [1]
    assert not candidate("lib/app/core/app_translations.dart")
    assert not candidate("ios/NativeSurfaces/Localization/ko.lproj/Localizable.strings")
    assert not candidate("android/app/src/main/res/values-ko/strings.xml")
    assert candidate("android/app/src/main/res/values-night/strings.xml")
    assert candidate("android/app/src/main/res/values/strings.xml")
    assert candidate("ios/Runner/Info.plist")
    assert candidate("lib/app/ui/new_screen.dart")
    print("Korean literal scanner self-tests passed.")


def main():
    self_test()
    if "--self-test" in sys.argv[1:]:
        return 0
    tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT)
    paths = [p.decode("utf-8") for p in tracked.split(b"\0") if p]
    files = 0
    lines = 0
    errors = []
    for path in paths:
        if not candidate(path):
            continue
        files += 1
        try:
            data = (ROOT / path).read_text(encoding="utf-8")
        except (OSError, UnicodeError) as exc:
            errors.append(f"{path}: cannot inspect: {exc}")
            continue
        lines += len(data.splitlines())
        errors.extend(f"{path}:{n}: Korean literal outside translation resources"
                      for n in violations(data))
    print(f"Scanned {files} tracked runtime files, {lines} lines.")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print("No Korean literals outside localization resources.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
