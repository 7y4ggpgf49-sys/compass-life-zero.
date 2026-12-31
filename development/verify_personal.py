"""Read-only validation for the original, unsigned Personal download."""
from pathlib import Path
import hashlib
import json
import plistlib
import stat
import struct
import sys
import zipfile

APP = 'Payload/Compass.app/'
BUNDLE = 'com.compasslifezero.personal'
PURPOSES = ('FaceID','Microphone','SpeechRecognition','CalendarsFullAccess',
            'RemindersFullAccess','LocationWhenInUse','Camera')


def require(value, message):
    if not value:
        raise ValueError(message)


def verify(path, build, expected):
    with Path(path).open('rb') as stream:
        sha = hashlib.file_digest(stream,'sha256').hexdigest()
        require(sha == expected.lower().removeprefix('sha256:'),'Checksum mismatch')
        stream.seek(0)
        with zipfile.ZipFile(stream) as archive:
            names = set()
            total = 0
            for entry in archive.infolist():
                name = entry.filename.rstrip('/')
                require(name.startswith('Payload/') or name == 'Payload','Unexpected root')
                require(not {'','..','.'}.intersection(name.split('/')) and
                        '\\' not in name and not stat.S_ISLNK(entry.external_attr >> 16),
                        'Invalid archive member')
                require(name.casefold() not in names,'Duplicate member')
                names.add(name.casefold())
                total += entry.file_size
                require(total <= 2**31,'Personal archive exceeds review limit')
                require(name=='Payload' or name=='Payload/Compass.app' or
                        name.startswith(APP),'Unexpected app')
                require(not name.endswith('embedded.mobileprovision') and
                        not name.startswith(APP+'_CodeSignature/'),'Expected original unsigned archive')
            require(archive.testzip() is None,'CRC mismatch')
            info = plistlib.loads(archive.read(APP+'Info.plist'))
            for key,value in dict(CFBundleIdentifier=BUNDLE,CFBundleVersion=str(build),
                                  CFBundleExecutable='Compass',DTPlatformName='iphoneos',
                                  CFBundlePackageType='APPL').items():
                require(info.get(key)==value,'Unexpected '+key)
            require(BUNDLE+'.routine-refresh' in info.get('BGTaskSchedulerPermittedIdentifiers',[]),
                    'Missing background identifier')
            for p in PURPOSES:
                text = info.get('NS'+p+'UsageDescription')
                require(isinstance(text,str) and text.strip(),'Missing '+p+' purpose')
            with archive.open(APP+'Compass') as executable:
                require(executable.read(8)==struct.pack('<II',0xfeedfacf,0x100000c),
                        'Expected thin arm64 Mach-O')
    return dict(build=build,sha256=sha,members=len(names),uncompressedBytes=total,
                bundle=BUNDLE,platform='iphoneos',installationVerified=False)


if __name__ == '__main__':
    print(json.dumps(verify(sys.argv[1],int(sys.argv[2]),sys.argv[3]),indent=2))
