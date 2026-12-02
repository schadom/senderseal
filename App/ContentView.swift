import SwiftUI
import SenderSealCore

struct ContentView: View {
    @State private var settings = Settings.current
    @State private var trustedText = Settings.current.trustedAuthservIDs.joined(separator: "\n")
    @State private var rawHeaders = ContentView.sampleHeaders

    var body: some View {
        HSplitView {
            settingsPane
                .frame(minWidth: 300, idealWidth: 320)
            playground
                .frame(minWidth: 380)
        }
        .onChange(of: settings) { newValue in newValue.save() }
        .onChange(of: trustedText) { newValue in
            settings.trustedAuthservIDs = newValue
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
    }

    // MARK: - Settings

    private var settingsPane: some View {
        Form {
            Section {
                Text("Enable SenderSeal in Mail → Settings → Extensions.")
                    .foregroundStyle(.secondary)
            }

            Section {
                TextEditor(text: $trustedText)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 80)
            } header: {
                Text("Trusted servers (authserv-id)")
            } footer: {
                Text("One per line, e.g. mx1.example.com or .google.com for any subdomain. Only Authentication-Results headers from these servers are used; anything else in a message can be forged by the sender. If empty, the topmost header is used.")
                    .foregroundStyle(.secondary)
            }

            Section("Banner") {
                Toggle("Show banner for verified senders", isOn: $settings.showBannerForVerified)
                Toggle("Show banner on S/MIME and PGP messages (experimental)", isOn: $settings.bannerOnCryptoMessages)
            }

            Section("Message list") {
                Toggle("Colour failed messages red", isOn: $settings.colorFailedMessages)
                Toggle("Colour unaligned or unauthenticated messages yellow", isOn: $settings.colorWeakMessages)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Header playground

    private var playground: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Test with raw headers")
                .font(.headline)
            Text("In Mail, choose View → Message → Raw Source, copy the headers and paste them here.")
                .foregroundStyle(.secondary)
            TextEditor(text: $rawHeaders)
                .font(.system(.caption, design: .monospaced))
                .frame(minHeight: 180)
                .border(Color.secondary.opacity(0.3))
            Divider()
            DetailsView(report: Evaluator(trustedAuthservIDs: settings.trustedAuthservIDs)
                .evaluate(headers: HeaderParser.parse(rawHeaders)))
            Spacer(minLength: 0)
        }
        .padding()
    }

    static let sampleHeaders = """
    Authentication-Results: mx1.example.com;
    \tdkim=pass header.d=example.com header.s=mail2026;
    \tspf=pass smtp.mailfrom=alice@example.com;
    \tdmarc=pass (p=reject) header.from=example.com
    From: Alice Example <alice@example.com>
    Subject: Test
    """
}
