import SwiftUI

@main
struct CalorieBuddyApp: App {
    @StateObject private var model = Model()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(Color("Tomato"))
                .onOpenURL { url in
                    // caloriebuddy://k=KEY or an invite link opened in the app
                    if let k = API.extractKey(url.absoluteString) { Task { await model.signIn(k) } }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: Model
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if model.hasKey { DashboardView() }
            else if model.linkEntry { SetupView() }
            else { StartingView() }
        }
        .onChange(of: phase) { _, p in
            if p == .active, model.hasKey {
                if UserDefaults.standard.bool(forKey: "cb_open_camera") {
                    UserDefaults.standard.set(false, forKey: "cb_open_camera")
                    model.openCamera = true
                }
                Task { await model.reload() }
            }
        }
    }
}

/// App state: the signed-in person's key, the day being viewed, and that day's data.
@MainActor
final class Model: ObservableObject {
    @Published var hasKey = API.key != nil
    @Published var linkEntry = false      // they chose to open an existing log with a link
    @Published var openCamera = false     // Siri asked to take a meal photo
    @Published var data: DayData?
    @Published var viewDate: String?
    @Published var loading = false
    @Published var loadError: String?
    @Published var busy: String?          // "Working out the calories…" etc.
    @Published var lastMessage: String?   // result of the last log
    @Published var lastWasError = false

    func signIn(_ key: String) async -> String? {
        do {
            let d = try await API.load(date: nil, key: key)
            API.key = key
            data = d
            viewDate = d.date
            hasKey = true
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func startNew(name: String) async -> String? {
        do {
            let k = try await API.signup(name: name)
            return await signIn(k)
        } catch {
            return error.localizedDescription
        }
    }

    func signOut() {
        API.key = nil
        data = nil
        viewDate = nil
        hasKey = false
        linkEntry = true
    }

    /// "Delete my data": erases this person's log on the server, then starts them fresh.
    func deleteEverything() async {
        do {
            _ = try await API.act(["action": "delete_account"])
            API.key = nil
            data = nil
            viewDate = nil
            linkEntry = false
            hasKey = false
        } catch {
            lastMessage = error.localizedDescription
        }
    }

    func reload() async {
        guard hasKey else { return }
        loading = true
        defer { loading = false }
        do {
            let d = try await API.load(date: viewDate)
            data = d
            viewDate = d.date
            loadError = nil
        } catch API.Failure.badKey {
            signOut()
        } catch {
            loadError = "Couldn't load. Check your connection and pull down to try again."
        }
    }

    func go(days n: Int) async {
        guard let d = data else { return }
        let next = Day.add(d.date, n)
        if next > d.today { return }
        viewDate = next
        await reload()
    }

    /// Runs a server call that returns a sentence, shows it, then refreshes.
    func run(_ working: String, _ work: @escaping () async throws -> String) async {
        busy = working
        defer { busy = nil }
        do {
            lastMessage = try await work()
            lastWasError = false
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            lastMessage = error.localizedDescription
            lastWasError = true
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        await reload()
    }

    func act(_ body: [String: Any]) async throws -> String {
        var b = body
        if let viewDate { b["date"] = viewDate }
        return try await API.act(b)
    }
}

/// First launch: quietly makes the person their own log. Their key is kept in the iCloud Keychain,
/// so a returning person (new phone or reinstall) goes straight to their existing log instead.
struct StartingView: View {
    @EnvironmentObject var model: Model
    @State private var error: String?

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "fork.knife.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(Color("Tomato"))
            Text("Calorie Buddy").font(.largeTitle.bold())
            if let error {
                Text(error).foregroundStyle(.red).multilineTextAlignment(.center)
                Button("Try again") { Task { await go() } }.buttonStyle(.borderedProminent)
            } else {
                ProgressView("Setting up your log…")
            }
            Spacer()
            Button("I already have a Calorie Buddy link") { model.linkEntry = true }
                .font(.footnote)
                .padding(.bottom, 24)
        }
        .padding()
        .task { await go() }
    }

    private func go() async {
        error = nil
        error = await model.startNew(name: "")
    }
}
