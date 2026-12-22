import Foundation

struct local_store: vault_store {
    let base: URL

    func _03100_url(_ path: String) -> URL {
        path.isEmpty ? base : base.appendingPathComponent(path)
    }

    func _03101_reading<T>(_ url: URL, _ body: (URL) throws -> T) throws -> T {
        #if os(iOS)
        var failure: NSError?
        var result: Result<T, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &failure) { real in
            result = Result { try body(real) }
        }
        if let failure { throw failure }
        guard let result else { throw vault_error.store("could not read \(url.lastPathComponent)") }
        return try result.get()
        #else
        return try body(url)
        #endif
    }

    func _03102_writing(_ url: URL, _ body: (URL) throws -> Void) throws {
        #if os(iOS)
        var failure: NSError?
        var inner: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forReplacing, error: &failure) { real in
            do { try body(real) } catch { inner = error }
        }
        if let failure { throw failure }
        if let inner { throw inner }
        #else
        try body(url)
        #endif
    }

    func _03001_list(_ path: String) async throws -> [store_item] {
        let dir = _03100_url(path)
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
        let urls = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys)
        var out: [store_item] = []
        for url in urls {
            var name = url.lastPathComponent
            if name.hasPrefix("."), name.hasSuffix(".icloud") {
                name = String(name.dropFirst().dropLast(".icloud".count))
                #if os(iOS)
                try? FileManager.default.startDownloadingUbiquitousItem(at: dir.appendingPathComponent(name))
                #endif
                out.append(store_item(name: name, is_dir: false, size: 0))
                continue
            }
            let values = try? url.resourceValues(forKeys: Set(keys))
            out.append(store_item(name: name, is_dir: values?.isDirectory ?? false, size: Int64(values?.fileSize ?? 0)))
        }
        return out
    }

    func _03002_read(_ path: String) async throws -> Data {
        try _03101_reading(_03100_url(path)) { try Data(contentsOf: $0) }
    }

    func _03003_write(_ path: String, _ data: Data) async throws {
        try _03102_writing(_03100_url(path)) { try data.write(to: $0, options: .atomic) }
    }

    func _03004_fetch(_ path: String, to local: URL) async throws {
        try _03101_reading(_03100_url(path)) { try FileManager.default.copyItem(at: $0, to: local) }
    }

    func _03005_put(_ path: String, from local: URL) async throws {
        try _03102_writing(_03100_url(path)) { real in
            if FileManager.default.fileExists(atPath: real.path) {
                _ = try FileManager.default.replaceItemAt(real, withItemAt: local)
            } else {
                try FileManager.default.copyItem(at: local, to: real)
            }
        }
    }

    func _03006_make_dir(_ path: String) async throws {
        try FileManager.default.createDirectory(at: _03100_url(path), withIntermediateDirectories: true)
    }

    func _03007_remove(_ path: String, is_dir: Bool) async throws {
        try _03102_writing(_03100_url(path)) { try FileManager.default.removeItem(at: $0) }
    }

    func _03008_move(_ from: String, _ to: String, is_dir: Bool) async throws {
        try FileManager.default.moveItem(at: _03100_url(from), to: _03100_url(to))
    }

    func _03009_exists(_ path: String) async throws -> Bool {
        let url = _03100_url(path)
        if FileManager.default.fileExists(atPath: url.path) { return true }
        let placeholder = url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".icloud")
        return FileManager.default.fileExists(atPath: placeholder.path)
    }
}
