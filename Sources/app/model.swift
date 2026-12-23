import PhotosUI
import SwiftUI

@MainActor
final class vault_model: ObservableObject {
    @Published var records: [vault_record] = []
    @Published var session: vault_session?
    @Published var open_record: vault_record?
    @Published var path: [crumb] = []
    @Published var entries: [vault_entry] = []
    @Published var stage: String?
    @Published var note: banner?
    private var scoped: URL?

    static let records_key = "vault_records"

    init() {
        if let data = UserDefaults.standard.data(forKey: vault_model.records_key),
           let saved = try? JSONDecoder().decode([vault_record].self, from: data) {
            records = saved
        }
        _00200_wipe_temp()
    }

    var dir: String { path.last?.node ?? "" }
    var busy: Bool { stage != nil }

    func _00200_wipe_temp() {
        let tmp = FileManager.default.temporaryDirectory
        for name in ["open", "in"] {
            try? FileManager.default.removeItem(at: tmp.appendingPathComponent(name))
        }
        if let items = try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil) {
            for item in items where item.lastPathComponent.hasPrefix("seal-") || item.lastPathComponent.hasPrefix("sealed-") {
                try? FileManager.default.removeItem(at: item)
            }
        }
    }

    func _00201_save() {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: vault_model.records_key)
        }
    }

    func _00202_say(_ ok: Bool, _ text: String) {
        note = banner(ok: ok, text: text)
    }

    func _00203_fail(_ error: Error) {
        _00202_say(false, _00207_text(error))
    }

    func _00207_text(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    // One message for the whole import, so that a good file never hides a failed one.
    func _00208_report(_ done: Int, of total: Int, _ noun: String, failed: [String]) {
        if failed.isEmpty {
            _00202_say(true, "\(done) \(noun)\(done == 1 ? "" : "s") encrypted")
            return
        }
        var lines = ["\(done) of \(total) \(noun)\(total == 1 ? "" : "s") encrypted"] + failed.prefix(5)
        if failed.count > 5 { lines.append("and \(failed.count - 5) more failed") }
        _00202_say(false, lines.joined(separator: "\n"))
    }

    static func _00204_app_dir(_ id: UUID) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("vaults").appendingPathComponent(id.uuidString)
    }

    func _00205_store(_ record: vault_record) throws -> vault_store {
        _00206_release()
        switch record.kind {
        case .app:
            return local_store(base: vault_model._00204_app_dir(record.id))
        case .files:
            guard let bookmark = record.bookmark else { throw vault_error.store("folder access is missing, add the vault again") }
            var stale = false
            let url = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
            guard url.startAccessingSecurityScopedResource() else {
                throw vault_error.store("iOS refused access to the folder, add the vault again")
            }
            scoped = url
            if stale, let fresh = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil),
               let index = records.firstIndex(where: { $0.id == record.id }) {
                records[index].bookmark = fresh
                _00201_save()
            }
            return local_store(base: record.sub.isEmpty ? url : url.appendingPathComponent(record.sub))
        case .server:
            guard let base = URL(string: record.url), base.scheme == "http" || base.scheme == "https" else {
                throw vault_error.store("bad server address")
            }
            return webdav_store(base: base, user: record.user, password: keychain._00101_get(record.id.uuidString) ?? "")
        }
    }

    func _00206_release() {
        scoped?.stopAccessingSecurityScopedResource()
        scoped = nil
    }

    func _00210_create(_ record: vault_record, password: String, server_password: String) async {
        stage = "making keys"
        note = nil
        defer { stage = nil }
        var record = record
        do {
            if record.kind == .server { keychain._00100_set(record.id.uuidString, server_password) }
            if record.kind == .app {
                try FileManager.default.createDirectory(at: vault_model._00204_app_dir(record.id), withIntermediateDirectories: true)
            }
            let store = try _00205_store(record)
            let made = try await vault_session._02001_create(store: store, password: password)
            record.name = record.name.trimmingCharacters(in: .whitespaces)
            records.append(record)
            _00201_save()
            _00220_enter_session(made, record)
            _00202_say(true, "vault created")
        } catch {
            _00206_release()
            if record.kind == .server { keychain._00102_delete(record.id.uuidString) }
            if record.kind == .app { try? FileManager.default.removeItem(at: vault_model._00204_app_dir(record.id)) }
            _00203_fail(error)
        }
    }

    func _00211_create_in_folder(_ parent: URL, name: String, password: String) async {
        guard parent.startAccessingSecurityScopedResource() else {
            _00202_say(false, "iOS refused access to that folder")
            return
        }
        defer { parent.stopAccessingSecurityScopedResource() }
        do {
            let target = parent.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: target.path) {
                let inside = (try? FileManager.default.contentsOfDirectory(atPath: target.path)) ?? []
                if !inside.filter({ !$0.hasPrefix(".") }).isEmpty { throw vault_error.store("a folder named \(name) is already there and not empty") }
            }
            let bookmark = try parent.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
            let record = vault_record(name: name, kind: .files, bookmark: bookmark, sub: name)
            await _00210_create(record, password: password, server_password: "")
        } catch {
            _00203_fail(error)
        }
    }

    func _00212_add_folder(_ folder: URL) {
        guard folder.startAccessingSecurityScopedResource() else {
            _00202_say(false, "iOS refused access to that folder")
            return
        }
        defer { folder.stopAccessingSecurityScopedResource() }
        do {
            let config = folder.appendingPathComponent(vault_session.config_name)
            let placeholder = folder.appendingPathComponent("." + vault_session.config_name + ".icloud")
            guard FileManager.default.fileExists(atPath: config.path) || FileManager.default.fileExists(atPath: placeholder.path) else {
                throw vault_error.bad_vault("no gocryptfs.conf in that folder, pick the vault folder itself")
            }
            let bookmark = try folder.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
            records.append(vault_record(name: folder.lastPathComponent, kind: .files, bookmark: bookmark))
            _00201_save()
            _00202_say(true, "vault added")
        } catch {
            _00203_fail(error)
        }
    }

    func _00213_add_server(name: String, url: String, user: String, password: String) async {
        stage = "checking server"
        note = nil
        defer { stage = nil }
        let record = vault_record(name: name, kind: .server, url: url, user: user)
        keychain._00100_set(record.id.uuidString, password)
        do {
            let store = try _00205_store(record)
            guard try await store._03009_exists(vault_session.config_name) else {
                throw vault_error.bad_vault("no gocryptfs.conf at that address")
            }
            records.append(record)
            _00201_save()
            _00202_say(true, "vault added")
        } catch {
            keychain._00102_delete(record.id.uuidString)
            _00203_fail(error)
        }
    }

    func _00214_forget(_ record: vault_record, erase: Bool) {
        records.removeAll { $0.id == record.id }
        _00201_save()
        if record.kind == .server { keychain._00102_delete(record.id.uuidString) }
        if record.kind == .app && erase { try? FileManager.default.removeItem(at: vault_model._00204_app_dir(record.id)) }
    }

    func _00215_unlock(_ record: vault_record, password: String) async -> Bool {
        stage = "unlocking"
        note = nil
        defer { stage = nil }
        do {
            let store = try _00205_store(record)
            let made = try await vault_session._02002_unlock(store: store, password: password)
            _00220_enter_session(made, record)
            return true
        } catch {
            _00206_release()
            _00203_fail(error)
            return false
        }
    }

    func _00220_enter_session(_ made: vault_session, _ record: vault_record) {
        session = made
        open_record = record
        path = []
        entries = []
        Task { await _00230_refresh() }
    }

    func _00221_lock() {
        session = nil
        open_record = nil
        note = nil
        path = []
        entries = []
        _00206_release()
        _00200_wipe_temp()
    }

    func _00230_refresh() async {
        guard let session else { return }
        let wanted = dir
        do {
            let listed = try await session._02011_list(wanted)
            if dir == wanted { entries = listed }
        } catch {
            _00203_fail(error)
        }
    }

    func _00231_enter(_ entry: vault_entry) {
        path.append(crumb(name: entry.name, node: entry.node))
        entries = []
        Task { await _00230_refresh() }
    }

    func _00232_back() {
        guard !path.isEmpty else { return }
        path.removeLast()
        entries = []
        Task { await _00230_refresh() }
    }

    func _00240_import(_ urls: [URL]) async {
        guard let session else { return }
        let target = dir
        var done = 0
        var failed: [String] = []
        for (i, url) in urls.enumerated() {
            stage = "encrypting \(i + 1)/\(urls.count)"
            let scoped = url.startAccessingSecurityScopedResource()
            do {
                let local = try _00241_local_copy(url)
                defer { try? FileManager.default.removeItem(at: local.deletingLastPathComponent()) }
                _ = try await session._02021_import(local, name: url.lastPathComponent, in: target)
                done += 1
            } catch {
                failed.append("\(url.lastPathComponent): \(_00207_text(error))")
            }
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        stage = nil
        _00208_report(done, of: urls.count, "file", failed: failed)
        await _00230_refresh()
    }

    func _00241_local_copy(_ url: URL) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("in").appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dst = dir.appendingPathComponent(url.lastPathComponent)
        var failure: NSError?
        var inner: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: .withoutChanges, error: &failure) { real in
            do { try FileManager.default.copyItem(at: real, to: dst) } catch { inner = error }
        }
        if let failure { throw failure }
        if let inner { throw inner }
        return dst
    }

    func _00242_import_photos(_ items: [PhotosPickerItem]) async {
        guard let session else { return }
        let target = dir
        var done = 0
        var failed: [String] = []
        for (i, item) in items.enumerated() {
            stage = "encrypting \(i + 1)/\(items.count)"
            do {
                guard let media = try await item.loadTransferable(type: picked_media.self) else {
                    throw vault_error.store("could not read it from Photos")
                }
                defer { try? FileManager.default.removeItem(at: media.url.deletingLastPathComponent()) }
                _ = try await session._02021_import(media.url, name: media.url.lastPathComponent, in: target)
                done += 1
            } catch {
                failed.append("item \(i + 1): \(_00207_text(error))")
            }
        }
        stage = nil
        _00208_report(done, of: items.count, "item", failed: failed)
        await _00230_refresh()
    }

    func _00243_new_folder(_ name: String) async {
        guard let session else { return }
        stage = "making folder"
        defer { stage = nil }
        do {
            try await session._02020_make_dir(name.trimmingCharacters(in: .whitespaces), in: dir)
        } catch {
            _00203_fail(error)
        }
        await _00230_refresh()
    }

    func _00244_rename(_ entry: vault_entry, _ name: String) async {
        guard let session else { return }
        stage = "renaming"
        defer { stage = nil }
        do {
            try await session._02024_rename(entry, to: name.trimmingCharacters(in: .whitespaces), in: dir)
        } catch {
            _00203_fail(error)
        }
        await _00230_refresh()
    }

    func _00245_delete(_ entry: vault_entry) async {
        guard let session else { return }
        stage = "deleting"
        defer { stage = nil }
        do {
            try await session._02023_delete(entry)
            _00202_say(true, "deleted \(entry.name)")
        } catch {
            _00203_fail(error)
        }
        await _00230_refresh()
    }

    func _00246_decrypt(_ entry: vault_entry) async -> URL? {
        guard let session else { return nil }
        stage = "decrypting"
        defer { stage = nil }
        do {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("open")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return try await session._02022_export(entry, into: folder)
        } catch {
            _00203_fail(error)
            return nil
        }
    }
}
