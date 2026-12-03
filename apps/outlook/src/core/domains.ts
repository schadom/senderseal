// Port of SenderSealCore/Domains.swift. Keep both in step (see spec/verdicts.md).

import { trimWS } from "./headerParser";

/**
 * Extracts the domain from an address-ish value:
 * `Alice <alice@example.com>`, `alice@example.com`, `bounce+x@mail.example.com` or a bare `example.com`.
 */
export function domainFromAddress(value: string): string | undefined {
  let address = trimWS(value);
  const open = address.lastIndexOf("<");
  if (open >= 0) {
    const afterOpen = address.slice(open + 1);
    const close = afterOpen.indexOf(">");
    address = close < 0 ? afterOpen : afterOpen.slice(0, close);
  }
  // Like Swift's split(separator:), which omits empty pieces.
  const parts = address.split("@").filter((p) => p !== "");
  const domainPart = parts.length > 0 ? parts[parts.length - 1]! : address;
  const cleaned = domainPart
    .replace(/^[ \t<>"']+|[ \t<>"']+$/g, "")
    .replace(/^\.+|\.+$/g, "")
    .toLowerCase();
  if (cleaned === "" || !cleaned.includes(".") || cleaned.includes(" ")) return undefined;
  return cleaned;
}

const MULTI_LABEL_SUFFIXES = new Set([
  "co.at", "or.at", "ac.at", "gv.at",
  "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk", "ltd.uk", "plc.uk",
  "com.au", "net.au", "org.au", "edu.au", "gov.au",
  "co.nz", "org.nz", "co.jp", "ne.jp", "or.jp", "ac.jp",
  "com.br", "com.cn", "com.mx", "com.tr", "co.za", "co.in", "co.kr",
]);

/**
 * Approximates the organizational domain (RFC 7489 §3.2) for relaxed alignment.
 * Prototype heuristic: last two labels, or three for a few multi-label public suffixes.
 */
export function organizationalDomain(domain: string): string {
  const labels = domain.toLowerCase().split(".").filter((l) => l !== "");
  if (labels.length <= 2) return labels.join(".");
  const lastTwo = labels.slice(-2).join(".");
  const take = MULTI_LABEL_SUFFIXES.has(lastTwo) ? 3 : 2;
  return labels.slice(-take).join(".");
}

/** Relaxed DMARC alignment: same organizational domain. */
export function isAligned(a: string | undefined, b: string | undefined): boolean {
  if (!a || !b) return false;
  return organizationalDomain(a) === organizationalDomain(b);
}
