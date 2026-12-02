import Foundation

public enum Domains {
    /// Extracts the domain from an address-ish value:
    /// `Alice <alice@example.com>`, `alice@example.com`, `bounce+x@mail.example.com` or a bare `example.com`.
    public static func domain(fromAddress value: String) -> String? {
        var address = value.trimmingCharacters(in: .whitespaces)
        if let open = address.lastIndex(of: "<") {
            let afterOpen = address[address.index(after: open)...]
            address = String(afterOpen.prefix { $0 != ">" })
        }
        let domainPart = address.split(separator: "@").last.map(String.init) ?? address
        let cleaned = domainPart
            .trimmingCharacters(in: CharacterSet(charactersIn: " \t<>\"'"))
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        guard !cleaned.isEmpty, cleaned.contains("."), !cleaned.contains(" ") else { return nil }
        return cleaned
    }

    /// Approximates the organizational domain (RFC 7489 §3.2) for relaxed alignment.
    ///
    /// Prototype heuristic: last two labels, or three for a handful of well-known multi-label
    /// public suffixes. A real implementation should use the Public Suffix List.
    public static func organizationalDomain(of domain: String) -> String {
        let labels = domain.lowercased().split(separator: ".").map(String.init)
        guard labels.count > 2 else { return labels.joined(separator: ".") }
        let lastTwo = labels.suffix(2).joined(separator: ".")
        let take = multiLabelSuffixes.contains(lastTwo) ? 3 : 2
        return labels.suffix(take).joined(separator: ".")
    }

    /// Relaxed DMARC alignment: same organizational domain.
    public static func isAligned(_ a: String?, with b: String?) -> Bool {
        guard let a, let b, !a.isEmpty, !b.isEmpty else { return false }
        return organizationalDomain(of: a) == organizationalDomain(of: b)
    }

    static let multiLabelSuffixes: Set<String> = [
        "co.at", "or.at", "ac.at", "gv.at",
        "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk", "ltd.uk", "plc.uk",
        "com.au", "net.au", "org.au", "edu.au", "gov.au",
        "co.nz", "org.nz", "co.jp", "ne.jp", "or.jp", "ac.jp",
        "com.br", "com.cn", "com.mx", "com.tr", "co.za", "co.in", "co.kr",
    ]
}
