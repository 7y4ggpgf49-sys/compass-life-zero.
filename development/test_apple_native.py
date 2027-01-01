"""Check supplemental tracker integrity independently of native workflow results."""
import json
import unittest
from unittest.mock import patch

if __package__:
    from .apple_native import ROOT, attach
else:
    from apple_native import ROOT, attach


class AppleNativeTests(unittest.TestCase):
    def setUp(self):
        self.report = json.loads((ROOT/'master.json').read_text())
        self.report.pop('appleNative', None)

    def test_preserves_baseline_and_is_repeatable(self):
        original = json.dumps(self.report)
        self.assertEqual(330, self.report['requirementCounts']['original'])
        attach(self.report, 76)
        first = self.report['appleNative']
        attach(self.report, 76)
        self.assertEqual(first, self.report.pop('appleNative'))
        self.assertEqual(original, json.dumps(self.report))

    def test_integrity_and_evidence_boundaries(self):
        attach(self.report, 76)
        phases = self.report['appleNative']
        self.assertEqual([f'N{i:02}' for i in range(1,24)], [p['id'] for p in phases])
        self.assertEqual([15,23,14,20,20,23,24,19,14,19,20,14,23,21,18,16,14,25,21,36,27,13,14],
                         [len(p['tasks']) for p in phases])
        for phase in phases:
            for path in phase['files'] + phase['coverage']:
                self.assertTrue((ROOT.parent/path).is_file(), path)
            for i, task in enumerate(phase['tasks'], 1):
                self.assertEqual(f"{phase['id']}.{i}", task['id'])
                self.assertEqual(phase['id'], task['phase'])
                self.assertEqual(76, task['lastUpdatedBuild'])
                self.assertTrue(task['dependencies'])
                self.assertTrue(task['remainingDefects'])
                for status in ('implementationStatus','verification','automaticStatus','physicalStatus'):
                    self.assertEqual('Requires retesting', task[status])
                self.assertEqual([], task['verificationEvidence'])
                self.assertEqual(phase['externalBlockers'], task['externalBlockers'])
        self.assertTrue(phases[20]['externalBlockers'])

    def test_reject_invalid_graph_duplicate_tasks_and_invalid_sources(self):
        source = (ROOT/'apple_native.txt').read_text()
        for invalid in [source.replace('N01 16 A12|','N02 16 A12|'),
                        source.replace('2 Deliver the complete tracker','2 Deliver updated native source'),
                        source.replace('WorkspaceGrid ', '../other.swift ', 1)]:
            with patch('pathlib.Path.read_text',return_value=invalid):
                with self.assertRaises(ValueError):
                    attach(self.report,76)
            self.assertNotIn('appleNative',self.report)


if __name__ == '__main__':
    unittest.main()
