// Checks an update's EdDSA signature against the public key built into Verbly, the same check
// Sparkle makes before it installs an update. Used by scripts/make-appcast.sh.
//
//   xcrun swift scripts/verify-update-signature.swift <public key> <signature> <file>
import CryptoKit
import Foundation

let arguments = CommandLine.arguments.dropFirst()
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: verify-update-signature.swift <public key> <signature> <file>\n".utf8))
    exit(2)
}
let values = Array(arguments)

guard let keyData = Data(base64Encoded: values[0]),
      let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData) else {
    FileHandle.standardError.write(Data("error: SUPublicEDKey is not a valid EdDSA public key\n".utf8))
    exit(1)
}
guard let signature = Data(base64Encoded: values[1]) else {
    FileHandle.standardError.write(Data("error: the signature is not base64\n".utf8))
    exit(1)
}
guard let file = FileManager.default.contents(atPath: values[2]) else {
    FileHandle.standardError.write(Data("error: cannot read \(values[2])\n".utf8))
    exit(1)
}

if publicKey.isValidSignature(signature, for: file) {
    print("==> The update signature matches the app's public key")
} else {
    FileHandle.standardError.write(Data("""
        error: the update signature does not match SUPublicEDKey in the app.
        The private key (SPARKLE_PRIVATE_KEY or your keychain) is not the one that
        scripts/make-update-key.sh wrote into Verbly/Info.plist.

        """.utf8))
    exit(1)
}
