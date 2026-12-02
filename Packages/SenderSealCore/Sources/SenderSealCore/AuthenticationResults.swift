import Foundation

/// A parsed `Authentication-Results` header (RFC 8601).
public struct AuthenticationResults: Equatable, Sendable {
    /// Identifier of the server that performed the checks, e.g. `mx.google.com`.
    /// Empty for Microsoft 365, which omits it.
    public let authservID: String
    public let results: [MethodResult]

    public init(authservID: String, results: [MethodResult]) {
        self.authservID = authservID
        self.results = results
    }

    public func results(for method: String) -> [MethodResult] {
        let lowered = method.lowercased()
        return results.filter { $0.method == lowered }
    }
}

/// One `method=result` clause, e.g. `dkim=pass header.d=example.com header.s=sel1`.
public struct MethodResult: Equatable, Sendable {
    /// Lowercased method name: `spf`, `dkim`, `dmarc`, `arc`, …
    public let method: String
    public let version: String?
    /// Lowercased result: `pass`, `fail`, `softfail`, `none`, …
    public let result: String
    public let reason: String?
    /// Properties keyed by lowercased `ptype.property`, e.g. `header.d`, `smtp.mailfrom`.
    public let properties: [String: String]
    /// Text of any `( … )` comments inside the clause, e.g. `p=REJECT sp=REJECT dis=NONE`.
    public let comments: [String]

    public init(method: String, version: String? = nil, result: String, reason: String? = nil,
                properties: [String: String] = [:], comments: [String] = []) {
        self.method = method
        self.version = version
        self.result = result
        self.reason = reason
        self.properties = properties
        self.comments = comments
    }

    public func property(_ key: String) -> String? {
        properties[key.lowercased()]
    }
}

public enum AuthenticationResultsParser {
    public static func parse(_ value: String) -> AuthenticationResults? {
        let segments = tokenize(value)
        guard let first = segments.first else { return nil }

        var authservID = ""
        var resultSegments = Array(segments.dropFirst())

        if let head = first.tokens.first, head.contains("=") {
            // Microsoft 365 style: no authserv-id, the first segment already is a result.
            resultSegments.insert(first, at: 0)
        } else if let head = first.tokens.first {
            // Any further tokens in this segment are the optional version number; ignored.
            authservID = head.lowercased()
        } else {
            return nil
        }

        let results = resultSegments.compactMap(parseResult)
        return AuthenticationResults(authservID: authservID, results: results)
    }

    // MARK: - Result clause

    private static func parseResult(_ segment: Segment) -> MethodResult? {
        guard let head = segment.tokens.first,
              let eq = head.firstIndex(of: "=") else { return nil } // also skips "none"

        let methodPart = head[..<eq]
        let result = String(head[head.index(after: eq)...]).lowercased()
        guard !methodPart.isEmpty, !result.isEmpty else { return nil }

        let methodPieces = methodPart.split(separator: "/", maxSplits: 1)
        let method = methodPieces[0].trimmingCharacters(in: .whitespaces).lowercased()
        let version = methodPieces.count > 1 ? String(methodPieces[1]) : nil

        var reason: String?
        var properties: [String: String] = [:]
        for token in segment.tokens.dropFirst() {
            guard let tokenEq = token.firstIndex(of: "=") else { continue }
            let key = token[..<tokenEq].lowercased()
            let value = String(token[token.index(after: tokenEq)...])
            if key == "reason" {
                reason = reason ?? value
            } else if properties[key] == nil {
                properties[key] = value
            }
        }

        return MethodResult(method: method, version: version, result: result, reason: reason,
                            properties: properties, comments: segment.comments)
    }

    // MARK: - Tokenizer

    struct Segment: Equatable {
        var tokens: [String] = []
        var comments: [String] = []
    }

    /// Splits the header value into `;`-separated segments of whitespace-separated tokens.
    /// Handles quoted strings, (nested) comments, backslash escapes and optional whitespace around `=`.
    static func tokenize(_ input: String) -> [Segment] {
        var segments: [Segment] = []
        var segment = Segment()
        var token = ""
        var afterEquals = false   // swallow whitespace right after "=" ("header.d= example.com")

        func flushToken() {
            if !token.isEmpty { segment.tokens.append(token) }
            token = ""
            afterEquals = false
        }

        var chars = Array(input)[...]
        while let c = chars.popFirst() {
            switch c {
            case "(":
                // "header.s=(comment) value": keep the pending "key=" token open.
                if !afterEquals { flushToken() }
                var depth = 1
                var comment = ""
                while depth > 0, let n = chars.popFirst() {
                    if n == "\\", let escaped = chars.popFirst() {
                        comment.append(escaped)
                    } else if n == "(" {
                        depth += 1
                        comment.append(n)
                    } else if n == ")" {
                        depth -= 1
                        if depth > 0 { comment.append(n) }
                    } else {
                        comment.append(n)
                    }
                }
                let trimmed = comment.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { segment.comments.append(trimmed) }

            case "\"":
                afterEquals = false
                while let n = chars.popFirst(), n != "\"" {
                    if n == "\\", let escaped = chars.popFirst() {
                        token.append(escaped)
                    } else {
                        token.append(n)
                    }
                }

            case "=":
                // "dkim = pass": glue the "=" to the previous token.
                if token.isEmpty, let previous = segment.tokens.popLast() {
                    token = previous
                }
                token.append("=")
                afterEquals = true

            case ";":
                flushToken()
                segments.append(segment)
                segment = Segment()

            case " ", "\t", "\r", "\n", "\r\n":
                if !afterEquals { flushToken() }

            default:
                afterEquals = false
                token.append(c)
            }
        }
        flushToken()
        if !segment.tokens.isEmpty || !segment.comments.isEmpty { segments.append(segment) }
        return segments
    }
}
