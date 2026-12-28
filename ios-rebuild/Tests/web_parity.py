"""Generate the action inventory offline. No script evaluation or network access."""
from collections import Counter
from pathlib import Path
import re, json, sys

native = Path(__file__).resolve().parents[1]
root = native.parent
out = native / 'WEB-ACTION-MAP.md'
def read(path):
    return (root / path).read_text(encoding="utf-8")
sources = re.findall(r'<script\b[^>]*\bsrc=["\']([\w.-]+\.js)', read('index.html'))
assert 'compact.js' in sources and 'core.js' in sources
swift = {}
for file in sorted((native/'Sources').glob('*.swift')):
    for n,line in enumerate(file.read_text().splitlines(),1):
        for name in re.findall(r'\b(?:struct|class|enum|actor)\s+(\w+)',line):
            swift.setdefault(name,[]).append(f'Sources/{file.name}#L{n}')

# Explicit reviewed associations. Each rule names candidate Swift declarations,
# its scope boundary, then pipe-separated exact registration labels / action keys.
rules = {}
def add(symbols, limit, keys):
    for sym in symbols.split():
        assert len(swift.get(sym,[]))==1, (sym,swift.get(sym))
    for key in keys.split('|'):
        rules[key.casefold()] = (symbols,limit)

add('HomeScreen DayCompass','Dashboard layout differs','home|fullHome|compactHome|Command center|center|greeting|hello')
add('WorkspaceGrid ToolLibrary','Navigation differs','more|Tools|nav|assistantTools|assistant-tools')
add('AssistantScreen CompassBackend','Configured provider required','Chat & AI|chat|assistant|ask|prompt|testAI|mode|Assistant mode|Agent preferences|sessionChat|Optional AI context|context|clearAI|style|Response style|Response preference')
add('AssistantScreen ConversationArchive','Opt-in local transcript','older|session|history')
add('CompassVoice VoiceControls','Apple speech and device checks required','Voice readiness|voice|voiceStop|listen|interrupt|voiceTest|voiceStyle|wake|voicePrefs|Playback preferences|Voice pacing|Voice and dashboard preferences|Quiet hours and voice')
add('CompassBackend','Provider configuration and error behavior unverified','Free AI backup|aiFallback|Ask free backup|modelRouter|reconnect|connect|disconnect|forgetDevice|Private backend|Connections')
add('PermissionDesk','Capability checks only','Permissions center|permission|diagnostics|diag|Integration readiness|capabilities|checks')
add('AccountSecurity LocalPrivacyDesk','Separate native vault and security model','Security readiness|settings|Change vault passphrase|rotate|audit|recover|Recover vault|recovery')
add('LocalRecovery ArchiveImport','Different formats and coverage','Import & export|imports|Create offline recovery kit|restoreArchive|Backup recovery drill|Verify encrypted backup|Local recovery verification|backupCheck|checkpoint|checkpointExport|checkpointNow|checkpointRestore|checkpointToggle|checkpointDelete|restore')
add('NativeVaultSettingsScreen VaultDecisions','Native encrypted sync covers core records, optional Studio drafts and selected daily logs','Cloud sync|cloud|syncInspect')
add('NativeBackendSettingsScreen','Requires owner token and HTTPS origin','token|New owner token')
add('ProfileInterview GuidedInterview','Different question and sharing model','profile|Communication preferences|prefs')
add('NativeMemoryScreen MemoryReview','Review merge and deletion manually','Memory|Consolidate memory|Memory conflict review|Extended memory review|memorySearch|memory|consolidate|resolve|recall|recallAll|remember|rememberCurrent|forget|fact|factRemove|note|noteDelete|rememberReview|Find matching memory|Recall memory and lessons|Search local memory')
add('LocalSemanticSearch','Language and model dependent','semantic|related|Find related facts|Related memory|Related memory search')
add('AgentDesk ResearchMonitor','Backend uptime and authorization required','Scheduled public research|Queue public research|Schedule server-side public job|Public server research|cloudNew|cloudCancel|cloudRefresh|cloudRemove|cloudRetry|jobs|researchAgain')
add('SpecialistDesk RemoteMission','Local reports or user-reviewed remote steps','Agents|Mission control|Agent queue|mission|missions|team|delegate|newMission|runMission|removeMission|chief|Delegate a job|Delegate a mission|Delegate coordinated mission|Create reviewed agent mission|Use mission template|Local report history|template')
add('ActionPlan RemoteMission','Reviewed proposals only','Reasoning workspace|Analyze a public problem|reason|aiMission|Prepare a model action proposal|Review model input|applyPlan|clearPlan|runPlan')
add('RoutineDesk RoutineRules','Foreground checks and local conditions','Workflows|Workflow templates|Dependent workflows|Automatic local scheduling|workflow|automation|autoSettings|autoPrefs|autoPlan|routine|routineDone|queueAdd|queueApply|queuePrepare|queuePlan|queueRetry|queueRemove|deleteTemplate|saveTemplate|loadTemplate|removeWorkflow|rule|ruleRemove|ruleToggle|ruleDelete|Assign routine period|Approve a local automation|Foreground automation|Ordered workflow|Prepare workflow|Save workflow template|Recurring coordinated mission')
add('ResearchDesk','Provider-specific results and authorization','Research|Free public research|Scholarly research|Scholarly publication search|Public news|Live information|Public news search|US city forecast|Public source lookup|researchAdd|researchDelete|researchRun|scholar|news|weather|weatherPermission|research')
add('EvidenceDesk SourceReview','Manual assessment, no accuracy guarantee','Evidence review|claim|removeClaim|evidence|Review a claim|Add reviewed evidence|Record evidence assessment|compare')
add('MailDesk GoogleDesk GoogleCompose','Server authorization and explicit send review','Email|Google authorization|Google activation|inbox|read|send|mailApp|gmailCheck|closeMail|Local email draft|removeDraft')
add('MessageDesk ContactAddressPicker','System review and supported device required','iPhone actions|call|sms|Prepare device action')
add('MailFollowUp CorrespondenceShelf','Local copies and date extraction','Communication follow-ups|Manual communication follow-up|followup|followupToggle|removeFollowup|Approve a local follow-up task')
add('PlannerScreen NativeCalendarScreen','EventKit authorization required','Planner|calendar|event|timeline|schedule')
add('GoogleDesk CombinedPlanner','Linked timed events only','calendarCheck|calPublish|calRefresh|calLoad|Publish selected event|Review calendar import')
add('AdaptivePlanner','Manual approval and fresh conflict checks','Adaptive schedule|plan|planSettings|planSuggested|planToday|localPlan|duration|focus|Planning hours|Find a free time block|Reserve weekly time|Set task duration|Task priority and duration|Choose a suggested time|Build a focus plan|Queue a local day plan')
add('NativeReminderScreen AppleRemindersSection','Local notification and EventKit permissions','Reminders|reminder|reminderDelete|snooze|Schedule background reminder')
add('LocationReminders','iOS region delivery depends on system permissions','Location reminder|geoStart|geoStop|place|placeToggle|placeDelete')
add('ProgressDesk TaskPlanEditor','Native recurrence and prerequisite logic','Tasks & goals|task|tasks|taskForm|taskCsv|priority|repeat|recurring|Recurring tasks|Recurring task rule|Overdue task recovery|Preview overdue task changes|reschedule|New priority|Create a task|Local task proposal|Accountability next action')
add('GoalDesk ActionPlan','Local goals and reviewed proposals','goal|goals|New goal|Update goal|applyGoal|discardGoal|Draft goal checkpoints')
add('GrowthDesk PracticeDesk','Progress rules may differ','progression|Progress|growth|Faith & principles|grade|reveal|card|removeCard|learning|learningDelete|skills|reviewAdd|reviewDelete|practice|lesson|New study card|Create practice card')
add('ProjectDesk','Local project records','milestone|project|projects|projectDelete|projectEdit|deleteProject|exportProject')
add('LifeModules DailyBook','Manual logs and local units','Life management|lifeplus|record|recordDelete|log|Daily log|career|checkin|Daily check-in|Personal reflection|Evening reflection|reflection|reflectionDelete')
add('WeeklyInsights SpecialistDesk','Recorded data only','Seven-day analytics|Weekly personal review|Daily alerts|alerts|insights|weekly|digest|brief|briefing|Briefings|Your briefing|Briefing preferences|morning|evening|dailyReport|briefSettings')
add('DecisionReview','Local scoring model','Decision assistant|decision|Compare options locally|Rate each option, 0–10 (higher is better)')
add('NativeFinanceScreen MonthlyBudget','Recorded USD totals only','Money|finance|budget|Budget settings|spend|spendLimit|Monthly spending limits|Daily recorded spending threshold|categories|applyAll|applyCategory|Merchant category rule|autoCategories')
add('FinanceReview DebtComparison','Estimates using entered figures','Recorded income baseline|Debt and recurring expense review|Multiple-debt payoff comparison|debt|debts|subscription|subscriptions|removeSubscription|subDelete|Compare debt strategies|Debt payment scenario|Extra monthly payment|Recurring cost|Confirmed subscription')
add('CashPlanner SavingScenarios','Manual assumptions, no transactions','CFO scenarios|allocation|forecast|savings|removeSavings|purchase|afford|Check proposed purchase|Cash scenario|Cash flow scenario|Paycheck split|Savings scenario|Savings target projection')
add('MoneyHistory','Manual snapshots','Balance sheet')
add('BillDesk BillReview','No payment execution','Bill reminder generator|Bill reminder preview|Add bill|bill|bills|editbill')
add('BankDesk','Authorized backend required','bank|balances|bankLink|bankSync|bankView|Review bank import')
add('LedgerImport OfficeDesk','Bounded grid and CSV subset','CSV analysis|table|clearSheet')
add('NativeHealthScreen HealthXMLImport','Full target for HealthKit, limited XML metrics','healthplus|Health & fitness|Review Apple Health import|healthDelete')
add('HealthCoach MealPlanner SmokingPlan','Logged data only','health|wellness|meal|protein|smoking|Protein target split|Model smoking reduction')
add('SportCoach TrainingReview','Manual training entries','Adaptive training draft|Strength progression|boxing|set|setDelete|train|training|saveTraining|program|programDelete|Training draft|Training session|Record working set|Controlled boxing technique|Weekly training template')
add('NativeStudio DocumentIndex','Text copies, file format limits','Compass Studio|studio|Documents|Create reports|Document finder|Create text document|Document tags|Search document|Find document passage|Find saved documents|Search private text library|Read pasted text|docDownload|docDelete|docReport|docSearch|docFind|searchDocs|archiveDoc|removeDoc|openDoc|clearDoc|draft|paste|customReport|reportExport|textExport')
add('OfficeDesk OfficeXML','Bounded DOCX and XLSX subset','Word and Excel|docx|xlsx')
add('PDFMarkupDesk StudioDocument','Text extraction and annotation only','PDF text reading|pdfExport')
add('PhotoAdjustments','Image adjustments only','clearPhoto')
add('ToolLibrary','Maps handoff requires compatible device','Navigation handoff|navigate|maps|Prepare Maps destination')

