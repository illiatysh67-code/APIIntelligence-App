import SwiftUI
import PhotosUI

struct ChatView: View {
    @EnvironmentObject var app: AppState
    @State private var chat: ChatThread
    @State private var input = ""
    @State private var isSending = false
    @State private var errorText: String?
    @State private var noticeText: String?
    @State private var generateNext = false
    @State private var pendingImage: Data?
    @State private var pendingPreview: UIImage?
    @State private var showLibrary = false
    @State private var showCamera = false
    @State private var pickerItem: PhotosPickerItem?

    init(chat: ChatThread) {
        _chat = State(initialValue: chat)
    }

    private var canSend: Bool {
        let hasText = !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return (hasText || pendingImage != nil) && !isSending && chat.keyID != nil && chat.model != nil
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            AppBackground()
            VStack(spacing: 0) {
                usageBar
                messageList
            }
            composer
        }
        .navigationTitle(chat.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { modelMenu }
        .photosPicker(isPresented: $showLibrary, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    attach(image)
                }
                pickerItem = nil
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(isPresented: $showCamera) { image in
                attach(image)
            }
            .ignoresSafeArea()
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

    @ViewBuilder
    private var usageBar: some View {
        if let entry = app.key(for: chat.keyID) {
            let u = app.usage(for: entry.id)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "chart.bar.fill")
                    Text("\(entry.name) · \(chat.model ?? "no model")")
                        .lineLimit(1)
                    Spacer()
                    Text("\(u.requests) req · \(formatTokens(u.totalTokens)) tokens · \(u.images) img")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                if let notice = noticeText {
                    Text(notice)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassSurface(cornerRadius: 16)
            .padding(.horizontal)
            .padding(.top, 4)
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(chat.messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }
                    if isSending {
                        HStack {
                            TypingIndicator()
                            Spacer(minLength: 40)
                        }
                    }
                    Color.clear
                        .frame(height: 130)
                        .id("bottom")
                }
                .padding(.horizontal)
                .padding(.top, 10)
            }
            .onChange(of: chat.messages.count) { _ in
                withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if generateNext {
                HStack {
                    Label("Image mode: describe the picture", systemImage: "wand.and.stars")
                        .font(.caption)
                    Spacer()
                    Button { generateNext = false } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .glassSurface(cornerRadius: 14)
            }

            if let preview = pendingPreview {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button {
                        pendingImage = nil
                        pendingPreview = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white, .black)
                    }
                    .offset(x: 6, y: -6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(alignment: .bottom, spacing: 10) {
                Menu {
                    Button { showCamera = true } label: {
                        Label("Take Photo", systemImage: "camera")
                    }
                    Button { showLibrary = true } label: {
                        Label("Photo Library", systemImage: "photo.on.rectangle")
                    }
                    Button { generateNext.toggle() } label: {
                        Label("Generate Image", systemImage: "wand.and.stars")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.headline)
                        .frame(width: 40, height: 40)
                        .glassSurface(cornerRadius: 20)
                }

                TextField(generateNext ? "Describe an image…" : "Message", text: $input, axis: .vertical)
                    .lineLimit(1...6)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .glassSurface(cornerRadius: 22)

                Button(action: send) {
                    Image(systemName: generateNext ? "wand.and.stars" : "arrow.up")
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(canSend ? Color.accentColor : Color.gray.opacity(0.5), in: Circle())
                }
                .disabled(!canSend)
            }
        }
        .padding()
    }

    @ToolbarContentBuilder
    private var modelMenu: some ToolbarContent {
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
                Label(chat.model ?? "Choose model", systemImage: "cpu")
            }
        }
    }

    private func attach(_ image: UIImage) {
        pendingPreview = image
        pendingImage = compressJPEG(image)
    }

    private func send() {
        guard canSend else { return }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let wantsImage = generateNext

        var userMessage = ChatMessage(role: .user, text: text)
        userMessage.imageData = wantsImage ? nil : pendingImage
        chat.messages.append(userMessage)
        if chat.messages.count == 1 {
            chat.title = String((text.isEmpty ? "Photo" : text).prefix(40))
        }

        input = ""
        pendingImage = nil
        pendingPreview = nil
        generateNext = false
        noticeText = nil
        isSending = true
        persist()

        let history = chat.messages
        Task {
            await run(prompt: text, history: history, generate: wantsImage)
        }
    }

    private func run(prompt: String, history: [ChatMessage], generate: Bool) async {
        // The selected model first, then (if switching is on) every other saved key.
        var candidates: [(APIKeyEntry, String)] = []
        if let entry = app.key(for: chat.keyID), let model = chat.model {
            candidates.append((entry, model))
        }
        if app.settings.fallbackEnabled {
            for entry in app.keys where entry.id != chat.keyID {
                if let model = entry.models.first {
                    candidates.append((entry, model))
                }
            }
        }

        var lastError: Error = APIError.emptyReply
        for (entry, model) in candidates {
            guard let secret = app.secret(for: entry) else { continue }
            let client = LLMClient(entry: entry, apiKey: secret)
            do {
                let reply: LLMReply
                if generate {
                    guard let imageModel = entry.provider.imageModel else {
                        throw APIError.unsupported("This key's provider can't generate images.")
                    }
                    reply = try await client.generateImage(prompt: prompt, model: imageModel)
                } else {
                    reply = try await client.complete(model: model, messages: history)
                }

                var assistant = ChatMessage(role: .assistant, text: reply.text)
                assistant.imageData = reply.imageData
                chat.messages.append(assistant)
                app.recordUsage(keyID: entry.id, input: reply.inputTokens,
                                output: reply.outputTokens, image: reply.imageData != nil)

                if entry.id != chat.keyID {
                    chat.keyID = entry.id
                    chat.model = model
                    noticeText = "Switched to \(entry.name) after the previous key ran out of credits."
                }
                isSending = false
                persist()
                return
            } catch {
                lastError = error
                let canFallBack = app.settings.fallbackEnabled && (error as? APIError)?.isOutOfCredits == true
                if !canFallBack { break }
            }
        }

        isSending = false
        errorText = lastError.localizedDescription
        persist()
    }

    private func persist() {
        chat.updated = Date()
        app.save(chat)
    }
}
