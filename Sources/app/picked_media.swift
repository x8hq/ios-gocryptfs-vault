import SwiftUI
import UniformTypeIdentifiers

struct picked_media: Transferable {
    let url: URL

    static func _00110_copy(_ received: ReceivedTransferredFile) throws -> picked_media {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("in").appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dst = dir.appendingPathComponent(received.file.lastPathComponent)
        try FileManager.default.copyItem(at: received.file, to: dst)
        return picked_media(url: dst)
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { try _00110_copy($0) }
        FileRepresentation(importedContentType: .image) { try _00110_copy($0) }
    }
}
