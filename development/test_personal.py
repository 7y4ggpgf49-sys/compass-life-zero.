import hashlib
import plistlib
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
from verify_personal import APP, BUNDLE, PURPOSES, verify


class PersonalArchive(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name)/'fixture.ipa'

    def fixture(self, executable=b'\xcf\xfa\xed\xfe\x0c\x00\x00\x01', extras=(), **overrides):
        info = dict(CFBundleIdentifier=BUNDLE,CFBundleVersion='42',CFBundleExecutable='Compass',
                    DTPlatformName='iphoneos',CFBundlePackageType='APPL',
                    BGTaskSchedulerPermittedIdentifiers=[BUNDLE+'.routine-refresh'])
        info.update({'NS'+p+'UsageDescription':'Test only' for p in PURPOSES})
        info.update(overrides)
        with ZipFile(self.path,'w') as z:
            z.writestr(APP+'Info.plist',plistlib.dumps(info))
            z.writestr(APP+'Compass',executable)
            for member in extras:
                z.writestr(member,b'')
        return hashlib.sha256(self.path.read_bytes()).hexdigest()

    def test_header_review_does_not_prove_installation(self):
        self.assertFalse(verify(self.path,42,self.fixture())['installationVerified'])

    def test_wrong_build_or_digest(self):
        sha = self.fixture()
        for build,digest in [(41,sha),(42,'0'*64)]:
            with self.assertRaises(ValueError):
                verify(self.path,build,digest)

    def test_unexpected_archive_members(self):
        for name in [APP+'../other', APP+'info.plist','Payload/Second.app/',
                     APP+'embedded.mobileprovision',APP+'_CodeSignature/CodeResources']:
            with self.assertRaises(ValueError):
                verify(self.path,42,self.fixture(extras=[name]))

    def test_wrong_target_and_missing_permissions(self):
        for change in [dict(executable=b'wrong'),dict(DTPlatformName='iphonesimulator'),
                       dict(CFBundleIdentifier='other'),dict(NSMicrophoneUsageDescription=' '),
                       dict(BGTaskSchedulerPermittedIdentifiers=[])]:
            with self.assertRaises(ValueError):
                verify(self.path,42,self.fixture(**change))
