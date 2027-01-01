#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -f "$out/suite"; rmdir "$out"' EXIT
check_suite() {
  swiftc -parse-as-library "$@" -o "$out/suite"
  "$out/suite"
}
check_suite Sources/SpokenAction.swift Sources/FridayNavigation.swift Tests/FridayNavigationTest.swift
check_suite Sources/SpokenAction.swift Sources/FridayNavigation.swift Sources/UniversalLink.swift Tests/UniversalLinkTest.swift
python3 -B ../deploy/test_associated_domains.py
check_suite Sources/ReliabilityPolicy.swift Tests/ReliabilityPolicyTest.swift
if [[ "$(uname -s)" == Darwin ]]; then
  check_suite Sources/OfficePackage.swift Sources/OfficeSheet.swift Sources/OfficeXML.swift Sources/OfficeCheckpoint.swift Tests/OfficeTest.swift
fi
check_suite Sources/SingularityPolicy.swift Tests/SingularityPolicyTest.swift
check_suite Sources/FridayBubblePolicy.swift Tests/FridayBubbleTest.swift
if [[ "$(uname -s)" == Linux ]]; then
  # Swift 6.1 Linux dynamic Observation omits a required runtime symbol.
  check_suite -static-stdlib Sources/FridayDialogue.swift Tests/FridayDialogueTest.swift
else
  check_suite Sources/FridayDialogue.swift Tests/FridayDialogueTest.swift
fi
check_suite Sources/FridayPersonalityPolicy.swift Tests/FridayPersonalityTest.swift
check_suite Sources/FridayRegistry.swift Tests/FridayRegistryTest.swift
check_suite Sources/FridayWaveform.swift Tests/FridayWaveformTest.swift
check_suite Sources/CashProjection.swift Tests/ProjectionTest.swift
if [[ "$(uname -s)" == Darwin ]]; then check_suite Sources/LedgerCSV.swift Sources/BankReconcile.swift Tests/BankTest.swift; fi
check_suite Sources/Project365Plan.swift Tests/Project365Test.swift
check_suite Sources/SingularityPolicy.swift Sources/FridayFlight.swift Tests/FlightTest.swift
check_suite Sources/CloudSession.swift Tests/CloudSessionTest.swift
check_suite Sources/AccessProbe.swift Tests/AccessProbeTest.swift
check_suite Sources/StudioLayout.swift Tests/StudioLayoutTest.swift
check_suite Sources/LifePulse.swift Tests/LifePulseTest.swift
check_suite Sources/LifeInterview.swift Sources/PlanningOptions.swift Tests/PlanningOptionsTest.swift
check_suite Sources/FridayContinuity.swift Tests/FridayContinuityTest.swift
check_suite Sources/SingularityPolicy.swift Sources/FridayPresence.swift Tests/FridayPresenceTest.swift
check_suite Sources/VerificationLedger.swift Tests/VerificationLedgerTest.swift
check_suite Sources/VerificationLedger.swift Tests/GuideQueueTest.swift
check_suite Sources/ReminderLinkPolicy.swift Tests/ReminderLinkPolicyTest.swift
check_suite Sources/AccessProbe.swift Sources/ConnectionAdapter.swift Tests/ConnectionAdapterTest.swift
check_suite Sources/WristDelivery.swift Tests/WristDeliveryTest.swift
check_suite Sources/VerificationLedger.swift Sources/VerificationReport.swift Tests/VerificationReportTest.swift
check_suite Sources/MissionPolicy.swift Tests/MissionPolicyTest.swift
check_suite Sources/MissionPolicy.swift Sources/NativeActivityCenter.swift Tests/NativeActivityCenterTest.swift
check_suite Sources/PresenceMesh.swift Tests/PresenceMeshTest.swift
check_suite Sources/VerificationCatalog.swift Sources/MissionPolicy.swift Sources/LifeInterview.swift Sources/AccessProbe.swift Sources/ConnectionAdapter.swift Sources/FridayContinuity.swift Sources/VerificationLedger.swift Sources/VerificationReport.swift Tests/ReleaseRecoveryTest.swift
check_suite Sources/LifePulse.swift Sources/MissionPolicy.swift Sources/MissionBriefing.swift Tests/MissionBriefingTest.swift
check_suite Sources/MissionPolicy.swift Tests/MissionHistoryTest.swift
