import Foundation
import os

private let chatLog = Logger(subsystem: "com.zabathutech.Z.Ai", category: "ChatHistory")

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
    static func historyFileURL() -> URL {
        let fm = FileManager.default
        let baseDir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let appDir = baseDir.appendingPathComponent("Z.Ai", isDirectory: true)
        do {
            try fm.createDirectory(at: appDir, withIntermediateDirectories: true)
        } catch {
            chatLog.error("Failed to create Z.Ai Application Support dir: \(error.localizedDescription)")
        }
        return appDir.appendingPathComponent("chat_history.json")
    }

    static func loadThreadsWithStatus() -> (threads: [ChatThread], status: String) {
        let url = historyFileURL()
        guard FileManager.default.fileExists(atPath: url.path) else {
            let msg = "No saved file at launch"
            chatLog.info("\(msg): \(url.path)")
            return ([], msg)
        }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode([ChatThread].self, from: data)
            let msg = "Loaded \(decoded.count) threads (\(data.count) B)"
            chatLog.info("\(msg) from \(url.path)")
            return (decoded, msg)
        } catch {
            let msg = "Load failed: \(error.localizedDescription)"
            chatLog.error("\(msg)")
            return ([], msg)
        }
    }

    @discardableResult
    static func saveThreadsWithStatus(_ threads: [ChatThread]) -> String {
        let url = historyFileURL()
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(threads)
            try data.write(to: url, options: [.atomic])
            let msg = "Saved \(threads.count) threads (\(data.count) B)"
            chatLog.info("\(msg) to \(url.path)")
            return msg
        } catch {
            let msg = "Save failed: \(error.localizedDescription)"
            chatLog.error("\(msg)")
            return msg
        }
    }
}