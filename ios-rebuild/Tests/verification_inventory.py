"""Generate source evidence for the installed verification desk (Python stdlib only).

Run after changing native sources. --check fails on stale inventory, unresolved
workspace registrations or dependencies. This is a lexical source index. A
dynamic builder has a site, not one entry per runtime record, and source
presence never implies reachability, authorization, or a passing test.
"""
import argparse
from collections import Counter, defaultdict
from hashlib import sha256
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
TARGETS = ('Sources', 'WatchSources', 'WidgetSources', 'WristWidget')
OUTPUT = ROOT / 'Sources' / 'VerificationInventory.json'
DECL = re.compile(r'^(?:(?:@\w+(?:\([^\n]*?\))?|private|public|internal|final|fileprivate|nonisolated|indirect|open) +)*(struct|enum|class|actor|protocol|extension|func) +(\w+)([^\n{]*)', re.M)
METHOD = re.compile(r'\bfunc\s+(\w+)\s*[(<]')
SYNTAX = re.compile(r'//[^\n]*|/\*.*?\*/|#*""".*?"""#*|#*"(?:\\.|[^"\\\n])*"#*', re.S)
LABEL = re.compile(r'\(\s*"([^"\\\n]{1,94})"\s*(?=[,)])')
SITES = {
    'Button': 'Button UIButton UIBarButtonItem EditButton PasteButton RenameButton',
    'Input': 'TextField SecureField TextEditor DatePicker MultiDatePicker ColorPicker PhotosPicker Picker Slider Stepper Toggle searchable UITextField UITextView UISwitch',
    'Navigation': 'NavigationStack NavigationSplitView NavigationLink TabView navigationDestination sheet orbitSheet fullScreenCover popover Link openURL',
    'Gesture': 'swipeActions onDropSessionUpdated dropDestination onDragSessionUpdated onContinuousHover onHover contextMenu onTapGesture onLongPressGesture gesture simultaneousGesture highPriorityGesture onMove onDelete draggable onDrop onDrag onSubmit accessibilityAction refreshable UITapGestureRecognizer UIPanGestureRecognizer UILongPressGestureRecognizer',
    'Form': 'Form CompassForm CompassList',
    'Control': 'ShareLink Menu List ToolbarItem DisclosureGroup ControlGroup Chart fileImporter fileExporter confirmationDialog alert CommandMenu',
    'Setting': 'AppStorage SceneStorage',
    'Background': 'backgroundTask BGAppRefreshTaskRequest BGProcessingTaskRequest beginBackgroundTask',
}
KINDS = {name: kind for kind, names in SITES.items() for name in names.split()}
CONTROL = re.compile(r'\b('+'|'.join(KINDS)+r')\s*(?=[({])')
ENUMS = {
    'AlertKind': ('Notification',53), 'ReminderTopic': ('Notification',53),
    'RoutineEvent': ('Automation',25), 'AccessProbe': ('Integration',61),
    'FridayForm': ('Appearance',None), 'FridayEnergy': ('Appearance',None),
    'StudioFace': ('Appearance',None), 'StudioChart': ('Appearance',None),
    'StudioLook': ('Appearance',None), 'StudioCard': ('Appearance',None),
    'LifeMode': ('Setup',None),
}
TYPE_ROUTES = {
    'CompassCalendar':17, 'CompassHealth':22, 'CompassWatchBridge':23,
    'CompassNotifications':53, 'CompassNativeVaultSync':20, 'CompassBackend':62,
    'QuickCalculation':4, 'LifeProjectDraft':51, 'LifeKind':51, 'RoutineEvent':25,
    'CompassMemory':19, 'CompassGoal':16, 'CompassTask':15,
}
DOMAINS = [
    ('Security',r'Keychain|Access|Privacy|Secure|Permission|Auth|Security|Biometric'),
    ('Background',r'Background|RoutineRefresh'),
    ('Voice',r'Voice|Waveform|Speech|Interruption'),
    ('Memory',r'Memory|Conversation|Chat|Recall|Continuity'),
    ('Storage',r'Vault|Archive|Storage|Sync|Backup|DeviceEnvelope|KeyValue'),
    ('Notification',r'Alert|Notification|ReminderTopic'),
    ('Automation',r'Workflow|Routine|Automat|MonitorRule|Mission'),
    ('Appearance',r'Appearance|Theme|StudioLayout|FridayForm|FridayEnergy|FridayPresence|FridayPortrait|Gravity|Singularity'),
    ('Integration',r'Backend|Cloud|Google|Account|HealthKit|Connection|Bank|Calendar|AppleReminder|Contacts|LiveAccess|AccessProbe'),
    ('Setup',r'LifeSetup|Interview|LifeSchema|LifeField'),
    ('Friday',r'Friday|Intelligence|Assistant|Agent|SpokenAction|Specialist'),
]


