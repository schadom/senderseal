import type { AuthReport, Verdict } from "../core";

/** Outlook rejects info bar messages longer than 150 characters. */
export const INFO_BAR_MAX = 150;

export function statusGlyph(verdict: Verdict): string {
  switch (verdict) {
    case "verified": return "✓";
    case "weak": return "⚠";
    case "failed": return "✕";
    case "unknown": return "?";
  }
}

export function infoBarText(report: AuthReport): string {
  let text = `SenderSeal: ${report.headline}`;
  if (!report.fromTrustedServer && report.authservID !== undefined) {
    text += ` (results from ${report.authservID}, not configured as trusted)`;
  } else if (!report.fromTrustedServer && report.verdict !== "unknown") {
    text += " (source not configured as trusted)";
  }
  return text.length > INFO_BAR_MAX ? text.slice(0, INFO_BAR_MAX - 1) + "…" : text;
}

export function describeSource(report: AuthReport): string {
  if (report.verdict === "unknown" && report.authservID === undefined && !report.fromTrustedServer) {
    return "";
  }
  const server = report.authservID ?? "a server without authserv-id (e.g. Exchange Online)";
  return report.fromTrustedServer
    ? `Checked by ${server} (trusted)`
    : `Checked by ${server}, not configured as trusted`;
}
