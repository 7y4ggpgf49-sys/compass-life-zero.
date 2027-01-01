"""Attach the two supplemental directives after the native Apple registry."""
if __package__:
    from .apple_native import parse_sections
else:
    from apple_native import parse_sections


def attach(report, build):
    """Validate both series before updating either, preserving original counts."""
    groups = (('personalOS', 'P', 29), ('adaptivePresence', 'F', 20))
    expected = [f'{prefix}{i:02}' for _, prefix, count in groups for i in range(1, count+1)]
    sections = parse_sections(report, build, 'personal_os.txt', expected, ('appleNative',))
    for field, prefix, _ in groups:
        report[field] = [row for row in sections if row['id'].startswith(prefix)]
