"""Extract allowlisted, measured simulator results from GitHub Actions logs."""
import argparse
import json
import re
from pathlib import Path

CADENCE = re.compile(r'(Simulator display|SceneKit draw|Projection draw) callbacks (\d+) • mean Hz ([\d.]+) • longest gap ([\d.]+)s')
TEST = re.compile(r"Test Case '-\[FridayUITests.FridayUITests (\w+)\]' (passed|failed|skipped) \(([\d.]+) seconds\)")
PHASES = 'startup guidance route readback priorities receipt planner assistant lifeFirst fridayFirst lifeReturn fridayReturn minimize firstBubble pin dismiss reopen'.split()

TABS = ('lifeFirst', 'fridayFirst', 'lifeReturn', 'fridayReturn')


def tab_diagnostics(line):
    """CPU covers the whole process. Wall time is measured when the callback runs."""
    result = {}
    fields = line.partition(" • tab diagnostics ")[2].split(" • ")[0].strip()
    allowed = {'processCPU','callbackWall','tabs','life','assistant','access','friday'}
    seen=set()
    for part in fields.split(';'):
        key, _, value = part.partition('[')
        if key not in TABS or not value.endswith(']'):
            continue
        if key in seen:
            result.pop(key,None)
            continue
        seen.add(key)
        data={}
        for pair in value[:-1].split(','):
            label, _, number=pair.partition('=')
            if label in data or label not in allowed or not re.fullmatch('[0-9]{1,8}',number):
                break
            data[label]=int(number)
        else:
            if {'processCPU','callbackWall'} <= data.keys():
                result[key]=data
    return result


def tab_measurements(line):
    """Return only named simulator spans. Missing and inconsistent readings cannot pass."""
    fields = line.partition(" • tab ms ")[2].split(" • ")[0]
    allowed = {tab + suffix for tab in TABS for suffix in ('Appear', 'Tick', 'Setup')}
    timings = {}
    duplicate = set()
    for field in fields.strip().split(','):
        name, _, value = field.partition('=')
        if name not in allowed or not re.fullmatch(r'[0-9]{1,8}',value):
            continue
        if name in timings:
            duplicate.add(name)
        timings[name] = int(value)
    for name in duplicate:
        del timings[name]
    status = {}
    for tab in TABS:
        appeared = timings.get(tab+'Appear')
        tick = timings.get(tab+'Tick')
        if appeared is None or tick is None or appeared > tick:
            status[tab] = 'missing or invalid'
        elif tick >= 300:
            status[tab] = 'over target'
        else:
            status[tab] = 'within simulator target'
    return dict(tabMillis=timings, navigation=status)


def observations(lines,build):
    measures,tests=[],[]
    modes=['energy','economy','still'] if build>=73 else ['hologram','economy']
    mixed=0
    samples={}
    for line in lines:
        if match:=TEST.search(line):
            name,result,duration=match.groups()
            tests.append(dict(name=name,status=result,seconds=float(duration)))
        if not (match:=CADENCE.search(line)):
            continue
        kind,count,hz,gap=match.groups()
        row=dict(callback=kind,count=int(count),meanHz=float(hz),maxGapSeconds=float(gap))
        if '11-record encrypted recovery' in line or 'FAIL •' in line:
            row['exercise']='mixed'
            if build >= 81:
                row.update(tab_measurements(line))
            if build>=84:
                row['diagnostics']=tab_diagnostics(line)
            row['configuration']=modes[mixed] if mixed<len(modes) else 'unknown'
            mixed+=1
            row['fixture']='passed' if 'PASS • 11-record' in line else 'failed'
            if clearance:=re.search(r'guided clearance (clear|not-cleared)',line):
                row['clearance']=clearance[1]
            if label:=re.search(r'observed during (\w+)',line):
                row['callbackStage']=label[1] if label[1] in PHASES else 'unknown'
                row['stageMillis']={k:int(v) for k,v in re.findall(r'(\w+)=(\d+)',line) if k in PHASES}
        else:
            row['exercise']='isolated'
            i=samples.get(kind,0)
            samples[kind]=i+1
            row['configuration']=['portrait','full'][i] if i<2 else 'unknown'
        if wake:=re.search(r'wake delay ([0-9.e+-]+)s from (\w+) to (\w+)',line):
            if wake[2] in PHASES and wake[3] in PHASES:
                row.update(mainActorLateSeconds=float(wake[1]),wakeFrom=wake[2],wakeTo=wake[3])
        if build >= 81 and row['exercise']=='mixed':
            late = row.get('mainActorLateSeconds')
            row['wakeReview'] = ('unavailable' if late is None else 'investigate' if late >= .1 else 'within simulator target')
        measures.append(row)
    # Never infer the identity of missing mixed samples from their position.
    for row in measures:
        if row['exercise']=='mixed' and mixed!=len(modes):
            row['configuration']='unknown'
        elif row['exercise']=='isolated' and samples[row['callback']]!=2:
            row['configuration']='unknown'
    return dict(build=build,simulator=tests,measurements=measures,physical=[],
                interpretation='Intervals between callbacks, not hardware FPS. Stage at callback arrival does not establish causation. Durations include waits.')

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('build',type=int)
    parser.add_argument('log',type=Path)
    args=parser.parse_args()
    with args.log.open(errors='replace') as f:
        print(json.dumps(observations(f,args.build),indent=2))
