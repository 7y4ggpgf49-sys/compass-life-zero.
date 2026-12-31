"""Attach native Apple acceptance requirements without changing baseline counts.

Related source and test paths are inspection leads. A registered check, successful
compilation or automated policy fixture cannot establish device acceptance.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PENDING = 'Requires retesting'


def _paths(values, tests=False):
    paths = []
    for token in values.split():
        if '/' in token or '.' in token:
            path = Path(token)
        elif tests:
            path = Path('Tests', token+'Test.swift')
        else:
            path = Path('Sources', token+'.swift')
        if path.is_absolute() or '..' in path.parts:
            raise ValueError(f'Invalid native reference {token}')
        path = Path('ios-rebuild')/path
        if not (ROOT.parent/path).is_file():
            raise ValueError(f'Missing native reference {path}')
        paths.append(path.as_posix())
    if not paths or len(set(paths)) != len(paths):
        raise ValueError(f'Missing or duplicate reference in {values}')
    return paths


def attach(report,build):
    """Append the N series in place. Never infer passes from neighboring tasks."""
    expected = [f'N{i:02}' for i in range(1,24)]
    report['appleNative'] = parse_sections(report, build, 'apple_native.txt', expected)


def parse_sections(report, build, filename, expected, parents=()):
    if type(build) is not int or build < 1:
        raise ValueError('An audit build number is required')
    existing = {str(p['phase']) for p in report.get('phases',[])}
    for key in ('extensions','holographicRebuild','completionDirectives',*parents):
        existing.update(item['id'] for item in report.get(key,[]))
    sections = {}
    for raw in (ROOT/filename).read_text(encoding='utf-8').splitlines():
        line = raw.strip()
        if not line or line.startswith('#'):
            continue
        if '|' in line:
            key,title,dependencies,source,tests,acceptance = line.split('|')
            refs = dependencies.split()
            if key in existing or key in sections or not title or not acceptance:
                raise ValueError(f'Invalid native phase {key}')
            missing = set(refs)-existing-sections.keys()
            if missing or not refs:
                raise ValueError(f'Invalid dependencies for {key}: {missing}')
            section = dict(id=key,title=title,dependencies=refs,files=_paths(source),
                           coverage=_paths(tests,True),acceptance=acceptance,tasks=[],
                           implementationStatus=PENDING,verification=PENDING,
                           knownFailures=[],externalBlockers=[],lastUpdatedBuild=build)
            sections[key]=section
        elif line.startswith('! '):
            section['externalBlockers'].append(line[2:])
        elif line.startswith('? '):
            section['knownFailures'].append(line[2:])
        else:
            number,description = line.split(' ',1)
            if number != str(1+len(section['tasks'])) or not description.strip():
                raise ValueError(f'Missing or reordered native requirement in {key}')
            if any(t['requirement']==description for t in section['tasks']):
                raise ValueError(f'Duplicate requirement in {key}')
            section['tasks'].append(dict(
                id=key+'.'+number, phase=key, requirement=description,
                implementationStatus=PENDING, verification=PENDING,
                automaticStatus=PENDING, physicalStatus=PENDING,
                files=section['files'], coverage=section['coverage'],
                dependencies=section['dependencies'], verificationEvidence=[],
                remainingDefects=section['knownFailures']+[section['acceptance']],
                externalBlockers=section['externalBlockers'], lastUpdatedBuild=build))
    if list(sections) != expected or any(not s['tasks'] for s in sections.values()):
        raise ValueError(f'Expected {len(expected)} populated phases in {filename}')
    return list(sections.values())
