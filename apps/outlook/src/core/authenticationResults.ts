// Port of SenderSealCore/AuthenticationResults.swift. Keep both in step (see spec/verdicts.md).

/** One `method=result` clause, e.g. `dkim=pass header.d=example.com header.s=sel1`. */
export interface MethodResult {
  /** Lowercased method name: `spf`, `dkim`, `dmarc`, `arc`, … */
  method: string;
  version?: string;
  /** Lowercased result: `pass`, `fail`, `softfail`, `none`, … */
  result: string;
  reason?: string;
  /** Properties keyed by lowercased `ptype.property`, e.g. `header.d`, `smtp.mailfrom`. */
  properties: Record<string, string>;
  /** Text of any `( … )` comments inside the clause. */
  comments: string[];
}

/** A parsed `Authentication-Results` header (RFC 8601). */
export interface AuthenticationResults {
  /** Server that performed the checks. Empty for Microsoft 365, which omits it. */
  authservID: string;
  results: MethodResult[];
}

export function resultsFor(ar: AuthenticationResults, method: string): MethodResult[] {
  const lowered = method.toLowerCase();
  return ar.results.filter((r) => r.method === lowered);
}

export function property(r: MethodResult, key: string): string | undefined {
  return Object.prototype.hasOwnProperty.call(r.properties, key.toLowerCase())
    ? r.properties[key.toLowerCase()]
    : undefined;
}

export interface Segment {
  tokens: string[];
  comments: string[];
}

export function parseAuthenticationResults(value: string): AuthenticationResults | null {
  const segments = tokenize(value);
  const first = segments[0];
  if (!first) return null;

  let authservID = "";
  const resultSegments = segments.slice(1);
  const head = first.tokens[0];

  if (head !== undefined && head.includes("=")) {
    // Microsoft 365 style: no authserv-id, the first segment already is a result.
    resultSegments.unshift(first);
  } else if (head !== undefined) {
    // Any further tokens in this segment are the optional version number; ignored.
    authservID = head.toLowerCase();
  } else {
    return null;
  }

  const results = resultSegments.map(parseResult).filter((r): r is MethodResult => r !== null);
  return { authservID, results };
}

function parseResult(segment: Segment): MethodResult | null {
  const head = segment.tokens[0];
  if (head === undefined) return null;
  const eq = head.indexOf("=");
  if (eq < 0) return null; // also skips "none"

  const methodPart = head.slice(0, eq);
  const result = head.slice(eq + 1).toLowerCase();
  if (methodPart === "" || result === "") return null;

  const slash = methodPart.indexOf("/");
  const method = trimSpaces(slash < 0 ? methodPart : methodPart.slice(0, slash)).toLowerCase();
  const versionPart = slash < 0 ? "" : methodPart.slice(slash + 1);
  const version = versionPart === "" ? undefined : versionPart;

  let reason: string | undefined;
  const properties: Record<string, string> = {};
  for (const token of segment.tokens.slice(1)) {
    const tokenEq = token.indexOf("=");
    if (tokenEq < 0) continue;
    const key = token.slice(0, tokenEq).toLowerCase();
    const val = token.slice(tokenEq + 1);
    if (key === "reason") {
      reason = reason ?? val;
    } else if (!Object.prototype.hasOwnProperty.call(properties, key)) {
      properties[key] = val;
    }
  }

  const out: MethodResult = { method, result, properties, comments: segment.comments };
  if (version !== undefined) out.version = version;
  if (reason !== undefined) out.reason = reason;
  return out;
}

function trimSpaces(s: string): string {
  return s.replace(/^[ \t]+|[ \t]+$/g, "");
}

/**
 * Splits the header value into `;`-separated segments of whitespace-separated tokens.
 * Handles quoted strings, (nested) comments, backslash escapes and optional whitespace around `=`.
 */
export function tokenize(input: string): Segment[] {
  const segments: Segment[] = [];
  let segment: Segment = { tokens: [], comments: [] };
  let token = "";
  let afterEquals = false; // swallow whitespace right after "=" ("header.d= example.com")

  const flushToken = () => {
    if (token !== "") segment.tokens.push(token);
    token = "";
    afterEquals = false;
  };

  const chars = Array.from(input);
  let i = 0;
  const next = (): string | undefined => (i < chars.length ? chars[i++] : undefined);

  let c: string | undefined;
  while ((c = next()) !== undefined) {
    switch (c) {
      case "(": {
        // "header.s=(comment) value": keep the pending "key=" token open.
        if (!afterEquals) flushToken();
        let depth = 1;
        let comment = "";
        let n: string | undefined;
        while (depth > 0 && (n = next()) !== undefined) {
          if (n === "\\") {
            const escaped = next();
            if (escaped !== undefined) comment += escaped;
          } else if (n === "(") {
            depth += 1;
            comment += n;
          } else if (n === ")") {
            depth -= 1;
            if (depth > 0) comment += n;
          } else {
            comment += n;
          }
        }
        const trimmed = trimSpaces(comment);
        if (trimmed !== "") segment.comments.push(trimmed);
        break;
      }
      case '"': {
        afterEquals = false;
        let n: string | undefined;
        while ((n = next()) !== undefined && n !== '"') {
          if (n === "\\") {
            const escaped = next();
            if (escaped !== undefined) token += escaped;
          } else {
            token += n;
          }
        }
        break;
      }
      case "=": {
        // "dkim = pass": glue the "=" to the previous token.
        if (token === "" && segment.tokens.length > 0) token = segment.tokens.pop()!;
        token += "=";
        afterEquals = true;
        break;
      }
      case ";":
        flushToken();
        segments.push(segment);
        segment = { tokens: [], comments: [] };
        break;
      case " ":
      case "\t":
      case "\r":
      case "\n":
        if (!afterEquals) flushToken();
        break;
      default:
        afterEquals = false;
        token += c;
    }
  }
  flushToken();
  if (segment.tokens.length > 0 || segment.comments.length > 0) segments.push(segment);
  return segments;
}
