import copy
import json
import unittest
from pathlib import Path
from build_evidence import review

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

    def test_reject_bad_evidence(self):
        for change in [lambda x:x.update(build=79),lambda x:x['simulator'].append(x['simulator'][0]),
                       lambda x:x['measurements'][0].update(meanHz=float('nan'))]:
            record=copy.deepcopy(self.record)
            change(record)
            with self.assertRaises(ValueError):
                review(record,self.names)
if __name__=='__main__':
    unittest.main()
