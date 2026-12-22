import Foundation

enum vault_kind: String, Codable {
    case app
    case files
    case server
}

struct vault_record: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var kind: vault_kind
    var bookmark: Data?
    var sub = ""
    var url = ""
    var user = ""

    var place: String {
        switch kind {
        case .app: return "on this iphone, inside the app"
        case .files: return "files app folder"
        case .server: return url
        }
    }

    var icon: String {
        switch kind {
        case .app: return glyph.phone
        case .files: return glyph.folder
        case .server: return glyph.server
        }
    }
}

struct crumb: Hashable {
    let name: String
    let node: String
}

struct banner: Identifiable {
    let id = UUID()
    let ok: Bool
    let text: String
}
