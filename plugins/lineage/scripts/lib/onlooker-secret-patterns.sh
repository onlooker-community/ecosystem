#!/usr/bin/env bash
# Secret-shaped redaction, shared by every plugin that stores agent text.
#
# One copy, because two copies diverged: lineage carried a bare `sk-` pattern
# and a KV pattern accepting `:` and quotes, historian carried neither, and
# historian is the plugin that stores whole session transcripts. Two shapes
# reached disk verbatim for as long as both copies existed (ONL-167).
#
# The patterns themselves live in onlooker-secret-patterns.json beside this
# file, vendored with it. The event emitter (onlooker-redact.mjs) reads the
# same table, so the shell lib, its python, and the JS redactor share one list.
#
# Conservative by design: false positives are acceptable, false negatives are
# the failure mode that matters. Bearer matches case-insensitively on the
# scheme name because RFC 6750 defines it that way and both cases occur.
#
# BATCH INTERFACE, deliberately. A per-string helper would cost one python3
# start per call, and historian's largest session on the machine this was
# measured on holds 243 chunks against a ~21ms python3 start - about 5.1s
# inside a SessionEnd hook whose default abort window is 1.5s. One call
# handles the whole batch whatever its size.
#
# Usage: onlooker_redact_secrets '<json array of strings>'
#   stdout: JSON array of {"redacted": string, "count": integer}, element i
#           corresponding to input element i.
#
# Takes no enable/disable flag: a caller that does not want redaction does not
# call it, which keeps that branch in the caller rather than in here.
#
# FAILS CLOSED. If python3 is missing or errors, stdout is empty and no raw
# input text escapes. A redactor that failed open would be the leak it exists
# to prevent.
#
# DETECTION reads the same table. onlooker_detect_secrets reports which kinds a
# string holds, for customs, which pairs a kind with the hosts that issued it.
# It substitutes as it goes, in table order, so an Anthropic key is
# anthropic_key and never openai_key too, and a bearer whose value is a GitHub
# token is a github_token. KV_PATTERN is redaction-only and never a kind:
# "max_output_tokens: 192" matches it, which costs a placeholder in a stored
# transcript but would cost a permission prompt in a gate.
#
# Usage: onlooker_detect_secrets '<json array of strings>'
#   stdout: JSON array of {"kinds": [string, ...]}, element i for input i.

_onlooker_secret_patterns_run() {
	local mode="$1"
	local inputs="${2:-[]}"
	# Beside this file, wherever it is vendored. The emitter's JS redactor
	# reads the same file, so the two cannot drift (ONL-348).
	local table
	table="$(dirname "${BASH_SOURCE[0]}")/onlooker-secret-patterns.json"

	python3 - "$mode" "$inputs" "$table" <<'PY'
import json, re, sys

mode = sys.argv[1]
inputs = json.loads(sys.argv[2] or "[]")

# A missing or malformed table raises here, before anything is printed, which
# is the fail-closed path: no stdout at all.
with open(sys.argv[3], encoding="utf-8") as fh:
    table = json.load(fh)


def _compile(entry):
    return re.compile(entry["pattern"], re.IGNORECASE if entry.get("flags") == "i" else 0)


PLACEHOLDER = table["placeholder"]

# (kind, pattern). Order is load-bearing, and the JSON keeps it: sk-ant-
# precedes the bare sk- so an Anthropic key is labeled by the more specific
# pattern, and every specific shape precedes bearer so `Bearer ghp_...` is a
# github_token.
TOKEN_PATTERNS = [(t["kind"], _compile(t)) for t in table["tokens"]]

# KEY=value or "key": "value" where the key name implies a secret. Group 1
# captures the key, the separator and any opening quote, so the replacement
# preserves the original form instead of normalizing every pair to `key=`.
# The name starts at a word boundary and is bounded on both sides of the
# keyword: unbounded, the pattern retried from every position and backtracked
# through the whole run of word characters, and "KEY" x 1000 took 38s.
KV_PATTERN = _compile(table["kv"])


def redact(text):
    count = 0
    out = text
    for _kind, pat in TOKEN_PATTERNS:
        found = pat.findall(out)
        if found:
            count += len(found)
            out = pat.sub(PLACEHOLDER, out)

    # Counted per match, and only when the match actually changes: a pair
    # whose value is already the placeholder matches again but rewrites to
    # itself, and counting it would mark clean text as redacted.
    kv_changed = 0

    def _kv(m):
        nonlocal kv_changed
        replacement = m.group(1) + PLACEHOLDER
        if replacement != m.group(0):
            kv_changed += 1
        return replacement

    out = KV_PATTERN.sub(_kv, out)
    count += kv_changed
    return {"redacted": out, "count": count}


def detect(text):
    kinds = []
    out = text
    for kind, pat in TOKEN_PATTERNS:
        if pat.search(out):
            kinds.append(kind)
            out = pat.sub(PLACEHOLDER, out)
    return {"kinds": kinds}


fn, empty = {
    "redact": (redact, {"redacted": "", "count": 0}),
    "detect": (detect, {"kinds": []}),
}[mode]

# Non-strings are coerced rather than raising: one malformed element must not
# cost the whole batch, which for historian is a whole session's transcript.
print(json.dumps([fn(t) if isinstance(t, str) else empty for t in inputs]))
PY
}

onlooker_redact_secrets() {
	_onlooker_secret_patterns_run redact "${1:-[]}"
}

onlooker_detect_secrets() {
	_onlooker_secret_patterns_run detect "${1:-[]}"
}
