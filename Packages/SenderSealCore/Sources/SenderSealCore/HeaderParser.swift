import Foundation

/// A single, unfolded RFC 5322 header field.
public struct MessageHeader: Equatable, Sendable {
    public let name: String
    public let value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

public enum HeaderParser {
    /// Parses the header block of a raw RFC 5322 message (everything before the first empty line).
    /// Header order is preserved: index 0 is the topmost header, i.e. the one added last in transit.
    public static func parse(_ data: Data) -> [MessageHeader] {
        let headerData = data.prefix(headerBlockLength(of: data))
        // Header fields should be 7-bit ASCII; decoding as UTF-8 never fails (invalid bytes become U+FFFD).
        return parse(String(decoding: headerData, as: UTF8.self))
    }

    public static func parse(_ text: String) -> [MessageHeader] {
        var headers: [MessageHeader] = []
        var currentName: String?
        var currentValue = ""

        func flush() {
            if let name = currentName {
                headers.append(MessageHeader(name: name, value: currentValue.trimmingCharacters(in: .whitespaces)))
            }
            currentName = nil
            currentValue = ""
        }

        // Note: in Swift "\r\n" is a single Character, so split on isNewline (matches CRLF, LF and CR).
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            if line.isEmpty { break } // end of header block

            if let first = line.first, first == " " || first == "\t" {
                // Folded continuation line (RFC 5322 §2.2.3): unfold into a single space.
                if currentName != nil {
                    currentValue += " " + line.trimmingCharacters(in: .whitespaces)
                }
                continue
            }

            flush()
            guard let colon = line.firstIndex(of: ":") else { continue } // e.g. mbox "From " line
            let name = line[..<colon].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, !name.contains(" ") else { continue }
            currentName = name
            currentValue = String(line[line.index(after: colon)...])
        }
        flush()
        return headers
    }

    /// Byte length of the header block, excluding the separating empty line.
    static func headerBlockLength(of data: Data) -> Int {
        let crlf = data.range(of: Data("\r\n\r\n".utf8))?.lowerBound
        let lf = data.range(of: Data("\n\n".utf8))?.lowerBound
        let candidates = [crlf, lf].compactMap { $0 }
        guard let end = candidates.min() else { return data.count }
        return data.distance(from: data.startIndex, to: end)
    }
}

public extension Array where Element == MessageHeader {
    /// All values of the header with the given name (case-insensitive), top to bottom.
    func values(named name: String) -> [String] {
        let lowered = name.lowercased()
        return filter { $0.name.lowercased() == lowered }.map(\.value)
    }

    func firstValue(named name: String) -> String? {
        values(named: name).first
    }
}
