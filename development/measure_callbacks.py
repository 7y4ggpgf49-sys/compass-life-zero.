"""Extract allowlisted, measured simulator results from GitHub Actions logs."""
import argparse
import json
import re
from pathlib import Path

CADENCE = re.compile(r'(Simulator display|SceneKit draw|Projection draw) callbacks (\d+) • mean Hz ([\d.]+) • longest gap ([\d.]+)s')
TEST = re.compile(r"Test Case '-\[FridayUITests.FridayUITests (\w+)\]' (passed|failed|skipped) \(([\d.]+) seconds\)")
PHASES = 'startup guidance route readback priorities receipt planner assistant minimize firstBubble pin dismiss reopen'.split()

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