def digest(value):
    return sha256(value.encode()).hexdigest()[:20]


def words(name):
    return re.sub(r'(?<=[a-z0-9])(?=[A-Z])',' ',name).strip().replace('_',' ')


def mask(text):
    """Keep offsets for source navigation. Never emit literal data from comments."""
    return SYNTAX.sub(lambda m: re.sub(r'[^\n]', ' ', m[0]), text)


def safe(label):
    # Accept short presentation copy and identifiers only. Never include
    # interpolations, source snippets, defaults, provider URLs or test inputs.
    if re.search(r'[\\@=\r\n]|://|\d{6,}|[a-zA-Z0-9_-]{32,}|(?:bearer|password|token|secret|api.key)\s*[: ]', label,re.I):
        return ''
    if re.search(r'(?:\d[ .()-]*){8,}|(?:[a-zA-Z0-9]{16,}\.){2}|\b(?:sk-|ghp_|github_pat_|xox[bpa]-)',label):
        return ''
    return label.strip()[:95]


def domain(name):
    return next((kind for kind,rx in DOMAINS if re.search(rx,name)), 'Operation')


def route_map(code):
    titles = re.findall(r'\(id:\s*(\d+),\s*title:\s*"([^"]+)",\s*icon:',code)
    entries = re.findall(r'case\s+(\d+):\s*(?:ScrollView\s*\{\s*)?(\w+)\(',code)
    handlers = dict(entries)
    if len(entries)!=len(handlers):
        raise ValueError('Duplicate destination ID')
    if not titles or set(handlers) != {i for i,_ in titles} or len(titles) != len(handlers):
        raise ValueError('Workspace declaration and destination mismatch')
    if len(set(handlers.values())) != len(handlers):
        raise ValueError('Duplicate workspace destination requires separate route entries')
    return {handlers[i]:(int(i),title) for i,title in titles}


def declarations(sources):
    for path,text in sorted(sources.items()):
        code = mask(text)
        matches = list(DECL.finditer(code))
        for index,m in enumerate(matches):
            end = matches[index+1].start() if index+1<len(matches) else len(text)
            name = m[2]
            body = text[m.start():end]
            tokens = code[m.start():end]
            kind = domain(name+' '+Path(path).stem)
            if m[1] == 'func':
                kind = 'Operation'
            elif re.search(r'\b(?:View|UIViewRepresentable|UIViewControllerRepresentable|ViewModifier)\b',m[3]):
                kind = 'Screen' if '.navigationTitle' in tokens or name in ('HomeScreen','PlannerScreen','WorkspaceGrid','SettingsScreen','AssistantScreen','RootView') else 'Component'
            elif 'AppIntent' in m[3]:
                kind = 'App Intent'
            elif '@Model' in m[0] or re.search(r'@Model\s*$',code[max(0,m.start()-20):m.start()]):
                kind = 'Model'
            if not path.startswith('Sources/'):
                kind = 'Widget' if path.startswith('WidgetSources') else 'Apple Watch'
            yield path, text.count('\n',0,m.start())+1, name, kind, body, tokens, m[1]=='extension'


