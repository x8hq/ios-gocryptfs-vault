import Foundation
import Testing
@testable import vault

/// Made with gocryptfs 2.7.0 on Linux: `gocryptfs -init -scryptn 12`, password `test-password`.
let gocryptfs_vault = Bundle.module.resourceURL!.appendingPathComponent("gocryptfs_vault")
let password = "test-password"

func _00010_temp_dir() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

func _00020_open(_ base: URL, _ password: String) async throws -> vault_session {
    try await vault_session._02002_unlock(store: local_store(base: base), password: password)
}

func _00030_read(_ session: vault_session, _ name: String, in dir: String = "") async throws -> Data {
    let entry = try #require(try await session._02011_list(dir).first { $0.name == name })
    let folder = try _00010_temp_dir()
    defer { try? FileManager.default.removeItem(at: folder) }
    return try Data(contentsOf: try await session._02022_export(entry, into: folder))
}

@Test func _01024_derive__matches_rfc_7914() throws {
    let out = try scrypt._01024_derive(password: Array("password".utf8), salt: Array("NaCl".utf8), n: 1024, r: 8, p: 16, length: 64)
    let hex = out.map { String(format: "%02x", $0) }.joined()
    #expect(hex == "fdbabe1c9d3472007856e7190d01e9fe7c6ad7cbc8237830e77376634b373162"
        + "2eaf30d92e22a3886ff109279d9830dac727afb94a83ee6d8360cbdfa2cc0640")
}

@Test func _01012_transform__decrypts_what_it_encrypted() {
    let cipher = aes_block(key: [UInt8](repeating: 7, count: 32))
    let tweak = [UInt8](repeating: 3, count: 16)
    let plain = (0..<64).map { UInt8($0) }
    let sealed = eme._01012_transform(cipher, tweak: tweak, plain, encrypt: true)
    #expect(sealed != plain)
    #expect(eme._01012_transform(cipher, tweak: tweak, sealed, encrypt: false) == plain)
}

@Test func _02011_list__reads_names_and_sizes_of_a_gocryptfs_vault() async throws {
    let entries = try await _00020_open(gocryptfs_vault, password)._02011_list("")
    let long_name = String(repeating: "long-", count: 40) + "name.txt"
    #expect(Dictionary(uniqueKeysWithValues: entries.map { ($0.name, $0.size) })
        == ["folder": 0, "blocks.bin": 10000, "empty.txt": 0, "hello.txt": 21, long_name: 5])
    #expect(entries.first { $0.is_dir }?.name == "folder")
}

@Test func _02022_export__reads_files_of_a_gocryptfs_vault() async throws {
    let session = try await _00020_open(gocryptfs_vault, password)
    #expect(try await _00030_read(session, "hello.txt") == Data("hello from gocryptfs\n".utf8))
    #expect(try await _00030_read(session, "empty.txt").isEmpty)
    #expect(try await _00030_read(session, "blocks.bin") == Data((0..<10000).map { UInt8($0 % 251) }))
    let folder = try #require(try await session._02011_list("").first { $0.is_dir })
    #expect(try await _00030_read(session, "inside.txt", in: folder.node) == Data("inside\n".utf8))
}

@Test func _02002_unlock__refuses_a_wrong_password() async throws {
    await #expect { _ = try await _00020_open(gocryptfs_vault, "wrong") } throws: { error in
        if case vault_error.bad_password = error { return true }
        return false
    }
}

@Test func _02022_export__refuses_a_changed_file() async throws {
    let base = try _00010_temp_dir().appendingPathComponent("vault")
    try FileManager.default.copyItem(at: gocryptfs_vault, to: base)
    let session = try await _00020_open(base, password)
    let entry = try #require(try await session._02011_list("").first { $0.name == "hello.txt" })
    let file = base.appendingPathComponent(entry.node)
    var bytes = try Data(contentsOf: file)
    bytes[bytes.count - 1] ^= 1
    try bytes.write(to: file)
    await #expect(throws: (any Error).self) { try await _00030_read(session, "hello.txt") }
}

/// Set KEEP_VAULT to a folder to keep the new vault and open it with gocryptfs.
@Test func _02001_create__makes_a_vault_that_opens_again() async throws {
    let kept = ProcessInfo.processInfo.environment["KEEP_VAULT"].map { URL(fileURLWithPath: $0) }
    let base = try kept ?? _00010_temp_dir()
    let made = try await vault_session._02001_create(store: local_store(base: base), password: password)
    let source = try _00010_temp_dir().appendingPathComponent("a.txt")
    let long_name = String(repeating: "x", count: 200) + ".txt"
    try Data("made here\n".utf8).write(to: source)
    _ = try await made._02021_import(source, name: "a.txt", in: "")
    _ = try await made._02021_import(source, name: "a.txt", in: "")
    _ = try await made._02021_import(source, name: long_name, in: "")
    try await made._02020_make_dir("folder", in: "")

    let again = try await _00020_open(base, password)
    #expect(try await again._02011_list("").map(\.name) == ["folder", "a 1.txt", "a.txt", long_name])
    #expect(try await _00030_read(again, long_name) == Data("made here\n".utf8))

    let entry = try #require(try await again._02011_list("").first { $0.name == long_name })
    try await again._02024_rename(entry, to: "b.txt", in: "")
    #expect(try await _00030_read(again, "b.txt") == Data("made here\n".utf8))
}
