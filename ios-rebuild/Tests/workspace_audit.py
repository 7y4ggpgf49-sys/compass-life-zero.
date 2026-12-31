"""Build the on-device, label-only guide and a source-linked acceptance matrix."""
from pathlib import Path
import json, re, sys

native = Path(__file__).resolve().parents[1]
root = native / 'Sources'
src = {p.name:p.read_text() for p in sorted(root.glob('*.swift'))}
ws=src['WorkspaceGrid.swift']
routes={int(i):(title,icon) for i,title,icon in re.findall(r'\(id:(\d+),title:"([^"]+)",icon:"([^"]+)"',ws)}
routeNames={int(i):name for i,name in re.findall(r'case (\d+): (\w+)\(',ws)}
routeNames[67]='FocusTimerPanel'
views={}
for f,s in src.items():
 matches=list(re.finditer(r'^(?:(?:private|public|internal|final|fileprivate|@MainActor) )*(?:struct|enum|class|extension) +(\w+)([^\n]*)',s,re.M))
 for idx,m in enumerate(matches):
  if not re.search(r':[^\n{]*\b(?:View|UIViewRepresentable|UIViewControllerRepresentable|ViewModifier)\b',m[2]):continue
  body=s[m.start():matches[idx+1].start() if idx+1<len(matches) else len(s)]
  labels=list(dict.fromkeys(re.findall(r'(?:Button|NavigationLink|Section|Picker|Toggle|TextField|DatePicker|SecureField|Menu|Label)\("([^"\\]{2,55})"',body)))
  views[m[1]]=f,body,labels
table={}
for name,(file,b,labels) in views.items():
 # Only constant labels from Swift source enter the application index.
 title=re.search(r'\.navigationTitle\("([^"\\]+)"\)',b)
 route=next((i for i,v in routeNames.items() if v==name),None)
 title=routes[route][0] if route else (title[1] if title else re.sub('(?<=[a-z])([A-Z])',r' \1',name))
 fields=list(dict.fromkeys(re.findall(r'(?:TextField|Picker|DatePicker|SecureField)\("([^"\\]{2,50})"',b)))
 table[name]={'title':title,'route':route,'controls':labels[:12],'fields':fields[:7]}
table['HomeScreen']['title']='Home'
table['WorkspaceGrid']['title']='More'
table['AssistantScreen']['title']='Assistant'
def output(path,contents):
    if '--check' in sys.argv:
        assert path.read_text()==contents, f'Regenerate {path.name} with Tests/workspace_audit.py'
    else:
        path.write_text(contents)

plans={int(i):v for i,v in re.findall(r'^ +(\d+):"([^"]+)"',src['WorkspacePaths.swift'],re.M)}
personal = sorted(set(routes)-{22,23})
assert set(personal)==set(range(1,69))-{22,23,24} and set(routeNames)==set(plans)==set(routes)
assert all(name in views for name in routeNames.values())
assert len({title for title,icon in routes.values()})==len(routes)
output(root/'WorkspaceIndex.json',json.dumps(table,ensure_ascii=False,indent=1)+'\n')

def summary(b,keywords):
    return ', '.join(title for token,title in keywords if token in b)

def clean(v):
    return str(v).replace('|','/').replace('\n',' ')

def source(f,b):
    return f"[{f}](Sources/{f}#L{src[f][:src[f].index(b)].count(chr(10))+1})"

def add(*cells):
    lines.append(' | '.join(map(clean,cells)))

def heading(title,headers):
    lines.extend(['','## '+title,'',headers,'|'.join(['---']*len(headers.split('|')))])

lines=['# Compass native page inventory and acceptance plan','',
       f'The Personal build has {len(personal)} routed workspaces. HealthKit and Watch are conditional. ID 24 is unused. The source scan includes reusable components, native bridges, view modifiers and test fixtures separately, so these rows must not be counted as distinct user pages.','',
       'Each row lists source evidence and a page-specific workflow to exercise. An entry describes implemented code, not a successful device test. A shared form or list remains a shared layout unless additional mechanics are listed. Field guidance sees participating blank labels only with page context enabled. Apple-owned authorization, camera and message screens keep control of their own UI.','',
       'For every workflow check VoiceOver order, larger text, Reduce Motion, input recovery, cancellation, re-entry and retention of unsaved changes. For integrations test denied permission, missing data and service failure before using a signed account. Verify results before committing any write.','',
       'The simulator catalog test mounts each Personal destination and checks a local conversation through the shared session. It does not exercise every field, data mutation, private service or conditional sheet. Use the build run for pass/fail evidence.']
