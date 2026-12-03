import XCTest
@testable import SenderSealCore

final class AuthenticationResultsParserTests: XCTestCase {

    func testGmailStyleWithComments() throws {
        let value = """
        mx.google.com; dkim=pass header.i=@example.com header.s=mail2026 header.b=AbCdEf12; \
        spf=pass (google.com: domain of alice@example.com designates 203.0.113.5 as permitted sender) \
        smtp.mailfrom=alice@example.com; dmarc=pass (p=REJECT sp=REJECT dis=NONE) header.from=example.com
        """
        let ar = try XCTUnwrap(AuthenticationResultsParser.parse(value))
        XCTAssertEqual(ar.authservID, "mx.google.com")
        XCTAssertEqual(ar.results.map(\.method), ["dkim", "spf", "dmarc"])

        let dkim = try XCTUnwrap(ar.results(for: "dkim").first)
        XCTAssertEqual(dkim.result, "pass")
        XCTAssertEqual(dkim.property("header.i"), "@example.com")
        XCTAssertEqual(dkim.property("header.s"), "mail2026")

        let spf = try XCTUnwrap(ar.results(for: "spf").first)
        XCTAssertEqual(spf.property("smtp.mailfrom"), "alice@example.com")
        XCTAssertEqual(spf.comments.count, 1)

        let dmarc = try XCTUnwrap(ar.results(for: "dmarc").first)
        XCTAssertEqual(dmarc.comments, ["p=REJECT sp=REJECT dis=NONE"])
        XCTAssertEqual(Evaluator.dmarcPolicy(dmarc), "reject")
    }

    /// Real-world Fastmail header (from MailAuthInfoViewer issue #14), with many extension methods.
    func testFastmailStyleManyMethods() throws {
        let value = """
        phl-mx-01.messagingengine.com; x-csa=none; x-me-sender=none; \
        x-ptr=pass smtp.helo=rn2-txn-daspmsbadger08103.apple.com policy.ptr=rn2-txn-daspmsbadger08103.apple.com; \
        bimi=pass header.d=email.apple.com header.selector=default policy.authority=pass \
        policy.mark-type="Registered Mark" policy.authority-uri=https://www.apple.com/bimi/v2/apple.pem; \
        arc=none (no signatures found); dkim2=none (no signatures found); \
        dkim=pass (2048-bit rsa key sha256) header.d=email.apple.com header.i=@email.apple.com header.b=XyZ header.a=rsa-sha256 header.s=email0517 x-bits=2048; \
        dmarc=pass policy.published-domain-policy=reject policy.applied-disposition=none \
        policy.evaluated-disposition=none (p=reject,d=none,d.eval=none) policy.policy-from=p header.from=email.apple.com; \
        spf=pass smtp.mailfrom=bounce@email.apple.com smtp.helo=rn2-txn-daspmsbadger08103.apple.com
        """
        let ar = try XCTUnwrap(AuthenticationResultsParser.parse(value))
        XCTAssertEqual(ar.authservID, "phl-mx-01.messagingengine.com")

        let bimi = try XCTUnwrap(ar.results(for: "bimi").first)
        XCTAssertEqual(bimi.property("policy.mark-type"), "Registered Mark")
        XCTAssertEqual(bimi.property("policy.authority-uri"), "https://www.apple.com/bimi/v2/apple.pem")

        XCTAssertEqual(ar.results(for: "dkim").count, 1, "dkim2 must not be confused with dkim")
        XCTAssertEqual(ar.results(for: "dkim").first?.property("header.d"), "email.apple.com")
        XCTAssertEqual(ar.results(for: "arc").first?.result, "none")

        let dmarc = try XCTUnwrap(ar.results(for: "dmarc").first)
        XCTAssertEqual(Evaluator.dmarcPolicy(dmarc), "reject")
    }

    /// Microsoft 365 omits the authserv-id.
    func testMicrosoftWithoutAuthservID() throws {
        let value = """
        spf=pass (sender IP is 203.0.113.5) smtp.mailfrom=example.com; dkim=pass (signature was verified) \
        header.d=example.com;dmarc=pass action=none header.from=example.com;compauth=pass reason=100
        """
        let ar = try XCTUnwrap(AuthenticationResultsParser.parse(value))
        XCTAssertEqual(ar.authservID, "")
        XCTAssertEqual(ar.results.map(\.method), ["spf", "dkim", "dmarc", "compauth"])
        XCTAssertEqual(ar.results(for: "compauth").first?.reason, "100")
        XCTAssertEqual(ar.results(for: "dmarc").first?.property("header.from"), "example.com")
    }

    func testNoneAndVersion() throws {
        let ar = try XCTUnwrap(AuthenticationResultsParser.parse("example.org 1; none"))
        XCTAssertEqual(ar.authservID, "example.org")
        XCTAssertTrue(ar.results.isEmpty)
    }

    func testWhitespaceAroundEqualsQuotesAndMethodVersion() throws {
        let value = #"mx.example.com; dkim/1 = pass header.d = "example.com" header.s=(selector) s1; spf=FAIL smtp.mailfrom=a\@b"#
        let ar = try XCTUnwrap(AuthenticationResultsParser.parse(value))
        let dkim = try XCTUnwrap(ar.results(for: "dkim").first)
        XCTAssertEqual(dkim.version, "1")
        XCTAssertEqual(dkim.result, "pass")
        XCTAssertEqual(dkim.property("header.d"), "example.com")
        XCTAssertEqual(dkim.property("header.s"), "s1")
        XCTAssertEqual(dkim.comments, ["selector"])
        XCTAssertEqual(ar.results(for: "spf").first?.result, "fail")
    }

    func testNestedComment() {
        let segments = AuthenticationResultsParser.tokenize("a; spf=pass (outer (inner) text) smtp.mailfrom=x.org")
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[1].tokens, ["spf=pass", "smtp.mailfrom=x.org"])
        XCTAssertEqual(segments[1].comments, ["outer (inner) text"])
    }

    func testEmptyValue() {
        XCTAssertNil(AuthenticationResultsParser.parse(""))
        XCTAssertNil(AuthenticationResultsParser.parse("   "))
    }
}
