import Foundation
import XCTest
@testable import SenderSealCore

/// Runs every case from the repository's shared `fixtures/expected-results.json`,
/// which the Outlook add-in's tests run as well (see `spec/verdicts.md`).
final class SharedFixtureTests: XCTestCase {

    private struct Manifest: Decodable {
        let cases: [Case]
    }

    private struct Case: Decodable {
        let file: String
        let trustedAuthservIDs: [String]
        let expect: Expectation
    }

    private struct Expectation: Decodable {
        let verdict: String
        let headline: String?
        let fromDomain: String?
        let fromTrustedServer: Bool?
        /// Absent: not checked. `null`: must be nil. String: must match.
        let authservID: String?
        let checksAuthservID: Bool

        private enum CodingKeys: String, CodingKey {
            case verdict, headline, fromDomain, fromTrustedServer, authservID
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            verdict = try c.decode(String.self, forKey: .verdict)
            headline = try c.decodeIfPresent(String.self, forKey: .headline)
            fromDomain = try c.decodeIfPresent(String.self, forKey: .fromDomain)
            fromTrustedServer = try c.decodeIfPresent(Bool.self, forKey: .fromTrustedServer)
            checksAuthservID = c.contains(.authservID)
            authservID = try c.decodeIfPresent(String.self, forKey: .authservID)
        }
    }

    /// Walks up from this source file to the directory that contains `fixtures/`.
    private func fixturesDirectory() throws -> URL {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<10 {
            let candidate = dir.appendingPathComponent("fixtures")
            if FileManager.default.fileExists(atPath: candidate.appendingPathComponent("expected-results.json").path) {
                return candidate
            }
            dir = dir.deletingLastPathComponent()
        }
        throw XCTSkip("Shared fixtures not found above \(#filePath)")
    }

    func testSharedFixtures() throws {
        let fixtures = try fixturesDirectory()
        let manifestData = try Data(contentsOf: fixtures.appendingPathComponent("expected-results.json"))
        let manifest = try JSONDecoder().decode(Manifest.self, from: manifestData)
        XCTAssertFalse(manifest.cases.isEmpty)

        for testCase in manifest.cases {
            let raw = try Data(contentsOf: fixtures.appendingPathComponent("eml").appendingPathComponent(testCase.file))
            let report = Evaluator(trustedAuthservIDs: testCase.trustedAuthservIDs).evaluate(messageData: raw)
            let expect = testCase.expect
            let name = testCase.file

            XCTAssertEqual(report.verdict.rawValue, expect.verdict, name)
            if let headline = expect.headline {
                XCTAssertEqual(report.headline, headline, name)
            }
            if let fromDomain = expect.fromDomain {
                XCTAssertEqual(report.fromDomain, fromDomain, name)
            }
            if let trusted = expect.fromTrustedServer {
                XCTAssertEqual(report.fromTrustedServer, trusted, name)
            }
            if expect.checksAuthservID {
                XCTAssertEqual(report.authservID, expect.authservID, name)
            }
        }
    }
}
