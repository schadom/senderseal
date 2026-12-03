// Runs every case from the repository's shared fixtures/expected-results.json,
// which the Swift core tests run as well (see spec/verdicts.md).
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { Evaluator } from "../src/core";

interface FixtureCase {
  file: string;
  description?: string;
  trustedAuthservIDs: string[];
  expect: {
    verdict: string;
    headline?: string;
    fromDomain?: string;
    fromTrustedServer?: boolean;
    authservID?: string | null;
  };
}

const fixturesDir = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..", "fixtures");
const manifest = JSON.parse(readFileSync(join(fixturesDir, "expected-results.json"), "utf8")) as {
  cases: FixtureCase[];
};

describe("shared fixtures", () => {
  it("has cases", () => {
    expect(manifest.cases.length).toBeGreaterThan(0);
  });

  for (const c of manifest.cases) {
    it(`${c.file}: ${c.description ?? ""}`, () => {
      // Outlook hands us the header block as a string; the body is cut off by the parser either way.
      const raw = readFileSync(join(fixturesDir, "eml", c.file), "utf8");
      const report = new Evaluator(c.trustedAuthservIDs).evaluateRaw(raw);

      expect(report.verdict).toBe(c.expect.verdict);
      if (c.expect.headline !== undefined) expect(report.headline).toBe(c.expect.headline);
      if (c.expect.fromDomain !== undefined) expect(report.fromDomain).toBe(c.expect.fromDomain);
      if (c.expect.fromTrustedServer !== undefined) {
        expect(report.fromTrustedServer).toBe(c.expect.fromTrustedServer);
      }
      if ("authservID" in c.expect) expect(report.authservID ?? null).toBe(c.expect.authservID);
    });
  }
});
