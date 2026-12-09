import SwiftUI

struct SetupView: View {
    @EnvironmentObject var model: Model
    @State private var text = ""
    @State private var error: String?
    @State private var working = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "fork.knife.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Color("Tomato"))
                    .padding(.top, 40)
                Text("Welcome to Calorie Buddy")
                    .font(.largeTitle.bold())
                Text("Paste the link you were sent. It looks like **terrytass.github.io/calorie-buddy/#k=…** and opens your own private log.")
                    .foregroundStyle(.secondary)

                Button {
                    if let s = UIPasteboard.general.string { text = s; Task { await go() } }
                } label: {
                    Label("Paste my link", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)

                TextField("…or type your key here", text: $text, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
                    .onSubmit { Task { await go() } }

                Button("Open my log") { Task { await go() } }
                    .buttonStyle(.bordered)
                    .disabled(text.isEmpty || working)

                if working { ProgressView() }
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            }
            .padding(24)
        }
    }

    private func go() async {
        guard let key = API.extractKey(text) else {
            error = "That doesn't look like a Calorie Buddy link. Please paste the whole link you were sent."
            return
        }
        working = true
        error = await model.signIn(key)
        working = false
    }
}
