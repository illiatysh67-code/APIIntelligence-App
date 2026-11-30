import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDeleteChats = false
    @State private var confirmResetUsage = false

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { app.settings[keyPath: keyPath] },
            set: { value in app.updateSettings { $0[keyPath: keyPath] = value } }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    TextField("Your name", text: binding(\.userName))
                }

                Section("API Keys") {
                    NavigationLink {
                        APIKeysView()
                    } label: {
                        HStack {
                            Text("Manage keys & models")
                            Spacer()
                            Text("\(app.keys.count)/\(AppState.maxKeys)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    Toggle("Switch keys when out of credits", isOn: binding(\.fallbackEnabled))
                    Toggle("Highlight important text", isOn: binding(\.highlightImportant))
                } header: {
                    Text("Behavior")
                } footer: {
                    Text("Off by default. When on and a key runs out of credits, the next saved key is used automatically.")
                }

                Section("Default for new chats") {
                    Picker("Key", selection: Binding(
                        get: { app.settings.defaultKeyID },
                        set: { newID in
                            app.updateSettings { settings in
                                settings.defaultKeyID = newID
                                settings.defaultModel = app.key(for: newID)?.models.first
                            }
                        }
                    )) {
                        Text("None").tag(UUID?.none)
                        ForEach(app.keys) { entry in
                            Text(entry.name).tag(Optional(entry.id))
                        }
                    }

                    if let entry = app.key(for: app.settings.defaultKeyID) {
                        Picker("Model", selection: Binding(
                            get: { app.settings.defaultModel ?? "" },
                            set: { model in app.updateSettings { $0.defaultModel = model } }
                        )) {
                            ForEach(entry.models, id: \.self) { model in
                                Text(model).tag(model)
                            }
                        }
                    }
                }

                Section {
                    ForEach(app.keys) { entry in
                        let u = app.usage(for: entry.id)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name)
                            Text("\(u.requests) requests · \(formatTokens(u.inputTokens)) in · \(formatTokens(u.outputTokens)) out · \(u.images) images")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Reset usage counters", role: .destructive) {
                        confirmResetUsage = true
                    }
                } header: {
                    Text("API Usage")
                } footer: {
                    Text("Counts what this app has sent. Your real balance and billing are on each provider's dashboard.")
                }

                Section("Appearance") {
                    Picker("Theme", selection: binding(\.appearance)) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Data") {
                    Button("Delete all chats", role: .destructive) {
                        confirmDeleteChats = true
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Delete all chats?", isPresented: $confirmDeleteChats, titleVisibility: .visible) {
                Button("Delete all", role: .destructive) { app.deleteAllChats() }
            }
            .confirmationDialog("Reset usage counters?", isPresented: $confirmResetUsage, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { app.resetUsage() }
            }
        }
    }
}
