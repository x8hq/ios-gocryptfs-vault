import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

struct vault_keys: Sendable {
    let content: gcm_blocks
    let names: aes_block
    let raw64: Bool
    let long_names: Bool
    let long_name_max: Int

    static let flags_default = ["HKDF", "GCMIV128", "DirIV", "EMENames", "LongNames", "Raw64"]
    static let flags_known: Set<String> = ["HKDF", "GCMIV128", "DirIV", "EMENames", "LongNames", "Raw64", "PlaintextNames", "AESSIV", "FIDO2", "XChaCha20Poly1305"]

    static func _01050_hkdf(_ key: [UInt8], _ info: String) -> [UInt8] {
        let out = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: key), salt: Data(),
                                         info: Data(info.utf8), outputByteCount: 32)
        return out.withUnsafeBytes { Array($0) }
    }

    static func _01051_password(_ password: String) -> [UInt8] {
        Array(password.utf8)
    }

    static func _01052_make(master: [UInt8], flags: Set<String>, long_name_max: Int) -> vault_keys {
        let hkdf = flags.contains("HKDF")
        let content_key = hkdf ? _01050_hkdf(master, "AES-GCM file content encryption") : master
        let name_key = hkdf ? _01050_hkdf(master, "EME filename encryption") : master
        return vault_keys(content: gcm_blocks(key: SymmetricKey(data: content_key), nonce_size: flags.contains("GCMIV128") ? 16 : 12),
                          names: aes_block(key: name_key),
                          raw64: flags.contains("Raw64"),
                          long_names: flags.contains("LongNames"),
                          long_name_max: long_name_max)
    }

    static func _01053_key_box(_ kek: [UInt8], hkdf: Bool, iv128: Bool) -> gcm_blocks {
        let key = hkdf ? _01050_hkdf(kek, "AES-GCM file content encryption") : kek
        return gcm_blocks(key: SymmetricKey(data: key), nonce_size: iv128 ? 16 : 12)
    }

    static func _01054_create(password: String) throws -> (config: String, keys: vault_keys) {
        let master = _01000_random(32)
        let salt = _01000_random(32)
        let kek = try scrypt._01024_derive(password: _01051_password(password), salt: salt, n: 65536, r: 8, p: 1, length: 32)
        let sealed = try _01053_key_box(kek, hkdf: true, iv128: true)._01040_seal(Data(master), index: 0, file_id: [])
        let flags = flags_default.map { "\t\t\"\($0)\"" }.joined(separator: ",\n")
        let config = """
        {
        \t"Creator": "ios-gocryptfs-vault 1.0",
        \t"EncryptedKey": "\(codec._01030_b64(Array(sealed)))",
        \t"ScryptObject": {
        \t\t"Salt": "\(codec._01030_b64(salt))",
        \t\t"N": 65536,
        \t\t"R": 8,
        \t\t"P": 1,
        \t\t"KeyLen": 32
        \t},
        \t"Version": 2,
        \t"FeatureFlags": [
        \(flags)
        \t]
        }

        """
        return (config, _01052_make(master: master, flags: Set(flags_default), long_name_max: 255))
    }

    static func _01055_unlock(config: Data, password: String) throws -> vault_keys {
        guard let root = try? JSONSerialization.jsonObject(with: config) as? [String: Any],
              let encrypted = (root["EncryptedKey"] as? String).flatMap(codec._01033_unb64),
              let scrypt_object = root["ScryptObject"] as? [String: Any],
              let salt = (scrypt_object["Salt"] as? String).flatMap(codec._01033_unb64),
              let n = scrypt_object["N"] as? Int,
              let r = scrypt_object["R"] as? Int,
              let p = scrypt_object["P"] as? Int,
              let key_length = scrypt_object["KeyLen"] as? Int
        else { throw vault_error.bad_vault("gocryptfs.conf is not readable") }
        guard (root["Version"] as? Int) == 2 else { throw vault_error.bad_vault("only gocryptfs config version 2 is supported") }
        let flags = Set(root["FeatureFlags"] as? [String] ?? [])
        if let unknown = flags.subtracting(flags_known).first { throw vault_error.bad_vault("unknown feature \(unknown)") }
        for missing in ["DirIV", "EMENames"] where !flags.contains(missing) {
            throw vault_error.bad_vault("vaults without \(missing) are not supported")
        }
        for unsupported in ["PlaintextNames", "AESSIV", "FIDO2", "XChaCha20Poly1305"] where flags.contains(unsupported) {
            throw vault_error.bad_vault("\(unsupported) vaults are not supported")
        }
        guard key_length == 32 else { throw vault_error.bad_vault("unsupported key length") }
        let kek = try scrypt._01024_derive(password: _01051_password(password), salt: salt, n: n, r: r, p: p, length: 32)
        let box = _01053_key_box(kek, hkdf: flags.contains("HKDF"), iv128: flags.contains("GCMIV128"))
        let master: Data
        do {
            master = try box._01041_open(Data(encrypted), index: 0, file_id: [])
        } catch {
            throw vault_error.bad_password
        }
        guard master.count == 32 else { throw vault_error.bad_vault("bad master key") }
        let long_max = root["LongNameMax"] as? Int ?? 255
        return _01052_make(master: Array(master), flags: flags, long_name_max: long_max > 0 ? long_max : 255)
    }

    func _01056_encrypt_name(_ name: String, iv: [UInt8]) throws -> String {
        let bytes = Array(name.utf8)
        guard !bytes.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\0") else {
            throw vault_error.name("\"\(name)\" is not a valid name")
        }
        let pad = 16 - bytes.count % 16
        let padded = bytes + [UInt8](repeating: UInt8(pad), count: pad)
        guard padded.count <= 2048 else { throw vault_error.name("name too long") }
        let sealed = eme._01012_transform(names, tweak: iv, padded, encrypt: true)
        return codec._01031_b64url(sealed, padded: !raw64)
    }

    func _01057_decrypt_name(_ encrypted: String, iv: [UInt8]) -> String? {
        guard let bytes = codec._01032_unb64url(encrypted, padded: !raw64), !bytes.isEmpty, bytes.count % 16 == 0,
              bytes.count <= 2048 else { return nil }
        let plain = eme._01012_transform(names, tweak: iv, bytes, encrypt: false)
        guard let pad = plain.last, pad >= 1, pad <= 16, Int(pad) <= plain.count,
              plain.suffix(Int(pad)).allSatisfy({ $0 == pad }) else { return nil }
        let name = String(decoding: plain.dropLast(Int(pad)), as: UTF8.self)
        guard !name.isEmpty, !name.contains("/"), name != ".", name != ".." else { return nil }
        return name
    }

    func _01058_long_name(_ encrypted: String) -> String {
        let hash = Array(SHA256.hash(data: Array(encrypted.utf8)))
        return "gocryptfs.longname." + codec._01031_b64url(hash, padded: !raw64)
    }
}
