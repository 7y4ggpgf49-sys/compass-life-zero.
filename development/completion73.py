"""Reconcile open groups without converting related evidence to sign-off."""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BUILD = 86
STATUS = ['Not implemented', 'Partially implemented', 'Implemented',
          'Automatically verified', 'Physically verified', 'Failed', 'Blocked', 'Requires retesting']
ORIGIN = '69c55e6918ae0d7a167a16f33e5499bc0df59921c9f5614f07496cac049c7ce6'
GROUPS = '3cef356ca35c2073aba5ead436865788a401e2b8f2b11c488cd0c3f064c742b5'
FAILURES = {
    'movement': 'User-reported physical failure on Build 72. Miniature figure slides without purposeful movement or credible body mechanics. Retest with actual motion footage.',
    'visual': 'User-reported physical failure on Build 72. Generic avatar, clothing, framing and materials do not meet the required cinematic standard. Retest with captures.',
    'stall': 'Build 72 mixed simulator workload reached a 4.58 s callback gap. Root cause and hardware impact remain open.'
}

def sections():
    groups = {}
    for line in (ROOT/'directives73.txt').read_text().splitlines():
        if not line or line.startswith('#'):
            continue
        if '|' in line:
            key,title,links,stems,tests,acceptance = line.split('|')
            assert key not in groups
            files = ['ios-rebuild/Sources/'+x+'.swift' for x in stems.split()]
            coverage = ['ios-rebuild/Tests/'+x+'Test.swift' for x in tests.split()]
            if key in ('M11','D13','V05'):
                coverage += ['ios-rebuild/UITests/FridayUITests.swift']
            if key in ('V01','M02','D02'):
                files += ['ios-rebuild/Character/bake.py']
            assert all((ROOT.parent/f).is_file() for f in files+coverage),key
            if key in ('D11','D12','V06','M12'):
                files += ['development/tracker.py','development/completion73.py']
                coverage.append('development/test_tracker.py')
            groups[key] = dict(id=key,title=title,dependencies=links.split(),files=files,
                               coverage=coverage,acceptance=acceptance,tasks=[])
        else:
            assert line not in groups[key]['tasks']
            groups[key]['tasks'].append(line)
    assert list(groups)==[prefix+f'{i:02}' for prefix,n in [('D',14),('M',12),('V',6)] for i in range(1,n+1)]
    return groups

