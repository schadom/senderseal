import { type AuthReport, type CheckStatus, Evaluator, headerValues, parseHeaders } from "../core";
import { describeSource, infoBarText, statusGlyph } from "./presentation";

const SETTINGS_KEY = "trustedAuthservIDs";
const NOTIFICATION_KEY = "senderseal";

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;

Office.onReady((info) => {
  if (info.host !== Office.HostType.Outlook) {
    render(null, "Open this add-in from a message in Outlook.");
    return;
  }
  setupSettings();
  void refresh();
  // A pinned task pane stays open while the user clicks through messages.
  Office.context.mailbox.addHandlerAsync(Office.EventType.ItemChanged, () => void refresh());
});

function trustedList(): string[] {
  const stored = Office.context.roamingSettings.get(SETTINGS_KEY) as unknown;
  return Array.isArray(stored) ? stored.filter((s): s is string => typeof s === "string") : [];
}

function setupSettings() {
  const textarea = $<HTMLTextAreaElement>("trusted");
  const state = $<HTMLSpanElement>("save-state");
  const list = trustedList();
  textarea.value = list.join("\n");
  if (list.length === 0) $<HTMLDetailsElement>("settings").open = true;

  $<HTMLButtonElement>("save").addEventListener("click", () => {
    const entries = textarea.value.split(/[\s,]+/).map((s) => s.trim()).filter(Boolean);
    Office.context.roamingSettings.set(SETTINGS_KEY, entries);
    state.textContent = "Saving…";
    Office.context.roamingSettings.saveAsync((result) => {
      state.textContent = result.status === Office.AsyncResultStatus.Succeeded ? "Saved" : "Couldn't save. Try again.";
      void refresh();
    });
  });
}

async function refresh() {
  const item = Office.context.mailbox.item as Office.MessageRead | null | undefined;
  if (!item) {
    render(null, "Select a message.");
    return;
  }
  if (!Office.context.requirements.isSetSupported("Mailbox", "1.8")) {
    render(null, "This Outlook version can't read message headers (needs Mailbox 1.8).");
    return;
  }

  const itemId = item.itemId;
  let headerText: string;
  try {
    headerText = await getHeaders(item);
  } catch (error) {
    render(null, `Couldn't read headers: ${String(error)}`);
    return;
  }
  // The user may have moved on while we were waiting.
  if ((Office.context.mailbox.item as Office.MessageRead | null)?.itemId !== itemId) return;

  const headers = parseHeaders(headerText);
  const report = new Evaluator(trustedList()).evaluate(headers);
  render(report, undefined, headerValues(headers, "Authentication-Results"));
  showInfoBar(item, report);
}

function getHeaders(item: Office.MessageRead): Promise<string> {
  return new Promise((resolve, reject) => {
    item.getAllInternetHeadersAsync((result) => {
      if (result.status === Office.AsyncResultStatus.Succeeded) resolve(result.value);
      else reject(result.error?.message ?? "unknown error");
    });
  });
}

function showInfoBar(item: Office.MessageRead, report: AuthReport) {
  const failed = report.verdict === "failed";
  const message = infoBarText(report);
  const details: Office.NotificationMessageDetails = failed
    ? { type: Office.MailboxEnums.ItemNotificationMessageType.ErrorMessage, message }
    : {
        type: Office.MailboxEnums.ItemNotificationMessageType.InformationalMessage,
        message,
        icon: "Icon.16x16",
        persistent: false,
      };
  item.notificationMessages.replaceAsync(NOTIFICATION_KEY, details);
}

// MARK: - Rendering

function render(report: AuthReport | null, notice?: string, rawResults: string[] = []) {
  const status = $<HTMLElement>("status");
  const checks = $<HTMLElement>("checks");
  checks.replaceChildren();

  if (!report) {
    status.className = "status status--unknown";
    $("status-glyph").textContent = "?";
    $("status-headline").textContent = notice ?? "";
    $("status-source").textContent = "";
    $("raw-results").textContent = "–";
    return;
  }

  status.className = `status status--${report.verdict}`;
  $("status-glyph").textContent = statusGlyph(report.verdict);
  $("status-headline").textContent = report.headline;
  $("status-source").textContent = describeSource(report);

  if (report.dmarc) {
    const extra = [
      report.dmarc.headerFrom && `header.from=${report.dmarc.headerFrom}`,
      report.dmarc.policy && `p=${report.dmarc.policy}`,
    ].filter(Boolean).join(" · ");
    addCheck(checks, "DMARC", report.dmarc.status, report.dmarc.rawResult, extra);
  }
  for (const dkim of report.dkim) {
    const extra = [
      dkim.domain && `d=${dkim.domain}`,
      dkim.selector && `s=${dkim.selector}`,
      dkim.aligned ? "aligned" : "not aligned",
    ].filter(Boolean).join(" · ");
    addCheck(checks, "DKIM", dkim.status, dkim.rawResult, extra);
  }
  if (report.spf) {
    const extra = [report.spf.domain, report.spf.aligned ? "aligned" : "not aligned"].filter(Boolean).join(" · ");
    addCheck(checks, "SPF", report.spf.status, report.spf.rawResult, extra);
  }
  if (report.arc) addCheck(checks, "ARC", report.arc === "pass" ? "pass" : "other", report.arc, "");
  if (!report.dmarc && report.dkim.length === 0 && !report.spf) {
    addCheck(checks, "Checks", "none", "none", "No SPF, DKIM or DMARC results");
  }

  $("raw-results").textContent = rawResults.length > 0 ? rawResults.join("\n\n") : "–";
}

function addCheck(list: HTMLElement, name: string, status: CheckStatus, raw: string, detail: string) {
  const wrapper = document.createElement("div");
  wrapper.className = "check";

  const row = document.createElement("div");
  row.className = "check__row";
  const dt = document.createElement("dt");
  dt.className = "check__name";
  dt.textContent = name;
  const result = document.createElement("dd");
  result.style.margin = "0";
  result.className = status === "pass" ? "pass" : status === "fail" || status === "permerror" ? "fail" : "other";
  result.textContent = raw;
  row.append(dt, result);
  wrapper.append(row);

  if (detail) {
    const dd = document.createElement("dd");
    dd.className = "check__detail";
    dd.textContent = detail;
    wrapper.append(dd);
  }
  list.append(wrapper);
}
