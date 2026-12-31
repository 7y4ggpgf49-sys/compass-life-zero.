"""Review recorded Apple runs without transferring a pass between revisions."""
from pathlib import Path
import re
import math
import json

ROOT = Path(__file__).resolve().parent

def review(record, expected):
    if record['build'] != 80:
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
