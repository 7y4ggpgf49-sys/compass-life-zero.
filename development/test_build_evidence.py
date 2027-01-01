import copy
import json
import unittest
from pathlib import Path
from build_evidence import review, timing_review

class ReviewTests(unittest.TestCase):
    def setUp(self):
        self.record=json.loads(Path(__file__).with_name("apple80.json").read_text())
        self.names={r['name'] for r in self.record['simulator']}

    def test_failure_is_retained(self):
        r=review(self.record,self.names)
        self.assertFalse(r['simulatorSuitePassed'])
        self.assertEqual(['testLocalPresentationReadsOnlySelectedMetric'],r['failed'])
        self.assertGreater(r['worstMixedCallbackGapSeconds'],1)

    def test_missing_case_and_missing_fixture(self):
        self.record['simulator']=[r for r in self.record['simulator'] if r['status']=='passed']
        self.record['measurements']=[]
        r=review(self.record,self.names)
        self.assertFalse(r['simulatorSuitePassed'])
        self.assertFalse(r['allMixedFixturesPassed'])
        self.assertIsNone(r['worstMixedCallbackGapSeconds'])

    def test_mixed_latency_is_independent_of_function(self):
        record = json.loads(Path(__file__).with_name("apple82.json").read_text())
        result = timing_review(record['measurements'])
        self.assertEqual(len(result['lateFirstTicks']),12)
        self.assertFalse(result['withinSampleThresholds'])
        self.assertFalse(timing_review([])['withinSampleThresholds'])
        self.assertEqual(len(timing_review([])['missingOrAmbiguous']),15)
        rows = [r for r in record['measurements'] if r['exercise']=='mixed']
        for r in rows:
            r['mainActorLateSeconds']=0.099
            r['tabMillis']={k:299 for k in r['tabMillis']}
        self.assertTrue(timing_review(rows)['withinSampleThresholds'])
        self.assertFalse(timing_review(rows+rows)['withinSampleThresholds'])
        rows[0]['tabMillis']['lifeFirstTick']=300
        rows[1]['mainActorLateSeconds']=0.1
        self.assertEqual(1,len(timing_review(rows)['lateFirstTicks']))
        self.assertEqual(1,len(timing_review(rows)['lateWakes']))

    def test_reject_bad_evidence(self):
        for change in [lambda x:x.update(build=79),lambda x:x['simulator'].append(x['simulator'][0]),
                       lambda x:x['measurements'][0].update(meanHz=float('nan'))]:
            record=copy.deepcopy(self.record)
            change(record)
            with self.assertRaises(ValueError):
                review(record,self.names)
if __name__=='__main__':
    unittest.main()
