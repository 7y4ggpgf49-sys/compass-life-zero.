import json
from pathlib import Path
import subprocess
import sys
import tempfile
import shutil
import unittest

ROOT = Path(__file__).resolve().parent.parent


class OriginalEvidence(unittest.TestCase):
    def test_drift_on_disposable_copy(self):
        # Execute the shipping --check branch with a temporary output location.
        with tempfile.TemporaryDirectory() as tmp:
            work=Path(tmp)
            for folder in ('Sources','WatchSources','WidgetSources','WristWidget','Tests'):
                (work/folder).mkdir()
                for src in (ROOT/'ios-rebuild'/folder).glob('*.swift'):
                    shutil.copyfile(src,work/folder/src.name)
            script=work/'Tests/verification_inventory.py'
            shutil.copyfile(ROOT/'ios-rebuild/Tests/verification_inventory.py',script)
            path=work/'Sources/VerificationInventory.json'
            def check(*flags):
                return subprocess.run([sys.executable,'-B',str(script),*flags],capture_output=True,text=True)
            initial=check()
            self.assertEqual(initial.returncode,0,initial.stderr)
            self.assertEqual(check('--check').returncode,0)
            with (work/'Sources/FridayPreferences.swift').open('a') as stream:
                stream.write('\nstruct DriftFixture: View { var body:some View { Button("New") {} } }\n')
            stale=check('--check')
            self.assertNotEqual(stale.returncode,0)
            self.assertIn('Stale verification inventory',stale.stderr)

    def test_originals(self):
        registry=json.loads((ROOT/'development/master.json').read_bytes())
        originals={t['id']:t for p in registry['phases'] for t in p['tasks']}
        review=registry['groupReview']['items']
        self.assertEqual(len(review),330)
        self.assertEqual(set(originals),{r['id'] for r in review})
        for row in review:
            t=originals[row['id']]
            self.assertEqual(row['clause'],t['requirement'])
            self.assertTrue(all((ROOT/f).is_file() for f in row['reviewFiles']+row['relatedTests']))
            if row['automation']=='Automatically verified':
                self.assertTrue(row['testResult'] and row['directEvidence'])
                self.assertEqual(row['implementation'],'Implemented')