def reconcile(report):
    phases = report['phases']
    pairs = [(p['phase'],t['id'],t['requirement']) for p in phases for t in p['tasks']]
    assert len(pairs)==330 and hashlib.sha256(json.dumps(pairs,ensure_ascii=False).encode()).hexdigest()==GROUPS
    origin = Path('/workspace/shared/Compass72/master.json')
    if origin.is_file():
        assert hashlib.sha256(origin.read_bytes()).hexdigest()==ORIGIN
    report['recoveryBaseline']=dict(build=72,source=report['projectionBuild72']['source'],
        registry='c23a9c2:development/master.json',sha256=ORIGIN)
    report['assessmentStatuses']=STATUS
    report['scope']+=' D01–14, M01–12 and V01–06 are overlapping acceptance sections. They do not change the original 330-group denominator. Last updated build is the audit target. Related source files and test coverage are review leads, never proof of a pass. Requires retesting includes unassessed implementation.'
    for phase in phases:
        number = phase['phase']
        failures = []
        if number in (5,6,9): failures.append(FAILURES['movement'])
        if number in (2,7,10): failures.append(FAILURES['visual'])
        if number in (15,17,28): failures.append(FAILURES['stall'])
        for task in phase['tasks']:
            state = {'Not started':'Not implemented','Implementation complete':'Implemented',
                     'Partially implemented':'Partially implemented','In progress':'Requires retesting'}[task['status']]
            task.update(phase=number,dependencies=phase['dependencies'],implementationStatus=state,
                files=phase['files'],coverage=phase['coverage'],lastUpdatedBuild=BUILD,
                verificationEvidence=[task[k] for k in ('evidence','automated','physical') if task.get(k)],
                remainingDefects=failures+[phase['remaining']],externalBlockers=[task['blockedReason']] if task.get('blockedReason') else [])
    all_tasks = [t for p in phases for t in p['tasks']]
    verified = sum(t['verification']=='Fully verified' for t in all_tasks)
    report['requirementCounts']=dict(original=len(pairs),fullyVerified=verified,remaining=len(pairs)-verified,
        implementationComplete=sum(t['status']=='Implementation complete' for t in all_tasks))
    prev = report['extensions']+report['holographicRebuild']
    valid = {str(p['phase']) for p in phases}|{p['id'] for p in prev}
    for entry in prev:
        entry.update(lastUpdatedBuild=BUILD,phase=entry['id'],
            requirement=entry.get('requiredScope',entry.get('acceptance')),
            implementationStatus='Partially implemented' if entry['implementation']=='Partially implemented' else 'Requires retesting',
            verificationEvidence=list(entry['evidence']),coverage=[entry['automated']])
        entry.setdefault('files',entry.get('relatedFiles',[]))
        entry.setdefault('externalBlockers',entry.get('external',[]))
        for name,keys in [('movement',('H10','H11','H20','H24')),('visual',('H03','H07','H24')),('stall',('H22','A16'))]:
            if entry['id'] in keys:
                entry['knownFailures'].append(FAILURES[name])
        entry['remainingDefects']=entry['knownFailures']+[entry['remaining']]
    rows=sections()
    for key,row in rows.items():
        assert set(row['dependencies'])<=valid and row['tasks']
        issues=[]
        if key.startswith('M') or key=='D02': issues.append(FAILURES['movement'])
        if key.startswith('V') or key=='D02': issues.append(FAILURES['visual'])
        if key in ('D01','M10'): issues.append(FAILURES['stall'])
        blocked=[]
        if key in ('M11','V05','D13','D14'):
            blocked.append('Physical acceptance requires a compatible signed installation and device access.')
        if key in ('D06','D08','D09'):
            blocked.append('Live validation requires service-specific authorization or device provisioning where applicable.')
        if key in ('V01','M02','D02'):
            blocked.append('Cinematic acceptance requires licensed or original detailed skin, eyes, lashes, fitted garments, groom, facial rig and compatible contact-aware motion. Build 72 materials and poses failed review. Asset authoring remains open.')
        row.update(lastUpdatedBuild=BUILD,knownFailures=issues,externalBlockers=blocked,
                   verification='Failed' if key in ('M01','V01') else 'Requires retesting')
        if key=='D04':
            row['tasks']+=['Complete all approved duties for '+agent['name'] for agent in report['agents']]
        row['tasks']=[dict(id=key+'.'+str(i),phase=key,requirement=text,
            implementationStatus='Requires retesting',verification='Requires retesting',
            files=row['files'],dependencies=row['dependencies'],coverage=row['coverage'],
            verificationEvidence=[],remainingDefects=[row['acceptance']],externalBlockers=blocked,
            lastUpdatedBuild=BUILD) for i,text in enumerate(row['tasks'],1)]
    from build_evidence import attach_runs
    attach_runs(report)
    report['completionDirectives']=list(rows.values())
    ids=[t['id'] for p in phases+report['completionDirectives'] for t in p['tasks']]
    assert len(ids)==len(set(ids))
    from apple_native import attach
    attach(report,BUILD)
    from personal_os import attach as attach_personal
    attach_personal(report,BUILD)
    from final_master import attach as attach_final
    attach_final(report,BUILD)
    native=(report['appleNative']+report['personalOS']+report['adaptivePresence']
            +report['finalMaster']+report['fridayCorrection'])
    report['scope']+=' N01–23 add the Apple-native reconstruction acceptance tasks. P01–29 and F01–20 extend it. F overrides permanent banners and floating objects. Original groups are retained independently.'
    tasks={t['id']:t for t in all_tasks+[x for row in list(rows.values())+native for x in row['tasks']]}
    for update in json.loads((ROOT/'evidence73.json').read_text()):
        # Supplemental checks can establish partial implementation only.
        # A completed original requires the evidence gates in tracker.py.
        assert update['evidence'].strip() and update['implementationStatus']=='Partially implemented'
        assert update['tasks'] and len(set(update['tasks']))==len(update['tasks'])
        for key in update['tasks']:
            current=tasks[key]
            for field in ('files','coverage'):
                extras=update.get(field,[])
                for f in extras:
                    assert not Path(f).is_absolute() and ".." not in Path(f).parts and f.startswith(("backend/","ios-rebuild/")),f
                    assert (ROOT.parent/f).is_file(),f
                current[field]=list(dict.fromkeys([*current[field],*extras]))
            if current['implementationStatus']!='Implemented':
                current['implementationStatus']=update['implementationStatus']
            current['verificationEvidence'].append(update['evidence'])
    for row in list(rows.values())+native:
        if row['id']=='D04':
            for task,agent in zip(row['tasks'][-30:], report['agents']):
                task['agentID']=agent['id']
                task['requiredDuties']=agent['requiredDuties']
        row['implementationStatus']='Partially implemented' if any(t['verificationEvidence'] for t in row['tasks']) else 'Requires retesting'

    for item in tasks.values():
        item['physicalStatus']='Physically verified' if item.get('physical') and item['verification']=='Fully verified' else 'Requires retesting'
        item['automaticStatus']='Automatically verified' if item.get('automated') and item['verification'] in ('Fully verified','Automated verification passed') else 'Requires retesting'
    for code in ['D01','M10','V05']:
        section=rows[code]
        if code=='V05':
            section['knownFailures'].append('Build 75 portrait capture had visibly coarsened filaments. See projection-images/Portrait75.jpg. Requires hardware retest.')
        else:
            section['knownFailures'].append('Build 75 economy exercise recorded a 3.675 s callback gap, even after isolation of panel state.')
    for agent in report['agents']:
        agent['lastUpdatedBuild']=BUILD
        agent['verificationEvidence']=['MissionPolicyTest checks local policy and readback guards across all 30 registered default roles. No role-wide verification.']
        agent['physicalStatus']='Requires retesting'
    for connection in report['connections']:
        connection['lastUpdatedBuild']=BUILD
        connection['physicalStatus']='Requires retesting'

    # Keep functional evidence distinct from the independent timing gate.
    for number in range(83,BUILD+1):
        current = report[f'build{number}']
        if current.get('reviewPending'):
            continue
        by_name = {t['name']:t['status'] for t in current['results']['simulator']}
        for case, subjects, image in [
            ('testAwakeningGreetsOnceWithoutMicrophone',['FC.1','FC.2','FC.3','FC.9','FC.12'],'Compact'),
            ('testLongConversationKeepsFullTextAsPassagesAdvance',['FC.2','FC.3','FC.12'],'Passage'),
            ('testLocalPresentationReadsOnlySelectedMetric',['FC.5','FC.7','FC.8','FC.12','FC.13'],'Stage')]:
            for name in subjects:
                item=tasks[name]
                item['automatedEvidence'].append(dict(build=number,run=current['nativeRun'],test=case,
                    status=by_name.get(case,'missing'),capture=f'development/projection-images/{image}{number}.jpg'))
        if not current['timing']['withinSampleThresholds']:
            for name in ['R05.3','R05.5']:
                item=tasks[name]
                item['automaticStatus']='Failed'
                item['remainingDefects'].append(f'Build {number} mixed simulator latency exceeded the acceptance thresholds. Hardware review outstanding.')
                item['automatedEvidence'].append(dict(build=number,run=current['nativeRun'],evidence=f'development/apple{number}.json',
                    type='Simulator latency',samples=current['timing']))
