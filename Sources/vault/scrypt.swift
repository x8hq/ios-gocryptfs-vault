import Foundation
#if canImport(CryptoKit)
import CommonCrypto
import CryptoKit
#else
import Crypto
import _CryptoExtras
#endif

enum scrypt {
    static func _01020_pbkdf2(_ password: [UInt8], _ salt: [UInt8], _ length: Int) -> [UInt8] {
        let key = SymmetricKey(data: password)
        var out: [UInt8] = []
        var index: UInt32 = 1
        while out.count < length {
            var mac = HMAC<SHA256>(key: key)
            mac.update(data: salt)
            mac.update(data: codec._01034_be32(index))
            out += Array(mac.finalize())
            index += 1
        }
        return Array(out[0..<length])
    }

    @inline(__always)
    static func _01021_rotl(_ a: UInt32, _ b: UInt32) -> UInt32 { (a << b) | (a >> (32 - b)) }

    static func _01022_salsa8(_ s: UnsafeMutablePointer<UInt32>, _ w: UnsafeMutablePointer<UInt32>) {
        for i in 0..<16 { w[i] = s[i] }
        for _ in 0..<4 {
            w[4] ^= _01021_rotl(w[0] &+ w[12], 7); w[8] ^= _01021_rotl(w[4] &+ w[0], 9)
            w[12] ^= _01021_rotl(w[8] &+ w[4], 13); w[0] ^= _01021_rotl(w[12] &+ w[8], 18)
            w[9] ^= _01021_rotl(w[5] &+ w[1], 7); w[13] ^= _01021_rotl(w[9] &+ w[5], 9)
            w[1] ^= _01021_rotl(w[13] &+ w[9], 13); w[5] ^= _01021_rotl(w[1] &+ w[13], 18)
            w[14] ^= _01021_rotl(w[10] &+ w[6], 7); w[2] ^= _01021_rotl(w[14] &+ w[10], 9)
            w[6] ^= _01021_rotl(w[2] &+ w[14], 13); w[10] ^= _01021_rotl(w[6] &+ w[2], 18)
            w[3] ^= _01021_rotl(w[15] &+ w[11], 7); w[7] ^= _01021_rotl(w[3] &+ w[15], 9)
            w[11] ^= _01021_rotl(w[7] &+ w[3], 13); w[15] ^= _01021_rotl(w[11] &+ w[7], 18)
            w[1] ^= _01021_rotl(w[0] &+ w[3], 7); w[2] ^= _01021_rotl(w[1] &+ w[0], 9)
            w[3] ^= _01021_rotl(w[2] &+ w[1], 13); w[0] ^= _01021_rotl(w[3] &+ w[2], 18)
            w[6] ^= _01021_rotl(w[5] &+ w[4], 7); w[7] ^= _01021_rotl(w[6] &+ w[5], 9)
            w[4] ^= _01021_rotl(w[7] &+ w[6], 13); w[5] ^= _01021_rotl(w[4] &+ w[7], 18)
            w[11] ^= _01021_rotl(w[10] &+ w[9], 7); w[8] ^= _01021_rotl(w[11] &+ w[10], 9)
            w[9] ^= _01021_rotl(w[8] &+ w[11], 13); w[10] ^= _01021_rotl(w[9] &+ w[8], 18)
            w[12] ^= _01021_rotl(w[15] &+ w[14], 7); w[13] ^= _01021_rotl(w[12] &+ w[15], 9)
            w[14] ^= _01021_rotl(w[13] &+ w[12], 13); w[15] ^= _01021_rotl(w[14] &+ w[13], 18)
        }
        for i in 0..<16 { s[i] = s[i] &+ w[i] }
    }

    static func _01023_block_mix(_ b: UnsafeMutablePointer<UInt32>, _ y: UnsafeMutablePointer<UInt32>,
                                 _ x: UnsafeMutablePointer<UInt32>, _ w: UnsafeMutablePointer<UInt32>, _ r: Int) {
        x.update(from: b + (2 * r - 1) * 16, count: 16)
        for i in 0..<(2 * r) {
            for k in 0..<16 { x[k] ^= b[i * 16 + k] }
            _01022_salsa8(x, w)
            let dest = (i % 2 == 0) ? (i / 2) * 16 : (r + i / 2) * 16
            (y + dest).update(from: x, count: 16)
        }
    }

    static func _01024_derive(password: [UInt8], salt: [UInt8], n: Int, r: Int, p: Int, length: Int) throws -> [UInt8] {
        guard n > 1, n & (n - 1) == 0, r > 0, p > 0, n <= 1 << 20, r <= 32, p <= 16 else {
            throw vault_error.bad_vault("unsupported scrypt settings")
        }
        let words = 32 * r
        var b = _01020_pbkdf2(password, salt, p * 128 * r)
        let v = UnsafeMutablePointer<UInt32>.allocate(capacity: words * n)
        let x = UnsafeMutablePointer<UInt32>.allocate(capacity: words)
        let y = UnsafeMutablePointer<UInt32>.allocate(capacity: words)
        let t = UnsafeMutablePointer<UInt32>.allocate(capacity: 16)
        let w = UnsafeMutablePointer<UInt32>.allocate(capacity: 16)
        defer {
            v.update(repeating: 0, count: words * n)
            x.update(repeating: 0, count: words)
            y.update(repeating: 0, count: words)
            v.deallocate(); x.deallocate(); y.deallocate(); t.deallocate(); w.deallocate()
        }
        for block in 0..<p {
            let base = block * 128 * r
            for k in 0..<words {
                let o = base + k * 4
                x[k] = UInt32(b[o]) | UInt32(b[o + 1]) << 8 | UInt32(b[o + 2]) << 16 | UInt32(b[o + 3]) << 24
            }
            for i in 0..<n {
                (v + i * words).update(from: x, count: words)
                _01023_block_mix(x, y, t, w, r)
                x.update(from: y, count: words)
            }
            for _ in 0..<n {
                let j = Int(x[(2 * r - 1) * 16] & UInt32(n - 1))
                let row = v + j * words
                for k in 0..<words { x[k] ^= row[k] }
                _01023_block_mix(x, y, t, w, r)
                x.update(from: y, count: words)
            }
            for k in 0..<words {
                let o = base + k * 4
                b[o] = UInt8(x[k] & 0xFF)
                b[o + 1] = UInt8((x[k] >> 8) & 0xFF)
                b[o + 2] = UInt8((x[k] >> 16) & 0xFF)
                b[o + 3] = UInt8(x[k] >> 24)
            }
        }
        return _01020_pbkdf2(password, b, length)
    }
}
