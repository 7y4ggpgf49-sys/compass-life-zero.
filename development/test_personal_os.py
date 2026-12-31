"""Regression checks for task identity, dependencies and evidence separation."""
import json
import unittest
from unittest.mock import patch
from pathlib import Path

if __package__:
    from .personal_os import attach
else:
    from personal_os import attach

ROOT = Path(__file__).resolve().parent


class DirectiveTests(unittest.TestCase):
    def setUp(self):
        self.report = json.loads((ROOT/'master.json').read_text())
        self.report.pop('personalOS', None)
        self.report.pop('adaptivePresence', None)

    def test_preserves_history(self):
        before = json.dumps(self.report)
        attach(self.report,78)
        after = json.dumps(self.report)
        attach(self.report,78)
        self.assertEqual(after, json.dumps(self.report))
        for field in ('personalOS','adaptivePresence'):
            self.report.pop(field)
        self.assertEqual(before, json.dumps(self.report))

    def test_task_boundaries(self):
        attach(self.report,78)
        self.assertEqual(40, len(self.report['adaptivePresence'][18]['tasks']))
        for field, count in [('personalOS',626), ('adaptivePresence',307)]:
            self.assertEqual(count, sum(len(p['tasks']) for p in self.report[field]))
        seen = set()
        for field,prefix,count in [('personalOS','P',29),('adaptivePresence','F',20)]:
            phases = self.report[field]
            self.assertEqual([f'{prefix}{i:02}' for i in range(1,count+1)], [p['id'] for p in phases])
            for phase in phases:
                self.assertTrue(phase['tasks'])
                for i,task in enumerate(phase['tasks'],1):
                    self.assertEqual(task['id'],f"{phase['id']}.{i}")
                    self.assertNotIn(task['id'],seen)
                    seen.add(task['id'])
                    self.assertTrue(task['dependencies'])
                    self.assertEqual(task['lastUpdatedBuild'],78)
                    self.assertTrue(task['remainingDefects'])
                    for status in ('verification','automaticStatus','physicalStatus','implementationStatus'):
                        self.assertEqual(task[status],'Requires retesting')
                    self.assertEqual([],task['verificationEvidence'])
                    for path in task['files']+task['coverage']:
                        self.assertTrue((ROOT.parent/path).is_file(),path)

    def test_reject_partial_directives(self):
        text = (ROOT/'personal_os.txt').read_text()
        for source in (text.partition('F20|')[0], text.replace('P02|','P01|',1)):
            with patch.object(Path,'read_text',return_value=source):
                with self.assertRaises(ValueError):
                    attach(self.report,78)
            self.assertNotIn('personalOS',self.report)
            self.assertNotIn('adaptivePresence',self.report)


if __name__ == '__main__':
    unittest.main()
