import unittest
from measure_callbacks import observations

class Measurements(unittest.TestCase):
    def test_allowlisted_diagnostics(self):
        from measure_callbacks import tab_diagnostics
        part = 'lifeFirst[processCPU=482,callbackWall=510,tabs=3,life=1]'
        start = ' • tab diagnostics '
        self.assertEqual(3,tab_diagnostics(start+part)['lifeFirst']['tabs'])
        self.assertEqual({},tab_diagnostics(start+part+';'+part))
        self.assertEqual({},tab_diagnostics(start+part.replace('tabs','secret')))
        self.assertEqual({},tab_diagnostics(start+part.replace('510','-1')))
        self.assertEqual({},tab_diagnostics(start+part[:-1]))
    def test_navigation_boundaries(self):
        sample = ('PASS • 11-record encrypted recovery Simulator display callbacks 30 • mean Hz 14.5 • longest gap 1.1s'
                  ' • wake delay 0.1s from lifeFirst to fridayFirst • tab ms lifeFirstAppear=42,lifeFirstTick=299,'
                  'fridayFirstAppear=280,fridayFirstTick=300,fridayFirstSetup=11,lifeReturnAppear=3,lifeReturnTick=2,'
                  'fridayReturnAppear=4,fridayReturnTick=5,fridayReturnTick=6,secret=98765')
        row = observations([sample],81)['measurements'][0]
        self.assertEqual(row['navigation'],dict(lifeFirst='within simulator target',fridayFirst='over target',
                                                lifeReturn='missing or invalid',fridayReturn='missing or invalid'))
        self.assertEqual(row['wakeReview'],'investigate')
        self.assertNotIn('98765',str(row))
        self.assertNotIn('navigation',observations([sample],80)['measurements'][0])

    def test_missing_samples(self):
        sample='FAIL • private Simulator display callbacks 30 • mean Hz 14.5 • longest gap 1.1s • observed during route • wall ms startup=12,route=1100,personal=12345'
        data=observations([sample],74)
        self.assertEqual([],data['physical'])
        self.assertEqual([],data['simulator'])
        self.assertNotIn('private',str(data))
        self.assertNotIn('12345',str(data))
        row=data['measurements'][0]
        self.assertEqual('unknown',row['configuration'])
        self.assertEqual('failed',row['fixture'])
        self.assertEqual(1100,row['stageMillis']['route'])
    def test_scheduler_and_clearance(self):
        line='PASS • 11-record encrypted recovery Simulator display callbacks 30 • mean Hz 14.5 • longest gap 1.1s • wake delay 0.52s from minimize to pin • guided clearance not-cleared'
        data=observations([line]*3,76)
        row=data['measurements'][0]
        self.assertEqual(row['configuration'],'energy')
        self.assertEqual(row['clearance'],'not-cleared')
        self.assertEqual(row['wakeFrom'],'minimize')
        self.assertEqual(row['mainActorLateSeconds'],0.52)
    def test_retries(self):
        pattern="Test Case '-[FridayUITests.FridayUITests testSample]' {} (2.01 seconds)"
        data=observations([pattern.format(s) for s in ('failed','passed')],74)
        self.assertEqual(['failed','passed'],[case['status'] for case in data['simulator']])
        self.assertFalse(data['measurements'])

if __name__=='__main__':
    unittest.main()
