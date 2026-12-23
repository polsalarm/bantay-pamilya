import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var server = Shared.server
    @State private var familyKey = Shared.familyKey
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "heart.text.square").font(.largeTitle).foregroundStyle(Color.blueGrey)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Bantay Pamilya").font(.title2.bold())
                        Text(model.fam?.family.name ?? "Pamilya").font(.headline).foregroundStyle(Color.mutedInk)
                    }
                }
                .padding(.vertical, 8)
                .foregroundStyle(Color.ink)
            }
            .listRowBackground(Frost())

            Section {
                Picker("Viewing as", selection: Binding(get: { model.viewer }, set: { model.switchViewer($0) })) {
                    ForEach(model.fam?.roster ?? []) { r in Text("\(r.avatar) \(r.name)").tag(r.id) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: { Label("Viewing as · Demo", systemImage: "person.2.fill") } footer: {
                Text("No sign-in in this prototype. The server only sends what this person is allowed to see.")
            }

            Section {
                if let fam = model.fam {
                    LabeledContent("Family", value: fam.family.name)
                    LabeledContent("Code", value: fam.family.code)
                }
                TextField("Server", text: $server)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onSubmit { Shared.server = server; model.refresh() }
                LabeledContent("Demo code") {
                    TextField("main", text: $familyKey)
                        .multilineTextAlignment(.trailing).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onSubmit {
                            familyKey = familyKey.trimmingCharacters(in: .whitespaces).lowercased()
                            if familyKey.isEmpty { familyKey = "main" }
                            Shared.familyKey = familyKey
                            model.switchViewer("ana")
                        }
                }
            } header: { Text("Family & server") } footer: {
                Text("The web app at this address is the backend. Demo code: copy the one in the web demo panel to follow the same family on both. “main” is the shared live demo.")
            }

            Section("Widgets & Live Activity") {
                Text("Long-press the Home Screen → Edit → Add Widget → Bantay Pamilya: one member's status with a “Nainom ko na ✓” button, the whole family, or the next medicine on the Lock Screen.")
                Text("When someone taps “Masama pakiramdam ko”, a Live Activity shows on the Lock Screen and Dynamic Island with a “Tatawagan ko” button.")
            }
            .font(.subheadline)

            Section("Demo") {
                Button("Open the sample prescription scan") { model.open(URL(string: "bantaypamilya://scan-sample")!) }
                Button("Simulate Lola's missed dose") { if let lola = model.member("lola") { model.simulateMiss(lola) } }
                Button("Reset demo data", role: .destructive) { confirmReset = true }
            }

            Section { Footer() }
        }
        .scrollContentBackground(.hidden)
        .background(IceBackground())
        .environment(\.defaultMinListRowHeight, 56)
        .navigationTitle("Settings")
        .confirmationDialog("Reset everyone's demo data?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { model.resetDemo() }
        }
    }
}
