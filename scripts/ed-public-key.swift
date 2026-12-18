// Print the base64 Ed25519 public key for a Sparkle private key (base64 seed) read from stdin.
import CryptoKit
import Foundation
let text = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
guard let seed = Data(base64Encoded: text), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed.prefix(32)) else {
    FileHandle.standardError.write(Data("not a Sparkle EdDSA private key\n".utf8)); exit(1)
}
print(key.publicKey.rawRepresentation.base64EncodedString())
