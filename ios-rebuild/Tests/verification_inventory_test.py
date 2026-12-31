"""Run with python3 -B Tests/verification_inventory_test.py. No user data needed."""
import json
import re
import unittest
from verification_inventory import files, generate, route_map

GRID = """struct WorkspaceEntry {
     WorkspaceEntry(id:1,title:"Fixture",icon:"circle")
     case 1: Fixture()
}
"""
FIXTURE = r'''struct Fixture: View {
    // Button("Ignore comment") {}
    /* TextField("Ignore multiline",text:$title) */
    @AppStorage("fixture.storage") private var example = "retained value"
    var body:some View {
        Button("Start") { check() }
        Button("Start") { check() }
        Button("Send to \(user)") {}
        TextField("email@example.test",text:$address)
        SecureField("Token: hidden",text:$password)
        Button("555-123-4567") {}
        Button("https://example.invalid") {}
        Button("sk-fake") {}
        NavigationLink("Edit") { EditSheet() }
    }
    func check() { service.verify() }
}
struct EditSheet: View {
    var body:some View { TextField("Title",text:$title) }
}
'''


def fixtures(text=FIXTURE,grid=GRID):
    return generate({'Sources/Fixture.swift':text,'Sources/WorkspaceGrid.swift':grid})


class InventoryTests(unittest.TestCase):
    def test_presentation_type_names(self):
        # File-local views may shadow a shared type and fail the app build.
        sources = files()
        decl = re.compile(r'^(?:@\w+ |(?:public|private|internal|final|indirect|fileprivate) )*(?:actor|struct|class|enum|protocol|typealias) (\w+)', re.M)
        owners = {}
        for path, text in sources.items():
            if path.startswith('Sources/'):
                for name in decl.findall(text):
                    owners.setdefault(name, []).append(path)
        for path in ['Sources/FridayTouch.swift','Sources/NativeDestinations.swift','Sources/FridayGravity.swift']:
            names = decl.findall(sources[path])
            self.assertTrue(names)
            for name in names:
                self.assertEqual(owners[name], [path], name)

    def test_exact_guide_targets(self):
        sources = files()
        rows = generate(sources)
        tagged = [x for x in rows if 'fieldLine' in x]
        actual = set()
        for row in tagged:
            path = row['source'].split(':')[0]
            key = path,row['fieldLine']
            self.assertNotIn(key,actual)
            actual.add(key)
            self.assertTrue(row['scene'])
            self.assertEqual(row['kind'],'Input')
        expected = {(p,n) for p,body in sources.items() for n,text in enumerate(body.splitlines(),1)
                    if p.startswith('Sources/') and '.guideField("' in text}
        self.assertEqual(expected,actual)
    def test_no_literals_outside_the_presentation_contract(self):
        content = json.dumps(fixtures())
        for word in ['retained value','storage','Ignore','hidden','555-123','example.invalid','sk-fake','Send to','@example']:
            self.assertNotIn(word,content)
        self.assertIn('Start',content)

    def test_identity_ignores_offsets_and_revision_tracks_the_containing_type(self):
        def index(text):
            return {x['id']:x for x in fixtures(text)}
        baseline = index(FIXTURE)
        shifted = index('\n// file header\n'+FIXTURE)
        changed = index(FIXTURE.replace('service.verify()', 'service.refresh()'))
        self.assertEqual(baseline.keys(),shifted.keys())
        self.assertEqual(baseline.keys(),changed.keys())
        for key,original in baseline.items():
            self.assertEqual(original['revision'],shifted[key]['revision'])
        start = [x for x in baseline.values() if x['title'].endswith('Start')]
        self.assertEqual(len(start),2)
        self.assertNotEqual(start[0]['id'],start[1]['id'])
        for row in start:
            self.assertNotEqual(changed[row['id']]['revision'],row['revision'])
        self.assertEqual([x for x in changed.values() if x['title'].endswith('Title')],
                         [x for x in baseline.values() if x['title'].endswith('Title')])
        self.assertGreater(len(fixtures(FIXTURE.replace('check() }','check(); Toggle("New",isOn:$flag) }'))),len(baseline))

    def test_nested_view_inherits_unambiguous_route(self):
        row = next(x for x in fixtures() if x['title'].endswith('Title'))
        self.assertEqual(row['route'],1)
        self.assertIn('workspace:1',row['dependencies'])
        self.assertIn('type:Sources/Fixture.EditSheet',row['dependencies'])

    def test_duplicate_and_missing_registration_rejected(self):
        with self.assertRaises(ValueError):
            fixtures(grid=GRID+GRID)
        with self.assertRaises(ValueError):
            fixtures(grid=GRID.replace('Fixture()', 'Missing()'))
        with self.assertRaises(ValueError):
            fixtures(text=FIXTURE+FIXTURE)

    def test_native_source_coverage(self):
        sources = files()
        rows = generate(sources)
        by_id = {row['id']:row for row in rows}
        self.assertEqual(len(by_id),len(rows))
        self.assertEqual({k for k in by_id if k.startswith('workspace:')},
                         {'workspace:'+str(i) for i,_ in route_map(sources['Sources/WorkspaceGrid.swift']).values()})
        lines = {path:len(content.splitlines()) for path,content in sources.items()}
        for row in rows:
            self.assertTrue(set(row['dependencies']).issubset(by_id))
            self.assertNotIn(row['id'],row['dependencies'])
            if row['route'] is not None:
                self.assertIn('workspace:'+str(row['route']),by_id)
            self.assertEqual(set(row)-{'scene','fieldLine'},{'title','id','revision','kind','source','dependencies','route'})
            path,line = row['source'].rsplit(':',1)
            self.assertTrue(0 < int(line) <= lines[path])
            self.assertNotIn('SimulatorCheck',path)
        for kind in ('Calculator','Tool','Voice','Setup','Integration','Apple Watch','Widget','Model','Memory','Background','Storage','Notification','App Intent'):
            self.assertTrue(any(x['kind']==kind for x in rows),kind)
        # Compare against the independent declaration formats, not a magic count.
        tool = sources['Sources/ToolLibrary.swift']
        groups = re.findall(r'\.init\((?:money|plan),',tool)
        ratios = re.findall(r'\("[^"]+","[^"]+",[\d._]+\)',tool)
        self.assertEqual(sum(x['kind']=='Calculator' for x in rows),len(groups)+2*len(ratios))
        self.assertEqual(sum(x['kind']=='Tool' for x in rows),tool.count('tool("'))
        self.assertIn('type:Sources/NativeServices.CompassCalendar',by_id['workspace:17']['dependencies'])
        questions = [x for x in rows if x['title'].endswith('?') and x['source'].startswith('Sources/LifeInterview.swift:')]
        self.assertFalse(questions)  # runtime registration covers these
        model = sources['Sources/LifeProjectPlan.swift']
        forms = model.split('var form: Form {')[1].split('var acceptsFile:')[0]
        cases = [key for case in re.findall(r'case ([.\w, ]+): return Form',forms) for key in re.findall(r'\.(\w+)',case)]
        nested = [x for x in rows if x['kind']=='Form' and x['source'].startswith('Sources/LifeProjectPlan.swift:')]
        self.assertEqual(len(nested),len(cases))
        # Check that we never leak values into additional personal targets.
        self.assertTrue(all(x['route'] is None for x in rows if x['source'].startswith(('WatchSources/','WristWidget/','WidgetSources/'))))


if __name__=='__main__':
    unittest.main()
