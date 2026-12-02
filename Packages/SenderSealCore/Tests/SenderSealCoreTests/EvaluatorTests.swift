import XCTest
@testable import SenderSealCore

final class EvaluatorTests: XCTestCase {

    private func message(_ headerLines: [String]) -> Data {
        Data((headerLines.joined(separator: "\r\n") + "\r\n\r\nBody text\r\n").utf8)
    }

    func testHeaderUnfoldingAndBodyBoundary() {
        let raw = message([
            "Authentication-Results: mx1.example.com;",
            "\tdkim=pass header.d=example.com;",
            "  spf=pass smtp.mailfrom=example.com",
            "From: Alice Example <alice@example.com>",
            "Subject: Test",
        ])
        let headers = HeaderParser.parse(raw)
        XCTAssertEqual(headers.count, 3)
        XCTAssertEqual(headers[0].value,
                       "mx1.example.com; dkim=pass header.d=example.com; spf=pass smtp.mailfrom=example.com")
        XCTAssertNil(headers.firstValue(named: "Body text"))
    }

    func testVerifiedViaDMARC() {
        let raw = message([
            "Authentication-Results: mx1.example.com; dkim=pass header.d=example.com header.s=mail2026; spf=pass smtp.mailfrom=alice@example.com; dmarc=pass (p=reject) header.from=example.com",
            "From: Alice Example <alice@example.com>",
        ])
        let report = Evaluator(trustedAuthservIDs: ["mx1.example.com"]).evaluate(messageData: raw)
        XCTAssertEqual(report.verdict, .verified)
        XCTAssertTrue(report.fromTrustedServer)
        XCTAssertEqual(report.fromDomain, "example.com")
        XCTAssertEqual(report.dmarc?.policy, "reject")
        XCTAssertEqual(report.dkim.first?.selector, "mail2026")
        XCTAssertEqual(report.dkim.first?.aligned, true)
        XCTAssertEqual(report.spf?.aligned, true)
    }

    func testForgedHeaderFromUntrustedServerIsIgnored() {
        let raw = message([
            // Topmost: added by our own MX.
            "Authentication-Results: mx1.example.com; dkim=none; spf=fail smtp.mailfrom=paypal.com; dmarc=fail (p=reject) header.from=paypal.com",
            // Lower down: injected by the attacker before the message reached us.
            "Authentication-Results: mx.paypal.com; dkim=pass header.d=paypal.com; dmarc=pass header.from=paypal.com",
            "From: PayPal <service@paypal.com>",
        ])
        let report = Evaluator(trustedAuthservIDs: ["mx1.example.com"]).evaluate(messageData: raw)
        XCTAssertEqual(report.verdict, .failed)
        XCTAssertEqual(report.authservID, "mx1.example.com")
        XCTAssertEqual(report.headline, "Sender not verified · DMARC fail (p=reject)")
    }

    func testNoTrustedResults() {
        let raw = message([
            "Authentication-Results: evil.example; dmarc=pass header.from=bank.com",
            "From: bank@bank.com",
        ])
        let report = Evaluator(trustedAuthservIDs: ["mx1.example.com"]).evaluate(messageData: raw)
        XCTAssertEqual(report.verdict, .unknown)
        XCTAssertEqual(report.headline, "No results from a trusted server")
    }

    func testSubdomainTrustEntry() {
        let evaluator = Evaluator(trustedAuthservIDs: [" .Example.com "])
        XCTAssertTrue(evaluator.isTrusted("mx1.example.com"))
        XCTAssertFalse(evaluator.isTrusted("example.com.evil.net"))
    }

    func testDKIMPassButNotAligned() {
        let raw = message([
            "Authentication-Results: mx1.example.com; dkim=pass header.d=sendgrid.net; spf=pass smtp.mailfrom=bounces.sendgrid.net",
            "From: Newsletter <news@shop.example>",
        ])
        let report = Evaluator(trustedAuthservIDs: ["mx1.example.com"]).evaluate(messageData: raw)
        XCTAssertEqual(report.verdict, .weak)
        XCTAssertEqual(report.headline, "Signed by sendgrid.net, not by shop.example")
    }

    func testAlignedSubdomainWithoutDMARC() {
        let raw = message([
            "Authentication-Results: mx1.example.com; dkim=pass header.d=mail.shop.example",
            "From: shop <info@shop.example>",
        ])
        let report = Evaluator().evaluate(messageData: raw)
        XCTAssertEqual(report.verdict, .verified)
        XCTAssertFalse(report.fromTrustedServer, "no trusted list configured → topmost header, flagged as unverified source")
    }

    func testBrokenDKIMSignature() {
        let raw = message([
            "Authentication-Results: mx1.example.com; dkim=fail (body hash did not verify) header.d=shop.example",
            "From: info@shop.example",
        ])
        XCTAssertEqual(Evaluator().evaluate(messageData: raw).verdict, .failed)
    }

    func testNothingChecked() {
        let raw = message(["From: someone@example.com"])
        let report = Evaluator().evaluate(messageData: raw)
        XCTAssertEqual(report.verdict, .unknown)
        XCTAssertEqual(report.headline, "No authentication results")
    }

    func testReportRoundTripsAsContext() throws {
        let raw = message([
            "Authentication-Results: mx1.example.com; dkim=pass header.d=example.com; dmarc=pass header.from=example.com",
            "From: alice@example.com",
        ])
        let report = Evaluator().evaluate(messageData: raw)
        let decoded = try JSONDecoder().decode(AuthReport.self, from: JSONEncoder().encode(report))
        XCTAssertEqual(decoded, report)
    }
}

final class DomainsTests: XCTestCase {
    func testAddressExtraction() {
        XCTAssertEqual(Domains.domain(fromAddress: "Alice Example <alice@Example.COM>"), "example.com")
        XCTAssertEqual(Domains.domain(fromAddress: "\"a@b\" <x@real.example>"), "real.example")
        XCTAssertEqual(Domains.domain(fromAddress: "@example.com"), "example.com")
        XCTAssertEqual(Domains.domain(fromAddress: "example.com"), "example.com")
        XCTAssertNil(Domains.domain(fromAddress: "<>"))
    }

    func testOrganizationalDomain() {
        XCTAssertEqual(Domains.organizationalDomain(of: "mail.example.com"), "example.com")
        XCTAssertEqual(Domains.organizationalDomain(of: "news.shop.co.at"), "shop.co.at")
        XCTAssertTrue(Domains.isAligned("bounce.shop.co.uk", with: "shop.co.uk"))
        XCTAssertFalse(Domains.isAligned("other.co.uk", with: "shop.co.uk"))
    }

    func testSMIMEDetection() {
        let headers = [MessageHeader(name: "Content-Type",
                                     value: #"application/pkcs7-mime; name="smime.p7m"; smime-type=enveloped-data"#)]
        XCTAssertTrue(MessageClassifier.isCryptographicallyWrapped(headers))
        XCTAssertFalse(MessageClassifier.isCryptographicallyWrapped([MessageHeader(name: "Content-Type", value: "text/plain")]))
    }
}
