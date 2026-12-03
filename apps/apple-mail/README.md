# SenderSeal for Apple Mail

A MailKit extension for Apple Mail that shows whether a message's sender is authenticated, using **SPF, DKIM and DMARC**. It reads these results from the `Authentication-Results` header that your own mail server adds.

> Status: **prototype**. The parsing and evaluation logic is unit-tested. The extension works in Apple Mail 16.0.

![SenderSeal banner and details panel in Apple Mail (mockup)](../../docs/screenshot.png)

## What it does

- **Banner above each message**, such as `✓ Sender verified · DMARC pass (example.com)` or `⚠ Signed by sendgrid.net, not by shop.example`. Clicking **Details** opens a panel with SPF, DKIM (domain, selector, alignment), DMARC (policy), ARC and the server that did the checks.
- **Message-list colouring** (optional): red for DMARC/SPF/DKIM failures, yellow for authentication that isn't aligned with the From domain.
- **A companion app** where you configure your trusted servers and paste raw headers to test the evaluation live.

## How it decides

The full rules are in [`spec/verdicts.md`](../../spec/verdicts.md), shared with the Outlook add-in. In short:

| Verdict | When |
|---|---|
| ✓ verified | `dmarc=pass`, or DKIM/SPF pass for a domain aligned with the From domain (relaxed alignment) |
| ⚠ weak | something passed, but for another domain, or nothing was checked |
| ✕ failed | `dmarc=fail`, an invalid DKIM signature, or `spf=fail` |
| ? unknown | no `Authentication-Results` from a trusted server |

### Why "trusted servers" matters

Anyone can put an `Authentication-Results: mx.paypal.com; dmarc=pass` header into a message. SenderSeal therefore only uses the **topmost** header whose authserv-id is in your trusted list, which should be your own MX (for example `mx1.example.com`). If the list is empty, it falls back to the topmost header and marks the details as "not configured as trusted".

## Architecture

```
Packages/SenderSealCore     pure Swift, no Apple-only APIs, also runs on Linux
  HeaderParser                RFC 5322 header block, unfolding
  AuthenticationResults       RFC 8601 parser (comments, quotes, MS365 without authserv-id)
  Evaluator                   trust selection, alignment, verdict → AuthReport (Codable)
  Domains                     address parsing, organizational domain (heuristic)
Extension                   Mail extension
  SecurityHandler             MEMessageSecurityHandler → banner + details view
  ActionHandler               MEMessageActionHandler   → message-list colour
  DetailsViewController       hosts the SwiftUI DetailsView
App                         container app: settings + header playground
Shared                      Settings (App Group) and DetailsView, used by both targets
```

The `AuthReport` is JSON-encoded into the `MEDecodedMessage` context. That way the details view doesn't need to parse the message again.

## Build

Requires macOS 13+ and Xcode 15+. Run these from `apps/apple-mail/`.

```sh
brew install xcodegen
xcodegen generate
open SenderSeal.xcodeproj
```

1. Set your team in *Signing & Capabilities* for both targets (or `DEVELOPMENT_TEAM` in `project.yml`).
2. Run the **SenderSeal** scheme once and add your MX to the trusted servers.
3. In Mail, go to **Settings → Extensions** and enable SenderSeal.

The core tests run anywhere:

```sh
swift test --package-path Packages/SenderSealCore
```

## Known gaps and open questions

- **S/MIME and PGP messages are skipped by default.** It isn't clear yet how Mail resolves a security extension and its built-in S/MIME handling claiming the same message. There's an experimental toggle in the app to try it.
- **Banner styling is Mail's.** The status is carried by the glyph and text, and the colours only appear in the details view.
- **Organizational domain** uses a small hard-coded list of multi-label suffixes (`co.uk`, `co.at`, …). This should use the Public Suffix List.
- **`Info.plist` keys for the Mail extension** (`MEExtensionCapabilities`) were written from memory. If Mail doesn't list the extension, compare against Xcode's *Mail Extension* target template.
- The UI is English only. A German localization is still to do.
- Adding ARC evaluation would help with forwarded mail and mailing lists.

## Icon

The app and extension icon lives in `Shared/Assets.xcassets/AppIcon.appiconset`. Its source is the SVG in `docs/icon/icon-source.html` at the repository root: open it in a browser, export the 1024 px icon and resize it to the other sizes.
