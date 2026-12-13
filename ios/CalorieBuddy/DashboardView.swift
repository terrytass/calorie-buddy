import Charts
import PhotosUI
import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var model: Model
    @StateObject private var dictation = Dictation()
    @StateObject private var askDictation = Dictation()
    @State private var foodText = ""
    @State private var weightText = ""
    @State private var askText = ""
    @State private var askAnswer: String?
    @State private var asking = false
    @State private var editing: Meal?
    @State private var photoItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showLibrary = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                if let d = model.data {
                    VStack(alignment: .leading, spacing: 18) {
                        dayHeader(d)
                        if d.settings.start_weight == nil && d.settings.goal_weight == nil {
                            Label("New here? Scroll down to **Goals** to set your weight and daily calories.", systemImage: "hand.wave")
                                .font(.callout)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color("Tomato").opacity(0.12)))
                        }
                        GaugeCard(data: d)
                        micCard
                        foodSection(d)
                        askCard
                        weightSection(d)
                        historySection(d)
                        GoalsForm(settings: d.settings)
                    }
                    .padding()
                } else if let e = model.loadError {
                    ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(e))
                        .padding(.top, 80)
                } else {
                    ProgressView().padding(.top, 120)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await model.reload() }
            .navigationTitle("Calorie Buddy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        focused = false
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .task { if model.data == nil { await model.reload() } }
            .onChange(of: model.openCamera) { _, open in
                if open { model.openCamera = false; showCamera = UIImagePickerController.isSourceTypeAvailable(.camera); if !showCamera { showLibrary = true } }
            }
            .onAppear { if model.openCamera { model.openCamera = false; showCamera = true } }
            .sheet(item: $editing) { meal in
                MealEditor(meal: meal).environmentObject(model)
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in
                    Task { await model.run("Looking at your photo…") { try await API.photo(image, date: model.viewDate) } }
                }
                .ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        await model.run("Looking at your photo…") { try await API.photo(img, date: model.viewDate) }
                    }
                    photoItem = nil
                }
            }
        }
    }

    // MARK: Day header

    private func dayHeader(_ d: DayData) -> some View {
        HStack {
            Button { Task { await model.go(days: -1) } } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Previous day")
            Spacer()
            VStack(spacing: 2) {
                Text(d.date == d.today ? "Today" : Day.pretty(d.date)).font(.title2.bold())
                Text("Daily goal \(d.settings.daily_calorie_goal.grouped) calories").font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Button { Task { await model.go(days: 1) } } label: { Image(systemName: "chevron.right") }
                .disabled(d.date == d.today)
                .accessibilityLabel("Next day")
        }
        .font(.title3.weight(.semibold))
        .buttonStyle(.bordered)
    }

    // MARK: Microphone

    private var micCard: some View {
        VStack(spacing: 10) {
            MicButton(dictation: dictation) { said in
                Task { await model.run("Working it out…") { try await API.say(said) } }
            }
            Group {
                if dictation.isListening {
                    Text(dictation.transcript.isEmpty ? "Listening… tap the square to stop" : "“\(dictation.transcript)”")
                } else if let busy = model.busy {
                    HStack(spacing: 8) { ProgressView(); Text(busy) }
                } else if let msg = model.lastMessage {
                    Text(msg).foregroundStyle(model.lastWasError ? .red : .primary)
                } else {
                    Text("Tap and say what you ate, your weight, or fix an entry (“that sandwich was only 500”)")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            .multilineTextAlignment(.center)
            if let p = dictation.problem { Text(p).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(card)
    }

    // MARK: Food

    private func foodSection(_ d: DayData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Food").font(.title2.bold())
            VStack(spacing: 0) {
                if d.meals.isEmpty {
                    Text("Nothing logged yet.").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 22)
                }
                ForEach(d.meals) { m in
                    HStack(alignment: .top, spacing: 10) {
                        Button { editing = m } label: { mealRow(m) }
                            .buttonStyle(.plain)
                        VStack(spacing: 6) {
                            Button {
                                Task { await model.run("Adding another…") { try await model.act(["action": "set_qty", "id": m.id, "qty": (m.qty ?? 1) + 1]) } }
                            } label: {
                                Image(systemName: "plus.circle").font(.body).foregroundStyle(Color("Tomato")).frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Add another \(m.description)")
                            Button {
                                Task { await model.run("Removing…") { try await model.act(["action": "delete_meal", "id": m.id]) } }
                            } label: {
                                Image(systemName: "xmark").font(.footnote.weight(.medium)).foregroundStyle(.secondary).frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(m.description)")
                        }
                    }
                    .padding(.vertical, 10).padding(.horizontal, 14)
                    if m.id != d.meals.last?.id { Divider().padding(.horizontal, 16) }
                }
            }
            .background(card)

            HStack(spacing: 10) {
                TextField("e.g. turkey sandwich and a Coke", text: $foodText)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(addFood)
                    .padding(.horizontal, 14)
                    .frame(height: 50)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(.separator), lineWidth: 1))
                Button(action: addFood) {
                    Text("Add").font(.headline).foregroundStyle(.white).frame(width: 76, height: 50)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color("Tomato")))
                }
                .disabled(foodText.trimmingCharacters(in: .whitespaces).isEmpty)
                Menu {
                    Button { showCamera = true } label: { Label("Take photo", systemImage: "camera") }
                        .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                    Button { showLibrary = true } label: { Label("Choose from Photos", systemImage: "photo") }
                } label: {
                    Text("Photo").font(.headline).foregroundStyle(.black).frame(width: 92, height: 50)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.87, green: 0.72, blue: 0.29)))
                }
            }
        }
        .photosPicker(isPresented: $showLibrary, selection: $photoItem, matching: .images)
    }

    /// One food: bold name (×count), the breakdown beneath in small plain text, then meal and time.
    private func mealRow(_ m: Meal) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(m.description).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    if let q = m.qty, q > 1 {
                        Text("×\(q)").font(.caption.weight(.bold)).foregroundStyle(Color("Tomato"))
                    }
                }
                .multilineTextAlignment(.leading)
                ForEach(Array((m.items ?? []).enumerated()), id: \.offset) { _, i in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text([i.name, i.portion].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        if let c = i.calories { Text(c.grouped).monospacedDigit() }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                if let p = m.protein_g, let c = m.carbs_g, let f = m.fat_g {
                    Text("Protein \(Int(p.rounded()))g · Carbs \(Int(c.rounded()))g · Fat \(Int(f.rounded()))g")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Text(([m.meal_type.capitalized, m.t, m.source == "photo" ? "photo" : nil].compactMap { $0 }).joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 6)
            Text(m.calories.grouped).font(.headline).monospacedDigit().foregroundStyle(.primary)
        }
        .contentShape(Rectangle())
    }

    // MARK: Ask about food (answers only; nothing is logged)

    private var askCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ask about food").font(.headline)
            HStack(spacing: 8) {
                TextField("e.g. calories in a boiled egg?", text: $askText)
                    .focused($focused)
                    .submitLabel(.search)
                    .onSubmit(ask)
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(.separator), lineWidth: 1))
                Button {
                    askDictation.toggle { said in askText = said; ask() }
                } label: {
                    Image(systemName: askDictation.isListening ? "stop.fill" : "mic.fill")
                        .font(.body.weight(.semibold)).foregroundStyle(.white).frame(width: 42, height: 42)
                        .background(Circle().fill(askDictation.isListening ? Color.red : Color("Tomato")))
                }
                .accessibilityLabel(askDictation.isListening ? "Stop" : "Say your question")
                Button(action: ask) {
                    Text("Ask").font(.subheadline.weight(.semibold)).frame(width: 52, height: 42)
                }
                .buttonStyle(.bordered)
                .disabled(askText.trimmingCharacters(in: .whitespaces).isEmpty || asking)
            }
            if askDictation.isListening {
                Text(askDictation.transcript.isEmpty ? "Listening… tap the square to stop" : "“\(askDictation.transcript)”").font(.footnote)
            }
            if let p = askDictation.problem { Text(p).font(.footnote).foregroundStyle(.red) }
            if asking { HStack(spacing: 6) { ProgressView(); Text("Thinking…") }.font(.footnote) }
            if let askAnswer { Text(askAnswer).font(.footnote) }
            Text("Answers only. Nothing is added to your log.").font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(card)
    }

    private func ask() {
        let q = askText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !asking else { return }
        focused = false
        asking = true
        Task {
            defer { asking = false }
            do { askAnswer = try await API.ask(q) } catch { askAnswer = error.localizedDescription }
        }
    }

    private func addFood() {
        let t = foodText.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        foodText = ""
        focused = false
        Task { await model.run("Working out the calories…") { try await model.act(["action": "add_food", "text": t]) } }
    }

    // MARK: Weight

    private func weightSection(_ d: DayData) -> some View {
        let u = d.settings.u
        return VStack(alignment: .leading, spacing: 10) {
            Text("Weight").font(.title2.bold())
            if d.weights.isEmpty {
                Text("Log your weight to see the trend.").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 80).background(card)
            } else {
                let ws = d.weights.map { (Day.date($0.d), $0.w) }
                let lo = (ws.map(\.1) + [d.settings.goal_weight].compactMap { $0 }).min()! - 2
                let hi = (ws.map(\.1) + [d.settings.goal_weight].compactMap { $0 }).max()! + 2
                Chart {
                    ForEach(ws, id: \.0) { p in
                        LineMark(x: .value("Day", p.0), y: .value(u, p.1)).foregroundStyle(Color("Tomato"))
                        PointMark(x: .value("Day", p.0), y: .value(u, p.1)).foregroundStyle(Color("Tomato"))
                    }
                    if let g = d.settings.goal_weight {
                        RuleMark(y: .value("Goal", g))
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            .foregroundStyle(.green)
                            .annotation(position: .top, alignment: .trailing) { Text("goal \(g.formatted())").font(.caption2).foregroundStyle(.green) }
                    }
                }
                .chartYScale(domain: lo...hi)
                .frame(height: 180)
                .padding()
                .background(card)
            }
            HStack {
                TextField("Weight for this day (\(u))", text: $weightText)
                    .keyboardType(.decimalPad)
                    .focused($focused)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground)))
                Button("Save") {
                    let w = weightText.replacingOccurrences(of: ",", with: ".")
                    weightText = ""
                    focused = false
                    Task { await model.run("Saving…") { try await model.act(["action": "log_weight", "weight": w]) } }
                }
                .buttonStyle(.borderedProminent)
                .disabled(weightText.isEmpty)
            }
            if !d.weights.isEmpty {
                DisclosureGroup("All weigh-ins") {
                    ForEach(d.weights.reversed()) { w in
                        HStack {
                            Text(Day.pretty(w.d))
                            Spacer()
                            Text("\(w.w.formatted()) \(u)").bold()
                            Button(role: .destructive) {
                                Task { await model.run("Removing…") { try await model.act(["action": "delete_weight", "id": w.id]) } }
                            } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remove")
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    // MARK: Last 14 days

    private func historySection(_ d: DayData) -> some View {
        let goal = d.settings.daily_calorie_goal
        let start = Day.add(d.today, -13)
        let byDay = Dictionary(uniqueKeysWithValues: d.days.map { ($0.d, $0.c) })
        let days = (0..<14).map { Day.add(start, $0) }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Last 14 days").font(.title2.bold())
            Chart {
                ForEach(days, id: \.self) { day in
                    let c = byDay[day] ?? 0
                    BarMark(x: .value("Day", Day.short(day)), y: .value("Calories", c))
                        .foregroundStyle(c > goal ? Color.red : Color.yellow)
                }
                RuleMark(y: .value("Goal", goal)).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4])).foregroundStyle(.secondary)
            }
            // Label every other day so the dates don't run into each other.
            .chartXAxis {
                AxisMarks(values: days.enumerated().filter { $0.offset % 2 == 1 }.map { Day.short($0.element) }) { _ in
                    AxisValueLabel().font(.system(size: 9))
                }
            }
            .frame(height: 170)
            .padding()
            .background(card)
            Text("Yellow is under your goal, red is over. The dashed line is your daily goal.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var card: some View { RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)) }
}

// MARK: - Calories-left gauge and stats

struct GaugeCard: View {
    let data: DayData

    var body: some View {
        let s = data.settings
        let goal = s.daily_calorie_goal
        let eaten = data.meals.reduce(0) { $0 + $1.calories }
        let left = goal - eaten
        let last = data.weights.last
        VStack(spacing: 14) {
            ZStack {
                Group {
                    Circle().trim(from: 0, to: 0.75).stroke(Color(.systemGray5), style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    Circle().trim(from: 0, to: 0.75 * min(1, Double(eaten) / Double(max(goal, 1))))
                        .stroke(left >= 0 ? Color("Tomato") : Color.primary, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                        .animation(.easeOut(duration: 0.6), value: eaten)
                }
                .rotationEffect(.degrees(135)) // gap at the bottom, like a speedometer
                VStack(spacing: 0) {
                    Text(abs(left).grouped).font(.system(size: 48, weight: .heavy, design: .rounded))
                    Text(left >= 0 ? "calories left" : "calories over").foregroundStyle(.secondary).font(.subheadline.weight(.semibold))
                }
            }
            .frame(width: 210, height: 210)
            .padding(.top, 4)

            HStack {
                stat("Eaten", "\(eaten.grouped) cal")
                stat("Weight", last.map { "\($0.w.formatted()) \(s.u)" } ?? "—")
                if let g = s.goal_weight, let last {
                    stat("To goal", last.w - g > 0 ? "\((last.w - g).formatted(.number.precision(.fractionLength(1)))) \(s.u)" : "Reached!")
                } else {
                    stat("Goal", s.goal_weight.map { "\($0.formatted()) \(s.u)" } ?? "Not set")
                }
            }
            if let st = s.start_weight, let g = s.goal_weight, let last, st > g {
                let lost = st - last.w, total = st - g, pct = max(0, min(1, lost / total))
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(lost >= 0 ? "Down" : "Up") \(abs(lost).formatted(.number.precision(.fractionLength(1)))) of \(total.formatted(.number.precision(.fractionLength(1)))) \(s.u) to lose (\(Int(pct * 100))%)")
                        .font(.subheadline.weight(.semibold))
                    ProgressView(value: pct).tint(.green)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline)
        }
        .frame(maxWidth: .infinity)
    }
}
