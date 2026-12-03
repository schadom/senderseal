import MailKit

/// Principal class of the Mail extension (see `NSExtensionPrincipalClass` in project.yml).
final class MailExtension: NSObject, MEExtension {
    func handlerForMessageSecurity() -> MEMessageSecurityHandler {
        SecurityHandler.shared
    }

    func handlerForMessageActions() -> MEMessageActionHandler {
        ActionHandler.shared
    }
}
