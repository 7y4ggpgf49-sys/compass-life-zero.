"""Create a review bundle from committed, nonpersonal development evidence."""
import csv
import hashlib
import io
import json
from pathlib import Path
import sys
from zipfile import ZipFile, ZIP_DEFLATED

root=Path(__file__).resolve().parent

def table(rows):
    stream=io.StringIO(newline='')
    writer=csv.DictWriter(stream,list(rows[0]))
    writer.writeheader()
    for row in rows:
        writer.writerow({k:json.dumps(v,ensure_ascii=False) if isinstance(v,(list,dict)) else v for k,v in row.items()})
    return stream.getvalue().encode('utf-8-sig')

def export(folder):
    data=(root/'master.json').read_bytes()
    report=json.loads(data)
    build=report['completionDirectives'][0]['lastUpdatedBuild']
    assert build==86
    groups=[t for p in report['phases'] for t in p['tasks']]
    extras=[t for p in report['completionDirectives'] for t in p['tasks']]
    assert len(groups)==report['requirementCounts']['original']
    assert len(groups+extras)==len(set(t['id'] for t in groups+extras))
    folder.mkdir(exist_ok=True,parents=True)
    files={f'Compass{build}-Master-Tracker.json':data}
    for name in ('agents','connections'):
        files[name+'.csv']=table(report[name])
    for name,items in [('original',groups),('additional',extras),*[(label,[t for p in report[key] for t in p['tasks']]) for label,key in [('apple-native','appleNative'),('personal-os','personalOS'),('adaptive-presence','adaptivePresence'),('final-master','finalMaster'),('friday-corrections','fridayCorrection')]]]:
        fields=['id','phase','requirement','implementationStatus','verification','physicalStatus','automaticStatus','files','dependencies','coverage',
                'verificationEvidence','remainingDefects','externalBlockers','lastUpdatedBuild']
        files[name+'.csv']=table([{k:t[k] for k in fields} for t in items])
    files['group-review.csv']=table(report['groupReview']['items'])
    for file in ['capture_native.py','character_review.py','test_character_review.py','AssociationRoundTrip.swift','check-association.sh','association86.txt','validation86.md','backend86.txt','neural86.txt','RetestPolicyTest.swift','retest86.txt','life86.txt','portable86.txt','life85.txt','portable85.txt','files85.txt','files86.txt','validation85.md',
                 'navigation84.csv','navigation85.csv','optimized84.json','optimized84.csv','life84.txt','portable84.txt','backend84.txt','files84.txt','neural84.txt','scope84.txt',
                 'scope_benchmark.swift','profile83.json','validation84.md','identity84.md','compare_navigation.py']:
        files[file]=(root/file).read_bytes()
    for file in ['backend/LOCAL-VOICE.md','deploy/UNIVERSAL-LINKS.md','ios-rebuild/Character/inspect_gltf.py']:
        files[Path(file).name]=(root.parent/file).read_bytes()
    for file in ['review_presence.py','DEVICE83.md','validation83.md','files83.txt','life83.txt','portable83.txt','DEVICE82.md','validation82.md','verify_personal.py','files82.txt','life82.txt','backend82.txt','portable81.txt','portable82.txt','final_master.txt','CHECKPOINT.md','endurance74.txt','directives73.txt','evidence73.json','apple_native.txt','architecture77.md','personal_os.txt','files78.txt','files79.txt','portable79.txt','files80.txt','portable80.txt','DEVICE80.md','validation80.md']+[
            f'{stem}{b}.{ext}' for b in (74,75,76,77) for stem,ext in [('DEVICE','md'),('validation','md'),('files','txt'),
            ('apple','json'),('portable','txt'),('projection-images/Full','jpg'),('projection-images/Portrait','jpg')]]:
        files[file]=(root/file).read_bytes()
    for version in (81,82,83,84,85,86):
        for file in [root/f'apple{version}.json',*sorted((root/'projection-images').glob(f'*{version}.jpg'))]:
            if file.is_file():
                files[str(file.relative_to(root))]=file.read_bytes()
    for file in ['apple80b.json','projection-images/Full80b.jpg','projection-images/Portrait80b.jpg','apple80.json','projection-images/Full80.jpg','projection-images/Portrait80.jpg']:
        if (root/file).is_file():
            files[file]=(root/file).read_bytes()
    for file in ['Character/README.md' ,'Character/LICENSE.ASSETS.md','Character/inputs.sha256','WORKSPACE-AUDIT.md']:
        files[file]=(root.parent/'ios-rebuild'/file).read_bytes()
    files['SHA256SUMS.txt']=''.join(hashlib.sha256(raw).hexdigest()+'  '+n+'\n' for n,raw in files.items()).encode()
    for name,raw in files.items():
        target=folder/name
        target.parent.mkdir(exist_ok=True,parents=True)
        target.write_bytes(raw)
    with ZipFile(folder/'Evidence.zip','w',compression=ZIP_DEFLATED) as z:
        for name,raw in files.items():
            z.writestr(name,raw)
    with ZipFile(folder/'Evidence.zip') as z:
        assert z.testzip() is None and all(z.read(name)==raw for name,raw in files.items())
    print(len(files),'verified files',len(groups),'original groups',len(extras),'overlapping items')

if __name__=='__main__':
    export(Path(sys.argv[1]))
