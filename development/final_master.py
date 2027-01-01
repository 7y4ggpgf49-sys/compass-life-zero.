"""Join acceptance criteria to the master registry without promoting overlapping scope."""
import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent
# A change to previously approved requirements needs explicit review.
DIRECTIVE_SHA256 = 'de6b19d96285a811cfcf43007b829a31602e666319fb69bb993082722ab87360'
AGENTS = ('executive secretary strategy productivity relationships organizer finance budget '
          'investment career business opportunity health fitness nutrition sleep habits learning '
          'research developer automation security maintenance connection data travel shopping '
          'creative communication projects').split()
PENDING = 'Requires retesting'
DEVICE = 'Physical review requires a compatible signed installation and supported hardware.'
RIG = ('Human acceptance needs a professionally detailed licensed character, clothing, groom, '
       'facial rig, skeletal motion and rendered review. Energy is the interim presentation only.')
STALL = ('Build 80 rerun recorded a 2.226 s mixed simulator callback gap and a 1.408 s '
         'wake delay spanning Life and Friday. This does not measure hardware frame rate.')
OVERLAP = ('User reported compact controls over the Today greeting. Retest safe-area layout, '
           'opening and dismissing the keyboard, scrolling and accessible text sizes.')
ACCESS = 'User reported loss of direct visual access inside Friday. Retest transitions with a live conversation.'


def rates(groups):
    """Use the frozen baseline and count positive group-level evidence only."""
    if not groups or len(groups) != len({g['id'] for g in groups}):
        raise ValueError('Expected unique, nonempty acceptance groups')
    counts = dict(implementation=0, automatedVerification=0, physicalVerification=0, finalAcceptance=0)
    for group in groups:
        complete = (group['status'] == 'Implementation complete'
                    and bool(group.get('evidence','').strip()))
        verified = group['verification'] == 'Fully verified'
        auto = (complete and bool(group.get('automated','').strip())
                and (verified or group['verification'] == 'Automated verification passed'))
        device = complete and verified and bool(group.get('physical','').strip())
        counts['implementation'] += int(complete)
        counts['automatedVerification'] += int(auto)
        counts['physicalVerification'] += int(device)
        counts['finalAcceptance'] += int(auto and device and verified)
    return dict(denominator=len(groups),
                basis=('Documented closure of unique original groups in phases 1–93. Excludes all '
                       'overlapping directives, partial credit, source associations, individual test '
                       'and fixture counts. These rates do not estimate lines of code implemented. '
                       'Remaining supplemental requirements still gate product acceptance.'),
                metrics={k:dict(groups=n,percent=round(n*100/len(groups),2)) for k,n in counts.items()})


def review_paths(key, refs, prior):
    # Paths locate implementations to review. They never confer implementation or test credit.
    files, tests = [], []
    if key in ('R01','R02','R47','R52','R53'):
        files.append('development/tracker.py')
        tests.append('development/test_tracker.py')
    if key in ('R05','R46','R48','R49'):
        files.extend(['ios-rebuild/Sources/FridaySimulatorCheck.swift','development/measure_callbacks.py'])
        tests.append('ios-rebuild/UITests/FridayUITests.swift')
    if key in ('R25','R26','R27','R28','R29'):
        for stem in {'R25':['scheduler','agent-platform'], 'R26':['agent-platform','connection-check'],
                     'R27':['connection-check','google-consent'], 'R28':['free-router','private-model'],
                     'R29':['free-agent-router','free-router']}[key]:
            files.append('backend/'+stem+'.mjs')
            tests.append('backend/'+stem+'.test.mjs')
    if key in ('R07','R08','R09','R13','FC'):
        files.extend(['ios-rebuild/Sources/NativeDestinations.swift','ios-rebuild/Sources/RootView.swift'])
    if key in ('R13','R14','FC'):
        files.extend('ios-rebuild/Sources/'+s+'.swift' for s in
                     ['FridayOrbit','FridayTouch','FridayPreferences','FridayBubble','GravityPreview'])
        tests.extend(['ios-rebuild/UITests/FridayUITests.swift','ios-rebuild/Tests/FridayPresenceTest.swift'])
    for ref in refs:
        files.extend(prior[ref]['files'][:1])
        tests.extend([s for s in prior[ref]['coverage'] if s.startswith('ios-rebuild/')][:1])
    for s in files+tests:
        if Path(s).is_absolute() or '..' in Path(s).parts or not (ROOT.parent/s).is_file():
            raise ValueError(f'Invalid review reference {s}')
    if not files or not tests:
        raise ValueError(f'Missing review locations in {key}')
    return list(dict.fromkeys(files)), list(dict.fromkeys(tests))


