# SenderSeal

Shows whether a message's sender is authenticated, using **SPF, DKIM and DMARC**, right in your mail client. SenderSeal reads the results from the `Authentication-Results` header that your own mail server adds, and only trusts that header when it comes from a server you configured.

> Status: **prototype**.

| Client | Folder | How it shows up |
|---|---|---|
| Apple Mail (macOS 13+) | [`apps/apple-mail`](apps/apple-mail) | MailKit extension: banner above each message, optional message-list colouring |
| Outlook (Windows, Mac, web) | [`apps/outlook`](apps/outlook) | Office web add-in: info bar above the message, pinnable task pane |

![SenderSeal banner and details panel in Apple Mail (mockup)](docs/screenshot.png)

## Repository layout

```
apps/
  apple-mail/        Swift: Xcode project (XcodeGen), MailKit extension, SenderSealCore package
  outlook/           TypeScript: Office add-in, manifest, core port, tests
spec/verdicts.md     how headers become a verdict, the contract both clients follow
fixtures/            shared test mails and the results both clients must produce
docs/                screenshots and the icon source
```

The two clients share no code (Swift vs. TypeScript), but they share the rules and the tests. Both test suites run every case in [`fixtures/expected-results.json`](fixtures/expected-results.json), so a change in how one client judges a message fails CI until the other matches. When you change a rule, update `spec/verdicts.md`, both implementations and the fixtures in the same commit.

## Verdicts

| Verdict | When |
|---|---|
| ✓ verified | `dmarc=pass`, or DKIM/SPF pass for a domain aligned with the From domain (relaxed alignment) |
| ⚠ weak | something passed, but for another domain, or nothing was checked |
| ✕ failed | `dmarc=fail`, an invalid DKIM signature, or `spf=fail` |
| ? unknown | no `Authentication-Results` from a trusted server |

Details, including the exact headlines, are in [`spec/verdicts.md`](spec/verdicts.md).

## CI

Each client has its own workflow, triggered only by changes to its folder or to `fixtures/`:

- `.github/workflows/apple-mail.yml`: Swift core tests on Linux, plus the app build on macOS.
- `.github/workflows/outlook.yml`: typecheck, tests and build of the add-in.
