// Checks ios/Runner/DocumentCipher.swift on a Mac, without a phone:
//
//   swiftc ios/Runner/DocumentCipher.swift tool/ios_cipher/main.swift -o /tmp/check && /tmp/check
import Foundation

func check(_ what: String, _ ok: Bool) {
  print("\(ok ? "ok" : "FAILED"): \(what)")
  if !ok { exit(1) }
}

let key = Data(0..<32)
let about = Data("t1~p1".utf8)
let plain = Data("specimen".utf8)
// Sealed by DartCipher; test/services/document_cipher_test.dart opens the same
let sample = Data(base64Encoded: "sIUoVRBmSq7ISaDbCh5hc3n2A3IHhY8pQhFwsL2QjxNtgLxz")!

check("opens the sample", DocumentCipher.open(sample, key: key, about: about) == plain)
let sealed = try DocumentCipher.seal(plain, key: key, about: about)
check("has the same layout", sealed.count == 12 + plain.count + 16)
check("opens what it sealed", DocumentCipher.open(sealed, key: key, about: about) == plain)
check("is new each time", try DocumentCipher.seal(plain, key: key, about: about) != sealed)
check("refuses another place",
  DocumentCipher.open(sealed, key: key, about: Data("t1~p2".utf8)) == nil)
check("refuses another key",
  DocumentCipher.open(sealed, key: Data(1..<33), about: about) == nil)
var changed = sealed
changed[13] ^= 1
check("refuses a changed copy", DocumentCipher.open(changed, key: key, about: about) == nil)
check("refuses half a copy", DocumentCipher.open(sealed.prefix(20), key: key, about: about) == nil)
