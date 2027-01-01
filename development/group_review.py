"""Add focused source and regression references without inheriting pass status."""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Area-level coverage is a starting point for review. Only progress.json
# records acceptance of the individual clauses from requirements.txt.
SCOPES = """
1 FridayLivingLayer FridayTouch FridayOrbit FridayAccess|FridayPresence
2-4 FridayPresence GravityPreview FridayPortrait|FridayPresence PresenceMesh
5-7 FridayPresence FridayFlight FridayMotion|Flight FridayPresence
8 CompassVoice FridayWaveform FridaySpeechTransport|FridayWaveform VoiceEndpoint
9 SingularityPolicy SingularityWindow|SingularityPolicy
10-12 FridayBubble FridayTouch FridayOrbit FridayAccess NativeFeatureViews|FridayBubble FridayDialogue
13 AppearanceStudio CinemaStudio StudioRuntime|StudioLayout
14-16 FridayPresence FridayDisplay GravityPreview Stability|FridayPresence PresenceMesh
17 FridayContinuity NativeFeatureViews StabilityDesk DeviceEnvelope|FridayContinuity Envelope
18 FridaySimulatorCheck CompassRebuiltApp NativeDestinations|ReleaseRecovery
19-20 VerificationLedger VerificationCenter VerificationCatalog|VerificationLedger ReleaseRecovery
21 LifeSetup LifeInterview LifeApplication|LifeInterview
22-24 GuidedWalkthrough VerificationCenter VerificationLedger|GuideQueue VerificationLedger
25-27 FridaySimulatorCheck VerificationReport FridayRegistryService|FridayRegistry ReleaseRecovery
28 Stability StabilityDesk|VerificationLedger
29 AlertHub AlertSeries StabilityDesk|AlertPolicy
30-31 Stability VerificationCenter LocalRecovery|ReliabilityPolicy
32-33 VerificationLedger VerificationReport VerificationCenter|VerificationLedger VerificationReport
34-35 VerificationExport VerificationReport|VerificationReport
36-37 GuidedWalkthrough VerificationLedger|GuideQueue
38 DeviceEnvelope VaultSyncPolicy|Envelope VaultSyncPolicy
39-40 ConnectionAdapter ConnectionEngine ConnectionCommandCenter|ConnectionAdapter
41-43 NativeServices CloudSession RetryPlan|CloudSession ReliabilityPolicy
44-46 AppleLinkMonitor AppleReminderEditor CalendarEditor ReminderLinkPolicy|ReminderLinkPolicy
47 HealthXMLImport WellnessHistory|VitalAnalysis
48 WristDelivery WristInbox WatchWorkoutSync|WristDelivery
49 UniversalLink CompassShortcuts PersonalAppleDesk|UniversalLink
50 GoogleDesk GoogleConsentView GoogleConflictDesk|ConnectionAdapter
51 BankDesk BankReconcile LedgerCSV|Bank
52 NativeServices CloudDesk FridaySpeechTransport|CloudSession FridayWaveform
53-54 RoutineRefresh WorkflowRecovery ConnectionEngine|ReliabilityPolicy ConnectionAdapter
55 GoogleConflictDesk ReminderLinkPolicy VaultSyncPolicy|ReminderLinkPolicy VaultSyncPolicy
56 LifePulse LifeWorkflows LifeApplication|LifePulse LifeWorkflows
57 PermissionDesk FridayAuthority|FridayAuthority
58-61 ConnectionCommandCenter ConnectionEngine ConnectionAdapter VerificationCatalog|ConnectionAdapter ReleaseRecovery
62 DeviceEnvelope AccountSecurity RecoveryRotation|Envelope
63 FridaySimulatorCheck ConnectionEngine|ReleaseRecovery
64-65 MissionPolicy MissionEngine|MissionPolicy
66-68 MissionControl MissionRooms SpecialistDesk|MissionBriefing MissionPolicy
69-70 MissionEngine NativeActivityCenter|NativeActivityCenter MissionPolicy
71 MissionRooms MissionPolicy|MissionPolicy
72-74 MissionEngine MissionControl WorkflowRecovery|MissionPolicy MissionHistory
75-76 SpecialistDesk MissionControl MissionPolicy|MissionPolicy
77 MissionRooms MemoryLearning MissionPolicy|MissionHistory
78 MissionEngine MissionPolicy FridayRegistryService|MissionPolicy FridayRegistry
79-80 ConnectionEngine RemoteMission RoutineRefresh|ConnectionAdapter MissionPolicy
81-82 MissionPolicy MissionBriefing|MissionHistory MissionBriefing
83-86 MissionEngine MissionPolicy FridayAuthority|MissionPolicy FridayAuthority
87-89 MissionRooms MissionBriefing|MissionBriefing MissionHistory
90-91 NativeDestinations MissionControl FridayNavigation|FridayNavigation
92-93 VerificationCatalog MissionDiagnostic FridaySimulatorCheck|ReleaseRecovery MissionPolicy
"""


def reconcile_groups(report):
    mapping = {}
    for line in SCOPES.strip().splitlines():
        key, rest = line.split(' ',1)
        sources, tests = rest.split('|')
        bounds = list(map(int,key.split('-')))
        for n in range(bounds[0],bounds[-1]+1):
            if n in mapping:
                raise ValueError('Overlapping source scope')
            mapping[n]=(['ios-rebuild/Sources/'+name+'.swift' for name in sources.split()],
                        ['ios-rebuild/Tests/'+name+'Test.swift' for name in tests.split()])
    if set(mapping)!=set(range(1,94)):
        raise ValueError('Missing phase mapping')
    rows = []
    for phase in report['phases']:
        n=phase['phase']
        files,tests=mapping[n]
        if n==32:
            tests.append('development/RetestPolicyTest.swift')
        if n==20:
            files.append('ios-rebuild/Tests/verification_inventory.py')
            tests.append('ios-rebuild/Tests/verification_inventory_test.py')
        if n in (5,10,12,17,18,25,28,37,90,93):
            tests.append('ios-rebuild/UITests/FridayUITests.swift')
        for path in files+tests:
            if not (ROOT/path).is_file():
                raise ValueError('Missing reference '+path)
        for task in phase['tasks']:
            task['files']=list(dict.fromkeys(files+task['files']))
            task['coverage']=list(dict.fromkeys(tests+task['coverage']))
            evidence = task.get('automated')
            covered = task['automaticStatus']=='Automatically verified'
            if covered and not evidence:
                raise ValueError('Missing automated evidence')
            if covered:
                task['phaseContext']=task['remainingDefects']
                task['remainingDefects']=[]
            rows.append(dict(id=task['id'],clause=task['requirement'],phase=n,
                             implementation=task['implementationStatus'],automation=task['automaticStatus'],
                             physical=task['physicalStatus'],directEvidence=task.get('evidence'),
                             testResult=evidence,reviewFiles=files,relatedTests=tests))
    if len(rows)!=330 or len(set(r['id'] for r in rows))!=len(rows):
        raise ValueError('Original scope changed')
    report['groupReview']=dict(items=rows,scope='Source and test associations are review leads. A missing direct result is an open evidence gap. Related tests never count as direct verification.')
