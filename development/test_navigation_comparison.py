import json
import unittest
from pathlib import Path
from compare_navigation import compare


class NavigationComparison(unittest.TestCase):
    def setUp(self):
        self.record = json.loads(Path(__file__).with_name('apple83.json').read_text())

    def test_completeness(self):
        rows=list(compare(self.record,self.record))
        self.assertEqual(len(rows),12)
        self.assertEqual(len({(r['mode'],r['selection']) for r in rows}),12)
        self.assertTrue(all(r['deltaMS']==0 and not r['under300'] for r in rows))
        self.assertTrue(all(r['callbackWallMS'] is None for r in rows))

    def test_invalid_timing(self):
        mixed=next(m for m in self.record['measurements'] if m['exercise']=='mixed')
        mixed['tabMillis']['lifeReturnTick']=0
        with self.assertRaises(ValueError):
            list(compare(self.record,self.record))

    def test_missing_or_duplicate_mode(self):
        mixed=[m for m in self.record['measurements'] if m['exercise']=='mixed']
        for rows in (mixed[:-1],mixed+[mixed[0]]):
            with self.assertRaises(ValueError):
                list(compare(self.record,dict(measurements=rows)))

    def test_failed_fixture(self):
        next(m for m in self.record['measurements'] if m['exercise']=='mixed')['fixture']='failed'
        with self.assertRaises(ValueError):
            list(compare(self.record,self.record))
