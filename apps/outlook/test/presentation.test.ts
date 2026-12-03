import { describe, expect, it } from "vitest";
import type { AuthReport } from "../src/core";
import { INFO_BAR_MAX, describeSource, infoBarText, statusGlyph } from "../src/taskpane/presentation";

const base: AuthReport = {
  verdict: "verified",
  headline: "Sender verified · DMARC pass (example.com)",
  fromDomain: "example.com",
  authservID: "mx1.example.com",
  fromTrustedServer: true,
  dkim: [],
};

describe("presentation", () => {
  it("shows the headline for trusted results", () => {
    expect(infoBarText(base)).toBe("SenderSeal: Sender verified · DMARC pass (example.com)");
    expect(describeSource(base)).toBe("Checked by mx1.example.com (trusted)");
    expect(statusGlyph("failed")).toBe("✕");
  });

  it("flags results from a server that isn't trusted", () => {
    const report = { ...base, fromTrustedServer: false };
    expect(infoBarText(report)).toContain("not configured as trusted");
    expect(describeSource(report)).toBe("Checked by mx1.example.com, not configured as trusted");
  });

  it("names Exchange Online when there's no authserv-id", () => {
    const { authservID: _unused, ...rest } = base;
    const report: AuthReport = { ...rest, fromTrustedServer: false };
    expect(infoBarText(report)).toBe(
      "SenderSeal: Sender verified · DMARC pass (example.com) (source not configured as trusted)",
    );
    expect(describeSource(report)).toContain("Exchange Online");
  });

  it("keeps info bar text within Outlook's limit", () => {
    const report = { ...base, fromTrustedServer: false, headline: "x".repeat(200) };
    expect(infoBarText(report).length).toBe(INFO_BAR_MAX);
  });

  it("says nothing about the source when no results were found", () => {
    const report: AuthReport = { verdict: "unknown", headline: "No authentication results", fromTrustedServer: false, dkim: [] };
    expect(describeSource(report)).toBe("");
    expect(infoBarText(report)).toBe("SenderSeal: No authentication results");
  });
});
