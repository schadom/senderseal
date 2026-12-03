// Port of SenderSealCore/HeaderParser.swift. Keep both in step (see spec/verdicts.md).

/** A single, unfolded RFC 5322 header field. */
export interface MessageHeader {
  name: string;
  value: string;
}

/** Trims spaces and tabs only, like Swift's `.whitespaces`. */
export function trimWS(s: string): string {
  return s.replace(/^[ \t]+|[ \t]+$/g, "");
}

/**
 * Parses an RFC 5322 header block (everything before the first empty line).
 * Order is preserved: index 0 is the topmost header, i.e. the one added last in transit.
 */
export function parseHeaders(text: string): MessageHeader[] {
  const headers: MessageHeader[] = [];
  let currentName: string | null = null;
  let currentValue = "";

  const flush = () => {
    if (currentName !== null) headers.push({ name: currentName, value: trimWS(currentValue) });
    currentName = null;
    currentValue = "";
  };

  for (const line of text.split(/\r\n|\n|\r/)) {
    if (line === "") break; // end of header block

    if (line[0] === " " || line[0] === "\t") {
      // Folded continuation line (RFC 5322 §2.2.3): unfold into a single space.
      if (currentName !== null) currentValue += " " + trimWS(line);
      continue;
    }

    flush();
    const colon = line.indexOf(":");
    if (colon < 0) continue; // e.g. mbox "From " line
    const name = trimWS(line.slice(0, colon));
    if (name === "" || name.includes(" ")) continue;
    currentName = name;
    currentValue = line.slice(colon + 1);
  }
  flush();
  return headers;
}

/** All values of the header with the given name (case-insensitive), top to bottom. */
export function headerValues(headers: MessageHeader[], name: string): string[] {
  const lowered = name.toLowerCase();
  return headers.filter((h) => h.name.toLowerCase() === lowered).map((h) => h.value);
}

export function firstHeaderValue(headers: MessageHeader[], name: string): string | undefined {
  return headerValues(headers, name)[0];
}
