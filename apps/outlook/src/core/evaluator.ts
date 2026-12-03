// Port of SenderSealCore/Evaluator.swift. Keep both in step (see spec/verdicts.md).

import {
  type AuthenticationResults,
  type MethodResult,
  parseAuthenticationResults,
  property,
  resultsFor,
} from "./authenticationResults";
import { domainFromAddress, isAligned } from "./domains";
import { type MessageHeader, firstHeaderValue, headerValues, parseHeaders, trimWS } from "./headerParser";

export type Verdict = "verified" | "weak" | "failed" | "unknown";

export type CheckStatus =
  | "pass" | "fail" | "softfail" | "neutral" | "none" | "policy" | "temperror" | "permerror" | "other";

const KNOWN_STATUSES: ReadonlySet<string> = new Set([
  "pass", "fail", "softfail", "neutral", "none", "policy", "temperror", "permerror",
]);

function checkStatus(raw: string): CheckStatus {
  const lower = raw.toLowerCase();
  return KNOWN_STATUSES.has(lower) ? (lower as CheckStatus) : "other";
}

export interface SPFCheck {
  status: CheckStatus;
  rawResult: string;
  domain?: string;
  aligned: boolean;
}

export interface DKIMCheck {
  status: CheckStatus;
  rawResult: string;
  domain?: string;
  selector?: string;
  aligned: boolean;
}

export interface DMARCCheck {
  status: CheckStatus;
  rawResult: string;
  headerFrom?: string;
  policy?: string;
}

/** Everything the UI needs; same shape as the Swift `AuthReport`. */
export interface AuthReport {
  verdict: Verdict;
  headline: string;
  fromDomain?: string;
  /** Server whose results were used (undefined if none, or it had no id). */
  authservID?: string;
  /** True if a trusted list is configured and matched; false if the topmost header was used. */
  fromTrustedServer: boolean;
  spf?: SPFCheck;
  dkim: DKIMCheck[];
  dmarc?: DMARCCheck;
  arc?: string;
}

export class Evaluator {
  /**
   * authserv-ids of your own receiving servers, e.g. `mx1.example.com`.
   * An entry starting with "." matches any subdomain. If empty, the topmost
   * Authentication-Results header is used, which is spoofable.
   */
  readonly trustedAuthservIDs: string[];

  constructor(trustedAuthservIDs: string[] = []) {
    this.trustedAuthservIDs = trustedAuthservIDs
      .map((s) => trimWS(s).toLowerCase())
      .filter((s) => s !== "");
  }

  evaluateRaw(headerText: string): AuthReport {
    return this.evaluate(parseHeaders(headerText));
  }

  evaluate(headers: MessageHeader[]): AuthReport {
    const fromValue = firstHeaderValue(headers, "From");
    const fromDomain = fromValue !== undefined ? domainFromAddress(fromValue) : undefined;
    const parsed = headerValues(headers, "Authentication-Results")
      .map(parseAuthenticationResults)
      .filter((r): r is AuthenticationResults => r !== null);

    const chosen = this.trustedAuthservIDs.length === 0
      ? parsed[0]
      : parsed.find((ar) => this.isTrusted(ar.authservID));

    if (!chosen) {
      return {
        verdict: "unknown",
        headline: this.trustedAuthservIDs.length === 0 || parsed.length === 0
          ? "No authentication results"
          : "No results from a trusted server",
        ...(fromDomain !== undefined && { fromDomain }),
        fromTrustedServer: false,
        dkim: [],
      };
    }
    return this.report(chosen, fromDomain);
  }

  isTrusted(authservID: string): boolean {
    const id = authservID.toLowerCase();
    return this.trustedAuthservIDs.some((entry) => (entry.startsWith(".") ? id.endsWith(entry) : id === entry));
  }

