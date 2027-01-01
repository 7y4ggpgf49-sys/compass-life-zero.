"""Review recorded Apple runs without transferring a pass between revisions."""
from pathlib import Path
import re
import math
import json

ROOT = Path(__file__).resolve().parent

def review(record, expected, build=80):
    if record["build"] != build:
        raise ValueError('Build mismatch')
    results = {}
    for test in record['simulator']:
        name = test['name']
        if name in results or name not in expected:
            raise ValueError('Ambiguous test identity')
        if test['status'] not in {'passed','failed','skipped'}:
            raise ValueError('Unknown result')
        if not math.isfinite(test['seconds']) or test['seconds'] < 0:
            raise ValueError('Invalid measurement')
        results[name] = test['status']
    missing = sorted(set(expected) - set(results))
    mixed = [m for m in record['measurements'] if m['exercise']=='mixed']
    modes = {m['configuration'] for m in mixed}
    complete = (len(mixed) == 3 and modes == {'energy','economy','still'}
                and all(m.get('fixture')=='passed' for m in mixed))
    for m in record['measurements']:
        for k in ['maxGapSeconds','meanHz']:
            if not math.isfinite(m[k]) or m[k]<0:
                raise ValueError('Invalid timing')
    failed = sorted(n for n,s in results.items() if s == 'failed')
    skipped = sorted(n for n,s in results.items() if s == 'skipped')
    return dict(passed=sum(s=='passed' for s in results.values()),failed=failed,
                skipped=skipped,missing=missing,allMixedFixturesPassed=complete,
                simulatorSuitePassed=bool(expected) and not (failed or skipped or missing),
                worstMixedCallbackGapSeconds=max((m['maxGapSeconds'] for m in mixed),default=None),
                worstMixedWakeDelaySeconds=max((m['mainActorLateSeconds'] for m in mixed if 'mainActorLateSeconds' in m),default=None))

def attach_runs(report):
    test_file = ROOT.parent/'ios-rebuild/UITests/FridayUITests.swift'
    tests = re.findall(r'\bfunc (test\w+)\(',test_file.read_text())
    if not tests or len(tests)!=len(set(tests)):
        raise ValueError('Missing or duplicate simulator test definition')
    runs = []
    for commit,run,file in [
        ('e957da12eb1b0dad68649a2640c76ebd731826a8',53026489749,'apple80.json'),
        ('b97e503eec175eb79d754eee01360105c76a3b28',53031295767,'apple80b.json'),
    ]:
        record=json.loads((ROOT/file).read_text())
        runs.append(dict(commit=commit,run=run,evidence=file,review=review(record,tests),results=record))
    report['build80'] = dict(simulatorRuns=runs,
        package=dict(commit=runs[0]['commit'],run=53026482642,artifact=18357132319,
                     sha256='c4697a779d7cda409a69f9b279fdacad53a03aeb355ca794aebcaa5a22db128b',
                     signed=False,checks='CI archive and checksum passed. Independent download forbidden.'),
        physicalEvidence=[],releaseApproved=False,
        interpretation='Simulator intervals include scheduling delays. Legacy planner span marks Life in Build 80. No hardware FPS inferred.')
    report['build82'] = dict(
        commit='73899513e37ce841b882fc639e42c0f5bf3191c9',
        regression=53044862181, nativeRun=53044862103,
        package=dict(run=53044854724,artifact=18361529313,bytes=23068693,
            sha256='9157b0c97e2e8a7c885899668ac53af71499cf78f318d9c164742dab011d701d',
            signed=False,checks='CI archive and checksum passed. Independent download returned HTTP 403.'),
        priorCompileFailures=[
            dict(build=81,run=53043432673,commit='1de24a97bfdf5f97b457255f3c7664086df025d2'),
            dict(build=82,run=53044619185,commit='33be5777b347cee147c3ba64f0ef96d26f333d8f')],
        failure='AssistantScreen type checking exceeded the compiler budget before the view split.',
        localChecks=dict(backendPassed=131,inventoryTestsPassed=7,syntheticStorageRows=22362),
        physicalEvidence=[],releaseApproved=False)
    attach_current(report['build82'],tests,82)
    report['build83'] = dict(
        commit='4fc090a43d82a1ef9f24623848c6a96189c096b8',
        regression=53049579628, nativeRun=53049579617,
        package=dict(run=53049572360,artifact=18365740149,bytes=23067986,
            sha256='9dcc9828d128eff0eaf31169809ba1d5c1620dd8e287264ac71efa0f73e45900',
            signed=False,checks='CI archive and checksum passed. Independent download returned HTTP 403.'),
        localChecks=dict(inventoryTestsPassed=7,syntheticStorageRows=22362),
        physicalEvidence=[],releaseApproved=False)


    attach_current(report["build83"],tests,83)

    for number, commit, native, regression in [
        (84,'4d4b9c96d529fd118906fbf546f096c7d9ed609c',53069759172,53069759188),
        (85,'85307f17604f041d49959d9cc208b11ab86c2de9',53073055848,53073055847),
        (86,'88021c062b66d3dee3da01a2395bf5d4d59a2f20',53178885022,53178884857),
    ]:
        entry=dict(commit=commit, nativeRun=native, regression=regression,
                   package=None, physicalEvidence=[], releaseApproved=False)
        report[f'build{number}']=entry
        if (ROOT/f'apple{number}.json').exists():
            attach_current(entry,tests,number)
        else:
            entry['reviewPending']=True
    report['build84']['optimizedProfile']=dict(nativeRun=53070182328,
        diagnosticOnly=True,results=json.loads((ROOT/'optimized84.json').read_text()))

def timing_review(rows):
    modes = ('energy','economy','still')
    stages = ('lifeFirst','fridayFirst','lifeReturn','fridayReturn')
    missing, slow, wakes = [], [], []
    for mode in modes:
        matches = [r for r in rows if r.get('exercise')=='mixed' and r.get('configuration')==mode]
        m = matches[0] if len(matches)==1 else {}
        times = m.get('tabMillis',{})
        for stage in stages:
            start, tick = times.get(stage+'Appear'), times.get(stage+'Tick')
            key = mode+'/'+stage
            if type(start) is not int or type(tick) is not int or not 0<=start<=tick:
                missing.append(key)
            elif tick>=300:
                slow.append(dict(sample=key,ms=tick))
        delay = m.get('mainActorLateSeconds')
        if type(delay) not in (int,float) or not math.isfinite(delay) or delay<0:
            missing.append(mode+'/wake')
        elif delay>=0.1:
            wakes.append(dict(mode=mode,seconds=delay))
    return dict(missingOrAmbiguous=missing,lateFirstTicks=slow,lateWakes=wakes,
                withinSampleThresholds=not (missing or slow or wakes),
                interpretation='Synthetic mixed simulator run only. No hardware performance acceptance.')


def attach_current(entry,tests,build):
    record=json.loads((ROOT/f'apple{build}.json').read_text())
    entry.update(review=review(record,tests,build),results=record,timing=timing_review(record['measurements']))
