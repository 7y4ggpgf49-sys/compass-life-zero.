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
        for name in ['RetestPolicyTest.swift','tracker.py','group_review.py','test_tracker.py','measure_callbacks.py','final_master.txt','final_master.py','build_evidence.py','apple80.json','apple80b.json','apple82.json','apple83.json','apple84.json','apple85.json','optimized84.json','personal_os.py','personal_os.txt','apple_native.py','apple_native.txt','completion73.py','evidence73.json','directives73.txt','apple72.json','projection69.json','extensions.txt','apple67.json','apple68.json','apple66.json','baseline57.json','progress.json','evidence.json','requirements.txt','agent-acceptance.json']:
            shutil.copy(current/name,self.root/name)
        (self.root.parent/'ios-rebuild').symlink_to(current.parent/'ios-rebuild',target_is_directory=True)
        (self.root.parent/'backend').symlink_to(current.parent/'backend',target_is_directory=True)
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

    def test_baseline_and_overlapping_scope(self):
        report=self.generate()
        counts=report['requirementCounts']
        self.assertEqual(330,counts['original'])
        self.assertEqual(counts['original'], counts['fullyVerified']+counts['remaining'])
        sections=report['completionDirectives']
        self.assertEqual([10,20,22,43,17,27,43,17,16,15,17,13,16,15,9,18,10,10,6,13,6,9,7,6,15,8,11,7,9,10,15,7],
                         [len(s['tasks']) for s in sections])
        self.assertEqual({a['id'] for a in report['agents']},{t['agentID'] for t in sections[3]['tasks'] if 'agentID' in t})
        self.assertTrue({'M01','V01'} <= {s['id'] for s in sections if s['verification']=='Failed'})
        ids=set()
        for phase in report['phases']+sections:
            for task in phase['tasks']:
                self.assertTrue({'phase','id','requirement','dependencies','files','coverage','verificationEvidence','remainingDefects','externalBlockers','lastUpdatedBuild'} <= task.keys())
                self.assertIn(task['implementationStatus'],report['assessmentStatuses'])
                self.assertNotIn(task['id'],ids)
                ids.add(task['id'])

    def test_final_master_scope(self):
        report=self.generate()
        final=report['finalMaster']
        self.assertEqual([f'R{n:02}' for n in range(1,54)],[r['id'] for r in final])
        self.assertEqual(1102,sum(len(p['tasks']) for p in final))
        self.assertEqual(12,len(report['verificationDimensions']))
        self.assertEqual([x['id'] for x in report['agents']],
                         [x['agentID'] for x in final[20]['tasks'][:30]])
        self.assertEqual(14,len(report['fridayCorrection'][0]['tasks']))
        sections=['phases','appleNative','personalOS','adaptivePresence','completionDirectives',
                  'finalMaster','fridayCorrection']
        ids=[t['id'] for k in sections for p in report[k] for t in p['tasks']]
        self.assertEqual(len(ids),len(set(ids)))
        for p in final+report['fridayCorrection']:
            for t in p['tasks']:
                self.assertTrue(t['acceptance'] and t['relatedScope'] and t['files'] and t['coverage'])
                self.assertTrue(all((self.root.parent/f).is_file() for f in t['files']+t['coverage']))
        self.assertEqual(330,report['completionRates']['denominator'])

    def test_edited_directive_cannot_pass_silently(self):
        path=self.root/'final_master.txt'
        path.write_text(path.read_text().replace('under 100 ms','under 500 ms'))
        self.generate(False)

    def test_no_duplicate_credit_from_overlapping_scope(self):
        self.updates.clear()  # Isolate rate arithmetic from actual evidence.
        self.updates['1.1']=dict(status='Implementation complete',verification='Automated verification passed',
                                  automated='policy fixture',evidence='test only')
        self.updates['1.2']=dict(status='Implementation complete',verification='Fully verified',
                                  automated='policy fixture',physical='device fixture',evidence='test only')
        self.updates['1.3']=dict(status='Implementation complete',evidence='test only')
        file=self.root/'evidence73.json'
        data=json.loads(file.read_text())
        data.append(dict(tasks=['FC.6','R14.1'],implementationStatus='Partially implemented',
                         evidence='test-only related observation'))
        file.write_text(json.dumps(data))
        rates=self.generate()['completionRates']
        self.assertEqual(330,rates['denominator'])
        for name,count in dict(implementation=3,automatedVerification=2,physicalVerification=1,
                               finalAcceptance=1).items():
            self.assertEqual(dict(groups=count,percent=round(100*count/330,2)),rates['metrics'][name])

    def test_reject_modified_acceptance(self):
        path=self.root/'requirements.txt'
        path.write_text(path.read_text().replace('Audit legacy renderer','Ignore legacy renderer'))
        self.generate(False)

    def test_reject_unsupported_verification(self):
        path=self.root/'evidence73.json'
        data=json.loads(path.read_text())
        data[0]['implementationStatus']='Physically verified'
        path.write_text(json.dumps(data))
        self.generate(False)

    def test_missing_implementation_source(self):
        path=self.root/'evidence73.json'
        data=json.loads(path.read_text())
        data[0]['files']=['backend/missing-regression-file.mjs']
        path.write_text(json.dumps(data))
        self.generate(False)

    def test_supplement_cannot_mark_implementation_complete(self):
        path=self.root/'evidence73.json'
        data=json.loads(path.read_text())
        data[0]['implementationStatus']='Implemented'
        path.write_text(json.dumps(data))
        self.generate(False)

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
