"""Check the generated tracker and reject unsafe evidence edits in disposable copies."""
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

class GateTests(unittest.TestCase):
    def setUp(self):
        scratch=tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        current=Path(__file__).resolve().parent
        self.root=Path(scratch.name)/'development'
        self.root.mkdir()
        for name in ['tracker.py','apple72.json','projection69.json','extensions.txt','apple67.json','apple68.json','apple66.json','baseline57.json','progress.json','evidence.json','requirements.txt','agent-acceptance.json']:
            shutil.copy(current/name,self.root/name)
        (self.root.parent/'ios-rebuild').symlink_to(current.parent/'ios-rebuild',target_is_directory=True)
        self.progress=self.root/'progress.json'
        self.updates=json.loads(self.progress.read_text())

    def generate(self,valid=True):
        self.progress.write_text(json.dumps(self.updates))
        result=subprocess.run([sys.executable,'tracker.py'],cwd=self.root,capture_output=True)
        self.assertEqual(result.returncode==0,valid,result.stderr)
        if valid:
            return json.loads((self.root/'master.json').read_text())

    def test_coverage(self):
        report=self.generate()
        self.assertEqual(list(range(1,94)),[p['phase'] for p in report['phases']])
        self.assertEqual(30,len(report['agents']))
        self.assertEqual(46,len(report["extensions"]))
        self.assertTrue(all(x["physical"]=="Physical verification required" for x in report["extensions"]))
        for p in report['phases'][:18]:
            self.assertIn('C'+str(p['phase']),p['originalRequirements'])

    def test_no_inferred_completion(self):
        self.updates['1.1']=dict(status='Implementation complete',verification='Automated verification passed',automated='test fixture',evidence='fixture only')
        report=self.generate()
        self.assertEqual(report['phases'][0]['implementation'],'Partially implemented')
        self.assertNotEqual(report['phases'][0]['verification'],'Fully verified')

    def test_no_physical_pass_from_automation(self):
        self.updates['1.1']=dict(status='Implementation complete',verification='Fully verified',automated='test fixture',evidence='fixture only')
        self.generate(False)

    def test_blockers_require_explanation(self):
        self.updates['1.1']=dict(status='Not started',verification='Blocked',evidence='fixture only')
        self.generate(False)

    def test_stray_requirement(self):
        self.updates['94.1']=dict(status='Not started',evidence='fixture only')
        self.generate(False)

if __name__=='__main__':
    unittest.main()
