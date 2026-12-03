// Ports of the Swift unit tests in apps/apple-mail/Packages/SenderSealCore/Tests.
import { describe, expect, it } from "vitest";
import {
  Evaluator,
  dmarcPolicy,
  domainFromAddress,
  firstHeaderValue,
  isAligned,
  organizationalDomain,
  parseAuthenticationResults,
  parseHeaders,
  property,
  resultsFor,
  tokenize,
} from "../src/core";

const message = (lines: string[]) => lines.join("\r\n") + "\r\n\r\nBody text\r\n";

describe("Authentication-Results parser", () => {
  it("parses Gmail style with comments", () => {
    const ar = parseAuthenticationResults(
      "mx.google.com; dkim=pass header.i=@example.com header.s=mail2026 header.b=AbCdEf12; " +
        "spf=pass (google.com: domain of alice@example.com designates 203.0.113.5 as permitted sender) " +
        "smtp.mailfrom=alice@example.com; dmarc=pass (p=REJECT sp=REJECT dis=NONE) header.from=example.com",
    )!;
    expect(ar.authservID).toBe("mx.google.com");
    expect(ar.results.map((r) => r.method)).toEqual(["dkim", "spf", "dmarc"]);
    const dkim = resultsFor(ar, "dkim")[0]!;
    expect(dkim.result).toBe("pass");
    expect(property(dkim, "header.i")).toBe("@example.com");
    expect(property(dkim, "header.s")).toBe("mail2026");
    const spf = resultsFor(ar, "spf")[0]!;
    expect(property(spf, "smtp.mailfrom")).toBe("alice@example.com");
    expect(spf.comments.length).toBe(1);
    const dmarc = resultsFor(ar, "dmarc")[0]!;
    expect(dmarc.comments).toEqual(["p=REJECT sp=REJECT dis=NONE"]);
    expect(dmarcPolicy(dmarc)).toBe("reject");
  });

  it("parses many extension methods (Fastmail style)", () => {
    const ar = parseAuthenticationResults(
      "phl-mx-01.messagingengine.com; x-csa=none; x-me-sender=none; " +
        "x-ptr=pass smtp.helo=rn2-txn.apple.com policy.ptr=rn2-txn.apple.com; " +
        'bimi=pass header.d=email.apple.com header.selector=default policy.authority=pass ' +
        'policy.mark-type="Registered Mark" policy.authority-uri=https://www.apple.com/bimi/v2/apple.pem; ' +
        "arc=none (no signatures found); dkim2=none (no signatures found); " +
        "dkim=pass (2048-bit rsa key sha256) header.d=email.apple.com header.i=@email.apple.com header.b=XyZ header.a=rsa-sha256 header.s=email0517 x-bits=2048; " +
        "dmarc=pass policy.published-domain-policy=reject policy.applied-disposition=none " +
        "policy.evaluated-disposition=none (p=reject,d=none,d.eval=none) policy.policy-from=p header.from=email.apple.com; " +
        "spf=pass smtp.mailfrom=bounce@email.apple.com smtp.helo=rn2-txn.apple.com",
    )!;
    expect(ar.authservID).toBe("phl-mx-01.messagingengine.com");
    const bimi = resultsFor(ar, "bimi")[0]!;
    expect(property(bimi, "policy.mark-type")).toBe("Registered Mark");
    expect(property(bimi, "policy.authority-uri")).toBe("https://www.apple.com/bimi/v2/apple.pem");
    expect(resultsFor(ar, "dkim").length).toBe(1);
    expect(property(resultsFor(ar, "dkim")[0]!, "header.d")).toBe("email.apple.com");
    expect(resultsFor(ar, "arc")[0]!.result).toBe("none");
    expect(dmarcPolicy(resultsFor(ar, "dmarc")[0]!)).toBe("reject");
  });

  it("handles Microsoft 365 without authserv-id", () => {
    const ar = parseAuthenticationResults(
      "spf=pass (sender IP is 203.0.113.5) smtp.mailfrom=example.com; dkim=pass (signature was verified) " +
        "header.d=example.com;dmarc=pass action=none header.from=example.com;compauth=pass reason=100",
    )!;
    expect(ar.authservID).toBe("");
    expect(ar.results.map((r) => r.method)).toEqual(["spf", "dkim", "dmarc", "compauth"]);
    expect(resultsFor(ar, "compauth")[0]!.reason).toBe("100");
    expect(property(resultsFor(ar, "dmarc")[0]!, "header.from")).toBe("example.com");
  });

  it("handles none and a version number", () => {
    const ar = parseAuthenticationResults("example.org 1; none")!;
    expect(ar.authservID).toBe("example.org");
    expect(ar.results).toEqual([]);
  });

  it("handles whitespace around =, quotes and method versions", () => {
    const ar = parseAuthenticationResults(
      String.raw`mx.example.com; dkim/1 = pass header.d = "example.com" header.s=(selector) s1; spf=FAIL smtp.mailfrom=a\@b`,
    )!;
    const dkim = resultsFor(ar, "dkim")[0]!;
    expect(dkim.version).toBe("1");
    expect(dkim.result).toBe("pass");
    expect(property(dkim, "header.d")).toBe("example.com");
    expect(property(dkim, "header.s")).toBe("s1");
    expect(dkim.comments).toEqual(["selector"]);
    expect(resultsFor(ar, "spf")[0]!.result).toBe("fail");
  });

  it("handles nested comments", () => {
    const segments = tokenize("a; spf=pass (outer (inner) text) smtp.mailfrom=x.org");
    expect(segments.length).toBe(2);
    expect(segments[1]!.tokens).toEqual(["spf=pass", "smtp.mailfrom=x.org"]);
    expect(segments[1]!.comments).toEqual(["outer (inner) text"]);
  });

  it("returns null for empty values", () => {
    expect(parseAuthenticationResults("")).toBeNull();
    expect(parseAuthenticationResults("   ")).toBeNull();
  });
});

