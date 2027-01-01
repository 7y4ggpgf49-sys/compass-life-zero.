"""Build the audit index from versioned requirements, baseline and native catalog."""
import json,re,sys
from pathlib import Path
root=Path(__file__).resolve().parent
src=root.parent/'ios-rebuild/Sources'
base=json.loads((root/'baseline57.json').read_text())
old=[v for g in base['phases'].values() for v in g]
req=dict(line.split('|',1) for line in (root/'requirements.txt').read_text().splitlines() if '|' in line)
assert len(old)==63 and len(req)==111
partial='Partially implemented'
statuses=['Not started','In progress',partial,'Implementation complete','Automated verification passed','Physical verification required','Failed verification','Blocked','Fully verified']
areas="""Orchestration|Attach all legacy research checkpoints and account policy
Permanent specialists|Expand beyond scoped local tools into the full named duties
Identity|Scope individual preference and resource overrides
Adaptive visuals|Individual motion profiles and cinematic materials
Three environments|Interactive live collaboration graph and spatial meeting controls
Activity|Instrument remote stages and dependencies
Executive supervision|Evidence-driven planning beyond keyword assignment
Collective intelligence|Independent citations, review of disagreements and joint synthesis
Opportunity generation|More permission-gated triggers beyond deadlines, failures and connections
Durable execution|Parallel stages, cancellation across distributed jobs and timeout budgets
Mission management|Conversational edits and cross-service approval review
Agent Studio|Conversational creation, temporary expiry and specialist tests
Profiles|Per-provider usage and revision deltas
Memory|Scoped knowledge provenance, confidence and corrections
Tools|Approved verified write adapters and discovery beyond read-only tools
Connections|Per-account data access and checkpointed reconnect
Hybrid execution|Unify server research and local state without duplicating effects
Learning|Compare verified outcomes between instruction versions
Performance|Attribution of verified benefit and provider cost when observable
Authority|Temporary access expiry and integration-scoped approval receipts
Central controls|Coordinate halt with existing server operations
Recovery|Provider handoff and automatic reassignment within approved scope
Resources|Token and quota telemetry and fair concurrent scheduling
Meetings|Interactive moderated team responses and voice participation
Reporting|Linked evidence, comparative presentations and follow-up queries
Briefings|Preference-aware periodic summaries with deduplication
Destinations|Complete cross-destination voice commands and search
Accessibility|Validate contrast, frame pacing and offscreen use
Verification|Exercise each tool against isolated live model containers
Release|Complete simulator, physical, migration and distribution gates""".splitlines()
roles=re.findall(r'^        add\("([^"]+)","([^"]+)",(\d),"([^"]+)","[^"]+",\[([^\]]+)\]\)',(src/'MissionPolicy.swift').read_text(),re.M)
assert len(roles)==len({v[0] for v in roles})==30
agents=[dict(id=i,name=name,division=int(d)+1,responsibility=r,tools=tools.replace('.','').split(','),status=partial,verified='Policy permit and readback guards only. Live source operations require verification.') for i,name,d,r,tools in roles]
duties=json.loads((root/'agent-acceptance.json').read_text())
assert set(duties)=={a['id'] for a in agents}
for a in agents:
    a['requiredDuties']=duties[a['id']]
    a['phase']=65
    a['acceptance']='For each duty, verify the role and source permission, inspect the result against an isolated fixture and revoke access before repeating.'
observed=json.loads((root/'evidence.json').read_text())
connections=[]
for k,name,needs,cap,check in re.findall(r'case \.([a-zA-Z]+):return \("([^"]*)","([^"]*)","([^"]*)","([^"]*)"\)',(src/'ConnectionAdapter.swift').read_text()):
    state={'microsoft':'Not started','googleTasks':'Not started','health':'Blocked','watch':'Blocked'}.get(k,partial)
    connections.append(dict(id=k,name=name or k,implementation=state,prerequisites=needs,capability=cap,check=check,liveEvidence='No current device response verified'))
