import SwiftUI
import UIKit

// MARK: - Edit or correct one food entry

struct MealEditor: View {
    @EnvironmentObject var model: Model
    @Environment(\.dismiss) private var dismiss
    @StateObject private var dictation = Dictation()
    let meal: Meal

    @State private var desc = ""
    @State private var calories = ""
    @State private var type = "lunch"
    @State private var feedback = ""
    @State private var fixing = false
    @State private var fixResult: String?
    @State private var qty = 1
    @State private var qtyReady = false

    private let types = ["breakfast", "lunch", "dinner", "snack", "drink"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $qty, in: 1...50) {
                        Text(qty == 1 ? "Just one" : "\(qty) of these").font(.body.weight(.semibold))
                    }
                    .onChange(of: qty) { old, new in
                        guard qtyReady, old != new else { return }
                        // Applies straight away; calories scale with the count.
                        calories = String(Int((Double(calories) ?? Double(meal.calories)) * Double(new) / Double(old)))
                        Task { await model.run("Updating…") { try await model.act(["action": "set_qty", "id": meal.id, "qty": new]) } }
                    }
                    if let items = meal.items, !items.isEmpty {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, i in
                            HStack {
                                Text([i.name, i.portion].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                Spacer()
                                if let c = i.calories { Text(c.grouped).monospacedDigit() }
                            }
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        }
                    }
                    if let p = meal.protein_g, let c = meal.carbs_g, let f = meal.fat_g {
                        Text("Protein \(Int(p))g · Carbs \(Int(c))g · Fat \(Int(f))g").font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("How many, and how it was worked out")
                } footer: {
                    if (meal.qty ?? 1) > 1 || qty > 1 { Text("The breakdown is for one.") }
                }

                Section("Disagree with \(meal.calories.grouped) calories?") {
                    TextField("e.g. the bread was 70 a slice and the 2 sausages 90 each", text: $feedback, axis: .vertical)
                        .lineLimit(2...5)
                    HStack {
                        Button {
                            dictation.toggle { said in feedback = said; Task { await fix() } }
                        } label: {
                            Label(dictation.isListening ? "Stop" : "Say it", systemImage: dictation.isListening ? "stop.fill" : "mic.fill")
                        }
                        .buttonStyle(.bordered)
                        .tint(dictation.isListening ? .red : .accentColor)
                        Spacer()
                        Button("Fix with Claude") { Task { await fix() } }
                            .buttonStyle(.borderedProminent)
                            .disabled(feedback.trimmingCharacters(in: .whitespaces).isEmpty || fixing)
                    }
                    if dictation.isListening, !dictation.transcript.isEmpty { Text("“\(dictation.transcript)”").foregroundStyle(.secondary) }
                    if fixing { HStack { ProgressView(); Text("Re-working the calories…") } }
                    if let fixResult { Text(fixResult) }
                    if let p = dictation.problem { Text(p).foregroundStyle(.red).font(.footnote) }
                }

                Section("Or change it yourself") {
                    TextField("What you had", text: $desc)
                    TextField("Calories", text: $calories).keyboardType(.numberPad)
                    Picker("Meal", selection: $type) {
                        ForEach(types, id: \.self) { Text($0.capitalized).tag($0) }
                    }
                }

                Section {
                    Button("Delete this entry", role: .destructive) {
                        Task {
                            await model.run("Removing…") { try await model.act(["action": "delete_meal", "id": meal.id]) }
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(meal.description)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            await model.run("Saving…") {
                                try await model.act(["action": "update_meal", "id": meal.id, "description": desc, "calories": calories, "meal_type": type])
                            }
                            dismiss()
                        }
                    }
                }
            }
            .onAppear {
                desc = meal.description
                calories = String(meal.calories)
                type = meal.meal_type
                qty = meal.qty ?? 1
                DispatchQueue.main.async { qtyReady = true }
            }
        }
    }

    private func fix() async {
        let t = feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        fixing = true
        defer { fixing = false }
        do {
            fixResult = try await model.act(["action": "correct_meal", "id": meal.id, "text": t])
            model.lastMessage = fixResult
            model.lastWasError = false
            await model.reload()
            try? await Task.sleep(for: .seconds(1.5))
            dismiss()
        } catch {
            fixResult = error.localizedDescription
        }
    }
}

// MARK: - Goals

struct GoalsForm: View {
    @EnvironmentObject var model: Model
    let settings: UserSettings
    @State private var unit = "lb"
    @State private var start = ""
    @State private var goal = ""
    @State private var daily = ""
    @State private var loaded = false
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Goals").font(.title2.bold())
            VStack(spacing: 12) {
                Picker("Weight unit", selection: $unit) {
                    Text("Kilograms (kg)").tag("kg")
                    Text("Pounds (lb)").tag("lb")
                }
                .pickerStyle(.segmented)
                .onChange(of: unit) { old, new in
                    guard loaded, old != new else { return }
                    // Convert what's typed so switching units doesn't change your real goals.
                    let f = new == "kg" ? 0.45359237 : 1 / 0.45359237
                    for b in [$start, $goal] {
                        if let v = Double(b.wrappedValue.replacingOccurrences(of: ",", with: ".")) {
                            b.wrappedValue = String((v * f * 10).rounded() / 10)
                        }
                    }
                }
                row("Starting weight (\(unit))", $start, .decimalPad)
                row("Goal weight (\(unit))", $goal, .decimalPad)
                row("Daily calories", $daily, .numberPad)
                Button {
                    Task {
                        await model.run("Saving…") {
                            try await model.act([
                                "action": "settings", "unit": unit,
                                "start_weight": start.replacingOccurrences(of: ",", with: "."),
                                "goal_weight": goal.replacingOccurrences(of: ",", with: "."),
                                "daily_calorie_goal": daily,
                            ])
                        }
                    }
                } label: { Text("Save goals").frame(maxWidth: .infinity, minHeight: 36) }
                    .buttonStyle(.borderedProminent)
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))

            HStack {
                Link("Privacy policy", destination: URL(string: "https://terrytass.github.io/calorie-buddy/privacy.html")!)
                Spacer()
                Button("Delete my data", role: .destructive) { confirmDelete = true }
            }
            .font(.footnote)
            .padding(.top, 8)
        }
        .confirmationDialog("Delete all your food, weights and goals? This can't be undone.",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) {
                Task { await model.deleteEverything() }
            }
            Button("Cancel", role: .cancel) {}
        }
        .onAppear(perform: fill)
        .onChange(of: settings.daily_calorie_goal) { _, _ in fill() }
        .onChange(of: settings.unit) { _, _ in fill() }
    }

    private func fill() {
        loaded = false
        unit = settings.u
        start = settings.start_weight.map { $0.formatted(.number.grouping(.never)) } ?? ""
        goal = settings.goal_weight.map { $0.formatted(.number.grouping(.never)) } ?? ""
        daily = String(settings.daily_calorie_goal)
        DispatchQueue.main.async { loaded = true }
    }

    private func row(_ label: String, _ value: Binding<String>, _ kb: UIKeyboardType) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("Not set", text: value)
                .keyboardType(kb)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
        }
    }
}

// MARK: - Camera

struct CameraPicker: UIViewControllerRepresentable {
    var onPick: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onPick(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
