"""Reproduce simulator extracts for a registered native run, never importing raw logs."""
import argparse
import base64
import csv
import io
import json
from pathlib import Path
import re
import subprocess
from zipfile import ZipFile
from build_evidence import review, timing_review
from compare_navigation import compare
from measure_callbacks import observations

ROOT=Path(__file__).resolve().parent
REPO='7y4ggpgf49-sys/compass-life-zero.'


def validate(run,entry):
    if (run['repository']['full_name']!=REPO or run['id']!=entry['nativeRun']
            or run['head_sha']!=entry['commit'] or run['head_branch']!='compass-1-6-native'
            or run['path']!='.github/workflows/compass-native-rebuild.yml'):
        raise ValueError('Unexpected source, workflow or revision')
    if run['status']!='completed' or run['conclusion']!='success':
        raise ValueError('Run pending or failed. Inspect failed steps before importing a complete run.')


def captures(text):
    result={}
    for name in ('Compact','Stage','Passage','Full','Portrait'):
        pieces=re.findall(r'(?:SURFACE|FRAME)-'+name+r'-([A-Za-z0-9+/=]+)',text)
        raw=base64.b64decode(''.join(pieces),validate=True)
        if not raw.startswith(b'\xff\xd8') or not raw.endswith(b'\xff\xd9') or raw.count(b'\xff\xd8')!=1:
            raise ValueError('Incomplete or duplicated capture '+name)
        result[name]=raw
    return result


def extract(build,archive):
    with ZipFile(archive) as z:
        entries=[i for i in z.infolist() if re.fullmatch(r'\d+_simulator.txt',i.filename)]
        if len(entries)!=1 or entries[0].file_size>128*1024*1024:
            raise ValueError('Missing or ambiguous simulator log')
        text=z.read(entries[0]).decode(errors='replace')
    data=observations(io.StringIO(text),build)
    tests=re.findall(r'\bfunc (test\w+)\(',(ROOT.parent/'ios-rebuild/UITests/FridayUITests.swift').read_text())
    verdict=review(data,tests,build)
    if not verdict['simulatorSuitePassed'] or not verdict['allMixedFixturesPassed']:
        raise ValueError('Incomplete simulator run')
    images=captures(text)
    baseline=json.loads((ROOT/'apple83.json').read_bytes())
    rows=list(compare(baseline,data))
    out=io.StringIO()
    writer=csv.DictWriter(out,list(rows[0]),lineterminator='\n')
    writer.writeheader()
    writer.writerows(rows)
    outputs={f'apple{build}.json':(json.dumps(data,indent=2)+'\n').encode(),
             f'navigation{build}.csv':out.getvalue().encode()}
    outputs.update({f'projection-images/{name}{build}.jpg':raw for name,raw in images.items()})
    return outputs,verdict,timing_review(data['measurements'])


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('build',type=int)
    args=parser.parse_args()
    entry=json.loads((ROOT/'master.json').read_bytes())[f'build{args.build}']
    base=f"repos/{REPO}/actions/runs/{entry['nativeRun']}"
    run=json.loads(subprocess.check_output(['gh','api',base]))
    validate(run,entry)
    outputs,ui,timing=extract(args.build,io.BytesIO(subprocess.check_output(['gh','api',base+'/logs'])))
    for name,raw in outputs.items():
        path=ROOT/name
        if path.exists() and path.read_bytes()!=raw:
            raise ValueError('Refusing to replace different evidence at '+name)
    for name,raw in outputs.items():
        path=ROOT/name
        if not path.exists():
            path.write_bytes(raw)
    print(json.dumps(dict(ui=ui,timing=timing),indent=2))


if __name__=='__main__':
    main()
