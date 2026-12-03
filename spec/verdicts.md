# SenderSeal verdict specification

Both clients (`apps/apple-mail`, `apps/outlook`) must turn the same message headers into the same report. This file is the contract; `fixtures/expected-results.json` is its executable form, and both test suites run every fixture in it.

When you change a rule here, change both implementations and add or update a fixture in the same commit.

## Input

The message's header block (everything before the first empty line), as delivered by the mail client:

- Apple Mail: raw message data from `MEMessage.rawData`.
- Outlook: `item.getAllInternetHeadersAsync()`.

Header parsing follows RFC 5322: lines are split on CRLF, LF or CR; continuation lines (starting with space or tab) are unfolded into a single space; order is preserved, so index 0 is the topmost header, the one added last in transit.

## Choosing which Authentication-Results to use

Settings: a list of trusted authserv-ids (case-insensitive, whitespace trimmed). An entry starting with `.` matches any id ending in it (`.example.com` matches `mx1.example.com`, not `example.com.evil.net`).

1. Parse every `Authentication-Results` header (RFC 8601). A header without an authserv-id, as Exchange Online writes it, has the authserv-id `""`.
2. If the trusted list is empty: use the topmost parsed header. The report's `fromTrustedServer` is `false`.
3. Otherwise: use the topmost header whose authserv-id is trusted. `fromTrustedServer` is `true`.
4. If nothing was chosen: verdict `unknown`, headline `No authentication results` when the list is empty or there is no parsable header at all, otherwise `No results from a trusted server`.

Headers below the chosen one are ignored. Anyone can add a header claiming `dmarc=pass` before the message reaches your own server.

## Per-method results

- **From domain**: domain of the `From` header; if missing, `header.from` of the DMARC result.
- **SPF**: first `spf` result. Domain from `smtp.mailfrom`, else `smtp.helo`. Aligned if it passed and the domain is aligned with the From domain.
- **DKIM**: every `dkim` result (not `dkim2` etc.). Domain from `header.d`, else the domain of `header.i`. Selector from `header.s`. Aligned if it passed and the domain is aligned.
- **DMARC**: first `dmarc` result. Policy from `policy.dmarc` or `policy.published-domain-policy`, else from a `p=` word inside a comment such as `(p=REJECT sp=REJECT dis=NONE)`. Lowercased.
- **ARC**: result of the first `arc` result, shown only.

Alignment is relaxed alignment (RFC 7489 §3.1): same organizational domain. The organizational domain is the last two labels, or three if the last two are a known multi-label suffix (`co.uk`, `co.at`, …; see the list in both `Domains` implementations). This is a heuristic until both clients use the Public Suffix List.

## Verdict

The first matching rule wins. `<from>` is the From domain or `unknown domain`.

| # | Condition | Verdict | Headline |
|---|---|---|---|
| 1 | DMARC `pass` | verified | `Sender verified · DMARC pass (<from>)` |
| 2 | DMARC `fail` | failed | `Sender not verified · DMARC fail` + ` (p=<policy>)` if known |
| 3 | an aligned DKIM pass | verified | `Sender verified · DKIM signed by <dkim domain>` |
| 4 | aligned SPF pass | verified | `Sender verified · SPF pass for <from>` |
| 5 | any DKIM `fail` or `permerror` | failed | `Authentication failed · invalid DKIM signature` |
| 6 | SPF `fail` | failed | `Authentication failed · SPF fail for <spf domain or from>` |
| 7 | any DKIM `pass` (not aligned) | weak | `Signed by <dkim domain>, not by <from>` |
| 8 | SPF `pass` (not aligned) | weak | `SPF pass for <spf domain>, not aligned with <from>` |
| 9 | otherwise | weak | `Sender not authenticated` |

## Display

| Verdict | Apple Mail | Outlook |
|---|---|---|
| verified | banner with ✓, green in details | informational info bar, green task pane header |
| weak | banner with ⚠, optional yellow list colour | informational info bar, yellow task pane header |
| failed | banner with ✕, optional red list colour | error info bar, red task pane header |
| unknown | banner with ? | informational info bar, grey task pane header |

When `fromTrustedServer` is `false` but results were used, the details must say that the source is not configured as trusted.