# Read literal registrations in script order, including later push/unshift extensions.
add('SavedShortcuts CompassShortcuts','Launch a named Apple Shortcut after confirmation.','Saved shortcuts')
add('DocumentIndex LocalRecovery','Local text index and encrypted backups. Per-document encryption unverified.','Encrypted text library')
add('CashPlanner BillDesk FinanceReview','Manual savings targets and recurring cost review','Savings and recurring costs')
add('PermissionDesk AccountSecurity','Manual checks only. No equivalent release test suite established.','Release verification')
add('AssistantScreen','Native composer. Check keyboard dismissal on device.','chat-form')
add('GoogleConsentView GoogleDesk','Requires server configuration, review and Google consent.','Google authorization|Google activation')
add('OfficeDesk OfficeXML','Editable DOCX text runs and paragraphs. Complex layouts remain unsupported.','Word and Excel')
rows={}
def register(group,key,label,file,number,info=None):
    identity=(group,key,label)
    if identity not in rows: rows[identity]=[info or rules.get(label.casefold()) or (rules.get(key.casefold()) if group=="Workspace" else None),[]]
    location=f'{file}#L{number}'
    if location not in rows[identity][1]:rows[identity][1].append(location)

for file in sources:
    code=read(file)
    for match in re.finditer(r'(?:const (c15Direct|c15Routes)\s*=\s*(\[\s*\[.*?\]\s*\]);|(c15Direct|c15Routes)\.(?:push|unshift)\((.*?)\);)',code,re.S):
        direct=(match[1] or match[3])=='c15Direct'
        entries=json.loads(match[2] or '['+match[4]+']')
        pos=match.start()
        for row in entries:
            pos=code.index(json.dumps(row[1],ensure_ascii=False),pos);
            register('Shortcut' if direct else 'Workspace',row[0],row[1],file,code.count('\n',0,pos)+1,rules.get(row[1].casefold()) if direct else None)
    for n,line in enumerate(code.splitlines(),1):
        if line.startswith('const modules='):
            for key,label in re.findall(r"(\w+):\['([^']+)'",line):
                register('Log',key,label,file,n,('DailyBook LifeModules','Local entry and units. Verify web import and precision.'))
        for key,label in re.findall(r'''data-(c\d+|c[a-z]|cc-[\w-]+|act|tool-layout|tab|page|task|log|cv|module|remove)=["']([A-Za-z0-9 _.-]+)["']''',line):
            register('Control',key,label,file,n,rules.get(label.casefold()))
        for label in re.findall(r'''<form[^>]*?\bid=["']([\w-]+)["']''',line):
            register('Form','form',label,file,n)

