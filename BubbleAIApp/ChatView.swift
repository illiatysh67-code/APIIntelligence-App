import SwiftUI

struct ChatView: View {
    @EnvironmentObject var app: AppState
    @State private var chat: ChatThread
    @State private var input = ""
    @State private var isSending = false
    @State private var errorText: String?

    init(chat: ChatThread) {
        _chat = State(initialValue: chat)
    }

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isSending
            && chat.keyID != nil
            && chat.model != nil
    }

    private var modelLabel: String {
        chat.model ?? "Choose model"
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            AppBackground()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(chat.messages) { message in
                            MessageBubble(message: message)
                                .id(message.id)
                        }
                        if isSending {
                            ProgressView()
                                .padding(.top, 8)
                        }
                        Color.clear
                            .frame(height: 100)
                            .id("bottom")
                    }
                    .padding(.horizontal)
                    .padding(.top, 12)
                }
                .onChange(of: chat.messages.count) { _, _ in
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }

            composer
        }
        .navigationTitle(chat.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if app.keys.isEmpty {
                        Text("Add an API key in Settings")
                    }
                    ForEach(app.keys) { entry in
                        Menu(entry.name) {
                            ForEach(entry.models, id: \.self) { model in
                                Button(model) {
                                    chat.keyID = entry.id
                                    chat.model = model
                                    persist()
                                }
                            }
                        }
                    }
                } label: {
                    Label(modelLabel, systemImage: "cpu")
                }
            }
        }
        .alert("Error", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("OK") { }
        } message: {
            Text(errorText ?? "")
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Message", text: $input, axis: .vertical)
                .lineLimit(1...6)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassSurface(cornerRadius: 22)

            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(canSend ? Color.accentColor : Color.gray.opacity(0.5), in: Circle())
            }
            .disabled(!canSend)
        }
        .padding()
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend,
              let entry = app.key(for: chat.keyID),
              let model = chat.model,
              let secret = app.secret(for: entry) else {
            errorText = "Pick a model from the top-right menu first. Keys can be added in Settings."
            return
        }

        chat.messages.append(ChatMessage(role: .user, text: text))
        if chat.messages.count == 1 {
            chat.title = String(text.prefix(40))
        }
        input = ""
        isSending = true
        persist()

        let history = chat.messages
        Task {
            do {
                let reply = try await LLMClient(entry: entry, apiKey: secret)
                    .complete(model: model, messages: history)
                chat.messages.append(ChatMessage(role: .assistant, text: reply))
            } catch {
                errorText = error.localizedDescription
            }
            isSending = false
            persist()
        }
    }

    private func persist() {
        chat.updated = Date()
        app.save(chat)
    }
}

struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        let isUser = message.role == .user
        HStack {
            if isUser { Spacer(minLength: 40) }
            Group {
                if isUser {
                    Text(message.text)
                        .foregroundStyle(.white)
                        .padding(14)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                } else {
                    Text(message.text)
                        .padding(14)
                        .glassSurface(cornerRadius: 20)
                }
            }
            .textSelection(.enabled)
            if !isUser { Spacer(minLength: 40) }
        }
    }
}
