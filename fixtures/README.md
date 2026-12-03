# Shared test fixtures

`eml/` holds test messages; `expected-results.json` says what each client must report for them, given the listed trusted authserv-ids. Both the Swift core tests and the Outlook add-in tests load every case, so the two implementations can't drift apart. The rules behind the expectations are in [`spec/verdicts.md`](../spec/verdicts.md).

Rules for new fixtures:

- Use only reserved domains (`example.com`, `example.org`, `example.net`, `*.example`, `*.test`) and documentation IP ranges (`192.0.2.0/24`, `198.51.100.0/24`, `203.0.113.0/24`). Never copy real mail from an inbox.
- Keep line endings as written: `.gitattributes` marks these files as binary-safe, and some fixtures use CRLF on purpose.
- In `expect`, only `verdict` is required. `headline`, `fromDomain`, `fromTrustedServer` and `authservID` are checked when present (`authservID: null` means no server was used, or it had no id).
