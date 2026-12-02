import MailKit
import SenderSealCore

/// Adds the SenderSeal banner above a message and supplies the details panel.
///
/// We use the message *security* hook only for its banner and view controller:
/// the message is passed through unchanged and we never sign or encrypt anything.
final class SecurityHandler: NSObject, MEMessageSecurityHandler {
    static let shared = SecurityHandler()

    // MARK: - MEMessageDecoder

    func decodedMessage(forMessageData data: Data) -> MEDecodedMessage? {
        let settings = Settings.current
        let headers = HeaderParser.parse(data)

        // Leave S/MIME and PGP messages to Mail (or other extensions) unless explicitly enabled.
        if !settings.bannerOnCryptoMessages, MessageClassifier.isCryptographicallyWrapped(headers) {
            return nil
        }

        let report = Evaluator(trustedAuthservIDs: settings.trustedAuthservIDs).evaluate(headers: headers)
        if report.verdict == .verified, !settings.showBannerForVerified {
            return nil
        }

        let banner = MEDecodedMessageBanner(
            title: "\(report.verdict.bannerGlyph) \(report.headline)",
            primaryActionTitle: "Details",
            dismissable: report.verdict == .verified || report.verdict == .unknown
        )
        let securityInfo = MEMessageSecurityInformation(
            signers: [], isEncrypted: false, signingError: nil, encryptionError: nil
        )
        return MEDecodedMessage(
            data: data,
            securityInformation: securityInfo,
            context: try? JSONEncoder().encode(report),
            banner: banner
        )
    }

    // MARK: - Views

    func extensionViewController(signers messageSigners: [MEMessageSigner]) -> MEExtensionViewController? {
        nil // we never report signers
    }

    func extensionViewController(messageContext context: Data) -> MEExtensionViewController? {
        DetailsViewController(context: context)
    }

    func primaryActionClicked(forMessageContext context: Data,
                              completionHandler: @escaping (MEExtensionViewController?) -> Void) {
        completionHandler(DetailsViewController(context: context))
    }

    // MARK: - MEMessageEncoder (required by the protocol; SenderSeal never encodes)

    func getEncodingStatus(for message: MEMessage, composeContext: MEComposeContext,
                           completionHandler: @escaping (MEOutgoingMessageEncodingStatus) -> Void) {
        completionHandler(MEOutgoingMessageEncodingStatus(
            canSign: false, canEncrypt: false, securityError: nil, addressesFailingEncryption: []
        ))
    }

    func encode(_ message: MEMessage, composeContext: MEComposeContext,
                completionHandler: @escaping (MEMessageEncodingResult) -> Void) {
        completionHandler(MEMessageEncodingResult(encodedMessage: nil, signingError: nil, encryptionError: nil))
    }
}
