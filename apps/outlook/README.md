# SenderSeal for Outlook

An Outlook web add-in that shows whether a message's sender is authenticated (SPF, DKIM, DMARC). It is the Outlook counterpart of the Apple Mail extension and follows the same rules ([`spec/verdicts.md`](../../spec/verdicts.md)).

> Status: **prototype**. The core logic passes the shared fixtures and runs in a mocked task pane; it hasn't been tested inside a real Outlook client yet.

![SenderSeal task pane (rendered with a mocked Office.js)](../../docs/outlook-taskpane.png)

## What it does

- **Info bar above the message**, such as `SenderSeal: Sender verified · DMARC pass (example.com)`. Failures use Outlook's error style.
- **Task pane** with the verdict, SPF, DKIM (domain, selector, alignment) and DMARC (policy), the raw `Authentication-Results` it used, and the trusted-server settings. Pin it, and it updates as you move between messages.
- **Trusted servers** are stored in the add-in's roaming settings, so they follow your mailbox across devices.

It runs only when the user opens it from the ribbon (or has the pane pinned). Outlook has no read-mode event that would let it run automatically on every message, and add-ins can't draw icons in the message list.

## Supported clients

One add-in package runs in classic Outlook on Windows, new Outlook on Windows, Outlook on Mac and Outlook on the web. It needs **Mailbox requirement set 1.8** for `getAllInternetHeadersAsync`.

Outlook add-ins are available for Microsoft 365, Exchange and Outlook.com mailboxes. **Plain IMAP/POP accounts usually don't get add-ins** in classic Outlook or Outlook for Mac. New Outlook for Windows syncs IMAP accounts through Microsoft's cloud and may show it; test before relying on that.

## Exchange Online and trusted servers

Exchange Online writes its `Authentication-Results` header without an authserv-id. SenderSeal parses that fine, but such a header can't be matched by a trusted-server entry. In a Microsoft 365 mailbox, either:

- leave the trusted list empty: the topmost header (Exchange Online's) is used, and the pane says the source isn't configured as trusted; or
- if your own MX sits in front of Exchange and adds its own header, enter that server's authserv-id.

A proper option to trust Exchange Online's header is an open question for the spec, because it affects both clients.

## Develop

Requires Node.js 20+.

```sh
cd apps/outlook
npm install
npm run certs        # once: create and trust the localhost dev certificate
npm run dev          # build, watch, serve on https://localhost:3000
npm run sideload     # in another terminal: sideload manifest.xml into Outlook desktop
```

Other scripts: `npm test`, `npm run typecheck`, `npm run build`, `npm run validate` (needs internet access to Microsoft's validation service), `npm run unsideload`.

To sideload by hand instead, add `manifest.xml` in Outlook under **Get Add-ins → My add-ins → Add a custom add-in → Add from file** (or at `https://aka.ms/olksideload` for Outlook on the web and new Outlook).

The manifest points at `https://localhost:3000`. For a hosted deployment, replace the URLs in `manifest.xml` and serve `dist/` from that host.

## Layout

```
manifest.xml               add-in only XML manifest (read-mode button, pinnable task pane)
src/core/                  TypeScript port of SenderSealCore: header parser, RFC 8601 parser, domains, evaluator
src/taskpane/              task pane UI, info bar, roaming settings
src/commands/commands.html FunctionFile the manifest requires (no function commands yet)
test/                      core tests (ported from Swift), shared fixtures, presentation
scripts/                   esbuild bundle, HTTPS dev server
```

## Known gaps

- **Not yet run in a real Outlook client.** The manifest is well-formed and follows Microsoft's template, but hasn't passed Microsoft's online validator in CI.
- **No own DKIM verification.** Like the Apple Mail version, it trusts the receiving server's results. Verifying signatures itself would need `getAsFileAsync` (Mailbox 1.14) for the raw message and DNS-over-HTTPS for the keys.
- **No message-list markers.** Setting Outlook categories ("Verified", "Auth failed") would need `ReadWriteItem` permission and only works for messages already opened.
- **Organizational domain** uses the same small suffix list as the Swift core instead of the Public Suffix List.
