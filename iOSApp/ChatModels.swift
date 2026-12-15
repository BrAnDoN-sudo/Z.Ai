import Foundation

enum ChatRole: String, Codable, Sendable {
    case system
    case user
    case assistant
}

struct ChatMessage: Identifiable, Codable, Sendable {
    let id: UUID
    let role: ChatRole
    var content: String
    let timestamp: Date

    init(id: UUID = UUID(), role: ChatRole, content: String, timestamp: Date = Date()) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
    }
}

struct ChatThread: Identifiable, Codable, Sendable {
    let id: UUID
    var title: String
    var updatedAt: Date
    var modelFileName: String
    var messages: [ChatMessage]

    init(
        id: UUID = UUID(),
        title: String = "New Chat",
        updatedAt: Date = Date(),
        modelFileName: String = "",
        messages: [ChatMessage] = []
    ) {
        self.id = id
        self.title = title
        self.updatedAt = updatedAt
        self.modelFileName = modelFileName
        self.messages = messages
    }
}

enum ChatHistoryStore {
    private static func historyFileURL() -> URL {
        let fm = FileManager.default
        let baseDir = (try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fm.temporaryDirectory

        let appDir = baseDir.appendingPathComponent("Z.Ai", isDirectory: true)
        try? fm.createDirectory(at: appDir, withIntermediateDirectories: true)
        return appDir.appendingPathComponent("chat_history.json")
    }

    static func loadThreads() -> [ChatThread] {
        let url = historyFileURL()
        guard let data = try? Data(contentsOf: url) else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([ChatThread].self, from: data)) ?? []
    }

    static func saveThreads(_ threads: [ChatThread]) {
        let url = historyFileURL()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(threads) else { return }
        try? data.write(to: url, options: [.atomic])
    }
}