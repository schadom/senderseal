import Foundation

public enum Verdict: String, Codable, Sendable {
    /// DMARC pass, or SPF/DKIM pass aligned with the From domain.
    case verified
    /// Something passed, but not for the From domain (or nothing was checked at all).
    case weak
    /// DMARC fail, or SPF/DKIM explicitly failed.
    case failed
    /// No usable Authentication-Results from a trusted server.
    case unknown
}

public enum CheckStatus: String, Codable, Sendable {
    case pass, fail, softfail, neutral, none, policy, temperror, permerror, other

    init(_ raw: String) {
        self = CheckStatus(rawValue: raw.lowercased()) ?? .other
    }
}

public struct SPFCheck: Codable, Equatable, Sendable {
    public var status: CheckStatus
    public var rawResult: String
    public var domain: String?
    public var aligned: Bool
}

public struct DKIMCheck: Codable, Equatable, Sendable {
    public var status: CheckStatus
    public var rawResult: String
    public var domain: String?
    public var selector: String?
    public var aligned: Bool
}

public struct DMARCCheck: Codable, Equatable, Sendable {
    public var status: CheckStatus
    public var rawResult: String
    public var headerFrom: String?
    public var policy: String?
}

/// Everything the UI needs. Codable so it can travel as the `MEDecodedMessage` context.
public struct AuthReport: Codable, Equatable, Sendable {
    public var verdict: Verdict
    public var headline: String
    public var fromDomain: String?
    /// Server whose results were used (nil if none found).
    public var authservID: String?
    /// True if `authservID` matched the configured trusted list; false if we fell back to the topmost header.
    public var fromTrustedServer: Bool
    public var spf: SPFCheck?
    public var dkim: [DKIMCheck]
    public var dmarc: DMARCCheck?
    public var arc: String?
}

public struct Evaluator: Sendable {
    /// authserv-ids of your own receiving servers, e.g. `mx1.example.com`.
    /// An entry starting with "." matches any subdomain (".google.com").
    /// If empty, the topmost Authentication-Results header is used, which is spoofable.
    public var trustedAuthservIDs: [String]

    public init(trustedAuthservIDs: [String] = []) {
        self.trustedAuthservIDs = trustedAuthservIDs
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
    }

    public func evaluate(messageData: Data) -> AuthReport {
        evaluate(headers: HeaderParser.parse(messageData))
    }

    public func evaluate(headers: [MessageHeader]) -> AuthReport {
        let fromDomain = headers.firstValue(named: "From").flatMap(Domains.domain(fromAddress:))
        let parsed = headers.values(named: "Authentication-Results").compactMap(AuthenticationResultsParser.parse)

        let chosen: AuthenticationResults?
        if trustedAuthservIDs.isEmpty {
            chosen = parsed.first
        } else {
            chosen = parsed.first { isTrusted($0.authservID) }
        }

        guard let results = chosen else {
            return AuthReport(
                verdict: .unknown,
                headline: trustedAuthservIDs.isEmpty || parsed.isEmpty
                    ? "No authentication results"
                    : "No results from a trusted server",
                fromDomain: fromDomain, authservID: nil, fromTrustedServer: false,
                spf: nil, dkim: [], dmarc: nil, arc: nil)
        }

        return report(for: results, fromDomain: fromDomain)
    }

    func isTrusted(_ authservID: String) -> Bool {
        let id = authservID.lowercased()
        return trustedAuthservIDs.contains { entry in
            entry.hasPrefix(".") ? id.hasSuffix(entry) : id == entry
        }
    }

    // MARK: - Report

    private func report(for ar: AuthenticationResults, fromDomain headerFromDomain: String?) -> AuthReport {
        let dmarc = ar.results(for: "dmarc").first.map { r in
            DMARCCheck(status: CheckStatus(r.result), rawResult: r.result,
                       headerFrom: r.property("header.from")?.lowercased(),
                       policy: Self.dmarcPolicy(r))
        }
        let fromDomain = headerFromDomain ?? dmarc?.headerFrom

        let spf = ar.results(for: "spf").first.map { r -> SPFCheck in
            let domain = (r.property("smtp.mailfrom") ?? r.property("smtp.helo")).flatMap(Domains.domain(fromAddress:))
            let status = CheckStatus(r.result)
            return SPFCheck(status: status, rawResult: r.result, domain: domain,
                            aligned: status == .pass && Domains.isAligned(domain, with: fromDomain))
        }

        let dkim = ar.results(for: "dkim").map { r -> DKIMCheck in
            let domain = r.property("header.d")?.lowercased()
                ?? r.property("header.i").flatMap(Domains.domain(fromAddress:))
            let status = CheckStatus(r.result)
            return DKIMCheck(status: status, rawResult: r.result, domain: domain,
                             selector: r.property("header.s"),
                             aligned: status == .pass && Domains.isAligned(domain, with: fromDomain))
        }

        let arc = ar.results(for: "arc").first?.result

        let (verdict, headline) = Self.verdict(spf: spf, dkim: dkim, dmarc: dmarc, fromDomain: fromDomain)
        return AuthReport(verdict: verdict, headline: headline, fromDomain: fromDomain,
                          authservID: ar.authservID.isEmpty ? nil : ar.authservID,
                          fromTrustedServer: !trustedAuthservIDs.isEmpty,
                          spf: spf, dkim: dkim, dmarc: dmarc, arc: arc)
    }

    static func verdict(spf: SPFCheck?, dkim: [DKIMCheck], dmarc: DMARCCheck?,
                        fromDomain: String?) -> (Verdict, String) {
        let from = fromDomain ?? "unknown domain"

        if let dmarc, dmarc.status == .pass {
            return (.verified, "Sender verified · DMARC pass (\(from))")
        }
        if let dmarc, dmarc.status == .fail {
            let policy = dmarc.policy.map { " (p=\($0))" } ?? ""
            return (.failed, "Sender not verified · DMARC fail\(policy)")
        }
        if let aligned = dkim.first(where: \.aligned) {
            return (.verified, "Sender verified · DKIM signed by \(aligned.domain ?? from)")
        }
        if let spf, spf.aligned {
            return (.verified, "Sender verified · SPF pass for \(from)")
        }
        if dkim.contains(where: { $0.status == .fail || $0.status == .permerror }) {
            return (.failed, "Authentication failed · invalid DKIM signature")
        }
        if let spf, spf.status == .fail {
            return (.failed, "Authentication failed · SPF fail for \(spf.domain ?? from)")
        }
        if let foreign = dkim.first(where: { $0.status == .pass }) {
            return (.weak, "Signed by \(foreign.domain ?? "another domain"), not by \(from)")
        }
        if let spf, spf.status == .pass {
            return (.weak, "SPF pass for \(spf.domain ?? "another domain"), not aligned with \(from)")
        }
        return (.weak, "Sender not authenticated")
    }

    /// DMARC policy from `policy.dmarc=` (RFC 8601 registry) or the common `(p=REJECT …)` comment.
    static func dmarcPolicy(_ r: MethodResult) -> String? {
        if let p = r.property("policy.dmarc") ?? r.property("policy.published-domain-policy") {
            return p.lowercased()
        }
        for comment in r.comments {
            for word in comment.split(whereSeparator: { $0 == " " || $0 == "," || $0 == ";" }) {
                let lower = word.lowercased()
                if lower.hasPrefix("p=") { return String(lower.dropFirst(2)) }
            }
        }
        return nil
    }
}