assert len(connections)==22
phases=[]
for n in range(1,94):
    i=str(n)
    baseline=old[n-1] if n<=63 else None
    if n<=18:
        files='FridayDisplay PresenceMesh FridayPortrait CinemaStudio FridayLivingLayer FridayBubble CompassVoice FridayContinuity'
        tests='PresenceMesh FridayPresence FridayContinuity'
        device='Check speech, transitions, interruptions, navigation, frame pacing and energy at 30s, 2m, 5m, 15m, 30m on iPhone.'
        need='Test current SceneKit rig and accessibility fallback on iPhone. Finish cinematic amendment and reconcile prior limitations.'
        deps='Device graphics, authorized audio for voice, compatible appearance preferences'
    elif n<=38:
        files='VerificationCatalog VerificationCenter VerificationLedger VerificationReport VerificationExport LifeInterview Stability'
        tests='ReleaseRecovery VerificationLedger VerificationReport LifeInterview'
        device='Upgrade a test install, interrupt and resume the corresponding check. Compare stored results and exported evidence.'
        need='Check implementation against each setup and test path, including interrupted runs.'
        deps='Stable inventory IDs, protected device storage, source-specific access'
    elif n<=63:
        files='ConnectionEngine ConnectionCommandCenter ConnectionAdapter CloudSession ReminderLinkPolicy WatchWorkoutSync BankDesk GoogleDesk'
        tests='ConnectionAdapter ReminderLinkPolicy WristDelivery'
        device='Verify account isolation, expiration, relaunch and offline replay with authorized test data. Pair Watch where relevant.'
        need='Verify source adapter and close missing reconciliation and authorization paths.'
        deps='Provider authorization and device permissions. HealthKit and companion targets require suitable provisioning.'
    else:
        files='MissionDiagnostic MissionBriefing MissionPolicy MissionEngine MissionControl MissionRooms FridayRegistryReports ConnectionEngine VerificationCenter'
        tests="MissionBriefing MissionPolicy MissionHistory ReleaseRecovery"
        device='Review role scope, interrupt an isolated mission, deny access and verify evidence and recovery on relaunch.'
        need=areas[n-64].split('|')[1]
        deps='Protected storage, registry tools, authority at execution, approved provider for AI requests'
    title=baseline['title'] if baseline else areas[n-64].split('|')[0]
    keys=[i]+(['C'+i] if n<=18 else [])
    lines=[dict(id=f'{k}.{j}',requirement=t,status='In progress',verification='No individual pass recorded') for k in keys for j,t in enumerate(req[k].split(';'),1)]
    refs=['ios-rebuild/Sources/'+s+'.swift' for s in files.split()]
    coverage=['ios-rebuild/Tests/'+s+'Test.swift' for s in tests.split()]
    assert all((root.parent/f).exists() for f in refs+coverage)
    phases.append(dict(phase=n,title=title,implementation=partial,verification='Physical verification required',
        originalRequirements={k:req[k] for k in keys},tasks=lines,files=refs,dependencies=deps,remaining=need,
        coverage=coverage,actualResults='Related Swift suites passed on Linux. No phase-wide pass.',priorEvidence=baseline,sourceAudit=observed.get(i,baseline and baseline["evidenceAndLimits"]),
        knownFailures='Build 57 Intel UI timing failures on Assistant and Life Setup. Retest current build.' if n in (12,17,18,21,25,93) else 'No phase-specific failure established by local policy tests. See prior evidence and open requirements.',
        physical=device,acceptance='Demonstrate each listed behavior using authorized records, preserve prior data and verify failure and recovery paths. '+device))
progress=json.loads((root/'progress.json').read_text())
seen=set()
for phase in phases:
    for task in phase['tasks']:
        key=task['id']
        assert key not in seen
        seen.add(key)
        if key not in progress: continue
        update=progress[key]
        assert update['status'] in statuses[:4] and update['evidence'].strip()
        assert set(update) <= {'status','evidence','verification','automated','physical','blockedReason'}
        result=update.get('verification')
        if result:
            assert result in statuses[4:]
            if result in ('Automated verification passed','Fully verified'):
                assert update.get('automated') and update['status']=='Implementation complete'
            if result=='Fully verified':
                assert update.get('physical')
            if result=='Blocked':
                assert update.get('blockedReason')
        task.update(update)
    if all(t['status']=='Implementation complete' for t in phase['tasks']):
        phase['implementation']='Implementation complete'
        if all(t['verification']=='Fully verified' for t in phase['tasks']):
            phase['verification']='Fully verified'
assert not set(progress)-seen
apple=json.loads((root/'apple66.json').read_text())
assert len(apple['simulator'])==len({x['test'] for x in apple['simulator']})==18
for phase in phases:
    n=phase['phase']
    phase['actualResults']='Related Swift suites passed on Linux. Build 66 compiled and launched in simulator. No phase-wide pass.'
    if n in (12,17,18,21,25,93):
        phase['knownFailures']='Build 57 Intel timing failures in Assistant and Life Setup. Build 66 passed both on Apple silicon. Intel not rerun.'
    if n in (14,15,17,28,91):
        phase['knownFailures']+=' Simulator callback gaps of 1.19s and 3.22s. Profile hardware before judging cause or smoothness.'
