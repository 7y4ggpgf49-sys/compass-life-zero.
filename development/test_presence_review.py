import json
from pathlib import Path
import unittest
from review_presence import REPOSITORY, METHOD, analyze, unique


class PresenceReview(unittest.TestCase):
    def setUp(self):
        self.master = json.loads(Path(__file__).with_name("master.json").read_bytes())
        version = "1.6 (%s)" % self.master['completionDirectives'][0]['lastUpdatedBuild']
        self.event = dict(build=version,method=METHOD,at='2026-12-31T10:00:00Z',
                          result='Fail',observation='canary')
        self.entry = dict(feature=dict(id='guided.F19.01'),history=[self.event],result='Fail')
        self.report = dict(repository=REPOSITORY,build=version,entries=[self.entry])

    def run_review(self):
        return analyze(self.report,self.master)

    def test_review_only(self):
        result = self.run_review()
        self.assertEqual(result['review'],['F19.1'])
        self.assertEqual(result['counts']['Missing from export'],39)
        self.assertNotIn('canary',json.dumps(result))
        self.event['result']=self.entry['result']='Pass'
        self.assertFalse(self.run_review()['automaticAcceptance'])

    def test_wrong_context(self):
        for key,value in [('method','User • simulator'),('method','User voice'),('build','old'),('result','Pass')]:
            original = self.event[key]
            self.event[key]=value
            self.assertFalse(self.run_review()['review'])
            self.event[key]=original
        self.entry['deferred']=True
        self.assertEqual(self.run_review()['counts']['Deferred'],1)

    def test_reject_ambiguous_evidence(self):
        with self.assertRaises(ValueError):
            unique([('build',1),('build',2)])
        self.report['entries'].append(self.entry)
        with self.assertRaises(ValueError):
            self.run_review()
        self.report['entries'].pop()
        self.entry['history'].append(dict(self.event,at='2026-12-30T11:00:00Z'))
        with self.assertRaises(ValueError):
            self.run_review()
