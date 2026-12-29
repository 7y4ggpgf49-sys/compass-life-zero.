import SwiftUI
import Foundation

struct ToolLibrary: View {
    @State private var search = ""
    @State private var groupIndex: Int?
    private func visible(_ i: Int) -> Bool { !search.isEmpty || groupIndex == nil || groupIndex == i }
    var body: some View {
        CompassList {
            if search.isEmpty {
                ToolOrbit(active: $groupIndex)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            if visible(0) {
                Section("Planning and organization") {
                    tool("Life systems and check-ins", "heart") { LifeModules() }
                    tool("Insights and alerts", "chart.bar") { WeeklyInsights() }
                    tool("Local specialists", "person.3") { SpecialistDesk() }
                    tool("Week and month planner", "calendar") { MonthPlan() }
                    tool("Adaptive schedule", "calendar") { AdaptivePlanner() }
                    tool("Decisions, evidence and training", "list.clipboard") { ReviewTools() }
                    tool("Offline backup and recovery", "lock.doc") { LocalRecovery() }
                    tool("Tasks and deadlines", "checklist") { TasksScreen() }
                    tool("Progress, habits and routines", "flag") { ProgressDesk() }
                    tool("Calendar", "calendar") { NativeCalendarScreen() }
                    tool("Reminders", "bell") { NativeReminderScreen() }
                    tool("Saved conversations", "message") { ConversationArchive() }
                    tool("Memory", "brain") { NativeMemoryScreen() }
                    tool("Profile", "person") { ProfileInterview() }
                    tool("Wellness and daily entries", "heart") { DailyBook() }
                }
            }
            if visible(1) {
                Section("Money") {
                    tool("Bills and subscriptions", "calendar") { BillDesk() }
                    tool("Accounts", "building.columns") { NativeFinanceScreen() }
                    tool("Monthly budget", "chart.bar") { MonthlyBudget() }
                    tool("Debt, spending and income review", "chart.line.uptrend.xyaxis") { FinanceReview() }
                    tool("Transaction import", "arrow.down.doc") { LedgerImport() }
                }
            }
            if visible(2) {
                Section("Creative and communication") {
                    tool("Studio, OCR and drafts", "doc.text") { NativeStudio() }
                    tool("Documents and spreadsheets", "tablecells") { OfficeDesk() }
                    tool("Camera, photos and PDF annotations", "photo") { MediaDesk() }
                    tool("Mail and SMS templates", "envelope") { MessageDesk() }
                    tool("Inbox", "tray") { MailDesk() }
                    tool("Writing statistics", "textformat") { TextMetrics() }
                }
            }
            if visible(3) {
                Section("Research and automation") {
                    tool("AI, search, news, papers and weather", "magnifyingglass") { ResearchDesk() }
                    tool("Scheduled agents", "clock") { AgentDesk() }
                    tool("Permissions and diagnostics", "lock.shield") { PermissionDesk() }
                    tool("Private backend", "server.rack") { NativeBackendSettingsScreen() }
                    tool("Encrypted sync", "lock") { NativeVaultSettingsScreen() }
                    tool("Restore web backup", "archivebox") { ArchiveImport() }
                }
            }
            if visible(4) {
                Section("Travel") {
                    tool("Trip packing checklist", "suitcase") { PackingTool() }
                    tool("Flight arrival across time zones", "airplane") { FlightClock() }
                    tool("Directions in Maps", "map") { TravelTool() }
                    tool("World time", "globe") { WorldClockTool() }
                }
            }
            if visible(5) {
                ForEach(QuickCalculation.groups, id: \.self) { group in
                    Section(group) {
                        ForEach(QuickCalculation.all.filter { $0.group == group }) { item in
                            tool(item.name, "function") { CalculationSheet(item: item) }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background { CompassSky() }
        .pageIdentity("ToolLibrary").navigationTitle("Tools")
        .searchable(text: $search, prompt: "Find a tool")
    }

    @ViewBuilder private func tool<V: View>(_ title: String, _ icon: String, @ViewBuilder destination: () -> V) -> some View {
        if search.isEmpty || title.localizedCaseInsensitiveContains(search) {
            NavigationLink(destination: destination) { Label(title, systemImage: icon) }
        }
    }
}

private struct QuickCalculation: Identifiable {
    var id: String { name }
    let group: String
    let name: String
    let fields: [String]
    let unit: String
    let compute: (Double, Double, Double) -> Double?
    init(_ group: String, _ name: String, _ fields: [String], _ unit: String, _ compute: @escaping (Double,Double,Double) -> Double?) {
        self.group = group
        self.name = name
        self.fields = fields
        self.unit = unit
        self.compute = compute
    }

    static let groups = ["Financial estimates", "Planning estimates", "Conversions"]
    static let all: [QuickCalculation] = {
        let money = groups[0], plan = groups[1], units = groups[2]
        var items: [QuickCalculation] = [
            .init(money,"Debt payoff",["Balance","Annual rate %","Monthly payment"],"months") { balance, apr, payment in
                let r = apr / 1200
                guard payment > balance * r else { return nil }
                return ceil(r == 0 ? balance / payment : -log1p(-balance * r / payment) / log1p(r))
            },
            .init(money,"Monthly loan payment",["Principal","Annual rate %","Months"],"USD") { amount, annual, months in
                let r = annual / 1200
                return r == 0 ? amount / months : amount * r / (1 - pow(1 + r, -months))
            },
            .init(money,"Savings timeline",["Target","Saved","Monthly contribution"],"months") { goal, saved, deposit in
                if goal <= saved { return 0 }
                return deposit > 0 ? ceil((goal - saved) / deposit) : nil
            },
            .init(money,"Cash flow forecast",["Monthly income","Monthly spending","Months"],"USD") { ($0 - $1) * $2 },
            .init(money,"Reserve coverage",["Liquid savings","Monthly expenses"],"months") { a,b,_ in a / b },
            .init(money,"Net worth",["Assets","Liabilities"],"USD") { a,b,_ in a - b },
            .init(money,"Savings rate",["Income","Expenses"],"%") { a,b,_ in (a - b) / a * 100 },
            .init(money,"Subscription annual cost",["Price","Payments per year"],"USD") { a,b,_ in a * b },
            .init(money,"Break-even sales",["Fixed cost","Unit price","Unit cost"],"units") { a,b,c in b > c ? ceil(a / (b - c)) : nil },
            .init(money,"Photography quote",["Hours","Hourly fee","Expenses"],"USD") { $0 * $1 + $2 },
            .init(money,"Split a check",["Total","Tip %","People"],"USD per person") { $0 * (1 + $1 / 100) / $2 },
            .init(money,"Sale price",["Price","Discount %","Sales tax %"],"USD") { $1 <= 100 ? $0 * (1 - $1 / 100) * (1 + $2 / 100) : nil },
            .init(money,"Fuel cost",["Miles","Miles per gallon","Price per gallon"],"USD") { $0 / $1 * $2 },
            .init(plan,"Travel duration",["Miles","Average mph","Break minutes"],"minutes") { $0 / $1 * 60 + $2 },
            .init(plan,"Training pace",["Minutes","Distance in miles"],"minutes per mile") { a,b,_ in a / b },
            .init(plan,"Focus blocks",["Available minutes","Work minutes","Break minutes"],"blocks") { $1 > 0 ? floor(($0 + $2) / ($1 + $2)) : nil },
            .init(plan,"Goal pace",["Target","Completed","Days left"],"per day") { max(0, $0 - $1) / $2 },
            .init(plan,"Photo print width",["Pixels","Pixels per inch"],"inches") { a,b,_ in a / b },
            .init(plan,"Storage required",["Files","Average MB"],"GB") { a,b,_ in a * b / 1000 },
            .init(plan,"Download duration",["Size in MB","Speed in Mbps"],"seconds") { a,b,_ in a * 8 / b }
        ]
        items.append(.init(plan,"Hyperfocal distance",["Focal length mm","Aperture f-number","Circle of confusion mm"],"meters") { f,n,c in
            guard f > 0, n > 0, c > 0 else { return nil }
            return (f*f/(n*c)+f)/1000
        })
        items.append(.init(plan,"Horizontal angle of view",["Sensor width mm","Focal length mm"],"degrees") { width,f,_ in
            guard width > 0, f > 0 else { return nil }
            return 2 * atan(width / (2*f)) * 180 / Double.pi
        })
        items.append(.init(plan,"ND filter shutter time",["Base exposure seconds","Filter stops"],"seconds") { time,stops,_ in
            time > 0 ? time * pow(2.0, stops) : nil
        })
        items.append(.init(plan,"Time-lapse capture duration",["Final video seconds","Frames per second","Interval seconds"],"seconds from first to last frame") { duration,fps,gap in
            guard duration > 0, fps > 0, gap > 0 else { return nil }
            return (ceil(duration * fps) - 1) * gap
        })
        items.append(.init(money,"Currency exchange after fees",["Amount","Destination units per source unit","Fee %"],"destination units") { value,rate,fee in
            rate > 0 && fee <= 100 ? value * rate * (1 - fee/100) : nil
        })
        items.append(.init(plan,"Fuel range with reserve",["Fuel gallons","Miles per gallon","Reserve gallons"],"miles") { gallons,mpg,reserve in
            reserve <= gallons && mpg > 0 ? (gallons-reserve) * mpg : nil
        })
        items.append(.init(money,"Trip lodging split",["Nightly price including tax","Nights","Guests"],"per guest") { price,nights,guests in
            guard nights > 0, guests > 0, nights.rounded() == nights, guests.rounded() == guests else { return nil }
            return price * nights / guests
        })
        let ratios: [(String, String, Double)] = [
            ("miles","kilometers",1.609344), ("feet","meters",0.3048), ("inches","centimeters",2.54),
            ("yards","meters",0.9144), ("pounds","kilograms",0.45359237), ("ounces","grams",28.349523125),
            ("US gallons","liters",3.785411784), ("US fluid ounces","milliliters",29.5735295625),
            ("acres","square meters",4046.8564224), ("mph","km/h",1.609344), ("hours","minutes",60),
            ("days","hours",24), ("kilocalories","kilojoules",4.184), ("megabytes","bytes",1_000_000)
        ]
        for (a,b,factor) in ratios {
            items.append(.init(units, a + " → " + b, [a], b) { value,_,_ in value * factor })
            items.append(.init(units, b + " → " + a, [b], a) { value,_,_ in value / factor })
        }
        return items
    }()
}

private struct CalculationSheet: View {
    let item: QuickCalculation
    @State private var inputs = ["","",""]
    private var result: String {
        var values = [0.0,0.0,0.0]
        for i in item.fields.indices {
            guard let x = Double(inputs[i].replacingOccurrences(of: ",", with: ".")), x.isFinite, x >= 0 else { return "Enter nonnegative numbers without grouping." }
            values[i] = x
        }
        guard let value = item.compute(values[0],values[1],values[2]), value.isFinite else { return "No finite result. Check the inputs." }
        return value.formatted(.number.precision(.fractionLength(0...8))) + " " + item.unit
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Text(item.group).font(.caption.bold()).foregroundStyle(.secondary)
                Text(item.fields.indices.contains(where:{inputs[$0].isEmpty}) ? "— " + item.unit : result)
                    .font(.largeTitle.weight(.medium)).monospacedDigit()
                    .frame(maxWidth:.infinity,alignment:.trailing).textSelection(.enabled)
                    .contentTransition(.numericText()).padding(.vertical,12).fridayLens()
                Divider()
                ForEach(item.fields.indices,id: \.self) { i in
                    VStack(alignment:.leading) {
                        Text(verbatim:item.fields[i]).font(.caption.bold())
                        TextField(item.fields[i],text:$inputs[i]).keyboardType(.decimalPad)
                            .guideField(item.fields[i],empty:inputs[i].isEmpty)
                            .font(.title2.monospacedDigit()).textFieldStyle(.roundedBorder)
                    }
                }
                HStack {
                    Button("Clear inputs") { inputs = ["","",""] }
                    Spacer()
                    ShareLink(item:result).disabled(item.fields.indices.contains { inputs[$0].isEmpty })
                }
                Text("Estimate using constant inputs. No records or accounts are changed.").font(.caption)
            }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
        .modifier(RememberEntry(key:"calculator-" + item.name.utf8.map { String($0,radix:16) }.joined(),active:true,value:Binding(get:{
            SavedEntry(name:"",details:"",inputs:inputs)
        },set:{ saved in if let values = saved.inputs,values.count == 3 { inputs = values } })))
        .pageIdentity("CalculationSheet").navigationTitle(item.name)
    }
}

private struct TextMetrics: View {
    @State private var text = ""
    @AppStorage("tools.reading.speed") private var speed = 200
    @State private var status = ""
    @State private var loaded = false
    private let url = DeviceEnvelope.file("writing-statistics")
    private func save() {
        guard loaded else { return }
        do {
            if text.isEmpty { try DeviceEnvelope.remove(url) }
            else { try DeviceEnvelope.save(text,to:url) }
            status = text.isEmpty ? "" : "Saved on this iPhone"
        } catch { status = "Could not save the text. Share a copy before leaving." }
    }
    var body: some View {
        let words = text.split(whereSeparator: { $0.isWhitespace }).count
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HStack {
                    VStack(alignment:.leading) {
                        Text(words.formatted()).font(.largeTitle.bold()).monospacedDigit()
                        Text("Words")
                    }
                    Spacer()
                    Label("\((words + speed - 1) / speed) min",systemImage:"book")
                }.padding().compassCard().fridayLens()
                TextEditor(text:$text).frame(minHeight:240).scrollContentBackground(.hidden)
                    .accessibilityLabel("Writing sample").padding(12).compassCard()
                LabeledContent("Characters",value:text.count.formatted())
                LabeledContent("UTF-8 bytes",value:text.utf8.count.formatted())
                Stepper("\(speed) words/min",value:$speed,in:100...500,step:25)
                Text(status).font(.caption)
                HStack {
                    Button("Clear text",role:.destructive) { text = ""; save() }
                    Spacer()
                    ShareLink(item:text).disabled(text.isEmpty)
                }
            }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
        .onAppear {
            if !loaded {
                do {
                    text = try DeviceEnvelope.load(String.self,from:url) ?? ""
                    loaded = true
                } catch { status = "Saved text is unavailable. Automatic saving paused." }
            }
        }
        .task(id:text) {
            do { try await Task.sleep(for:.milliseconds(400)) } catch { return }
            save()
        }
        .onDisappear { save() }
        .pageIdentity("TextMetrics").navigationTitle("Writing statistics")
    }
}

private struct TravelTool: View {
    @State private var destination = ""
    @AppStorage("tools.travel.mode") private var mode = "d"
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                Label("Current location",systemImage:"location.circle.fill").foregroundStyle(.secondary)
                Image(systemName:"ellipsis").rotationEffect(.degrees(90)).accessibilityHidden(true)
                HStack {
                    Image(systemName:"mappin.and.ellipse")
                    TextField("Destination",text: $destination).guideField("Destination",empty:destination.isEmpty)
                }.padding().compassCard()
                Picker("Travel mode",selection:$mode) {
                    Text("Drive").tag("d")
                    Text("Walk").tag("w")
                    Text("Transit").tag("r")
                }.pickerStyle(.segmented)
                if !destination.trimmingCharacters(in: .whitespaces).isEmpty, let url = route {
                    Link("Get directions in Apple Maps",destination:url).compassAction()
                    ShareLink(item:url)
                } else { Text("Enter a place or street address.").foregroundStyle(.secondary) }
            }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
        .pageIdentity("TravelTool").navigationTitle("Directions")
    }
    private var route: URL? {
        var parts = URLComponents(string:"https://maps.apple.com/")
        parts?.queryItems = [URLQueryItem(name:"daddr",value:destination),URLQueryItem(name:"dirflg",value:mode)]
        return parts?.url
    }
}

private struct WorldClockTool: View {
    @State private var date = Date()
    @AppStorage("tools.clock.zone") private var zone = TimeZone.current.identifier
    private var target:TimeZone { TimeZone(identifier:zone) ?? .current }
    private func dial(_ place:TimeZone) -> some View {
        var calendar = Calendar.current
        calendar.timeZone = place
        let hour = calendar.component(.hour,from:date)
        let minutes = hour*60 + calendar.component(.minute,from:date)
        return HStack {
            Gauge(value:Double(minutes)/1440) {
                Image(systemName:(6..<18).contains(hour) ? "sun.max" : "moon")
            }.gaugeStyle(.accessoryCircularCapacity).accessibilityHidden(true)
            VStack(alignment:.leading) {
                Text(place.identifier.replacingOccurrences(of:"_",with:" ")).font(.caption)
                Text(date,style:.time).font(.title.bold()).monospacedDigit()
                Text(date,style:.date).font(.subheadline)
            }
            Spacer()
        }.environment(\.timeZone,place).padding().compassCard().fridayLens()
    }
    var body:some View {
        ScrollView {
            VStack(spacing:14) {
                dial(.current)
                let difference = target.secondsFromGMT(for:date) - TimeZone.current.secondsFromGMT(for:date)
                Text("\(difference >= 0 ? "+" : "")\((Double(difference)/3600).formatted()) hours")
                dial(target)
                Picker("Destination",selection:$zone) {
                    ForEach(TimeZone.knownTimeZoneIdentifiers,id: \.self) { Text($0) }
                }.pickerStyle(.menu)
                DatePicker("Local time",selection:$date)
                Button("Now") { date = Date() }.compassAction()
            }.padding()
        }.background { CompassSky() }.pageIdentity("WorldClockTool").navigationTitle("World time")
    }
}