categories = dict(re.findall(r'"(\w+)":\s*"([^"]+)"', read('ios-rebuild/Sources/LifeModules.swift').split('@State')[0]))
for (group,key,label),value in rows.items():
    if group == 'Log' or key == 'module':
        name = categories.get(key if group == 'Log' else label)
        value[0] = ('LifeModules DailyBook',f'Native category: {name}. Check units and import.') if name else None
    if key.startswith('cc-') or label.startswith('push') or label in ('bankRemove','graphic','downloadGraphic','vision'):
        value[0] = None

# Keep this cohort distinct from general keyword-based candidates. A pair may
# only be assigned once. Fail if the cohort or any cited Swift declaration drifts.
cohort = {f'{key}:{label}': value for (group,key,label),value in rows.items()
          if group=='Control' and not value[0]}
assert len(cohort)==138, "Review changes to the original control cohort"
checklist = []
seen = set()
for line in read('ios-rebuild/Tests/native_controls.tsv').splitlines():
    if not line or line.startswith('#'): continue
    status, names, symbols, note = line.split('|')
    assert status in ('Added','Existing','Service','iOS')
    for symbol in symbols.split():
        assert len(swift.get(symbol,[]))==1, symbol
    for name in names.split():
        assert name in cohort and name not in seen, name
        seen.add(name)
        cohort[name][0] = (symbols, status + ' — ' + note)
        checklist.append((name,status,symbols,note))
