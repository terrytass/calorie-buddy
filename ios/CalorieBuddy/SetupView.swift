import SwiftUI

/// Opens an existing log with its private link (for people who used the web app first,
/// or who switched logs). New people never see this: the app makes their log automatically.
struct SetupView: View {
    @EnvironmentObject var model: Model
    @State private var link = ""
    @State private var error: String?
    @State private var working = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "link.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Color("Tomato"))
                    .padding(.top, 40)
                Text("Open my log").font(.largeTitle.bold())
                Text("Paste your private Calorie Buddy link. It looks like **terrytass.github.io/calorie-buddy/#k=…**")
                    .foregroundStyle(.secondary)

                Button {
                    if let s = UIPasteboard.general.string { link = s; Task { await open() } }
                } label: {
                    Label("Paste my link", systemImage: "doc.on.clipboard").frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)

                TextField("…or type your key", text: $link)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
                    .onSubmit { Task { await open() } }

                if working { ProgressView() }
                if let error { Text(error).foregroundStyle(.red) }

                Button("Start a new log instead") { model.linkEntry = false }
                    .font(.footnote)
                    .padding(.top, 12)
            }
            .padding(24)
        }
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
