import SwiftUI

struct ContentView: View {
    @EnvironmentObject var app: AppState
    @State private var showSettings = false
    @State private var showNewChat = false
    @State private var draftChat = ChatThread()

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let name = app.settings.userName.trimmingCharacters(in: .whitespaces)
        let suffix = name.isEmpty ? "" : ", \(name)"
        switch hour {
        case 5..<12: return "Good morning\(suffix)"
        case 12..<17: return "Good afternoon\(suffix)"
        case 17..<21: return "Good evening\(suffix)"
        case 21..<24: return "Good night\(suffix)"
        default: return "Hi, late bird\(suffix)"
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(greeting)
                            .font(.display(34))
                            .padding(.top, 8)

                        if app.keys.isEmpty {
                            Button { showSettings = true } label: {
                                Label("Add an API key to start chatting", systemImage: "key.fill")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(16)
                                    .glassSurface()
                            }
                            .buttonStyle(.plain)
                        }

                        if app.chats.isEmpty && !app.keys.isEmpty {
                            Text("No chats yet. Tap the pencil to start one.")
                                .foregroundStyle(.secondary)
                                .padding(.top, 24)
                        }

                        ForEach(app.chats) { chat in
                            NavigationLink {
                                ChatView(chat: chat)
                            } label: {
                                ChatRow(chat: chat)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    app.deleteChat(chat)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                }
                ToolbarItem(placement: .principal) {
                    Image("Logo")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.primary)
                        .frame(height: 28)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        draftChat = app.newChat()
                        showNewChat = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
            .navigationDestination(isPresented: $showNewChat) {
                ChatView(chat: draftChat)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
        }
    }
}

struct ChatRow: View {
    let chat: ChatThread

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(chat.title)
                .font(.headline)
                .foregroundStyle(.primary)
            Text(chat.messages.last?.text ?? "No messages yet")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassSurface()
    }
}
