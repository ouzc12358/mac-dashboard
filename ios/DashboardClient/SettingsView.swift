import SwiftUI

struct SettingsView: View {
    @ObservedObject var client: MetricsClient
    @Environment(\.dismiss) private var dismiss

    @State private var endpoint: String = ""

    var body: some View {
        NavigationStack {
            Form {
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
