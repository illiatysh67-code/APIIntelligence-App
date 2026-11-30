import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDeleteChats = false

    var body: some View {
        NavigationStack {
            Form {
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

                Section("Appearance") {
                    Picker("Theme", selection: Binding(
                        get: { app.settings.appearance },
                        set: { mode in app.updateSettings { $0.appearance = mode } }
                    )) {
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

                Section {
                    Text("Keys are stored in the iOS Keychain on this device only. Chats are stored locally. Nothing is sent anywhere except to the provider you chose.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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
        }
    }
}
