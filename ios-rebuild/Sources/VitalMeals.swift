import SwiftData
import SwiftUI

struct VitalMeals: View {
    private struct Meal {
        let name, ingredients:String
        let cost, prep, protein, carbs, fat, energy:Int
        let vegan:Bool
    }
    private let ideas = [
        Meal(name:"Banana oats",ingredients:"Oats ½ cup, Banana 1, Soy milk 1 cup",cost:175,prep:5,protein:13,carbs:60,fat:7,energy:355,vegan:true),
        Meal(name:"Rice and black beans",ingredients:"Cooked rice 1 cup, Black beans ½ cup, Salsa 2 tbsp",cost:220,prep:10,protein:12,carbs:67,fat:2,energy:335,vegan:true),
        Meal(name:"Yogurt and berries",ingredients:"Greek yogurt 1 cup, Berries ½ cup",cost:275,prep:3,protein:20,carbs:20,fat:4,energy:196,vegan:false),
        Meal(name:"Chicken wrap",ingredients:"Cooked chicken 100 g, Tortilla 1, Lettuce 1 cup",cost:450,prep:8,protein:35,carbs:28,fat:8,energy:324,vegan:false),
        Meal(name:"Lentil salad",ingredients:"Cooked lentils 1 cup, Tomatoes 1 cup, Olive oil 1 tbsp",cost:270,prep:8,protein:19,carbs:47,fat:15,energy:380,vegan:true)
    ]
    @Environment(\.modelContext) private var db
    @Query(sort:\DailyRecord.created) private var rows:[DailyRecord]
    @AppStorage("daily.protein") private var proteinTarget = 0
    @AppStorage("daily.energy") private var energyTarget = 0
    @AppStorage("vital.carbs") private var carbTarget = 0
    @AppStorage("vital.fat") private var fatTarget = 0
    @AppStorage("vital.groceryBudget") private var budget = 0
    @AppStorage("vital.plant") private var vegan = false
    @AppStorage("vital.pantryOnly") private var pantryOnly = false
    @AppStorage("vital.excludedIngredients") private var exclusions = ""
    @State private var ingredient = ""
    @State private var quantity = 1
    @AppStorage("vital.maxPrep") private var maxPrep = 10
    @AppStorage("saved.VitalMeals.cap") private var cap = ""
    @State private var name = ""
    @State private var ingredients = ""
    @State private var cost = ""
    @State private var nutrients = [0,0,0,0]
    @State private var portions = 1
    @State private var day = Date()
    @State private var status = ""
    private let labels = ["Calories","Protein (g)","Carbohydrates (g)","Fat (g)"]
    private var plans:[DailyRecord] { rows.filter { $0.category == "Planned meal" } }
    private var pantry:[DailyRecord] { rows.filter { $0.category == "Pantry portion" && $0.amount > 0 } }
    private var stock:[String:Int] {
        Dictionary(grouping:pantry) { VitalAnalysis.merchant($0.note) }.mapValues { $0.reduce(0) { $0 + $1.amount } }
    }
    private func ingredientsFor(_ idea:Meal) -> [String] {
        idea.ingredients.components(separatedBy:", ").map(Vital.clean)
    }
    private var suggestions:[Meal] {
        let needed = max(0,proteinTarget - Vital.total(rows,"Protein (g)",from:Vital.start(1)))
        let calories = energyTarget - Vital.total(rows,"Calories",from:Vital.start(1))
        let omitted = exclusions.split(separator:",").map { Vital.clean(String($0)).lowercased() }.filter { !$0.isEmpty }
        let inventory = stock
        let free = budget - plans.reduce(0) { $0 + $1.amount }
        var ranked = [(Meal,Int)]()
        for idea in ideas {
            guard (!vegan || idea.vegan), idea.prep <= maxPrep,
                  cap.isEmpty || idea.cost <= (Vital.amount(cap) ?? 0),
                  budget == 0 || idea.cost * portions <= free,
                  !omitted.contains(where:{ idea.ingredients.lowercased().contains($0) }) else { continue }
            let items = ingredientsFor(idea)
            let matches = items.filter { inventory[VitalAnalysis.merchant($0),default:0] >= portions }.count
            guard !pantryOnly || matches == items.count else { continue }
            let energyBonus = energyTarget > 0 && idea.energy <= calories ? 10 : 0
            ranked.append((idea,matches*20 + min(needed,idea.protein) + energyBonus))
        }
        return ranked.sorted { $0.1 == $1.1 ? $0.0.cost < $1.0.cost : $0.1 > $1.1 }.map { $0.0 }
    }
    private var pantryEditor:some View {
        Section("Available ingredients") {
            let items = Set(ideas.flatMap { ingredientsFor($0) }).sorted()
            Menu("Choose a recipe portion") {
                ForEach(items,id:\.self) { item in Button(item) { ingredient = item } }
            }
            TextField("Ingredient and amount per portion",text:$ingredient).guideField("Ingredient and amount per portion",empty:ingredient.isEmpty)
            Stepper("\(quantity) portions in stock",value:$quantity,in:1...100)
            Button("Add to pantry") {
                let name = Vital.clean(ingredient)
                guard !name.isEmpty else { return }
                if let row = pantry.first(where:{ VitalAnalysis.merchant($0.note) == VitalAnalysis.merchant(name) }) {
                    row.amount = min(10000,row.amount+quantity)
                    _ = Vital.save(db,status:&status)
                } else { _ = Vital.save(db,[DailyRecord("Pantry portion",name,quantity)],status:&status) }
                ingredient = ""
            }.disabled(Vital.clean(ingredient).isEmpty)
            ForEach(pantry) { row in
                Stepper(row.note + " × \(row.amount)",onIncrement:{
                    row.amount = min(10000,row.amount+1)
                    _ = Vital.save(db,status:&status)
                },onDecrement:{
                    row.amount -= 1
                    _ = Vital.save(db,status:&status)
                })
            }
            Text("Match the exact ingredient and amount shown in recipes. Planning reserves complete pantry portions immediately and checks them off the grocery list. Cost estimates include pantry items.").font(.caption)
        }
    }

