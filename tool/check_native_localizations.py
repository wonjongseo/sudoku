"""Verify generated translations and native resource wiring without mobile SDKs."""
import csv
import json
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
subprocess.run([sys.executable, str(ROOT / 'tool/check_no_korean_hardcoding.py')], check=True)
subprocess.run([sys.executable, str(ROOT / 'tool/generate_localizations.py'), '--check'], check=True)
with (ROOT / 'tool/localization_catalog.tsv').open(encoding='utf-8') as source:
    rows = list(csv.DictReader(source, delimiter='\t'))
languages = [key for key in rows[0] if key != 'key']
for row in rows:
    if row['key'].startswith('phrase_'):
        assert all(row[lang].count('${applicationName}') == 1 for lang in languages), row['key']

for module in ('app', 'wear'):
    source = ROOT / 'android' / module / 'src/main'
    resources = source / 'res'
    files = sorted(resources.glob('values*/sudoku_strings.xml'))
    reference = {element.attrib['name'] for element in ET.parse(resources / 'values/sudoku_strings.xml').getroot()}
    assert len(files) == 15, (module, len(files))
    for file in files:
        assert {element.attrib['name'] for element in ET.parse(file).getroot()} == reference, file
    for file in source.rglob('*'):
        if file.suffix not in ('.xml', '.kt'):
            continue
        data = file.read_text(encoding='utf-8')
        if file.suffix == '.xml':
            ET.fromstring(data)
        missing = set(re.findall(r'(?:@string/|R\.string\.)([A-Za-z0-9_]+)', data)) - reference
        assert not missing, (file, missing)

apple = ROOT / 'ios/NativeSurfaces/Localization'
project = (ROOT / 'ios/Runner.xcodeproj/project.pbxproj').read_text(encoding='utf-8')
for table, target_count in [('Localizable.strings', 7), ('InfoPlist.strings', 6), ('AppShortcuts.strings', 1)]:
    files = sorted(apple.glob(f'*.lproj/{table}'))
    assert len(files) == len(languages), table
    assert len(re.findall(rf'/\* {re.escape(table)} in Resources \*/ = \{{isa = PBXBuildFile;', project)) == target_count, table
    for file in files:
        assert f'Localization/{file.parent.name}/{table}' in project, file
        pairs = []
        for line in file.read_text(encoding='utf-8').splitlines():
            match = re.fullmatch(r'("(?:[^"\\]|\\.)*") = ("(?:[^"\\]|\\.)*");', line)
            assert match, (file, line)
            pairs.append(tuple(json.loads(s) for s in match.groups()))
        assert len(dict(pairs)) == len(pairs), file
print('Android app/Wear resource references and iOS localization tables verified.')
