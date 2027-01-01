import json
from datetime import datetime, timedelta, timezone
from pathlib import Path
import plistlib
import tempfile
import unittest
from unittest.mock import patch

import associated_domains as links

HOST = 'links.example.org'
PREFIX = 'ABC1234567'


class AssociationTests(unittest.TestCase):
    def setUp(self):
        self.grants, self.expected = links.configuration(HOST, PREFIX)

    def test_invalid_config(self):
        for host in ['', '*.example.org', 'https://links.example.org', 'localhost', 'bad..example.org', '127.0.0.1', 'a.test:443']:
            with self.assertRaises(ValueError):
                links.configuration(host, PREFIX)
        with self.assertRaises(ValueError):
            links.configuration(HOST, 'prefix')

    def test_stage(self):
        with tempfile.TemporaryDirectory() as folder:
            directory = Path(folder) / 'links'
            links.prepare(directory, HOST, PREFIX)
            with self.assertRaises(FileExistsError):
                links.prepare(directory, HOST, PREFIX)
            self.assertEqual(plistlib.loads((directory / 'CompassLinks.entitlements').read_bytes()), self.grants)
            self.assertIn('com.apple.developer.healthkit', self.grants)
            self.assertEqual(self.grants[links.KEY],['applinks:' + HOST])
            site = directory / 'public'
            links.check_document((site / links.AASA).read_bytes(),self.expected)
            self.assertEqual(len(list((site / 'open').iterdir())),9)
            self.assertFalse((site / 'CompassLinks.entitlements').exists())
            for route in self.expected['applinks']['details'][0]['components']:
                self.assertTrue((site / route['/'].lstrip('/')).is_file())

    def test_scope_mismatch(self):
        raw = json.dumps(self.expected).encode()
        for invalid in [raw.replace(b'/open/today', b'/*'), raw.replace(PREFIX.encode(),b'OTHER'),
                        raw + b' ' * links.MAX_SIZE, b'{"applinks":{},"applinks":{}}']:
            with self.assertRaises(ValueError):
                links.check_document(invalid, self.expected)

    def test_signed_fields(self):
        info = {'CompassLinkHost':HOST,'CFBundleIdentifier':links.BUNDLE}
        signed = dict(self.grants, **{'application-identifier':PREFIX + '.' + links.BUNDLE})
        links.check_signed_fields(info,signed,HOST,PREFIX)
        for original, claims in [(dict(info,CompassLinkHost='other.example.org'),signed),
                                 (dict(info,CFBundleIdentifier='com.compasslifezero.personal'),signed),
                                 (info,self.grants), (info, {**signed,links.KEY:['applinks:*.example.org']})]:
            with self.assertRaises(ValueError):
                links.check_signed_fields(original,claims,HOST,PREFIX)

    @patch('urllib.request.build_opener')
    def test_http_contract(self, build):
        url = 'https://' + HOST + '/' + links.AASA
        response = build.return_value.open.return_value.__enter__.return_value
        response.status = 200
        response.geturl.return_value = url
        response.read.return_value = json.dumps(self.expected).encode()
        response.headers.get_content_type.return_value = 'application/json'
        links.check_remote(url,self.expected)
        build.return_value.open.assert_called_with(url,timeout=12)
        response.read.assert_called_with(links.MAX_SIZE+1)
        self.assertIsInstance(build.call_args.args[0],links.NoRedirect)
        response.headers.get_content_type.return_value = 'text/plain'
        with self.assertRaises(ValueError):
            links.check_remote(url,self.expected)
        response.headers.get_content_type.return_value = 'application/json'
        response.status = 301
        with self.assertRaises(ValueError):
            links.check_remote(url,self.expected)

    def test_profile_constraints(self):
        now = datetime(2026,1,1,tzinfo=timezone.utc)
        team = 'com.apple.developer.team-identifier'
        grants = {team:'TEAM',links.KEY:'*','application-identifier':PREFIX+'.'+links.BUNDLE}
        profile = dict(TeamIdentifier=['TEAM'],Entitlements=grants,Platform=['iOS'],
                       ExpirationDate=now+timedelta(days=1))
        signed = {team:'TEAM',links.KEY:['applinks:'+HOST]}
        links.check_profile(profile,signed,HOST,PREFIX,now)
        for change in [dict(ExpirationDate=now),dict(Platform=['watchOS']),dict(TeamIdentifier=['other']),
                       dict(Entitlements={**grants,links.KEY:[]}),
                       dict(Entitlements={**grants,'application-identifier':PREFIX+'.*'})]:
            with self.assertRaises(ValueError):
                links.check_profile({**profile,**change},signed,HOST,PREFIX,now)

    def test_personal_and_default_do_not_claim_association(self):
        self.assertNotIn('COMPASS_LINK_HOST',(links.ROOT / 'PersonalPermissions.plist').read_text())
        self.assertNotIn('CompassLinks.entitlements',(links.ROOT / 'personal.yml').read_text())
        self.assertNotIn(links.KEY,plistlib.loads((links.ROOT / 'CompassRebuilt.entitlements').read_bytes()))
        self.assertEqual(plistlib.loads((links.ROOT / 'ProjectPermissions.plist').read_bytes())['CompassLinkHost'],
                         '$(COMPASS_LINK_HOST)')


if __name__=='__main__':
    unittest.main()
