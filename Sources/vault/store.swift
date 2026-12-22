import Foundation

struct store_item: Sendable {
    let name: String
    let is_dir: Bool
    let size: Int64
}

protocol vault_store: Sendable {
    func _03001_list(_ path: String) async throws -> [store_item]
    func _03002_read(_ path: String) async throws -> Data
    func _03003_write(_ path: String, _ data: Data) async throws
    func _03004_fetch(_ path: String, to local: URL) async throws
    func _03005_put(_ path: String, from local: URL) async throws
    func _03006_make_dir(_ path: String) async throws
    func _03007_remove(_ path: String, is_dir: Bool) async throws
    func _03008_move(_ from: String, _ to: String, is_dir: Bool) async throws
    func _03009_exists(_ path: String) async throws -> Bool
}
