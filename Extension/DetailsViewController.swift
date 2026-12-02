import AppKit
import MailKit
import SwiftUI
import SenderSealCore

/// Hosts the SwiftUI `DetailsView` inside Mail.
final class DetailsViewController: MEExtensionViewController {
    private let report: AuthReport?

    init(context: Data) {
        report = try? JSONDecoder().decode(AuthReport.self, from: context)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        let hosting = NSHostingView(rootView: DetailsView(report: report))
        view = hosting
        preferredContentSize = hosting.fittingSize
    }
}
