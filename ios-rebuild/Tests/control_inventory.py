"""Generate a source-location index. A source match is never a runtime result."""
from pathlib import Path
import csv
import re
import sys

native = Path(__file__).resolve().parent.parent
rows = []
types = re.compile(r'\b(struct|enum|class|actor|protocol|extension)\s+(\w+)')
controls = re.compile(r'(?<!\w)(Button|Link|ShareLink|Menu|Toggle|Picker|Stepper|DatePicker|MultiDatePicker|ColorPicker|Slider|TextField|SecureField|TextEditor|NavigationLink|NavigationStack|NavigationSplitView|Form|CompassForm|CompassList|List|PhotosPicker|ToolbarItem|TabView|DisclosureGroup|ControlGroup|Chart|navigationDestination|sheet|orbitSheet|fullScreenCover|swipeActions|contextMenu|fileImporter|fileExporter|onTapGesture|onLongPressGesture|gesture|simultaneousGesture|confirmationDialog|alert|accessibilityAction)\s*(?=[({])')
for folder in ['Sources','WatchSources','WidgetSources','WristWidget','Tests','UITests']:
    for path in sorted((native/folder).glob('*.swift')):
        owner = ''
        for number,line in enumerate(path.read_text().splitlines(),1):
            stripped = line.strip()
            if stripped.startswith('//'):continue
            def emit(kind,label):
                rows.append((folder,path.name,number,owner,kind,label[:180]))
            found = types.search(line.split('"')[0])
            if found:
                if not line[0].isspace():owner = found[2]
                emit(found[1],found[2])
            for match in controls.finditer(line):
                after = line[match.end():]
                title = re.match(r'\(\s*"([^"]*)"',after)
                emit(match[1],title[1] if title else 'Dynamic label or view builder')
            for match in re.finditer(r'@(AppStorage|SceneStorage)\("([^"]+)"',line):
                emit(match[1],match[2])
            for match in re.finditer(r'\bfunc\s+(\w+)\s*[(<]',line):
                emit('Test method' if match[1].startswith('test') else 'Function',match[1])
            for route in re.findall(r'(?:post|request|call)(?:\([^"]{0,32})"(/[A-Za-z0-9_/-]+)"',line):
                emit('Service path',route)
            if path.name=='FridayRegistry.swift' and stripped.startswith('Entry(.'):emit('Friday registration',stripped)
            if path.name=='WorkspaceGrid.swift' and 'result.append(' in line:emit('Workspace registration',stripped)
            if path.name=='StudioLayout.swift' and stripped.startswith('var '):emit('Studio field',stripped)
            if 'AppIntent' in line and found:emit('App Intent',found[2])
            if folder=='Tests' and 'precondition(' in line:emit('Test assertion',stripped)
            if re.search(r'\b(?:try!|as!|fatalError\(|FIXME\b|TODO\b)',line):emit('Review',stripped)
            if 'Button(' in line and re.search(r'\{\s*\}',line):emit('Review empty closure',stripped)
assert rows
with Path(sys.argv[1]).open('w',encoding='utf-8-sig',newline='') as out:
    writer = csv.writer(out)
    writer.writerow(['Target','Source','Line','Top-level type','Site','Label or symbol'])
    for row in rows:
        writer.writerow([("'"+s if isinstance(s,str) and s.startswith(('=','+','-','@')) else s) for s in row])
print(len(rows),'source sites indexed')