def row(name):
    f,b,labels=views[name]
    item=table[name]
    layout=summary(b,[('CompassForm','form'),('CompassList','list'),('Chart(','chart'),('Chart {','chart'),('Canvas','canvas'),('Gauge(','gauge'),('ScrollView','scroll'),('TextEditor','editor'),('ProgressView','progress'),('LazyVGrid','grid'),('Picker(','picker'),('MemoryMap(','memory map'),('TrendPlot(','chart'),('NavigationStack','navigation'),('TimelineView','timeline'),('UIViewControllerRepresentable','system controller'),('UIViewRepresentable','native control')])
    mechanics=summary(b,[('.searchable','search'),('.swipeActions','swipe'),('.onDelete','delete'),('.contextMenu','hold'),('DragGesture','drag'),('.orbitSheet','editor sheet'),('.fileImporter','import'),('.fileExporter','export'),('ShareLink','share'),('NavigationLink','drill down'),('.alert(','alert'),('.confirmationDialog','review'),('.task','async'),('.onChange','live updates'),('.sensoryFeedback','haptics')])
    access=summary(b,[('.accessibility','explicit accessibility'),('ContentUnavailableView','empty state'),('ProgressView','progress'),('error','error path'),('@AppStorage','stored setting'),('ReduceMotion','motion setting')])
    jump=re.search(r'Compass(?:List|Form)\("([^"]+)",(\[.*?\])\)',b)
    if jump:
        for stop in json.loads(jump[2]): assert '.id("'+stop+'")' in b,(name,stop)
        mechanics='Section jumps and bookmark. '+mechanics
    plan=plans.get(item['route'])
    if not plan:
        plan=' → '.join(labels[:4]) or 'Check '+name+' in its host and return without losing state.'
    why='Guide' if '.pageIdentity(' in b or item['route'] else 'Host context'
    if 'UIViewControllerRepresentable' in b:why='System UI'
    if 'guideField(' in b:why+=', blank fields'
    if '.fridayLens' in b:why+=', local lens'
    if jump:why+=', section commands'
    add(str(item['route'] or '')+' '+item['title']+' ('+name+')',layout or 'Host layout',mechanics or 'Inspect in host',plan,access or 'Verify in host',why,source(f,b))

headers='Screen | Visual structure | Mechanics | Operational plan | Usability evidence | Friday | Source'
heading('Personal workspaces',headers)
for i in personal:row(routeNames[i])
heading('Conditional destinations',headers)
for i in (22,23):row(routeNames[i])
extra=set(views)-set(routeNames.values())
page_types={n for n in extra if '.navigationTitle(' in views[n][1] or n in {'AssistantScreen','HomeScreen','WorkspaceGrid','MoreScreen','RootView'}}
heading('Tabs, editors and nested screens',headers)
for n in sorted(page_types):row(n)
heading('Additional destinations inside a shared screen','View | Embedded title | Source')
for n,(f,b,_) in sorted(views.items()):
    titles=re.findall(r'\.navigationTitle\("([^"\\]+)"\)',b)
    if len(titles)>1:
        for title in titles:add(n,title,source(f,b))
heading('Tools and calculators','Tool | Input or control | Operational test')
tool=src['ToolLibrary.swift']
for title,icon,kind in re.findall(r'tool\("([^"]+)", *"([^"]+)"\) \{ (\w+)\(',tool):
    add(title,icon,'Open '+kind+' from Tools and verify return and search state.')
calculations=re.findall(r'\.init\((?:money|plan),\s*"([^"]+)",\s*\[([^\]]+)\],\s*"([^"]+)"',tool)
for title,fields,unit in calculations:
    add(title,fields.replace('"',''),'Verify '+unit+', invalid input, clearing and sharing the result.')
ratios=re.findall(r'\("([^"]+)","([^"]+)",([\d._]+)\)',tool.split('let ratios:')[1].split('for (a,b')[0])
for a,b,k in ratios:
    add(a+' → '+b,a,'One unit should produce '+k+' '+b+'.')
    add(b+' → '+a,b,'Round trip '+k+' '+b+' to one '+a+'.')
heading('Life project record variants','Mode | Date and detail fields | Operational test')
for kind,label,date,fields in re.findall(r'case \.(\w+): return Form\("([^"]+)","([^"]+)",\[([^\]]*)\]',src['LifeProjectPlan.swift']):
    add(label,date+', '+fields.replace('"',''),'Create a '+kind+' draft, cancel once, then save and compare its summary.')
heading('Embedded components, modifiers and simulator fixtures',headers)
for n in sorted(extra-page_types):row(n)
heading('Additional Apple targets','Type | Target | Check')
for folder in ['WatchSources','WidgetSources','WristWidget']:
    for path in sorted((native/folder).glob('*.swift')):
        for name in re.findall(r'struct (\w+)\s*:\s*(?:View|Widget)\b',path.read_text()):
            add(name,folder,'Separate Apple provisioning and hardware required. Excluded from Personal.')
output(native/'WORKSPACE-AUDIT.md','\n'.join(lines)+'\n')
print('Routes',len(personal),'nested view types',len(page_types),'components',len(extra-page_types),'calculations',len(calculations)+2*len(ratios))
