#!/usr/bin/env python3
"""Check catalog coverage and printf ABI before a localized build."""
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / 'Ath10k Connectivity'
LANGUAGES = ('en', 'pt-BR', 'es')
ENTRY = re.compile(r'("(?:\\.|[^"\\])*")\s*=\s*("(?:\\.|[^"\\])*")\s*;')
FORMAT = re.compile(r'%(?:\d+\$)?[-+ #0]*(?:\d+|\*)?(?:\.(?:\d+|\*))?(?:hh|ll|[hljztL])?[@diouxXfFeEgGaAcCsSpn%]')

def read_catalog(path):
    text = re.sub(r'/\*.*?\*/', '', path.read_text(encoding='utf-8'), flags=re.S)
    pairs = [(json.loads(k), json.loads(v)) for k, v in ENTRY.findall(text)]
    assert not ENTRY.sub('', text).strip(), f'{path}: invalid strings syntax'
    assert len(pairs) == len(dict(pairs)), f'{path}: duplicate keys'
    return dict(pairs)

def formats(text):
    tokens = FORMAT.findall(text)
    assert not FORMAT.sub('', text).count('%'), f'Invalid printf token: {text!r}'
    # No positional reordering is used in these tables; exact types/order matter.
    assert not any(t.endswith('n') for t in tokens), 'Unsafe printf %n'
    return [x for x in tokens if x != '%%']

catalogs = {language: read_catalog(ROOT / 'Resources' / (language + '.lproj') / 'Localizable.strings') for language in LANGUAGES}
base = catalogs['pt-BR']
for language, catalog in catalogs.items():
    assert catalog.keys() == base.keys(), f'{language}: missing/extra translations'
    for key, value in catalog.items():
        assert value.strip(), f'{language}: empty value for {key!r}'
        assert formats(key) == formats(value), f'{language}: printf types/order differ for {key!r}'

used = set()
for path in APP.rglob('*.swift'):
    source = path.read_text()
    for key in re.findall(r'L10n\.(?:text|format)\(\s*("(?:\\.|[^"\\])*")', source):
        used.add(json.loads(key))
for path in APP.rglob('*.mm'):
    for key in re.findall(r'AthL\(@("(?:\\.|[^"\\])*")\)', path.read_text()):
        used.add(json.loads(key))
used.update(('sim', 'não'))
states = APP / 'InterfaceStatus.swift'
wire_states = re.findall(r'case\s+\w+\s*=\s*("(?:\\.|[^"\\])*")', states.read_text())
assert [json.loads(x) for x in wire_states] == [
    'Internet não verificada', 'Verificando Internet pela interface Wi-Fi…',
    'Internet verificada pela interface Wi-Fi', 'Possível portal de autenticação',
    'Teste de Internet inconclusivo'
], 'InternetState Codable values must retain compatibility with the previous agent'
used.update(json.loads(x) for x in wire_states)
assert used <= base.keys(), f'Missing lookup keys: {used - base.keys()}'

# Detect an omitted lookup, including values nested in a ternary expression.
literal = re.compile(r'@?"(?:\\.|[^"\\])*"')
for path in [*APP.glob('*.swift'), APP / 'Driver/AthDriver.mm']:
    if path.name == 'InterfaceStatus.swift':
        continue  # Raw enum values are translated by localizedDescription.
    source = path.read_text()
    for match in literal.finditer(source):
        try:
            key = json.loads(match.group().removeprefix('@'))
        except json.JSONDecodeError:
            continue  # Swift interpolated strings are inspected separately.
        if key in base:
            prefix = source[max(0, match.start() - 140):match.start()]
            assert re.search(r'(?:L10n\.(?:text|format)|AthL)\([^\n]*$', prefix), f'{path.name}: untranslated {key!r}'

agent = (APP / 'ConnectionAgent.swift').read_text()
assert '"EnvironmentVariables": ["ATH10K_APP_LANGUAGE": L10n.language]' in agent
assert 'AthAgentPeerTrusted(value)' in agent and 'AthAgentPeerTrusted(connection)' in agent
assert 'preferences: [String: Bool]' in agent
driver = (APP / 'Driver/AthDriver.mm').read_text()
assert 'App 0.5.' not in driver
assert 'objectForInfoDictionaryKey:@"CFBundleShortVersionString"' in driver
assert 'AthL(@"br.com.' not in driver

project = (ROOT / 'Ath10k Connectivity.xcodeproj/project.pbxproj').read_text()
assert project.count('MARKETING_VERSION = 2.0.0;') == 2
assert project.count('CURRENT_PROJECT_VERSION = 19;') == 2
assert 'isa = PBXVariantGroup;' in project
for language in LANGUAGES:
    assert language + '.lproj/Localizable.strings' in project
assert 'Localizable.strings in Resources' in project
assert project.count('INFOPLIST_KEY_LSUIElement = YES;') == 2
print(f'PASS: {len(base)} keys × {len(LANGUAGES)} languages; {len(used)} lookups covered; printf arguments, version and agent authentication checks preserved.')
