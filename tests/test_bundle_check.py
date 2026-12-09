"""Run the real bundle checker with isolated stand-ins for macOS tools.

This validates shell gates and lipo argument order, not a Mach-O or signature.
"""
from pathlib import Path
import os
import plistlib
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class BundleCheckTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder = Path(self.temp.name)
        self.mocks = self.folder / 'tools'
        self.mocks.mkdir()
        self.app = self.folder / 'Ath10k Connectivity.app'
        self.binary = self.app / 'Contents/MacOS/Ath10k Connectivity'
        self.binary.parent.mkdir(parents=True)
        self.binary.write_text('x86_64')
        self.binary.chmod(0o755)
        resources = self.app / 'Contents/Resources'
        resources.mkdir()
        (resources / 'Assets.car').write_bytes(b'asset')
        (resources / 'AppIcon.icns').write_bytes(b'icon')
        for language in ('en', 'pt-BR', 'es'):
            p = resources / (language + '.lproj/Localizable.strings')
            p.parent.mkdir()
            p.write_text('"key" = "value";\n')
        self.info = {
            'CFBundleIdentifier': 'br.com.jonasw8.Ath10k-Connectivity',
            'CFBundleShortVersionString': '2.0.0', 'CFBundleVersion': '19',
            'CFBundlePackageType': 'APPL', 'LSUIElement': True,
            'CFBundleExecutable': 'Ath10k Connectivity',
            'CFBundleDevelopmentRegion': 'en', 'CFBundleIconFile': 'AppIcon',
        }
        self.plist = self.app / 'Contents/Info.plist'
        self.tool('uname', 'print("Darwin")')
        self.tool('PlistBuddy', '''import plistlib,sys
with open(sys.argv[3], 'rb') as stream: info=plistlib.load(stream)
key=sys.argv[2].split(':',1)[1]
if key not in info: sys.exit(1)
value=info[key]
print(str(value).lower() if isinstance(value,bool) else value)
''')
        self.tool('lipo', '''import pathlib,sys
args=sys.argv[1:]
if len(args)!=3 or args[1:]!=['-verify_arch','x86_64']:
    print('invalid lipo argument order',file=sys.stderr);sys.exit(1)
sys.exit(0 if pathlib.Path(args[0]).read_text()=='x86_64' else 1)
''')
        self.tool('plutil', '''import pathlib,sys
sys.exit(0 if len(sys.argv)==3 and sys.argv[1]=='-lint' and pathlib.Path(sys.argv[2]).is_file() else 1)
''')
        self.tool('codesign', '''import pathlib,sys
sys.exit(0 if sys.argv[1:3]==['--verify','--strict'] and pathlib.Path(sys.argv[3]).is_dir() else 1)
''')

    def tool(self, name, body):
        path = self.mocks / name
        path.write_text('#!/usr/bin/env python3\n' + body + '\n')
        path.chmod(0o755)

    def check(self, old_order=False):
        self.plist.write_bytes(plistlib.dumps(self.info))
        source = (ROOT / 'scripts/check-app-bundle.sh').read_text()
        if old_order:
            source = source.replace('/usr/bin/lipo "$app/Contents/MacOS/$executable" -verify_arch x86_64',
                                    '/usr/bin/lipo -verify_arch x86_64 "$app/Contents/MacOS/$executable"')
        for absolute in ('/usr/libexec/PlistBuddy', '/usr/bin/lipo', '/usr/bin/plutil', '/usr/bin/codesign'):
            source = source.replace(absolute, str(self.mocks / Path(absolute).name))
        script = self.folder / 'check.sh'
        script.write_text(source)
        return subprocess.run(['sh', str(script), str(self.app)], capture_output=True, text=True,
                              env={**os.environ, 'PATH': str(self.mocks) + os.pathsep + os.environ['PATH']})

    def test_valid_bundle(self):
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_old_lipo_order_is_rejected(self):
        result = self.check(old_order=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('invalid lipo argument order', result.stderr)

    def test_wrong_architecture(self):
        self.binary.write_text('arm64')
        self.assertNotEqual(self.check().returncode, 0)

    def test_missing_executable(self):
        self.binary.unlink()
        self.assertNotEqual(self.check().returncode, 0)

    def test_wrong_version(self):
        self.info['CFBundleShortVersionString'] = '1.0.1'
        self.assertNotEqual(self.check().returncode, 0)

    def test_gui_marked_background_only(self):
        self.info['LSBackgroundOnly'] = True
        self.assertNotEqual(self.check().returncode, 0)

    def test_missing_translation(self):
        (self.app / 'Contents/Resources/es.lproj/Localizable.strings').unlink()
        self.assertNotEqual(self.check().returncode, 0)


if __name__ == '__main__':
    unittest.main()
