import Foundation

public enum MessageClassifier {
    /// True for S/MIME or PGP/MIME messages (signed or encrypted).
    ///
    /// SenderSeal leaves these alone by default so Mail's built-in S/MIME handling
    /// (and extensions like GPG Suite) keep working.
    public static func isCryptographicallyWrapped(_ headers: [MessageHeader]) -> Bool {
        guard let contentType = headers.firstValue(named: "Content-Type")?.lowercased() else { return false }
        return contentType.contains("application/pkcs7-mime")
            || contentType.contains("application/x-pkcs7-mime")
            || contentType.contains("multipart/signed")
            || contentType.contains("multipart/encrypted")
    }
}
