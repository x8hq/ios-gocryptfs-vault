import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

enum codec {
    static func _01030_b64(_ bytes: [UInt8]) -> String { Data(bytes).base64EncodedString() }

    static func _01031_b64url(_ bytes: [UInt8], padded: Bool) -> String {
        var s = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
        if !padded { s = s.replacingOccurrences(of: "=", with: "") }
        return s
    }

    static func _01032_unb64url(_ text: String, padded: Bool) -> [UInt8]? {
        if text.contains("+") || text.contains("/") { return nil }
        if !padded && text.contains("=") { return nil }
        var s = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        if !padded { while s.count % 4 != 0 { s += "=" } }
        guard let data = Data(base64Encoded: s) else { return nil }
        return Array(data)
    }

    static func _01033_unb64(_ text: String) -> [UInt8]? {
        Data(base64Encoded: text).map { Array($0) }
    }

    static func _01034_be32(_ value: UInt32) -> [UInt8] {
        [UInt8(value >> 24), UInt8((value >> 16) & 0xFF), UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)]
    }

    static func _01035_be64(_ value: UInt64) -> [UInt8] {
        (0..<8).map { UInt8((value >> UInt64(56 - $0 * 8)) & 0xFF) }
    }
}

struct gcm_blocks: Sendable {
    let key: SymmetricKey
    let nonce_size: Int

    static let clear_block = 4096

    var sealed_block: Int { gcm_blocks.clear_block + nonce_size + 16 }

    func _01040_seal(_ plain: Data, index: UInt64, file_id: [UInt8]) throws -> Data {
        let nonce = _01000_random(nonce_size)
        let box = try AES.GCM.seal(plain, using: key, nonce: AES.GCM.Nonce(data: nonce),
                                   authenticating: codec._01035_be64(index) + file_id)
        return Data(nonce) + box.ciphertext + box.tag
    }

    func _01041_open(_ sealed: Data, index: UInt64, file_id: [UInt8]) throws -> Data {
        guard sealed.count >= nonce_size + 16 else { throw vault_error.bad_data("block \(index) cut short") }
        if sealed.allSatisfy({ $0 == 0 }) {
            return Data(count: sealed.count - nonce_size - 16)
        }
        let bytes = Data(sealed)
        let nonce = bytes.prefix(nonce_size)
        let tag = bytes.suffix(16)
        let body = bytes.subdata(in: nonce_size..<(bytes.count - 16))
        do {
            let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: body, tag: tag)
            return try AES.GCM.open(box, using: key, authenticating: codec._01035_be64(index) + file_id)
        } catch {
            throw vault_error.bad_data("block \(index) is damaged or from another vault")
        }
    }

    func _01042_clear_size(_ sealed: Int64) -> Int64 {
        let body = sealed - 18
        guard body > 0 else { return 0 }
        let full = body / Int64(sealed_block)
        let rest = body % Int64(sealed_block)
        return full * Int64(gcm_blocks.clear_block) + max(0, rest - Int64(nonce_size + 16))
    }

    func _01043_encrypt(read: (Int) throws -> Data, write: (Data) throws -> Void) throws {
        var index: UInt64 = 0
        var file_id: [UInt8] = []
        while true {
            let chunk = try read(gcm_blocks.clear_block)
            if chunk.isEmpty { break }
            if index == 0 {
                file_id = _01000_random(16)
                try write(Data([0, 2] + file_id))
            }
            try write(try _01040_seal(chunk, index: index, file_id: file_id))
            index += 1
            if chunk.count < gcm_blocks.clear_block { break }
        }
    }

    func _01044_decrypt(read: (Int) throws -> Data, write: (Data) throws -> Void) throws {
        let header = try read(18)
        if header.isEmpty { return }
        guard header.count == 18 else { throw vault_error.bad_data("file header cut short") }
        let bytes = Array(header)
        guard bytes[0] == 0, bytes[1] == 2 else { throw vault_error.bad_data("unknown file header version") }
        let file_id = Array(bytes[2..<18])
        var index: UInt64 = 0
        while true {
            let chunk = try read(sealed_block)
            if chunk.isEmpty { break }
            try write(try _01041_open(chunk, index: index, file_id: file_id))
            index += 1
            if chunk.count < sealed_block { break }
        }
    }

    static func _01045_reader(_ data: Data) -> (Int) throws -> Data {
        var offset = 0
        return { count in
            let end = min(data.count, offset + count)
            let part = data.subdata(in: (data.startIndex + offset)..<(data.startIndex + end))
            offset = end
            return part
        }
    }

    static func _01046_reader(_ handle: FileHandle) -> (Int) throws -> Data {
        return { count in
            var out = Data()
            while out.count < count {
                guard let part = try handle.read(upToCount: count - out.count), !part.isEmpty else { break }
                out.append(part)
            }
            return out
        }
    }

    func _01047_encrypt_data(_ data: Data) throws -> Data {
        var out = Data()
        try _01043_encrypt(read: gcm_blocks._01045_reader(data), write: { out.append($0) })
        return out
    }

    func _01048_decrypt_data(_ data: Data) throws -> Data {
        var out = Data()
        try _01044_decrypt(read: gcm_blocks._01045_reader(data), write: { out.append($0) })
        return out
    }

    func _01049_file(from src: URL, to dst: URL, encrypt: Bool) throws {
        let input = try FileHandle(forReadingFrom: src)
        defer { try? input.close() }
        FileManager.default.createFile(atPath: dst.path, contents: nil)
        let output = try FileHandle(forWritingTo: dst)
        defer { try? output.close() }
        let read = gcm_blocks._01046_reader(input)
        let write: (Data) throws -> Void = { try output.write(contentsOf: $0) }
        if encrypt {
            try _01043_encrypt(read: read, write: write)
        } else {
            try _01044_decrypt(read: read, write: write)
        }
    }
}