    private func reserve(_ items:[String]) -> [String] {
        let marked = VitalAnalysis.pantry(items,stock:stock,servings:portions)
        for (name,item) in zip(items,marked) where item != name {
            var needed = portions
            for row in pantry where VitalAnalysis.merchant(row.note) == VitalAnalysis.merchant(name) {
                let used = min(needed,row.amount)
                row.amount -= used
                needed -= used
                if needed == 0 { break }
            }
        }
        return marked
    }
    var body:some View {
        CompassForm {
            if !status.isEmpty { Text(status) }
            Section("Daily nutrition") {
                let targets = [energyTarget,proteinTarget,carbTarget,fatTarget]
                ForEach(labels.indices,id:\.self) { i in
                    let value = Vital.total(rows,labels[i],from:Vital.start(1))
                    LabeledContent(labels[i],value:"\(value)" + (targets[i] > 0 ? " / \(targets[i])" : ""))
                }
                Stepper("Carb target · \(carbTarget) g",value:$carbTarget,in:0...1000,step:5)
                Stepper("Fat target · \(fatTarget) g",value:$fatTarget,in:0...500,step:5)
                NavigationLink("Energy and protein targets") { HealthCoach() }
            }
            pantryEditor
            recommendations
            editor
            shopping
        }.pageIdentity("VitalMeals").navigationTitle("Meal planner").scrollDismissesKeyboard(.interactively)
    }
    private var recommendations:some View {
        Section("Ideas for your time and budget") {
            Toggle("Plant based only",isOn:$vegan)
            Toggle("Use only available ingredients",isOn:$pantryOnly)
            TextField("Exclude ingredient words, comma separated",text:$exclusions).guideField("Exclude ingredient words, comma separated",empty:exclusions.isEmpty)
            Stepper("Plan for \(portions) servings",value:$portions,in:1...20)
            Stepper("Up to \(maxPrep) minutes",value:$maxPrep,in:3...60)
            VitalMoneyField("Maximum per serving",$cap)
            Text("Uses available ingredients, remaining protein and energy targets, and your remaining grocery budget. Ingredient word filters do not guarantee allergy safety. Estimates assume cooked ingredients. Check allergies, labels and local prices before using.").font(.caption)
            let matches = suggestions
            if matches.isEmpty { Text("No ideas match these limits. Add your own meal below.") }
            ForEach(matches,id:\.name) { idea in
                Button(idea.name + " · " + Vital.usd(idea.cost) + " · \(idea.prep) min" + "\n" + idea.ingredients) {
                    name = idea.name; ingredients = idea.ingredients
                    cost = NSDecimalNumber(decimal:Decimal(idea.cost)/100).stringValue
                    nutrients = [idea.energy,idea.protein,idea.carbs,idea.fat]
                    status = "Review the serving details below."
                }
            }
        }
    }
    private var editor:some View {
        Section("One serving") {
            TextField("Meal name",text:$name).guideField("Meal name",empty:name.isEmpty)
            TextField("Ingredients with amounts, comma separated",text:$ingredients,axis:.vertical)
            VitalMoneyField("Estimated serving cost",$cost)
            ForEach(labels.indices,id:\.self) { i in
                HStack {
                    Text(labels[i])
                    TextField(labels[i],value:$nutrients[i],format:.number.grouping(.never)).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                }
            }
            Button("Log one serving now") {
                guard valid else { status = "Check meal name and values (0–10000)."; return }
                let entries = labels.indices.map { DailyRecord(labels[$0],name,nutrients[$0]) }
                _ = Vital.save(db,entries,status:&status)
            }
            DatePicker("Plan for",selection:$day,displayedComponents:.date)
            Stepper("\(portions) servings",value:$portions,in:1...20)
            Button("Reserve portions and plan groceries") {
                let items = ingredients.split(separator:",").map { Vital.clean(String($0)) }.filter { !$0.isEmpty }
                guard valid, !items.isEmpty, let cents = Vital.amount(cost), cents <= 100_000 else { status = "Check name, ingredients, nutrients and cost up to $1,000 per serving."; return }
                let row = Vital.tagged("Planned meal",name,cents*portions,[String(portions)] + nutrients.map { String($0) } + reserve(items))
                row.created = day
                if Vital.save(db,[row],status:&status) { name = ""; ingredients = ""; cost = ""; nutrients = [0,0,0,0] }
            }
        }
    }
    private var valid:Bool { !Vital.clean(name).isEmpty && nutrients.allSatisfy { (0...10000).contains($0) } }
    private var shopping:some View {
        let total = plans.reduce(0) { $0 + $1.amount }
        let groups = Dictionary(grouping:plans) { DailyHabit.key($0.created) }
        return Section("Active plan and shopping list") {
            Stepper("Food budget · " + Vital.usd(budget),value:$budget,in:0...500000,step:500)
            LabeledContent("Estimated food cost",value:Vital.usd(total))
            if budget > 0 { LabeledContent(total > budget ? "Over budget" : "Remaining",value:Vital.usd(abs(budget-total))) }
            ForEach(groups.keys.sorted(),id:\.self) { key in
                let meals = groups[key] ?? []
                Text(key).font(.headline).fridayLens()
                ForEach(meals) { row in
                    if let tags = row.documentTags, tags.count > 5 {
                        DisclosureGroup(row.note + " × " + tags[0] + " · " + Vital.usd(row.amount)) {
                            ForEach(labels.indices,id:\.self) { i in LabeledContent(labels[i] + " per serving",value:tags[i+1]) }
                            ForEach(Array(tags.dropFirst(5).indices),id:\.self) { index in
                                let item = tags[index]
                                let checked = item.hasPrefix("✓ ")
                                Button {
                                    var copy = tags
                                    copy[index] = checked ? String(item.dropFirst(2)) : "✓ " + item
                                    row.documentTags = copy
                                    _ = Vital.save(db,status:&status)
                                } label: { Label(item + " × " + tags[0],systemImage:checked ? "checkmark.circle.fill" : "circle") }
                                .buttonStyle(.borderless)
                            }
                            Button("Log one serving now") {
                                let amounts = tags[1...4].compactMap { Int($0) }
                                guard amounts.count == 4, amounts.allSatisfy({ (0...10000).contains($0) }) else { return }
                                _ = Vital.save(db,labels.indices.map { DailyRecord(labels[$0],row.note,amounts[$0]) },status:&status)
                            }
                            Button("Archive meal and groceries") { row.category = "Archived meal"; _ = Vital.save(db,status:&status) }
                        }
                    }
                }
            }
        }
    }
}
