import SwiftUI

/// First screen for someone new. One tap makes their own private log.
/// People who already have a log (from the web app) can open it with their link instead.
struct SetupView: View {
    @EnvironmentObject var model: Model
    @State private var name = ""
    @State private var link = ""
    @State private var error: String?
    @State private var working = false
    @State private var showLink = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "fork.knife.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Color("Tomato"))
                    .padding(.top, 40)
                Text("Welcome to Calorie Buddy")
                    .font(.largeTitle.bold())
                Text("Say or snap what you eat, and Claude works out the calories. Your log is private to you.")
                    .foregroundStyle(.secondary)

                TextField("Your first name (optional)", text: $name)
                    .textContentType(.givenName)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))

                Button {
                    Task { await start() }
                } label: {
                    Text("Start my log").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(working)

                if working { ProgressView().frame(maxWidth: .infinity) }
                if let error { Text(error).foregroundStyle(.red) }

                DisclosureGroup("I already have a Calorie Buddy link", isExpanded: $showLink) {
                    VStack(alignment: .leading, spacing: 12) {
                        Button {
                            if let s = UIPasteboard.general.string { link = s; Task { await open() } }
                        } label: {
                            Label("Paste my link", systemImage: "doc.on.clipboard").frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        TextField("…or type your key", text: $link)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onSubmit { Task { await open() } }
                    }
                    .padding(.top, 8)
                }
                .padding(.top, 12)
                .font(.callout)
            }
            .padding(24)
        }
    }

    private func start() async {
        working = true
        error = await model.startNew(name: name.trimmingCharacters(in: .whitespaces))
        working = false
    }

    private func open() async {
        guard let key = API.extractKey(link) else {
            error = "That doesn't look like a Calorie Buddy link. Please paste the whole link."
            return
        }
        working = true
        error = await model.signIn(key)
        working = false
    }
}
