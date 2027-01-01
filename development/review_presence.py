"""Offline triage of a JSON export from the guided presence review.

Never ingest observations into the master automatically. A local export is
user-provided evidence to inspect, not an attestation of hardware execution.
"""
from datetime import datetime
import json
from pathlib import Path
import sys

REPOSITORY = '7y4ggpgf49-sys/compass-life-zero.'
METHOD = 'User • device observation'
VERDICTS = {'Pass','Fail','Blocked','Retest required','Not tested','Testing','Not applicable'}


def analyze(report, master):
    build = master['completionDirectives'][0]['lastUpdatedBuild']
    version = f'1.6 ({build})'
    if report.get('repository') != REPOSITORY or report.get('build') != version:
        raise ValueError('Export repository or revision does not match')
    group = next(p for p in master['adaptivePresence'] if p['id']=='F19')
    ids = {f'guided.F19.{int(t["id"].split(".")[1]):02}':t['id'] for t in group['tasks']}
    if len(ids)!=40:
        raise ValueError('Review updated presence definitions before continuing')
    selected = {}
    for item in report['entries']:
        key = item['feature']['id']
        if key not in ids:
            continue
        if key in selected:
            raise ValueError('Duplicate presence observation')
        selected[key] = item
    if not selected:
        raise ValueError('Select presence review in the verification export')
    result = {}
    for key,task in ids.items():
        entry = selected.get(key)
        status = 'Missing from export'
        if entry is not None:
            events = entry['history']
            current = events[-1] if events else {}
            verdict = entry['result']
            if verdict not in VERDICTS:
                raise ValueError('Unknown verdict')
            if entry.get('deferred') is True:
                status = 'Deferred'
            elif not events:
                status = 'No observation'
            elif current.get('build')!=version or current.get('result')!=verdict:
                status = 'Requires retesting'
            elif current.get('method') != METHOD:
                status = 'No current guided device observation'
            else:
                dates = [datetime.fromisoformat(e['at']) for e in events]
                if any(x.tzinfo is None for x in dates) or dates!=sorted(dates):
                    raise ValueError('Ambiguous observation sequence')
                status = 'Reported '+verdict
        result[task] = status
    return dict(build=build,automaticAcceptance=False,observations=result,
                counts={s:list(result.values()).count(s) for s in sorted(set(result.values()))},
                review=[k for k,s in result.items() if s=='Reported Fail'],
                note='Review source evidence separately. No rows have been signed off.')


def unique(pairs):
    result = dict(pairs)
    if len(result)!=len(pairs):
        raise ValueError('Duplicate JSON key')
    return result


if __name__=='__main__':
    try:
        with Path(sys.argv[1]).open('rb') as stream:
            data = stream.read(32*1024*1024+1)
        if len(data)>32*1024*1024:
            raise ValueError('Select a smaller export')
        report = json.loads(data, object_pairs_hook=unique)
        master = json.loads(Path(sys.argv[2]).read_bytes())
        print(json.dumps(analyze(report,master),indent=2))
    except (OSError, ValueError, TypeError, KeyError, IndexError, AttributeError, RecursionError):
        sys.exit('Cannot review. Check JSON files, selected presence rows, build and event order.')