def generate(sources):
    routes = route_map(sources['Sources/WorkspaceGrid.swift'])
    defs = list(declarations(sources))
    # Inherit only unambiguous screen hosts. Shared components remain unlinked.
    views = {name for _,_,name,k,_,_,_ in defs if k in ('Screen','Component')}
    if missing := set(routes)-views:
        raise ValueError('No view registered for '+str(sorted(missing)))
    parents = defaultdict(set)
    for _,_,name,_,_,code,_ in defs:
        if name in views:
            for child in views.intersection(re.findall(r'\b(\w+)\s*\(',code)) - {name}:
                parents[child].add(name)
    hosts = {name:{i} for name,(i,_) in routes.items()}
    while True:
        updates = {name:set().union(*(hosts.get(p,set()) for p in ps))
                   for name,ps in parents.items() if name not in routes}
        if all(hosts.get(n) == value for n,value in updates.items()):
            break
        hosts.update(updates)

    # Bind screens to unambiguous referenced implementation symbols. Avoid
    # cycles from cross-screen navigation and duplicate names across targets.
    unique = Counter(name for path,_,name,_,_,_,ext in defs if path.startswith('Sources/') and not ext)
    services = {name:'type:'+path.removesuffix('.swift')+'.'+name
                for path,_,name,k,_,_,ext in defs
                if path.startswith('Sources/') and not ext and unique[name]==1 and
                k in ('Model','Storage','Memory','Security','Background','Voice','Integration','Automation','Friday','Appearance','Notification')}
    sites = []
    duplicates = Counter()
    for path,line,name,kind,body,code,extension in defs:
        title = {'AssistantScreen':'Assistant','HomeScreen':'Home','WorkspaceGrid':'More','SettingsScreen':'Settings','PlannerScreen':'Planner'}.get(name,words(name))
        possible = hosts.get(name,set())
        route = next(iter(possible)) if len(possible) == 1 else TYPE_ROUTES.get(name)
        personal = path.startswith('Sources/')
        if not personal:
            route = None
        source_id = path.removesuffix('.swift')+'.'+name
        if extension:
            source_id += '.extension'
        owner = 'type:'+source_id
        if name in routes and not extension and personal:
            route,title = routes[name]
            kind = 'Workspace'
            owner = 'workspace:'+str(route)
        elif kind in ('Screen','Component'):
            heading = next((t for t in re.finditer(r'\.navigationTitle\("([^"\\\n]+)"\)',body)
                            if code[t.start()] == '.'), None)
            if name not in ('HomeScreen','WorkspaceGrid','AssistantScreen','PlannerScreen','SettingsScreen') and heading and safe(heading[1]):
                title = safe(heading[1])
        # A source change anywhere in the containing declaration conservatively
        # invalidates its sites, including closures on later lines. Line movement
        # elsewhere in the file does not change an ID or revision.
        signature = digest(body.strip())

        def add(uid,label,category,pos=0,link=route,deps=()):
            duplicates[uid] += 1
            if duplicates[uid]>1:
                if uid.startswith('workspace:'):
                    raise ValueError('Duplicate workspace '+uid)
                uid += ':'+str(duplicates[uid])
            references = list(deps)
            if link is not None and 'workspace:'+str(link) != uid:
                references.append('workspace:'+str(link))
            # Last privacy boundary before serialization. Even a future literal
            # in a tool registry must go through the same redaction checks.
            label = safe(label) or category+' · '+words(name)
            sites.append(dict(id=uid,title=label,kind=category,
                              source=f'{path}:{line + body.count(chr(10),0,pos)}',
                              revision=digest(signature+label+category+str(link)),route=link,
                              dependencies=sorted(set(references))))
            # Resolve the call site, not a potentially duplicated label. Keep any
            # user-entered values and preference keys outside the inventory.
            if personal and name in views and category in ('Input','Screen','Form','Button','Navigation','Control','Gesture'):
                sites[-1]['scene'] = name
                if category == 'Input':
                    # Resolve the modifier even when chained on the following
                    # line. Dynamic labels inside a loop require a row key.
                    lines = body[pos:pos+600].splitlines()
                    for offset,part in enumerate(lines[:5]):
                        if offset and not part.lstrip().startswith('.'):
                            break
                        if re.search(r'\.guideField\("',part):
                            sites[-1]['fieldLine'] = line + body.count(chr(10),0,pos) + offset
                            break
            return uid

        deps = []
        if name in views and personal:
            symbols = set(re.findall(r'\b[A-Z]\w+\b',code))
            deps = sorted(services[n] for n in symbols.intersection(services))
        owner = add(owner,title,kind,deps=deps)

        def feature(key,label,category,pos,link=route,extra=()):
            add('site:'+digest(owner+'|'+key),label,category,pos,link,[owner,*extra])

        methods = list(METHOD.finditer(code))
        for hit in CONTROL.finditer(code):
            token = hit[1]
            if name == 'LifeKind' and token=='Form':
                # One switch case currently shares form fields between two
                # maintenance activities, each with its own review title.
                project = re.search(r'case ([.\w, ]+): return $',code[:hit.start()])
                if not project:
                    continue
                args = body[hit.end():].split('\n',1)[0]
                field_lists = re.findall(r'\[([^\]]*)\]',args)
                labels = re.findall(r'"([^"\\]+)"',args.split('[',1)[0])
                names = re.findall(r'\.(\w+)',project[1])
                if len(labels) != len(names)+1:
                    raise ValueError('Review new project form registration '+project[1])
                for index,project_key in enumerate(names):
                    key = 'project:'+project_key
                    label = labels[-2-index]
                    feature(key,label,'Form',hit.start(),51)
                    parent = 'site:'+digest(owner+'|'+key)
                    fields = [labels[-1]]
                    for section in field_lists[:2]:
                        fields.extend(re.findall(r'"([^"\\]+)"',section))
                    for field in fields:
                        feature(key+':'+field,label+' · '+field,'Input',hit.start(),51,[parent])
                continue
            category = KINDS[token] if personal else kind
            match = LABEL.match(body,hit.end())
            label = safe(match[1]) if match else ''
            # For unlabeled builders prefer a stable symbolic binding or action.
            leading = code[hit.end():].split('\n',1)[0]
            binding = re.search(r'\$(\w+)|\baction:\s*(\w+)|\{\s*(\w+)\s*\(',leading)
            action = (binding[1] or binding[2] or binding[3]) if binding else ''
            if token in ('AppStorage','SceneStorage'):
                prop = re.search(r'\bvar\s+(\w+)',leading)
                if prop: action = prop[1]
                label = ''  # keep preference keys and defaults out of exports
            if not label and not action:
                # A dynamic control may have no title until SwiftUI builds
                # a row. Index its containing action or static accessibility ID.
                nearby = body[hit.end():].split('\n',1)[0]
                aid = re.search(r'\.accessibilityIdentifier\("([a-zA-Z0-9_.-]+)"\)',nearby)
                if aid: action = aid[1]
            fallback = words(action) or words(token)
            prefix = title + ' · '
            # Distinguish controls with identical visible text but different
            # bindings, such as the two date fields in a range editor.
            binding_id = action if token in ('TextField','SecureField','DatePicker','Toggle','Picker','Slider','Stepper') else ''
            feature(token+'|'+(label or action)+'|'+binding_id,prefix+(label or fallback),category,hit.start())
        for hit in methods:
            if hit[1] == name:  # the top-level function has its own row
                continue
            category = domain(name+' '+Path(path).stem) if personal and kind != 'App Intent' else kind
            feature('func:'+hit[1],title+' · '+words(hit[1]),category,hit.start())

        def rows(pattern):
            for hit in re.finditer(pattern,body,re.M):
                if code[hit.start()].strip():
                    yield hit

        for hit in rows(r'\b(?:post|request|call|makeRequest)\(\s*"(/[a-zA-Z0-9_/-]+)"'):
            feature('endpoint:'+hit[1],title+' · '+words(hit[1][1:].replace('/',' ')),'Integration',hit.start())
        if name in ENUMS and not extension:
            category,link = ENUMS[name]
            for hit in rows(r'\bcase\s+(?!\.)[^\n}:]+'):
                for pair in re.finditer(r'(?:case\s+|,\s*)(\w+)(?:\s*=\s*"([^"]+)")?',hit[0]):
                    value = pair[2] or words(pair[1])
                    if name == 'StudioFace' and pair[1]=='singularity':
                        value = 'Living Intelligence'
                    feature('case:'+pair[1],title+' · '+value,category,hit.start(),link)
        if name=='ToolLibrary':
            for hit in rows(r'\btool\("([^"\\]+)"'):
                feature('tool:'+hit[1],hit[1],'Tool',hit.start(),4)
        if name=='QuickCalculation':
            for hit in rows(r'\.init\((?:money|plan),\s*"([^"\\]+)"'):
                feature('calc:'+hit[1],hit[1],'Calculator',hit.start(),4)
            for hit in rows(r'\("([^"]+)","([^"]+)",[\d._]+\)'):
                for a,b in [(hit[1],hit[2]),(hit[2],hit[1])]:
                    feature('ratio:'+a+'/'+b,a+' → '+b,'Calculator',hit.start(),4)
        if name=='FridayRegistry':
            for hit in rows(r'Entry\(\.(\w+),(\d+),"([^"]+)","([^"]+)","([^"]+)"'):
                for i in (4,5):
                    feature('command:'+hit[1]+str(i),hit[i],'Friday',hit.start(),int(hit[2]))
        # LifeSchema.fields and ConnectionAdapter.allCases are registered
        # at runtime with their live applicability, permissions and tests.
        if name=='StudioTheme':
            for hit in rows(r'\bvar\s+(\w+)\s*[:=]'):
                feature('theme:'+hit[1],'Studio · '+words(hit[1]),'Appearance',hit.start())

    ids = {r['id'] for r in sites}
    if len(ids)!=len(sites):
        raise ValueError('Duplicate feature IDs')
    for row in sites:
        if row['id'] in row['dependencies'] or set(row['dependencies'])-ids:
            raise ValueError('Unresolved dependency '+row['id'])
    return sorted(sites,key=lambda r:(r['kind'],r['title'].casefold(),r['id']))


def files():
    return {p.relative_to(ROOT).as_posix():p.read_text(encoding='utf-8')
            for folder in TARGETS for p in sorted((ROOT/folder).rglob('*.swift'))
            if p.name != 'FridaySimulatorCheck.swift'}


def render():
    return '[\n'+',\n'.join(json.dumps(r,ensure_ascii=False,separators=(',',':'))
                             for r in generate(files()))+'\n]\n'


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    inventory = render()
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_text(encoding='utf-8') != inventory:
            raise SystemExit('Stale verification inventory. Run python3 Tests/verification_inventory.py')
    else:
        OUTPUT.write_text(inventory,encoding='utf-8')
    print(len(json.loads(inventory)), 'registered native source sites')
