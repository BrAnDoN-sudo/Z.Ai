import Foundation

struct ValidatedModelFile {
    let url: URL
    let filename: String
    let sizeBytes: Int64
    let ggufVersion: UInt32

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

enum ModelFileError: LocalizedError {
    case emptyFilename
    case pathEscapesDocuments
    case invalidExtension(String)
    case notFound(String)
    case emptyFile(String)
    case unreadable(String)
    case invalidGGUFHeader(String)
    case unsupportedGGUFVersion(UInt32)

    var errorDescription: String? {
        switch self {
        case .emptyFilename:
            return "Enter a .gguf filename in Settings."
        case .pathEscapesDocuments:
            return "Invalid path. Model must reside inside Documents."
        case .invalidExtension(let name):
            return "'\(name)' must end with .gguf."
        case .notFound(let name):
            return "Could not find '\(name)' in Documents."
        case .emptyFile(let name):
            return "'\(name)' is 0 bytes."
        case .unreadable(let name):
            return "'\(name)' cannot be opened for reading."
        case .invalidGGUFHeader(let name):
            return "'\(name)' is not a valid GGUF file (bad header)."
        case .unsupportedGGUFVersion(let version):
            return "Unsupported GGUF format version (\(version))."
        }
    }
}

enum ModelFileValidator {
    private static let ggufMagic = Data([0x47, 0x47, 0x55, 0x46]) // "GGUF"
    private static let supportedVersions: ClosedRange<UInt32> = 1...3

    static func validate(filename: String) throws -> ValidatedModelFile {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ModelFileError.emptyFilename
        }

        let normalizedName = trimmed.lowercased().hasSuffix(".gguf")
            ? trimmed
            : "\(trimmed).gguf"

        let docsURL = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .standardizedFileURL

        let candidateURL = docsURL
            .appendingPathComponent(normalizedName)
            .standardizedFileURL

        // 1. Prevent "../" path traversal outside Documents
        let docsPrefix = docsURL.path.hasSuffix("/") ? docsURL.path : docsURL.path + "/"
        guard candidateURL.path.hasPrefix(docsPrefix) else {
            throw ModelFileError.pathEscapesDocuments
        }

        // 2. Verify extension, existence, non-directory, size, and read permissions
        guard candidateURL.pathExtension.lowercased() == "gguf" else {
            throw ModelFileError.invalidExtension(normalizedName)
        }

        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: candidateURL.path, isDirectory: &isDir), !isDir.boolValue else {
            throw ModelFileError.notFound(normalizedName)
        }

        let attrs = try fm.attributesOfItem(atPath: candidateURL.path)
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        guard size >= 8 else {
            throw ModelFileError.emptyFile(normalizedName)
        }

        guard fm.isReadableFile(atPath: candidateURL.path) else {
            throw ModelFileError.unreadable(normalizedName)
        }

        // 3. Read first 8 bytes: 4-byte "GGUF" magic + 4-byte little-endian uint32 version
        let handle = try FileHandle(forReadingFrom: candidateURL)
        defer { try? handle.close() }

        guard let header = try handle.read(upToCount: 8), header.count == 8 else {
            throw ModelFileError.invalidGGUFHeader(normalizedName)
        }

        guard header.prefix(4) == ggufMagic else {
            throw ModelFileError.invalidGGUFHeader(normalizedName)
        }

        let version = header.subdata(in: 4..<8).withUnsafeBytes { rawBuffer in
            UInt32(littleEndian: rawBuffer.load(as: UInt32.self))
        }

        guard supportedVersions.contains(version) else {
            throw ModelFileError.unsupportedGGUFVersion(version)
        }

        return ValidatedModelFile(
            url: candidateURL,
            filename: normalizedName,
            sizeBytes: size,
            ggufVersion: version
        )
    }
}