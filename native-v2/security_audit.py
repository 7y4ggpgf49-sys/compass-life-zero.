#!/usr/bin/env python3
"""Static security audit for the Compass native iOS source tree."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent
sources = sorted(ROOT.glob("*.swift"))
failures = []
checks = []

def check(name, condition, detail):
    checks.append((name, bool(condition), detail))
    if not condition:
        failures.append(name)

declared_text = (ROOT / "project.yml").read_text()
declared = set(re.findall(r"^\s+-\s+([A-Za-z0-9_]+\.swift)\s*$", declared_text, re.M))
source_names = {p.name for p in sources}
all_source = "\n".join(p.read_text(errors="replace") for p in sources)

check("all Swift files declared", source_names <= declared,
      f"{len(source_names)} source files, {len(source_names - declared)} undeclared")
check("no duplicate top-level Swift types",
      len(re.findall(r"^(?:private\\s+)?(?:final\\s+)?(?:struct|class|enum|actor)\\s+([A-Za-z_][A-Za-z0-9_]*)", all_source, re.M)) ==
      len(set(re.findall(r"^(?:private\\s+)?(?:final\\s+)?(?:struct|class|enum|actor)\\s+([A-Za-z_][A-Za-z0-9_]*)", all_source, re.M))),
      "each top-level Swift type has one declaration")
check("no embedded browser", not re.search(r"\b(?:WKWebView|UIWebView)\b", all_source),
      "native app has no embedded web view")
check("no obvious committed API secrets",
      not re.search(r"(?i)(?:sk-[A-Za-z0-9]{20,}|api[_-]?key\s*[:=]\s*[\"'][^\"']{16,})", all_source),
      "no obvious provider key literals")
check("no literal cleartext HTTP endpoint",
      not re.search(r"""["']http://(?!schemas\.)[^\s"']+""", all_source),
      "no cleartext HTTP URL literals in Swift source")
check("AI redirect guard", "CompassAIRequestRedirectGuard" in all_source and "completionHandler(nil)" in all_source,
      "AI requests refuse redirects")
check("Research redirect guard", "CompassResearchRedirectGuard" in all_source,
      "Research requests refuse redirects")
check("device-only Keychain credentials",
      "kSecAttrAccessibleWhenUnlockedThisDeviceOnly" in all_source
      and "kSecAttrSynchronizable as String: kCFBooleanFalse as Any" in all_source,
      "provider key is local to the device")
check("authenticated encrypted backup",
      "PBKDF2" in (ROOT / "SECURITY_REVIEW.md").read_text()
      and "AES.GCM.seal" in (ROOT / "CompassDataTransfer.swift").read_text()
      and "AES.GCM.open" in (ROOT / "CompassDataTransfer.swift").read_text(),
      "backup source uses authenticated encryption")
check("transactional deletion boundary",
      "static func delete(_ entries: [CompassEntry], from context: ModelContext) throws" in
      (ROOT / "CompassLocalStore.swift").read_text()
      and len(re.findall(r"\b(?:modelContext|context)\.delete\(", all_source)) == 1,
      "persistent record deletion is centralized in one transaction helper")
check("network URL policy wired",
      "CompassNetworkPolicy.isAllowedHTTPSURL(components)" in (ROOT / "CompassAIView.swift").read_text()
      and "CompassNetworkPolicy.isAllowedHTTPSURL(parts)" in (ROOT / "CompassResearchService.swift").read_text(),
      "AI and Research share the endpoint policy")
check("security review limitations documented",
      "DNS rebinding" in (ROOT / "SECURITY_REVIEW.md").read_text()
      and "Independent reviewer deliverables" in (ROOT / "SECURITY_REVIEW.md").read_text(),
      "known limitations and external review scope are recorded")

for name, passed, detail in checks:
    print(f"{'PASS' if passed else 'FAIL'} | {name} | {detail}")
print(f"\n{len(checks) - len(failures)}/{len(checks)} security checks passed")
sys.exit(1 if failures else 0)
