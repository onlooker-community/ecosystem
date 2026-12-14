/**
 * Secret redaction for event payloads (ONL-348).
 *
 * The shared event log used to store every Bash command, WebFetch URL and
 * prompt excerpt exactly as typed, so a token pasted into a command stayed on
 * disk. buildCanonicalEvent now runs every payload through redactPayload
 * before the event exists.
 *
 * The patterns are not written here. They live in onlooker-secret-patterns.json
 * beside this file, which the python lib lineage, historian and customs vendor
 * also reads, so the four agree on what a secret is. test/node/onlooker-redact
 * holds this algorithm to the python one's output, count included.
 *
 * Zero dependencies, like the emitter that imports it (see ADR-005 for why).
 *
 * FAILS CLOSED. A missing or malformed table throws, and the emitter writes no
 * event rather than an unredacted one. That inverts ADR-005's fail-open rule
 * for this one failure, deliberately: ADR-007 records why.
 */
import { readFileSync } from 'node:fs';

const DEFAULT_TABLE = new URL('./onlooker-secret-patterns.json', import.meta.url);

const cache = new Map();

// `u` so that `i` folds case the way python's re does for str patterns:
// without it JS misses "ſecret=" (U+017F) and a Kelvin-sign "TOKEN=", which
// the python consumers catch.
function compile(entry) {
  return new RegExp(entry.pattern, `gu${entry.flags === 'i' ? 'i' : ''}`);
}

/** Load and compile the pattern table, once per path per process. Throws on a missing or invalid file. */
export function loadSecretPatterns(path = DEFAULT_TABLE) {
  const key = String(path);
  if (!cache.has(key)) {
    const table = JSON.parse(readFileSync(path, 'utf8'));
    if (typeof table.placeholder !== 'string' || !Array.isArray(table.tokens) || !table.kv) {
      throw new Error(`onlooker-redact: malformed pattern table at ${key}`);
    }
    cache.set(key, {
      placeholder: table.placeholder,
      tokens: table.tokens.map(compile),
      kv: compile(table.kv),
    });
  }
  return cache.get(key);
}

// A scheme followed by "://", with no whitespace anywhere. WHATWG parsing alone
// is too generous: it accepts "node:fs" and "tmux:new-session", which would put
// the encoded placeholder into ordinary commands.
const URL_SHAPE = /^[A-Za-z][A-Za-z0-9+.-]*:\/\/\S+$/;

function isUrl(text) {
  if (!URL_SHAPE.test(text)) return false;
  // `new URL` rather than URL.canParse: canParse arrived in Node 18.17 and
  // package.json allows any 18, and a throw here would drop the event.
  try {
    new URL(text);
    return true;
  } catch {
    return false;
  }
}

/**
 * Redact one string. Same algorithm as the python lib: each token pattern in
 * table order, then the KEY=value pattern keeping its key and separator.
 *
 * A KV match counts only when it changes the text. A pair whose value is
 * already the placeholder matches again and rewrites to itself, and counting
 * it would report clean text as redacted.
 *
 * In a URL the placeholder is percent-encoded, because tool.web.fetch.url is
 * format "uri" and the brackets would fail validation.
 */
export function redactString(text, patterns = loadSecretPatterns()) {
  const placeholder = isUrl(text) ? encodeURIComponent(patterns.placeholder) : patterns.placeholder;
  let out = text;
  let count = 0;
  for (const pattern of patterns.tokens) {
    out = out.replace(pattern, () => {
      count += 1;
      return placeholder;
    });
  }
  out = out.replace(patterns.kv, (match, prefix) => {
    const replacement = prefix + placeholder;
    if (replacement !== match) count += 1;
    return replacement;
  });
  return { text: out, count };
}

/**
 * Redact every string leaf of a payload, at any depth. Returns a copy; the
 * input is not touched. Object keys are never redacted or consulted, so an
 * opaque value whose only clue is the key it sits under is not caught.
 */
export function redactPayload(payload, patterns = loadSecretPatterns()) {
  let count = 0;
  const walk = (value) => {
    if (typeof value === 'string') {
      const result = redactString(value, patterns);
      count += result.count;
      return result.text;
    }
    if (Array.isArray(value)) return value.map(walk);
    if (value !== null && typeof value === 'object') {
      return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, walk(v)]));
    }
    return value;
  };
  return { payload: walk(payload), count };
}

/**
 * Redact one stored JSONL line of the event log. Returns {line, count}; the
 * line comes back unchanged when nothing matched. Shared by the secret scrub
 * and the log rotation, which re-reads every line it moves into a segment.
 */
export function redactEventLine(line, patterns = loadSecretPatterns()) {
  let parsed;
  try {
    parsed = JSON.parse(line);
  } catch {
    // A torn line (ONL-301) is text, not JSON: redact it as text and otherwise
    // leave it as it was. A torn line can hold a secret as well as any other.
    const { text, count } = redactString(line, patterns);
    return { line: text, count };
  }
  if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed) && 'payload' in parsed) {
    const { payload, count } = redactPayload(parsed.payload, patterns);
    if (count === 0) return { line, count };
    return { line: JSON.stringify({ ...parsed, payload, redacted: true }), count };
  }
  // Valid JSON that is not an event. Redacted as a value, never as raw text:
  // compact JSON has no spaces, so the KV pattern's \S+ would run through the
  // rest of the line and cut it off.
  const { payload, count } = redactPayload(parsed, patterns);
  return { line: count === 0 ? line : JSON.stringify(payload), count };
}
