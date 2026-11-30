import SwiftUI

struct APIKeysView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        List {
            if app.keys.isEmpty {
                Text("No API keys yet. Add one to start chatting.")
                    .foregroundStyle(.secondary)
            }

            ForEach(app.keys) { entry in
                NavigationLink {
                    KeyEditorView(entry: entry, isNew: false)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.name).font(.headline)
                        Text("\(entry.provider.title) · \(entry.models.count) model(s)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                let toDelete = offsets.map { app.keys[$0] }
                toDelete.forEach { app.deleteKey($0) }
            }

            Section {
                Text("\(app.keys.count) of \(AppState.maxKeys) keys used.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("API Keys")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    KeyEditorView(entry: nil, isNew: true)
                } label: {
                    Image(systemName: "plus")
                }
                .disabled(!app.canAddKey)
            }
        }
    }
}

struct KeyEditorView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    let isNew: Bool
    @State private var draft: APIKeyEntry
    @State private var secret = ""
    @State private var newModel = ""
    @State private var errorText: String?

    init(entry: APIKeyEntry?, isNew: Bool) {
        self.isNew = isNew
        let base = entry ?? APIKeyEntry(
            name: "",
            provider: .openAI,
            baseURL: ProviderKind.openAI.defaultBaseURL,
            models: ProviderKind.openAI.defaultModels
        )
        _draft = State(initialValue: base)
    }

    var body: some View {
        Form {
            Section("Name") {
                TextField("e.g. Work Gemini", text: $draft.name)
            }

            Section("Provider") {
                Picker("Provider", selection: $draft.provider) {
                    ForEach(ProviderKind.allCases) { provider in
                        Text(provider.title).tag(provider)
                    }
                }
                .onChange(of: draft.provider) { provider in
                    guard isNew else { return }
                    draft.baseURL = provider.defaultBaseURL
                    draft.models = provider.defaultModels
                }

                TextField("Base URL", text: $draft.baseURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            Section {
                SecureField(isNew ? "Paste API key" : "Leave blank to keep current key", text: $secret)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: secret) { value in
                        autoDetect(value)
                    }
            } header: {
                Text("API Key")
            } footer: {
                Text("The provider is detected automatically: sk-ant- is Anthropic, sk- is OpenAI, AIza is Google Gemini. Stored in the Keychain on this device only.")
            }

            Section("Models") {
                ForEach(draft.models, id: \.self) { model in
                    Text(model)
                }
                .onDelete { offsets in
                    draft.models.remove(atOffsets: offsets)
                }

                HStack {
                    TextField("Add model id", text: $newModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Add") {
                        let model = newModel.trimmingCharacters(in: .whitespaces)
                        if !model.isEmpty && !draft.models.contains(model) {
                            draft.models.append(model)
                        }
                        newModel = ""
                    }
                    .disabled(newModel.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            if let errorText {
                Text(errorText).foregroundStyle(.red)
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle(isNew ? "New Key" : "Edit Key")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
            }
        }
    }

    private func autoDetect(_ value: String) {
        guard isNew, let detected = ProviderKind.detect(from: value), detected != draft.provider else { return }
        draft.provider = detected
        draft.baseURL = detected.defaultBaseURL
        draft.models = detected.defaultModels
        if draft.name.isEmpty { draft.name = detected.title }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        let trimmedSecret = secret.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { errorText = "Give this key a name."; return }
        guard !draft.models.isEmpty else { errorText = "Add at least one model."; return }

        var entry = draft
        entry.name = name

        if isNew {
            guard !trimmedSecret.isEmpty else { errorText = "Paste the API key."; return }
            guard app.addKey(entry, secret: trimmedSecret) else {
                errorText = "You can store up to \(AppState.maxKeys) keys."
                return
            }
        } else {
            app.updateKey(entry, newSecret: trimmedSecret)
        }
        dismiss()
    }
}
