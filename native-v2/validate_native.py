#!/usr/bin/env python3
"""Fast, dependency-free release-gate checks for the Compass native target."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent
PROJECT = (ROOT / "project.yml").read_text()
SHELL = (ROOT / "NativeShell.swift").read_text()
STORE = (ROOT / "CompassLocalStore.swift").read_text()
TRANSFER = (ROOT / "CompassDataTransfer.swift").read_text()
AI = (ROOT / "CompassAIView.swift").read_text()
MIGRATION = (ROOT / "CompassLegacyMigration.swift").read_text()
SWIFT_FILES = list(ROOT.glob("*.swift"))

checks = []

def check(name, condition, detail):
    checks.append((name, bool(condition), detail))

# 1. Every Swift source in the native target is declared in XcodeGen.
declared = set(re.findall(r"^\s+-\s+([A-Za-z0-9_]+\.swift)\s*$", PROJECT, re.M))
actual = {path.name for path in SWIFT_FILES}
check("XcodeGen source coverage", actual <= declared,
      f"{len(actual)} Swift files, {len(actual - declared)} missing from project.yml")

# 2. The workspace catalog has sixteen unique module identifiers.
module_ids = re.findall(r'\.init\(id: "([^"]+)"', SHELL)
check("Workspace catalog", len(module_ids) == 16 and len(set(module_ids)) == 16,
      f"{len(module_ids)} identifiers, {len(set(module_ids))} unique")

# 3. Local-record capabilities cover every catalog module.
capability_block = STORE.split("offlineModules: Set<String> = [", 1)
capability_ids = set()
if len(capability_block) == 2:
    capability_ids = set(re.findall(r'"([a-z-]+)"', capability_block[1].split("]", 1)[0]))
check("Local capability coverage", set(module_ids) <= capability_ids,
      f"{len(set(module_ids) - capability_ids)} catalog modules missing local capability declaration")

# 4. The native target does not embed a web view.
webview_hits = []
for path in SWIFT_FILES:
    source = path.read_text()
    if re.search(r"\b(?:WKWebView|UIWebView)\b", source):
        webview_hits.append(path.name)
check("No embedded web view", not webview_hits,
      "No WKWebView/UIWebView references" if not webview_hits else ", ".join(webview_hits))

# 5. No obvious provider secret is committed in native Swift sources.
secret_hits = []
for path in SWIFT_FILES:
    source = path.read_text()
    if re.search(r'(?i)(?:sk-[A-Za-z0-9]{20,}|api[_-]?key\s*[:=]\s*["\'][^"\']{16,})', source):
        secret_hits.append(path.name)
check("No hard-coded provider secrets", not secret_hits,
      "No obvious API-key literals found" if not secret_hits else ", ".join(secret_hits))

# 6. Native archives include a SHA-256 digest and enforce bounded import.
check("Archive integrity and bounds",
      "SHA256.hash(data: payloadData)" in TRANSFER
      and "integrityCheckFailed" in TRANSFER
      and "maximumArchiveBytes" in TRANSFER
      and "maximumRecords" in TRANSFER,
      "SHA-256 integrity, byte cap and record cap are present")

# 7. Online AI requests require HTTPS and a review/approval action.
check("AI consent and HTTPS",
      'components.scheme?.lowercased() == "https"' in AI
      and "confirmationDialog" in AI
      and "Send approved prompt" in AI
      and "CompassAIKeychain" in AI,
      "HTTPS endpoint validation, explicit approval and Keychain integration are present")

# 8. Legacy vault import is authenticated and bounded before parsing.
check("Legacy vault protection",
      "data.count <= 20 * 1024 * 1024" in MIGRATION
      and "CCKeyDerivationPBKDF" in MIGRATION
      and "AES.GCM.open" in MIGRATION
      and "encrypted.count <= 16 * 1024 * 1024" in MIGRATION,
      "Input limits, PBKDF2 key derivation and authenticated AES-GCM decryption are present")

failed = 0
for name, passed, detail in checks:
    print(f"{'PASS' if passed else 'FAIL'}: {name} - {detail}")
    failed += not passed
print(f"\\n{len(checks) - failed}/{len(checks)} native release-gate checks passed.")
sys.exit(1 if failed else 0)