describe("Evaluator", () => {
  it("unfolds headers and stops at the body", () => {
    const headers = parseHeaders(
      message([
        "Authentication-Results: mx1.example.com;",
        "\tdkim=pass header.d=example.com;",
        "  spf=pass smtp.mailfrom=example.com",
        "From: Alice Example <alice@example.com>",
        "Subject: Test",
      ]),
    );
    expect(headers.length).toBe(3);
    expect(headers[0]!.value).toBe(
      "mx1.example.com; dkim=pass header.d=example.com; spf=pass smtp.mailfrom=example.com",
    );
    expect(firstHeaderValue(headers, "Body text")).toBeUndefined();
  });

  it("verifies via DMARC", () => {
    const report = new Evaluator(["mx1.example.com"]).evaluateRaw(
      message([
        "Authentication-Results: mx1.example.com; dkim=pass header.d=example.com header.s=mail2026; spf=pass smtp.mailfrom=alice@example.com; dmarc=pass (p=reject) header.from=example.com",
        "From: Alice Example <alice@example.com>",
      ]),
    );
    expect(report.verdict).toBe("verified");
    expect(report.fromTrustedServer).toBe(true);
    expect(report.fromDomain).toBe("example.com");
    expect(report.dmarc?.policy).toBe("reject");
    expect(report.dkim[0]?.selector).toBe("mail2026");
    expect(report.dkim[0]?.aligned).toBe(true);
    expect(report.spf?.aligned).toBe(true);
  });

  it("matches subdomain trust entries", () => {
    const evaluator = new Evaluator([" .Example.com "]);
    expect(evaluator.isTrusted("mx1.example.com")).toBe(true);
    expect(evaluator.isTrusted("example.com.evil.net")).toBe(false);
  });

  it("survives a JSON round trip (stored in roaming settings / passed to the UI)", () => {
    const report = new Evaluator().evaluateRaw(
      message([
        "Authentication-Results: mx1.example.com; dkim=pass header.d=example.com; dmarc=pass header.from=example.com",
        "From: alice@example.com",
      ]),
    );
    expect(JSON.parse(JSON.stringify(report))).toEqual(report);
  });
});

describe("Domains", () => {
  it("extracts address domains", () => {
    expect(domainFromAddress("Alice Example <alice@Example.COM>")).toBe("example.com");
    expect(domainFromAddress('"a@b" <x@real.example>')).toBe("real.example");
    expect(domainFromAddress("@example.com")).toBe("example.com");
    expect(domainFromAddress("example.com")).toBe("example.com");
    expect(domainFromAddress("<>")).toBeUndefined();
  });

  it("computes organizational domains", () => {
    expect(organizationalDomain("mail.example.com")).toBe("example.com");
    expect(organizationalDomain("news.shop.co.at")).toBe("shop.co.at");
    expect(isAligned("bounce.shop.co.uk", "shop.co.uk")).toBe(true);
    expect(isAligned("other.co.uk", "shop.co.uk")).toBe(false);
  });
});
