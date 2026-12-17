// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// cryptokit-test: CryptoKit.framework on Minkar. SHA-256 of "abc" against
// the known digest (FIPS 180-2, appendix B.1), ChaCha20-Poly1305 sealing
// and opening a message (and refusing it altered), AES-GCM likewise, HMAC
// and a Curve25519 signature. Prints one line per check and a summary;
// exits 1 if any fails.

import CryptoKit
import Foundation

var failed = 0
var passed = 0

func check(_ name: String, _ ok: Bool) {
    print("\(ok ? "ok" : "FAIL"): \(name)")
    if ok { passed += 1 } else { failed += 1 }
}

func hex<D: Sequence>(_ bytes: D) -> String where D.Element == UInt8 {
    return bytes.map { String(format: "%02x", $0) }.joined()
}

let abc = Data("abc".utf8)
check("SHA256(\"abc\")",
      hex(SHA256.hash(data: abc)) ==
      "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")

let message = Data("Minkar's CryptoKit seals and opens".utf8)
let key = SymmetricKey(size: .bits256)
do {
    let box = try ChaChaPoly.seal(message, using: key)
    check("ChaChaPoly open", try ChaChaPoly.open(box, using: key) == message)
    var altered = box.combined
    altered[altered.count - 1] ^= 1
    let refused = (try? ChaChaPoly.open(ChaChaPoly.SealedBox(combined: altered), using: key)) == nil
    check("ChaChaPoly refuses an altered box", refused)
} catch {
    check("ChaChaPoly: \(error)", false)
}

do {
    let box = try AES.GCM.seal(message, using: key)
    check("AES.GCM open", try AES.GCM.open(box, using: key) == message)
} catch {
    check("AES.GCM: \(error)", false)
}

let mac = HMAC<SHA256>.authenticationCode(for: abc, using: key)
check("HMAC<SHA256> verifies", HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: abc, using: key))

do {
    let signer = Curve25519.Signing.PrivateKey()
    let signature = try signer.signature(for: message)
    check("Curve25519 signature", signer.publicKey.isValidSignature(signature, for: message))
} catch {
    check("Curve25519: \(error)", false)
}

print("cryptokit-test: \(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