assert seen == set(cohort), sorted(set(cohort)-seen)
totals = Counter(item[1] for item in checklist)

tools=[]
for n,line in enumerate(read('ios-rebuild/Sources/ToolLibrary.swift').splitlines(),1):
    section=re.search(r'Section\("([^"]+)"',line)
    if section: area=section[1]
    def tool(group,name):
        tools.append((group,name,f'Sources/ToolLibrary.swift#L{n}'))
    for name in re.findall(r'tool\("([^"]+)"',line):
        tool(area,name)
    for category,name in re.findall(r'\.init\((money|plan),\s*"([^"]+)"',line):
        tool('Financial estimates' if category=='money' else 'Planning estimates',name)
    for a,b in re.findall(r'\("([^"]+)","([^"]+)",[\d._]+\)',line):
        tool('Conversions',a+' → '+b)
        tool('Conversions',b+' → '+a)

groups={'Workspace':'Web workspaces','Shortcut':'Web shortcuts','Log':'Daily logs','Control':'Literal control values','Form':'Literal form IDs'}
counts=Counter(g for g,k,l in rows)
areas=Counter(a for a,name,ref in tools)
assert len(tools)==len(set(name for a,name,ref in tools))
assert set(counts)==set(groups)
directory=sum(counts[k] for k in ['Workspace','Shortcut','Log'])
unmapped=sum(not info for (g,k,l),(info,refs) in rows.items() if g=='Control')
findings=[
('Bank access','BankDesk can request revocation. Verify in a test environment before using a real link.'),
('Google sign-in','The native flow requires backend OAuth configuration and explicit account review.'),
('Word and Excel','The editor supports paragraph spacing, alignment and styled runs. Images, complex layouts and macros are omitted. Save copies.'),
('Automation','Local routines check conditions while Compass is active. Scheduled public research needs a running backend. New monitor rules still need end-to-end testing.'),
('Shortcuts and voice','Siri opens Planner or Friday. Saved shortcuts launches an existing Apple Shortcut by name. Test speech, keyboard dismissal and task creation on the iPhone.'),
('Cloud and privacy','The native vault and web cloud account are separate. The phone syncs selected records. Encrypted backups do not establish encryption of individual indexed texts.'),
('Personal build','HealthKit, the Watch app and widgets require the full build. Live AI, banking, Google and cloud access remain unverified.')]
summary=f'{directory} web entries across {len(sources)} scripts. The native Tools menu has {len(tools)} entries, including {areas["Conversions"]} directional conversions. The two lists overlap and have different scopes.'
scope=f'The 138 previously unassigned controls are grouped by primary review need. {totals["Added"]} map to added app code, {totals["Existing"]} to prior code, {totals["Service"]} need configured services and {totals["iOS"]} have platform-specific behavior. These are source associations, not test results. Multiple controls may share an implementation.'
def render():
    lines=['# Compass feature inventory','',summary,'',scope,'',
           'Generated by python3 ios-rebuild/Tests/web_parity.py. The directory follows the literal registrations used by [c15SearchEntries](../compact.js#L71). The controls section scans selected data attributes in the linked JavaScript files. A Swift link identifies related source only. It does not prove equivalent behavior, device availability or authorization.','',
           '## Review findings','']
    lines.extend(f'- **{title}** — {detail}' for title,detail in findings)
    lines.extend(['','## Original 138 controls','', 'Control | Group | Native implementation | Device check or limitation','---|---|---|---'])
    for pair,status,symbols,note in checklist:
        links=', '.join(f'[{name}]({swift[name][0]})' for name in symbols.split())
        lines.append(f'{pair} | {status} | {links} | {note}')
    for area,total in areas.items():
        lines.extend(['',f'## Native Tools · {area} ({total})',''])
        lines.extend(f'- [{name}]({ref})' for a,name,ref in tools if a==area)
    for group,title in groups.items():
        lines.extend(['',f'## {title} ({counts[group]})','','Web entry | Key | Web references | Related Swift declarations | Scope','---|---|---|---|---'])
        for (g,key,label),(info,refs) in rows.items():
            if g!=group:continue
            web=', '.join(f'[{r}](../{r})' for r in refs)
            symbols,limit=info or ('','Unassigned. Inspect the web handler.')
            candidates=', '.join(f'[{s}]({swift[s][0]})' for s in symbols.split())
            lines.append(f'{label} | {key} | {web} | {candidates or "—"} | {limit}')
    return '\n'.join(lines)+'\n'

if __name__=='__main__':
    content=render()
    print(summary,scope,counts,areas)
    if '--check' in sys.argv:
        if not out.exists() or out.read_text()!=content:sys.exit('Regenerate WEB-ACTION-MAP.md')
    else:
        out.write_text(content)
