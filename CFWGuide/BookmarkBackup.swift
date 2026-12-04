import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct BookmarkBackup: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    private static let maxBytes = 512 * 1024

    struct Payload: Codable {
        let format: String
        let version: Int
        let bookmarks: [String]

        init(bookmarks: [String]) {
            format = "CFWGuide.Bookmarks"
            version = 1
            self.bookmarks = bookmarks
        }
    }

    let bookmarks: [String]

    init(bookmarks: [String]) { self.bookmarks = bookmarks }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        try self.init(data: data)
    }

    init(data: Data) throws {
        guard data.count <= Self.maxBytes else { throw CocoaError(.fileReadTooLarge) }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        guard payload.format == "CFWGuide.Bookmarks", payload.version == 1,
              payload.bookmarks.count <= 4_096,
              payload.bookmarks.allSatisfy(Self.isLocalPath) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        bookmarks = payload.bookmarks
    }

    private static func isLocalPath(_ path: String) -> Bool {
        guard path.hasPrefix("/"), path.utf8.count <= 512 else { return false }
        let decoded = path.removingPercentEncoding ?? path
        guard !decoded.hasPrefix("//"), !decoded.contains("\\"), !decoded.contains(":"), !decoded.contains("?"),
              !decoded.contains("#"), !decoded.contains("%"), !decoded.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else { return false }
        return decoded.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
    }

    init(url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let reader = try FileHandle(forReadingFrom: url)
        defer { try? reader.close() }
        // Read at most one byte beyond the cap, even if Files reports an inaccurate size.
        var data = Data()
        while data.count <= Self.maxBytes {
            guard let chunk = try reader.read(upToCount: min(64 * 1024, Self.maxBytes + 1 - data.count)),
                  !chunk.isEmpty else { break }
            data.append(chunk)
        }
        try self.init(data: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let data = try JSONEncoder().encode(Payload(bookmarks: bookmarks))
        // Do not produce an export the corresponding importer cannot restore.
        _ = try Self(data: data)
        return FileWrapper(regularFileWithContents: data)
    }
}