report=dict(apple66=apple,connections=connections,statuses=statuses,baseline=base['commit'],scope='Requirements normalized from the three directives and agent extension. C1–18 are additional acceptance gates, not extra phases. Individual evidence is tracked by requirement. Related tests are not end-to-end coverage.',agents=agents,phases=phases)
# Supplemental acceptance requirements
extensions=[]
for line in (root/'extensions.txt').read_text().splitlines():
    key,title,files,deps,requirements,remaining=line.split('|')
    refs=['ios-rebuild/Sources/'+name+'.swift' for name in files.split()]
    assert all((root.parent/path).is_file() for path in refs)
    evidence=[]
    if key in {'G04','G05','G16','G18'}:
        evidence.append('GuideQueueTest.swift • Linux Swift, Build 67 queue subset passed')
    if key in {'A02','A05'}:
        evidence.append('ProjectionTest.swift • Linux Swift, Build 67 cash scenarios passed')
    if key=='G03':
        evidence.append('verification_inventory_test.py • 5 checks passed. Registry discovery only.')
    blocks=[]
    if key in {'A09','A24','G11','A16','A26'}:
        blocks.append('Physical iPhone and paired Watch for hardware evidence. Provisioning for restricted capabilities.')
    if key in {'A11','A13','A25'}:
        blocks.append('Live authorized test accounts and provider configuration for external verification.')
    extensions.append(dict(id=key,directive='Guided Intelligence' if key.startswith('G') else 'Master completion and advanced intelligence',
        title=title,requiredScope=requirements,relatedFiles=refs,dependencies=deps.split(),remaining=remaining,
        implementation=partial if key in {'G01','G02','G03','G04','G05','G06','G08','G10','G11','G13','G15','G16','G17','G18','G19','G20','A02','A03','A05','A07','A09','A10','A11','A12','A16','A17','A18','A19','A23','A24'} else 'In progress',
        configuration='Not assessed',automated='Subset only' if evidence else 'No complete verification',physical='Physical verification required',
        knownFailures=['Simulator frame gaps on Build 66'] if key=='A16' else [],evidence=evidence,externalBlockers=blocks))
keys={x['id'] for x in extensions}
assert keys=={f'G{i:02d}' for i in range(1,21)}|{f'A{i:02d}' for i in range(1,27)} and len(extensions)==46
assert all(set(row['dependencies'])<=keys|set(map(str,range(1,94))) for row in extensions)
for run in ('apple67','apple68'):
    evidence=json.loads((root/(run+'.json')).read_text())
    assert len(evidence['simulator'])==len({row['test'] for row in evidence['simulator']})==19
    assert any(row['test']=='testGuidedSessionPauseResume' for row in evidence['simulator'])
    report[run]=evidence
for row in extensions:
    if row['id'] in ('G01','G16','A19'):
        row['evidence'].append('Build 68 Personal simulator • testGuidedSessionPauseResume passed. No device result.')
        row['automated']='Subset only'
    if row['id'] in ('G02','G03','G13'):
        row['evidence'].append('Build 68 inventory test matches 120 tagged literal fields to unique source locations. Exact navigation not established.')
        row['automated']='Subset only'
    if row['id']=='A16':
        row['knownFailures'].append('Startup simulator callback gaps of 3.60s and 2.04s in Build 68. Hardware impact unknown.')
    if row['id'] in ('G20','A24','A26'):
        row['evidence'].append('Build 68 unsigned packaging, full app, widget, Watch compilation and 19 simulator UI tests passed.')
        row['automated']='Subset only'
report['extensions']=extensions
report['scope']+=' G01–20 and A01–26 extend the baseline. Source references indicate relevant code only. No separate numbered set of 41 decisions was supplied.'
projection=json.loads((root/'projection69.json').read_text())
assert [entry['id'] for entry in projection]==[f'H{i:02}' for i in range(1,27)]
for entry in projection:
    assert entry['remaining'] and entry['physical']
    if entry['physical']=='Physically verified': assert entry.get('deviceEvidence')
    assert all((root.parent/file).is_file() for file in entry['files'])
report['holographicRebuild']=projection
verified72=json.loads((root/'apple72.json').read_text())
assert len({test['test'] for test in verified72['simulator'] if test['result']=='passed'})==20
assert len(verified72['measurements'])==6
report['projectionBuild72']=verified72
report['scope']+=' H01–26 supersede the primitive rendering design. No visual acceptance is inferred from source checks.'
from completion73 import reconcile
reconcile(report)
from group_review import reconcile_groups
reconcile_groups(report)
body=json.dumps(report,indent=2,ensure_ascii=False)+'\n'
path=root/'master.json'
if '--check' in sys.argv:
    assert path.read_text()==body
else:
    path.write_text(body)
print(len(phases),'phases,',len(agents),'agents,',sum(t['status']!='Implementation complete' for p in phases for t in p['tasks']),'groups pending implementation sign-off')
