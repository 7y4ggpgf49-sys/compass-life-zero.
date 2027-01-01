"""Export timing comparisons from completed mixed runs only."""
import csv
import json
import sys
from pathlib import Path
from measure_callbacks import TABS


def extract(record):
    data={}
    for row in record['measurements']:
        if row['exercise']!='mixed':
            continue
        mode=row['configuration']
        if mode in data or mode not in ('energy','economy','still') or row.get('fixture')!='passed':
            raise ValueError('Ambiguous or unsuccessful mixed sample')
        data[mode]=row
    if len(data)!=3:
        raise ValueError('Missing mixed mode')
    return data


def compare(a,b):
    before,after=extract(a),extract(b)
    for mode,row in after.items():
        for tab in TABS:
            d=row.get('diagnostics',{}).get(tab,{})
            ms=row['tabMillis']
            start=ms.get(tab+'Appear')
            tick=ms.get(tab+'Tick')
            prior=before[mode]['tabMillis'].get(tab+'Tick')
            if (any(type(n) is not int or n<0 for n in (start,tick,prior)) or start>tick):
                raise ValueError('Missing or invalid timing')
            yield dict(mode=mode,selection=tab,baselineMS=prior,appearMS=start,afterAppearanceMS=tick-start,
                       displayTickMS=tick,deltaMS=tick-prior,under300=tick<300,
                       callbackWallMS=d.get('callbackWall'),processCPUMS=d.get('processCPU'),
                       **{v+'Bodies':d.get(v,0) if d else None for v in ('assistant','access','tabs','life','friday')})


if __name__=='__main__':
    rows=list(compare(*(json.loads(Path(p).read_bytes()) for p in sys.argv[1:])))
    writer=csv.DictWriter(sys.stdout,fieldnames=list(rows[0]))
    writer.writeheader()
    writer.writerows(rows)