  private report(ar: AuthenticationResults, headerFromDomain: string | undefined): AuthReport {
    const dmarcResult = resultsFor(ar, "dmarc")[0];
    const dmarc: DMARCCheck | undefined = dmarcResult && compact({
      status: checkStatus(dmarcResult.result),
      rawResult: dmarcResult.result,
      headerFrom: property(dmarcResult, "header.from")?.toLowerCase(),
      policy: dmarcPolicy(dmarcResult),
    });
    const fromDomain = headerFromDomain ?? dmarc?.headerFrom;

    const spfResult = resultsFor(ar, "spf")[0];
    let spf: SPFCheck | undefined;
    if (spfResult) {
      const source = property(spfResult, "smtp.mailfrom") ?? property(spfResult, "smtp.helo");
      const domain = source !== undefined ? domainFromAddress(source) : undefined;
      const status = checkStatus(spfResult.result);
      spf = compact({
        status, rawResult: spfResult.result, domain,
        aligned: status === "pass" && isAligned(domain, fromDomain),
      });
    }

    const dkim = resultsFor(ar, "dkim").map((r): DKIMCheck => {
      const headerI = property(r, "header.i");
      const domain = property(r, "header.d")?.toLowerCase()
        ?? (headerI !== undefined ? domainFromAddress(headerI) : undefined);
      const status = checkStatus(r.result);
      return compact({
        status, rawResult: r.result, domain,
        selector: property(r, "header.s"),
        aligned: status === "pass" && isAligned(domain, fromDomain),
      });
    });

    const arc = resultsFor(ar, "arc")[0]?.result;
    const [verdict, headline] = decideVerdict(spf, dkim, dmarc, fromDomain);

    return compact({
      verdict, headline, fromDomain,
      authservID: ar.authservID === "" ? undefined : ar.authservID,
      fromTrustedServer: this.trustedAuthservIDs.length > 0,
      spf, dkim, dmarc, arc,
    });
  }
}

export function decideVerdict(
  spf: SPFCheck | undefined,
  dkim: DKIMCheck[],
  dmarc: DMARCCheck | undefined,
  fromDomain: string | undefined,
): [Verdict, string] {
  const from = fromDomain ?? "unknown domain";

  if (dmarc?.status === "pass") return ["verified", `Sender verified · DMARC pass (${from})`];
  if (dmarc?.status === "fail") {
    const policy = dmarc.policy !== undefined ? ` (p=${dmarc.policy})` : "";
    return ["failed", `Sender not verified · DMARC fail${policy}`];
  }
  const aligned = dkim.find((d) => d.aligned);
  if (aligned) return ["verified", `Sender verified · DKIM signed by ${aligned.domain ?? from}`];
  if (spf?.aligned) return ["verified", `Sender verified · SPF pass for ${from}`];
  if (dkim.some((d) => d.status === "fail" || d.status === "permerror")) {
    return ["failed", "Authentication failed · invalid DKIM signature"];
  }
  if (spf?.status === "fail") return ["failed", `Authentication failed · SPF fail for ${spf.domain ?? from}`];
  const foreign = dkim.find((d) => d.status === "pass");
  if (foreign) return ["weak", `Signed by ${foreign.domain ?? "another domain"}, not by ${from}`];
  if (spf?.status === "pass") {
    return ["weak", `SPF pass for ${spf.domain ?? "another domain"}, not aligned with ${from}`];
  }
  return ["weak", "Sender not authenticated"];
}

/** DMARC policy from `policy.dmarc=` (RFC 8601 registry) or the common `(p=REJECT …)` comment. */
export function dmarcPolicy(r: MethodResult): string | undefined {
  const p = property(r, "policy.dmarc") ?? property(r, "policy.published-domain-policy");
  if (p !== undefined) return p.toLowerCase();
  for (const comment of r.comments) {
    for (const word of comment.split(/[ ,;]/)) {
      const lower = word.toLowerCase();
      if (lower.startsWith("p=")) return lower.slice(2);
    }
  }
  return undefined;
}

/** Drops keys whose value is undefined, so reports compare and serialize cleanly. */
function compact<T extends object>(obj: T): T {
  for (const key of Object.keys(obj) as (keyof T)[]) {
    if (obj[key] === undefined) delete obj[key];
  }
  return obj;
}