def attach(report, build):
    raw = (ROOT/'final_master.txt').read_bytes()
    if hashlib.sha256(raw).hexdigest() != DIRECTIVE_SHA256:
        raise ValueError('Final master scope changed. Review acceptance criteria and ID continuity.')
    prior = {str(p['phase']):p for p in report['phases']}
    for name in ('extensions','holographicRebuild','completionDirectives','appleNative','personalOS','adaptivePresence'):
        prior.update({p['id']:p for p in report[name]})
    groups = [t for p in report['phases'] for t in p['tasks']]
    report['completionRates'] = rates(groups)
    if report['completionRates']['denominator'] != report['requirementCounts']['original']:
        raise ValueError('Acceptance denominator changed')
    roster = {a['id']:a for a in report['agents']}
    if len(roster) != len(report['agents']) or not set(AGENTS).issubset(roster):
        raise ValueError('Required specialist identity is missing or duplicated')
    sections = {}
    for line in raw.decode('utf-8').splitlines():
        if not line or line.startswith('#'):
            continue
        key, title, refs, needs, criteria, items = line.split('|')
        deps = [] if needs == '-' else needs.split()
        refs = refs.split()
        if key in prior or key in sections or set(deps)-sections.keys() or set(refs)-prior.keys():
            raise ValueError(f'Invalid phase or cross-reference {key}')
        files,tests = review_paths(key,refs,prior)
        tasks=[]
        for index,requirement in enumerate(items.split(';'),1):
            ident = f'{key}.{index}'
            issues, blockers = [], []
            if key=='R49' or ident in ('R05.9','R53.16'):
                blockers.append(DEVICE)
            if ident in ('FC.6','FC.13','R14.1','R14.5','R14.6'):
                blockers.append(RIG)
            if ident in ('FC.1','FC.2','FC.3','FC.4','R06.17','R13.16'):
                issues.append(OVERLAP)
            if ident in ('FC.5','FC.8','R14.13'):
                issues.append(ACCESS)
            if ident in ('R05.3','R05.5','R05.6'):
                issues.append(STALL)
            if ident in ('R49.4','R49.5','R49.6','R49.7'):
                blockers.append('Live verification requires source-specific authorization with isolated test data.')
            task = dict(id=ident, phase=key, requirement=requirement, acceptance=criteria,
                        dependencies=deps, relatedScope=refs, files=files, coverage=tests,
                        implementationStatus=PENDING, verification=PENDING,
                        automaticStatus=PENDING, physicalStatus=PENDING, verificationEvidence=[],
                        automatedEvidence=[],physicalEvidence=[],remainingDefects=issues+[criteria],
                        externalBlockers=blockers, lastUpdatedBuild=build)
            if STALL in issues:
                task['automatedEvidence'].append(dict(
                    build=80, run=53031295767, evidence='development/apple80b.json',
                    type='Simulator timing observation', observation=STALL))
            if key == 'R21' and index<=30:
                role = roster[AGENTS[index-1]]
                division = 1 + sum(index>last for last in (6,12,18,25))
                if role['division'] != division:
                    raise ValueError('Specialist division changed')
                task.update(agentID=role['id'], division=role['division'], requiredDuties=role['requiredDuties'],
                            sharedCriteria=[f'R21.{n}' for n in range(31,45)])
            tasks.append(task)
        sections[key]=dict(id=key,title=title,dependencies=deps,relatedScope=refs,
                           acceptance=criteria,files=files,coverage=tests,tasks=tasks,
                           implementationStatus=PENDING,verification=PENDING,lastUpdatedBuild=build,
                           knownFailures=list(dict.fromkeys(x for t in tasks for x in t['remainingDefects'][:-1])),
                           externalBlockers=list(dict.fromkeys(x for t in tasks for x in t['externalBlockers'])))
    if (list(sections)!=[f'R{i:02}' for i in range(1,54)]+['FC'] or
        len(sections['R21']['tasks'])!=44 or len(sections['FC']['tasks'])!=14):
        raise ValueError('Incomplete final scope')
    report['fridayCorrection']=[sections.pop('FC')]
    report['finalMaster']=list(sections.values())
    report['verificationDimensions']=[t['requirement'] for t in sections['R47']['tasks']]
    report['directiveSources'] = dict(finalMaster=dict(
        path='development/final_master.txt', sha256=DIRECTIVE_SHA256,
        phaseCount=len(sections), tasks=sum(len(p['tasks']) for p in sections.values()),
        fridayCorrections=len(report['fridayCorrection'][0]['tasks']),
        normalized=True, source='Final master development and completion directive with Friday correction'))
    report['scope']+=(' R01–53 and FC.1–14 retain the latest directive. Related scope and source '
                      'locations identify prior requirements to inspect without inheriting test results. '
                      'FC takes precedence on compact communication and direct access to the dedicated '
                      'cinematic experience. Ordinary screens must keep the no-roaming and idle-space rules.')
