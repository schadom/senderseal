import MailKit
import SenderSealCore

/// Colours incoming messages in the message list based on their authentication verdict.
final class ActionHandler: NSObject, MEMessageActionHandler {
    static let shared = ActionHandler()

    /// Ask Mail to hand us these headers before `decideAction` is called.
    var requiredHeaders: [String] {
        ["Authentication-Results", "From", "Content-Type"]
    }

    func decideAction(for message: MEMessage,
                      completionHandler: @escaping (MEMessageActionDecision?) -> Void) {
        let settings = Settings.current
        guard settings.colorFailedMessages || settings.colorWeakMessages,
              let headerDict = message.headers else {
            completionHandler(nil)
            return
        }

        // Values per header name keep their top-to-bottom order, which is all the evaluator needs.
        let headers = headerDict.flatMap { name, values in
            values.map { MessageHeader(name: name, value: $0) }
        }
        let report = Evaluator(trustedAuthservIDs: settings.trustedAuthservIDs).evaluate(headers: headers)

        switch report.verdict {
        case .failed where settings.colorFailedMessages:
            completionHandler(.action(.setBackgroundColor(.red)))
        case .weak where settings.colorWeakMessages:
            completionHandler(.action(.setBackgroundColor(.yellow)))
        default:
            completionHandler(nil)
        }
    }
}
