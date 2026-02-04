import SwiftUI

struct SettingsView: View {
    @ObservedObject var client: MetricsClient
    @Environment(\.dismiss) private var dismiss

    @AppStorage("dashboard.uiMode") private var uiMode: String = "simple" // simple | dense
    @AppStorage("dashboard.background") private var background: String = "plain" // plain | matrix

    @State private var endpoint: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("UI") {
                    Picker("Layout", selection: $uiMode) {
                        Text("Simple").tag("simple")
                        Text("Cards").tag("cards")
                        Text("Dense").tag("dense")
                    }
                    .pickerStyle(.segmented)

                    Picker("Background", selection: $background) {
                        Text("Plain").tag("plain")
                        Text("Matrix").tag("matrix")
                    }
                    .pickerStyle(.segmented)
                }

                Section("Endpoint") {
                    TextField("http://<mac-ip>:7331/metrics", text: $endpoint)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Save") {
                        client.endpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
                        EndpointStore.save(client.endpoint)
                        dismiss()
                    }
                }

                Section("Status") {
                    LabeledContent("State", value: client.status)
                    LabeledContent("Current", value: client.endpoint)
                }
            }
            .navigationTitle("Settings")
            .onAppear {
                endpoint = client.endpoint
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
