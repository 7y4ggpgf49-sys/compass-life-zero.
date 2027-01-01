"""Prepare Compass navigation links or review the association before release."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import urllib.request

ROOT = Path(__file__).resolve().parents[1] / 'ios-rebuild'
BUNDLE = 'com.compasslifezero.rebuilt'
KEY = 'com.apple.developer.associated-domains'
AASA = '.well-known/apple-app-site-association'
MAX_SIZE = 128 * 1024


def require(valid, reason):
    if not valid:
        raise ValueError(reason)


def configuration(host, prefix):
    require(len(host) <= 253 and re.fullmatch(r'(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}', host),
            'Expected an exact lowercase DNS host')
    require(re.fullmatch('[A-Z0-9]{10}', prefix), 'Expected the App ID prefix from the signing profile')
    source = (ROOT / 'Sources/UniversalLink.swift').read_text()
    paths = sorted(re.findall(r'"(/open/[a-z]+)"\s*:\s*\.[a-z]+', source))
    require(len(set(paths)) == len(paths) == 9, 'Review routing before updating association scope')
    base = plistlib.loads((ROOT / 'CompassRebuilt.entitlements').read_bytes())
    base[KEY] = ['applinks:' + host]
    detail = {'appIDs': [prefix + '.' + BUNDLE], 'components': [{'/': path} for path in paths]}
    return base, {'applinks': {'details': [detail]}}


def prepare(directory, host, prefix):
    entitlements, association = configuration(host, prefix)
    directory.mkdir(parents=True, exist_ok=False)
    (directory / 'CompassLinks.entitlements').write_bytes(plistlib.dumps(entitlements))
    site = directory / 'public'
    (site / AASA).parent.mkdir(parents=True)
    (site / AASA).write_text(json.dumps(association, indent=2) + '\n')
    for route in association['applinks']['details'][0]['components']:
        page = site / route['/'].lstrip('/')
        title = page.name.title()
        page.parent.mkdir(exist_ok=True)
        page.write_text('<!doctype html><html lang="en"><meta charset="utf-8">'
                        '<meta name="viewport" content="width=device-width,initial-scale=1">'
                        '<title>Compass · ' + title + '</title><main><h1>Compass</h1>'
                        '<p>Open ' + title + ' in Compass after unlocking the app.</p>'
                        '<p>This page has no access to your records.</p></main></html>\n')


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def unique(pairs):
    fields = dict(pairs)
    require(len(fields) == len(pairs), 'Duplicate association keys')
    return fields


def check_document(raw, expected):
    require(0 < len(raw) <= MAX_SIZE, 'Invalid association length')
    actual = json.loads(raw.decode('utf-8'), object_pairs_hook=unique)
    require(actual.get('applinks') == expected['applinks'], 'App ID or navigation scope mismatch')


def check_remote(url, expected):
    with urllib.request.build_opener(NoRedirect()).open(url, timeout=12) as response:
        require(response.status == 200 and response.geturl() == url, 'Cannot redirect association requests')
        require(response.headers.get_content_type() == 'application/json', 'Association must use application/json')
        check_document(response.read(MAX_SIZE + 1), expected)


def check_signed_fields(info, signed, host, prefix):
    require(info.get('CFBundleIdentifier') == BUNDLE, 'Unexpected target')
    require(info.get('CompassLinkHost') == host, 'Info.plist host mismatch')
    require(signed.get('application-identifier') == prefix + '.' + BUNDLE, 'App ID mismatch')
    require(signed.get(KEY) == ['applinks:' + host], 'Missing or unexpected signed association')


def check_profile(profile, signed, host, prefix, now):
    expiry = profile.get('ExpirationDate')
    require(isinstance(expiry, datetime), 'Profile expiry missing')
    if expiry.tzinfo is None:
        expiry = expiry.replace(tzinfo=timezone.utc)
    require(expiry > now, 'Expired provisioning profile')
    require('iOS' in profile.get('Platform', []), 'Not an iOS profile')
    grants = profile.get('Entitlements', {})
    require(grants.get('application-identifier') == prefix+'.'+BUNDLE,
            'An explicit App ID profile for the full app is required')
    team = signed.get('com.apple.developer.team-identifier')
    require(team and team in profile.get('TeamIdentifier', []) and
            grants.get('com.apple.developer.team-identifier') == team, 'Signing team mismatch')
    domains = grants.get(KEY)
    require(domains == '*' or isinstance(domains, list) and
            ('*' in domains or 'applinks:'+host in domains), 'Profile lacks Associated Domains')


def check_signed(app, host, prefix):
    require(app.is_dir() and app.suffix == '.app', 'Expected an extracted signed .app')
    target = str(app.resolve())
    subprocess.run(['/usr/bin/codesign','--verify','--strict','--deep',target], check=True)
    raw = subprocess.check_output(['/usr/bin/codesign','-d','--entitlements','-',target])
    signed = plistlib.loads(raw)
    check_signed_fields(plistlib.loads((app / 'Info.plist').read_bytes()), signed, host, prefix)
    embedded = app / 'embedded.mobileprovision'
    require(embedded.is_file(), 'Verify an archive with its embedded iOS provisioning profile')
    data = subprocess.check_output(['/usr/bin/security','cms','-D','-i',str(embedded)])
    check_profile(plistlib.loads(data), signed, host, prefix, datetime.now(timezone.utc))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('host')
    parser.add_argument('prefix')
    choices = parser.add_mutually_exclusive_group(required=True)
    choices.add_argument('--prepare',type=Path,metavar='NEW_DIRECTORY')
    choices.add_argument('--verify',type=Path,metavar='SIGNED_APP')
    args = parser.parse_args()
    if args.prepare:
        prepare(args.prepare, args.host, args.prefix)
        print('Prepared local files only. Hosting, signing and device routing remain unverified.')
        return
    _, expected = configuration(args.host, args.prefix)
    check_signed(args.verify, args.host, args.prefix)
    print('Signature, App ID, Info.plist and associated domain agree.')
    check_remote('https://' + args.host + '/' + AASA, expected)
    print('Direct origin association passed.')
    check_remote('https://app-site-association.cdn-apple.com/a/v1/' + args.host, expected)
    print('Apple CDN association passed. Device handoff still requires physical acceptance.')


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, AttributeError, subprocess.CalledProcessError, plistlib.InvalidFileException) as exc:
        sys.exit('Association review failed. ' + str(exc))
