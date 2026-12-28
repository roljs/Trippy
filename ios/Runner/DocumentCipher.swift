import CryptoKit
import Foundation

/// AES-256-GCM from CryptoKit for the saved copies of travel documents. The
/// result is the same as that of `DartCipher` in document_cipher.dart: 12 bytes
/// chosen anew each time, the encrypted data, and a 16-byte check.
enum DocumentCipher {
  static func seal(_ data: Data, key: Data, about: Data) throws -> Data {
    let box = try AES.GCM.seal(data, using: SymmetricKey(data: key), authenticating: about)
    // Always there with the usual 12 bytes at the start
    return box.combined!
  }

  /// Nil if it was changed, or belongs to another key or `about`
  static func open(_ data: Data, key: Data, about: Data) -> Data? {
    guard let box = try? AES.GCM.SealedBox(combined: data) else { return nil }
    return try? AES.GCM.open(box, using: SymmetricKey(data: key), authenticating: about)
  }
}
