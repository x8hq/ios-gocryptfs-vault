import Foundation
#if canImport(CryptoKit)
import CommonCrypto
import CryptoKit
#else
import Crypto
import _CryptoExtras
#endif

func _01000_random(_ count: Int) -> [UInt8] {
    var generator = SystemRandomNumberGenerator()
    return (0..<count).map { _ in UInt8.random(in: 0...255, using: &generator) }
}

final class aes_block: @unchecked Sendable {
    #if canImport(CommonCrypto)
    private var enc_ref: CCCryptorRef?
    private var dec_ref: CCCryptorRef?
    private let lock = NSLock()

    init(key: [UInt8]) {
        CCCryptorCreate(CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode),
                        key, key.count, nil, &enc_ref)
        CCCryptorCreate(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode),
                        key, key.count, nil, &dec_ref)
    }

    deinit {
        CCCryptorRelease(enc_ref)
        CCCryptorRelease(dec_ref)
    }

    func _01001_encrypt(_ block: [UInt8]) -> [UInt8] {
        lock.lock(); defer { lock.unlock() }
        var out = [UInt8](repeating: 0, count: 16)
        var moved = 0
        CCCryptorUpdate(enc_ref, block, 16, &out, 16, &moved)
        return out
    }

    func _01002_decrypt(_ block: [UInt8]) -> [UInt8] {
        lock.lock(); defer { lock.unlock() }
        var out = [UInt8](repeating: 0, count: 16)
        var moved = 0
        CCCryptorUpdate(dec_ref, block, 16, &out, 16, &moved)
        return out
    }
    #else
    private let key: SymmetricKey

    init(key: [UInt8]) { self.key = SymmetricKey(data: key) }

    func _01001_encrypt(_ block: [UInt8]) -> [UInt8] {
        var out = block
        try! AES.permute(&out, key: key)
        return out
    }

    func _01002_decrypt(_ block: [UInt8]) -> [UInt8] {
        var out = block
        try! AES.inversePermute(&out, key: key)
        return out
    }
    #endif
}

enum eme {
    static func _01010_double(_ b: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 16)
        out[0] = b[0] &<< 1
        if b[15] >= 128 { out[0] ^= 135 }
        for j in 1..<16 {
            out[j] = b[j] &<< 1
            if b[j - 1] >= 128 { out[j] &+= 1 }
        }
        return out
    }

    static func _01011_xor(_ a: [UInt8], _ b: [UInt8]) -> [UInt8] {
        var out = a
        for i in 0..<16 { out[i] ^= b[i] }
        return out
    }

    static func _01012_transform(_ cipher: aes_block, tweak: [UInt8], _ input: [UInt8], encrypt: Bool) -> [UInt8] {
        let m = input.count / 16
        precondition(tweak.count == 16 && input.count % 16 == 0 && m > 0 && m <= 128)
        let step: ([UInt8]) -> [UInt8] = encrypt ? cipher._01001_encrypt : cipher._01002_decrypt
        var table: [[UInt8]] = []
        var l = cipher._01001_encrypt([UInt8](repeating: 0, count: 16))
        for _ in 0..<m {
            l = _01010_double(l)
            table.append(l)
        }
        var c: [[UInt8]] = (0..<m).map { j in
            step(_01011_xor(Array(input[(j * 16)..<(j * 16 + 16)]), table[j]))
        }
        var mp = _01011_xor(c[0], tweak)
        for j in 1..<m { mp = _01011_xor(mp, c[j]) }
        let mc = step(mp)
        var mix = _01011_xor(mp, mc)
        for j in 1..<m {
            mix = _01010_double(mix)
            c[j] = _01011_xor(c[j], mix)
        }
        var ccc1 = _01011_xor(mc, tweak)
        for j in 1..<m { ccc1 = _01011_xor(ccc1, c[j]) }
        c[0] = ccc1
        var out: [UInt8] = []
        for j in 0..<m { out += _01011_xor(step(c[j]), table[j]) }
        return out
    }
}
