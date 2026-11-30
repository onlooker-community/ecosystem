#!/usr/bin/env bash
# Interactive control surface for the /librarian review skill.
#
# Exposes:
#   librarian_cli list                         # one-line summary + table of pending proposals
#   librarian_cli lessons list [--nominated]   # pending lesson queue, or the nominated ones
#   librarian_cli lessons rubric <lesson_id>   # criteria + definitions, for inspection
#   librarian_cli lessons judge-prompt <lesson_id>  # the whole prompt to hand each judge
#   librarian_cli lessons reobserve <lesson_id|--all>  # re-read pending candidates' versions
#   librarian_cli show <proposal_id>           # full proposal body + provenance + conflict state
#   librarian_cli accept <proposal_id>         # write to typed memory store, mark accepted
#   librarian_cli reject <proposal_id> [reason]  # tombstone + mark rejected
#   librarian_cli defer  <proposal_id>         # mark as deferred=true while keeping status pending
#   librarian_cli status                       # one-line counts (pending / accepted / rejected)
#
# Memory store writes go to:
#   ${CLAUDE_CONFIG_DIR}/projects/${CLAUDE_PROJECT_ENCODED}/memory/<filename>
#
# When CLAUDE_PROJECT_ENCODED is unset, the CLI derives the encoded form
# from the current working directory (replace `/` with `-`). The MEMORY.md
# index is updated in-place — the accepted memory is appended as a new
# bullet line, and the file is created if it doesn't exist.
#
# Depends on (sourced by the caller): librarian-config.sh,
# onlooker-project-key.sh, librarian-storage.sh, librarian-emit.sh,
# librarian-lesson-storage.sh, librarian-lesson-validate.sh,
# librarian-lesson-review.sh, librarian-lesson-judge.sh,
# librarian-lesson-rubric.sh, librarian-author-key.sh,
# librarian-lesson-promote.sh. librarian_cli_lessons_reconsider also calls
# librarian_lesson_transform_one, so a caller that reaches it sources
# librarian-lesson-observe.sh, librarian-lesson-scope.sh and
# librarian-lesson-transform.sh too. librarian_cli_lessons_reobserve needs
# librarian-lesson-observe.sh and librarian-lesson-scope.sh; librarian_cli_lessons_nominate
# needs librarian-lesson-scope.sh.

# ----------------------------------------------------------------------------
# Project key + memory store path resolution
# ----------------------------------------------------------------------------

# Resolve the project key for cwd into the variable named by the first argument.
#
# Assigns rather than prints, so a call site never wraps it in $(...). The
# event envelope takes its project from the ONLOOKER_PROJECT_KEY and
# ONLOOKER_PROJECT_BASIS that onlooker_project_resolve exports, and inside a
# command substitution those exports die with the subshell. Every vetoed,
# rejected and attended-judged event reached the bus with no project that way,
# so ONL-198 could attribute a veto only by joining on lesson_id.
#
# Usage: _librarian_cli_project_key <var> [cwd]
_librarian_cli_project_key() {
	local cwd="${2:-}"
	[[ -z "$cwd" ]] && cwd="$(pwd)"
	onlooker_project_resolve "$cwd"
	printf -v "$1" '%s' "$ONLOOKER_PROJECT_KEY"
}

_librarian_cli_memory_dir() {
	local cwd="${1:-}"
	[[ -z "$cwd" ]] && cwd="$(pwd)"

	local encoded="${CLAUDE_PROJECT_ENCODED:-}"
	if [[ -z "$encoded" ]]; then
		local abs
		abs=$(cd "$cwd" 2>/dev/null && pwd -P) || abs=""
		# Claude Code encodes the project path by replacing BOTH path
		# separators and dots with '-'. Replacing only '/' leaves a literal
		# dot, which names a directory Claude Code never reads — so accept
		# created it, wrote the memory into it, built a second MEMORY.md
		# there, and printed that path as a success (ONL-125). Every repo
		# cloned under a github.com-style path was affected.
		#
		# scripts/hooks/memory-recall-tracker.sh:126 carries the same
		# encoder and the same reasoning (ecosystem-449.12).
		[[ -n "$abs" ]] && encoded=$(printf '%s' "$abs" | sed -E 's#[/.]#-#g')
	fi
	[[ -z "$encoded" ]] && return 0

	# Read the same configured template the SessionEnd hook uses. This used to
	# build the path directly from $HOME, ignoring memory_store_path entirely —
	# so overriding it in settings.json moved where the hook looked but not
	# where /librarian accept actually wrote.
	local template=""
	if declare -F librarian_config_get >/dev/null 2>&1; then
		template=$(librarian_config_get '.librarian.memory_store_path' 2>/dev/null)
	fi
	[[ -z "$template" || "$template" == "null" ]] && \
		template='${CLAUDE_CONFIG_DIR}/projects/${CLAUDE_PROJECT_ENCODED}/memory'

	librarian_memory_resolve_path "$template" "$encoded"
}

# ----------------------------------------------------------------------------
# Helpers for the typed memory store
# ----------------------------------------------------------------------------

# Write a single memory file with provenance frontmatter and update
# MEMORY.md to reference it. Returns 0 on success.
#
# Usage: _librarian_cli_write_memory <memory_dir> <proposal_json>
_librarian_cli_write_memory() {
	local mem_dir="$1"
	local proposal="$2"
	[[ -z "$mem_dir" || -z "$proposal" ]] && return 1
	mkdir -p "$mem_dir" 2>/dev/null || return 1

	local type title body filename confidence description src_session_ids src_artifact_ids now
	type=$(printf '%s' "$proposal" | jq -r '.proposed.type // ""')
	title=$(printf '%s' "$proposal" | jq -r '.proposed.title // ""')
	body=$(printf '%s' "$proposal" | jq -r '.proposed.body // ""')
	filename=$(printf '%s' "$proposal" | jq -r '.proposed.filename // ""')
	confidence=$(printf '%s' "$proposal" | jq -r '.proposed.classifier_confidence // 0')
	# The recall hook: the frontmatter description and the MEMORY.md entry are
	# what a later session reads to decide whether this memory is relevant
	# (ONL-226). Proposals queued before the classifier wrote a description
	# fall back to the body's first sentence. Either way it is one line, since
	# both destinations are single-line, and bounded like a hand-written one.
	description=$(printf '%s' "$proposal" | jq -r '
		def oneline: gsub("\\s+"; " ") | ltrimstr(" ") | rtrimstr(" ");
		((.proposed.description | strings | oneline) // "") as $d
		| if $d != "" then $d
		  else ((.proposed.body // "") | split("\n\n")[0] | oneline
		        | (capture("^(?<s>.*?[.!?])(\\s|$)").s // .))
		  end
		| if length > 150 then .[0:147] + "..." else . end')
	src_session_ids=$(printf '%s' "$proposal" | jq -c '.source_session_ids // []')
	src_artifact_ids=$(printf '%s' "$proposal" | jq -c '.source_artifact_ids // []')
	now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

	[[ -z "$type" || -z "$title" || -z "$body" || -z "$filename" ]] && return 1

	# Strip any `/` or `..` from the filename — proposals come from a
	# trusted source, but the safety check costs nothing.
	case "$filename" in
		*/*|*..*|.*) return 1 ;;
	esac
	[[ "$filename" == *.md ]] || return 1

	local out_path="${mem_dir}/${filename}"

	# Build the provenance YAML frontmatter. Single-line description and
	# title come from the classifier; the source* arrays carry traceability.
	{
		printf -- '---\n'
		printf 'name: %s\n' "$title"
		printf 'description: %s\n' "$description"
		printf 'type: %s\n' "$type"
		printf 'source: librarian\n'
		printf 'classifier_confidence: %s\n' "$confidence"
		printf 'promoted_at: %s\n' "$now"
		printf 'source_session_ids: %s\n' "$src_session_ids"
		printf 'source_artifact_ids: %s\n' "$src_artifact_ids"
		printf -- '---\n\n'
		printf '%s\n' "$body"
	} > "$out_path" || return 1

	# Update MEMORY.md: append a one-line entry referencing the new file.
	local index_path="${mem_dir}/MEMORY.md"
	if [[ ! -f "$index_path" ]]; then
		printf '# Memory index\n\n' > "$index_path" || return 1
	fi
	# Avoid duplicate entries on repeated accepts of the same id (shouldn't
	# happen but is cheap to guard against).
	if ! grep -F -q "(${filename})" "$index_path"; then
		printf -- '- [%s](%s) — %s\n' "$title" "$filename" "$description" >> "$index_path"
	fi

	printf '%s' "$out_path"
}

# Update a proposal's status field (pending → accepted | rejected | deferred).
# Returns 0 on success.
_librarian_cli_set_proposal_status() {
	local key="$1"
	local proposal_id="$2"
	local new_status="$3"
	local extra_json="${4:-}"
	[ -z "$extra_json" ] && extra_json='{}'
	[[ -z "$key" || -z "$proposal_id" || -z "$new_status" ]] && return 1

	local path
	path="$(librarian_proposals_dir "$key")/${proposal_id}.json"
	[[ -f "$path" ]] || return 1

	local now updated
	now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
	updated=$(jq --arg status "$new_status" --arg t "$now" --argjson extra "$extra_json" \
		'. * { status: $status, updated_at: $t } * $extra' "$path" 2>/dev/null) || return 1
	[[ -z "$updated" || "$updated" == "null" ]] && return 1
	printf '%s\n' "$updated" > "$path"
}

# ----------------------------------------------------------------------------
# Public surface
# ----------------------------------------------------------------------------

librarian_cli_list() {
	local cwd="${1:-}"
	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 0; }

	local pending
	pending=$(librarian_storage_load_proposals "$key" \
		| jq '[.[] | select((.status // "pending") == "pending")]')
	local count
	count=$(printf '%s' "$pending" | jq 'length' 2>/dev/null) || count=0

	if [[ "$count" -eq 0 ]]; then
		printf 'No pending proposals.\n'
		return 0
	fi

	printf '%s pending proposal%s:\n\n' "$count" "$([ "$count" -eq 1 ] && echo "" || echo "s")"
	# Print header + rows together so `column -t` (BSD-portable) aligns both.
	# We can't use util-linux's `column -N` here — macOS ships BSD column,
	# which only supports `-t` and `-s`.
	{
		printf 'ID\tTYPE\tCONFIDENCE\tCONFLICT\tTITLE\n'
		printf '%s' "$pending" | jq -r '
			.[] | [
				(.id // ""),
				(.proposed.type // "?"),
				((.proposed.classifier_confidence // 0) | tostring),
				(.conflict_state // "none"),
				(.proposed.title // "")
			] | @tsv
		'
	} | column -t -s $'\t'
}

librarian_cli_show() {
	local proposal_id="${1:-}"
	local cwd="${2:-}"
	[[ -z "$proposal_id" ]] && { printf 'usage: librarian_cli show <proposal_id>\n'; return 1; }

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	local path
	path="$(librarian_proposals_dir "$key")/${proposal_id}.json"
	if [[ ! -f "$path" ]]; then
		printf 'Proposal %s not found.\n' "$proposal_id"
		return 1
	fi

	jq -r '
		"--- proposal " + .id + " (" + (.status // "pending") + ") ---",
		"created_at:           " + (.created_at // ""),
		"type:                 " + (.proposed.type // ""),
		"title:                " + (.proposed.title // ""),
		"description:          " + ((.proposed.description | strings) // "(none; accept uses the body'"'"'s first sentence)"),
		"filename:             " + (.proposed.filename // ""),
		"classifier_confidence: " + ((.proposed.classifier_confidence // 0) | tostring),
		"conflict_state:       " + (.conflict_state // "none"),
		"conflict_with:        " + ((.conflict_with // []) | if length == 0 then "(none)" else join(", ") end),
		"source_session_ids:   " + ((.source_session_ids // []) | join(", ")),
		"source_artifact_ids:  " + ((.source_artifact_ids // []) | join(", ")),
		"",
		"body:",
		(.proposed.body // "")
	' "$path"
}

librarian_cli_accept() {
	local proposal_id="${1:-}"
	local cwd="${2:-}"
	[[ -z "$proposal_id" ]] && { printf 'usage: librarian_cli accept <proposal_id>\n'; return 1; }

	local key session_id
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }
	session_id="${CLAUDE_SESSION_ID:-cli}"

	local path proposal
	path="$(librarian_proposals_dir "$key")/${proposal_id}.json"
	[[ -f "$path" ]] || { printf 'Proposal %s not found.\n' "$proposal_id"; return 1; }
	proposal=$(jq '.' "$path") || { printf 'Could not parse proposal.\n'; return 1; }

	local mem_dir
	mem_dir=$(_librarian_cli_memory_dir "$cwd")
	[[ -z "$mem_dir" ]] && { printf 'Could not resolve typed memory store path. Set CLAUDE_PROJECT_ENCODED or run from inside the project.\n'; return 1; }

	local out_path
	out_path=$(_librarian_cli_write_memory "$mem_dir" "$proposal") || {
		printf 'Failed to write memory file.\n'
		return 1
	}

	local filename
	filename=$(printf '%s' "$proposal" | jq -r '.proposed.filename')
	_librarian_cli_set_proposal_status "$key" "$proposal_id" "accepted" \
		"$(jq -cn --arg final_filename "$filename" '{accepted_via: "manual", final_filename: $final_filename}')" \
		|| { printf 'Wrote memory file at %s but failed to update proposal status.\n' "$out_path"; return 1; }

	librarian_emit "librarian.proposal.accepted" "$session_id" "$(jq -cn \
		--arg proposal_id "$proposal_id" \
		--arg final_filename "$filename" \
		--arg accepted_via "manual" \
		'{proposal_id: $proposal_id, final_filename: $final_filename, accepted_via: $accepted_via}')"

	printf 'Accepted. Wrote %s\n' "$out_path"
}

librarian_cli_reject() {
	local proposal_id="${1:-}"
	local reason="${2:-}"
	local cwd="${3:-}"
	[[ -z "$proposal_id" ]] && { printf 'usage: librarian_cli reject <proposal_id> [reason]\n'; return 1; }

	local key session_id
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }
	session_id="${CLAUDE_SESSION_ID:-cli}"

	local path proposal body original_filename body_hash
	path="$(librarian_proposals_dir "$key")/${proposal_id}.json"
	[[ -f "$path" ]] || { printf 'Proposal %s not found.\n' "$proposal_id"; return 1; }
	proposal=$(jq '.' "$path") || { printf 'Could not parse proposal.\n'; return 1; }
	body=$(printf '%s' "$proposal" | jq -r '.proposed.body // ""')
	original_filename=$(printf '%s' "$proposal" | jq -r '.proposed.filename // ""')

	# Tombstone keyed on body hash so the same content does not re-propose.
	body_hash=$(librarian_body_hash "$body")
	if [[ -n "$body_hash" ]]; then
		if librarian_storage_write_tombstone "$key" "$body_hash" "$original_filename"; then
			librarian_emit "librarian.tombstone.created" "$session_id" "$(jq -cn \
				--arg body_hash "$body_hash" \
				--arg original_filename "$original_filename" \
				'{body_hash: $body_hash, original_filename: (if $original_filename == "" then null else $original_filename end)}
				 | with_entries(select(.value != null))')"
		else
			printf 'Failed to write tombstone for proposal %s.\n' "$proposal_id"
			return 1
		fi
	fi

	_librarian_cli_set_proposal_status "$key" "$proposal_id" "rejected" \
		"$(jq -cn --arg reason "$reason" '{reason: (if $reason == "" then null else $reason end)}')" \
		|| return 1

	librarian_emit "librarian.proposal.rejected" "$session_id" "$(jq -cn \
		--arg proposal_id "$proposal_id" \
		--arg reason "$reason" \
		'{proposal_id: $proposal_id, reason: (if $reason == "" then null else $reason end)}
		 | with_entries(select(.value != null))')"

	printf 'Rejected proposal %s%s\n' "$proposal_id" "$([ -n "$reason" ] && echo " (reason: $reason)" || echo "")"
}

librarian_cli_defer() {
	local proposal_id="${1:-}"
	local cwd="${2:-}"
	[[ -z "$proposal_id" ]] && { printf 'usage: librarian_cli defer <proposal_id>\n'; return 1; }

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	local path
	path="$(librarian_proposals_dir "$key")/${proposal_id}.json"
	[[ -f "$path" ]] || { printf 'Proposal %s not found.\n' "$proposal_id"; return 1; }

	# Deferred proposals remain pending — we just stamp the proposal with
	# an updated_at so a reviewer can tell it was visited.
	_librarian_cli_set_proposal_status "$key" "$proposal_id" "pending" \
		'{"deferred": true}' || return 1
	printf 'Deferred proposal %s — still in the queue for next session.\n' "$proposal_id"
}

librarian_cli_status() {
	local cwd="${1:-}"
	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 0; }

	local all
	all=$(librarian_storage_load_proposals "$key")
	local pending accepted rejected
	pending=$(printf '%s' "$all" | jq '[.[] | select((.status // "pending") == "pending")] | length')
	accepted=$(printf '%s' "$all" | jq '[.[] | select(.status == "accepted")] | length')
	rejected=$(printf '%s' "$all" | jq '[.[] | select(.status == "rejected")] | length')
	printf 'pending: %s, accepted: %s, rejected: %s\n' "$pending" "$accepted" "$rejected"
}

# ----------------------------------------------------------------------------
# Lesson confirmation surface
#
# Namespaced under `lessons` and kept apart from the memory verbs on purpose.
# Accepting a memory writes a file on this machine; confirming a lesson commits
# it toward leaving this machine, irreversibly once synced. Those two decisions
# should not sit one keystroke apart.
# ----------------------------------------------------------------------------

# Usage: librarian_cli_lessons_list [--nominated] [cwd]
#
# Bare `list` shows the pending queue the review walk drives. `--nominated`
# (`--confirmed` is kept as an alias) shows lessons already nominated and not
# yet judged, which is otherwise undiscoverable: withdraw operates only on a
# nominated lesson, and the pending list by definition never contains one.
# Without this view a human who nominated at the wrong visibility last session has no way back to the id.
librarian_cli_lessons_list() {
	local status="pending" cwd="" json=0
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--nominated | --confirmed) status="confirmed"; shift ;;
			--json) json=1; shift ;;
			--*)
				# Same contract as the sibling verbs: an unrecognized flag is
				# refused rather than falling through to the cwd bucket, where
				# it would resolve no project key and report a path problem the
				# caller does not have.
				printf 'unknown option: %s\n' "$1" >&2
				return 1
				;;
			*) cwd="$1"; shift ;;
		esac
	done

	local key rows
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }
	rows=$(librarian_lesson_list_by_status "$key" "$status")

	# Checked before the empty-set branch below: the skill parses this output,
	# and an empty result must still emit `[]`, not the prose empty-state
	# message that follows.
	if [[ "$json" -eq 1 ]]; then
		printf '%s' "$rows"
		return 0
	fi

	if [[ "$(printf '%s' "$rows" | jq 'length')" -eq 0 ]]; then
		printf 'No %s lessons.\n' "$status"
		return 0
	fi
	# A candidate with no derivable range is marked, because nominate has to
	# ask for versions on one. Without the marker nothing on the row says why
	# it is still waiting.
	#
	# A pending candidate with an unresolved entry is marked too: nothing
	# confirms one until a person settles the entry (D6), so the person reading
	# this list is its only way out, and nothing else on the row says why it is still waiting. The
	# test is the gate's own, negated, so a candidate the gate holds because it
	# cannot read the evidence is marked too, and the condition always yields a
	# value: one that yielded nothing would drop the row from the list.
	printf '%s' "$rows" | jq -r --arg status "$status" '.[]
		| "\(.id)  \(.candidate.claim)"
		  + (if .candidate.applies_to.scope.kind == "unscoped"
		     then " — needs versions"
		     elif .candidate.applies_to.scope.kind == "no_stack"
		     then " — no tool" else "" end)
		  + (if $status == "pending"
		        and ((.candidate.evidence | type) == "object"
		             and ((.candidate.evidence.unresolved // []) | type == "array" and length == 0)
		             | not)
		     then " — unresolved" else "" end)'
}

librarian_cli_lessons_show() {
	local lesson_id="${1:-}"
	local cwd="${2:-}"
	[[ -z "$lesson_id" ]] && { printf 'usage: librarian_cli lessons show <lesson_id>\n'; return 1; }

	local key path
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id"; return 1; }

	# visibility sits next to status because the two are read together: it is
	# the field a human needs to check before deciding whether to withdraw,
	# and it is only set on a confirmed lesson. A pending one renders `—`
	# rather than a jq `null`, so the absence reads as "not decided yet".
	jq -r '
		"id:          \(.id)",
		"status:      \(.status)",
		"visibility:  \(.visibility // "—")",
		"artifact:    \(.artifact_id)",
		"claim:       \(.candidate.claim)",
		"rationale:   \(.candidate.rationale)",
		"resolution:  \(.candidate.evidence.resolution)",
		"stack:       \(.candidate.applies_to.stack | join(", "))",
		"scope:       \(.candidate.applies_to.scope | tojson)"
			+ (if .candidate.applies_to.scope.kind == "unscoped"
			   then "   — needs versions before it can be nominated"
			   elif .candidate.applies_to.scope.kind == "no_stack"
			   then "   — names no tool"
			   else "" end),
		# Entries no source could version: why this candidate waits for a
		# person (D6).
		(if ((.candidate.evidence | objects | .unresolved) // []) | . != [] then
			"unresolved:  \((.candidate.evidence.unresolved)
				| if type == "array" then join(", ") else tojson end)"
		 else empty end),
		# Why the unattended path declined to assert version-independence
		# (ONL-183; a path retired in step 5). Shown as history; absent when
		# nothing refused it.
		(if .auto_refusal then
			"refused:     \(.auto_refusal.reason // "(no reason given)")"
		 else empty end),
		# A person corrected the text the transform wrote, at nominate (ONL-307).
		(if .confirm_edits then
			"edited:      \(.confirm_edits.fields | join(", ")), by a person at nominate"
		 else empty end),
		# A version a person reported, not one read from the project.
		((.candidate.evidence | objects | .observed_on // {}) | to_entries[]
			| select(.value.source == "person")
			| "supplied:    \(.key) \(.value.version), by a person"),
		# A person held it against the unattended stage (ONL-112).
		(if .auto_hold then
			"held:        by \(.auto_hold.by) at \(.auto_hold.at); the unattended stage leaves it alone"
		 else empty end),
		# Why an unattended promote refused after the jury ruled (ONL-220).
		# Promote clears it on success, so its presence means still stranded.
		(if .promote_error then
			"promote:     refused at \(.promote_error.refused_at): \(.promote_error.reason // "(no reason given)")"
		 else empty end)
	' "$path"
}

# Usage: librarian_cli_lessons_nominate <lesson_id> <private|org|public> [--version ENTRY=VERSION]... [--topic ENTRY]... [--drop ENTRY]... [--claim TEXT] [--rationale TEXT] [cwd]
#
# Named flags only, and an unknown one is refused: this verb commits a lesson
# toward leaving this machine, so a typo'd flag must never fall through to the
# cwd bucket and nominate without the version or topic the caller meant.
#
# --version supplies a version for an entry no source could read, and --topic
# moves an entry out of the stack. --claim and --rationale replace the
# transform's text before the jury reads it (ONL-307).
librarian_cli_lessons_nominate() {
	local lesson_id="${1:-}"
	local visibility="${2:-}"
	[[ -z "$lesson_id" || -z "$visibility" ]] && {
		printf 'usage: librarian_cli lessons nominate <lesson_id> <private|org|public> [--version ENTRY=VERSION]... [--topic ENTRY]... [--drop ENTRY]... [--claim TEXT] [--rationale TEXT] [cwd]\n'
		return 1
	}
	shift 2

	local cwd="" versions='{}' topics='[]' drops='[]'
	local claim="" claim_given=0 rationale="" rationale_given=0 pair
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--version)
				pair="${2:-}"
				if [[ ! "$pair" =~ ^[^=]+=.+$ ]]; then
					printf -- '--version takes ENTRY=VERSION, with a non-empty entry and version.\n' >&2
					return 1
				fi
				versions=$(printf '%s' "$versions" | jq -c --arg k "${pair%%=*}" --arg v "${pair#*=}" '. + {($k): $v}') || return 1
				shift 2
				;;
			--topic)
				if [[ -z "${2:-}" ]]; then
					printf -- '--topic takes an entry from the stack.\n' >&2
					return 1
				fi
				topics=$(printf '%s' "$topics" | jq -c --arg e "$2" '. + [$e]') || return 1
				shift 2
				;;
			--drop)
				if [[ -z "${2:-}" ]]; then
					printf -- '--drop takes an entry from the stack.\n' >&2
					return 1
				fi
				drops=$(printf '%s' "$drops" | jq -c --arg e "$2" '. + [$e]') || return 1
				shift 2
				;;
			--claim | --rationale)
				case "$1" in
					--claim) claim="${2:-}"; claim_given=1 ;;
					--rationale) rationale="${2:-}"; rationale_given=1 ;;
				esac
				if [[ $# -ge 2 ]]; then
					shift 2
				else
					shift 1
				fi
				;;
			--*)
				printf 'unknown option: %s\n' "$1" >&2
				return 1
				;;
			*)
				cwd="$1"
				shift
				;;
		esac
	done

	# A blank edit would either fail the validator or be read downstream as
	# "no edit" while the caller believes the text was replaced.
	if [[ "$claim_given" -eq 1 ]] && [[ "$claim" =~ ^[[:space:]]*$ ]]; then
		printf 'claim is blank after trimming whitespace; omit --claim to keep the transform'"'"'s claim.\n' >&2
		return 1
	fi
	if [[ "$rationale_given" -eq 1 ]] && [[ "$rationale" =~ ^[[:space:]]*$ ]]; then
		printf 'rationale is blank after trimming whitespace; omit --rationale to keep the transform'"'"'s rationale.\n' >&2
		return 1
	fi

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	librarian_lesson_nominate "$key" "$lesson_id" "$visibility" "$versions" "$topics" \
		"$claim" "$rationale" "$drops" || return 1
	printf 'Nominated %s at %s visibility.\n' "$lesson_id" "$visibility"
}

librarian_cli_lessons_pass() {
	local lesson_id="${1:-}"
	local reason="${2:-}"
	local cwd="${3:-}"
	[[ -z "$lesson_id" ]] && { printf 'usage: librarian_cli lessons pass <lesson_id> [reason]\n'; return 1; }

	# reason and cwd are positional, not flags — but a flag-shaped token here
	# is almost always a typo for nominate's flags (the likeliest
	# guess is `--reason`). Reject it rather than silently accepting it as
	# the literal reason: librarian_lesson_pass writes to the append-only
	# passed.jsonl ledger with no CLI verb to correct a bad line afterward.
	case "$reason" in
		--*) printf 'unknown option: %s\n' "$reason" >&2; return 1 ;;
	esac
	case "$cwd" in
		--*) printf 'unknown option: %s\n' "$cwd" >&2; return 1 ;;
	esac

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	librarian_lesson_pass "$key" "$lesson_id" "$reason" || return 1
	printf 'Passed on %s.\n' "$lesson_id"
}

# Keep a lesson local (D1): its claim becomes a typed memory in this project,
# accepted in the same step since the person deciding is present, and the
# candidate is retired. Local knowledge then reaches memory instead of being
# passed or declined. No model call: the person picks the type.
#
# Usage: librarian_cli_lessons_keep_local <lesson_id> [type] [--title TEXT] [cwd]
librarian_cli_lessons_keep_local() {
	local lesson_id="${1:-}"
	[[ -z "$lesson_id" ]] && { printf 'usage: librarian_cli lessons keep-local <lesson_id> [user|feedback|project|reference] [--title TEXT] [cwd]\n'; return 1; }
	shift
	local type="project" title="" title_given=0 cwd=""
	case "${1:-}" in user | feedback | project | reference) type="$1"; shift ;; esac
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--title) title="${2:-}"; title_given=1; shift; [[ $# -gt 0 ]] && shift ;;
			--*) printf 'unknown option: %s\n' "$1" >&2; return 1 ;;
			*)
				if [[ -z "$cwd" && ! -d "$1" ]]; then
					printf 'memory type must be one of: user, feedback, project, reference\n' >&2
					return 1
				fi
				cwd="$1"; shift ;;
		esac
	done
	if [[ "$title_given" -eq 1 && "$title" =~ ^[[:space:]]*$ ]]; then
		printf 'title is blank after trimming whitespace; omit --title to use the claim.\n' >&2
		return 1
	fi

	# This verb needs only the classifier's filename rule. The skill's Setup
	# sources it, but the CLI is also reached outside the skill, so it is
	# resolved from this file when absent and a standalone copy still finds it.
	if ! declare -F librarian_classifier_filename >/dev/null; then
		# shellcheck disable=SC1091
		source "$(dirname "${BASH_SOURCE[0]}")/librarian-classifier.sh" || return 1
	fi

	local key path proposal status
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$lesson_id"; return 1; }
	proposal=$(jq '.' "$path") || return 1
	status=$(printf '%s' "$proposal" | jq -r '.status // ""')
	case "$status" in
		pending) ;;
		confirmed) printf 'Lesson %s is nominated; withdraw it first.\n' "$lesson_id" >&2; return 1 ;;
		kept_local) printf 'Lesson %s was already kept local.\n' "$lesson_id" >&2; return 1 ;;
		*) printf 'Lesson %s is %s; only a pending lesson can be kept local.\n' "$lesson_id" "$status" >&2; return 1 ;;
	esac

	local claim rationale body filename mem_dir
	claim=$(printf '%s' "$proposal" | jq -r '.candidate.claim')
	rationale=$(printf '%s' "$proposal" | jq -r '.candidate.rationale')
	[[ -z "$title" ]] && title="$claim"
	body=$(printf '%s\n\n**Why:** %s' "$claim" "$rationale")
	filename=$(librarian_classifier_filename "$type" "$title")
	mem_dir=$(_librarian_cli_memory_dir "$cwd")
	[[ -z "$mem_dir" ]] && { printf 'Could not resolve typed memory store path.\n'; return 1; }
	if [[ -e "${mem_dir}/${filename}" ]]; then
		printf 'A memory named %s already exists; give a different --title.\n' "$filename" >&2
		return 1
	fi

	local pid now mem_proposal
	pid=$(librarian_ulid)
	now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
	mem_proposal=$(printf '%s' "$proposal" | jq -c \
		--arg id "$pid" --arg t "$now" --arg type "$type" --arg fn "$filename" \
		--arg title "$title" --arg body "$body" --arg lid "$lesson_id" '
		{id: $id, created_at: $t,
		 source_artifact_ids: (.candidate.evidence.artifact_ids // []),
		 source_session_ids: (.candidate.evidence.session_ids // []),
		 proposed: {type: $type, filename: $fn, title: $title, body: $body,
		            description: .candidate.claim, classifier_confidence: 1},
		 conflict_state: "none", conflict_with: [], status: "pending",
		 kept_from_lesson: $lid}') || return 1
	librarian_storage_write_proposal "$key" "$pid" "$mem_proposal" >/dev/null || return 1
	librarian_cli_accept "$pid" "$cwd" >/dev/null || {
		printf 'Wrote memory proposal %s but could not accept it; the lesson stays pending. Review it with /librarian review.\n' "$pid" >&2
		return 1
	}

	local updated
	updated=$(printf '%s' "$proposal" | jq --arg t "$now" --arg pid "$pid" \
		'.status = "kept_local" | .kept_local_at = $t | .memory_proposal_id = $pid') || return 1
	librarian_lesson_write_atomic "$path" "$updated" || return 1
	librarian_emit "librarian.lesson.kept_local" "${CLAUDE_SESSION_ID:-cli}" "$(jq -cn \
		--arg l "$lesson_id" --arg p "$pid" --arg m "$type" \
		'{lesson_id: $l, proposal_id: $p, memory_type: $m}')"
	printf 'Kept %s local as %s memory %s.\n' "$lesson_id" "$type" "$filename"
}

librarian_cli_lessons_withdraw() {
	local lesson_id="${1:-}"
	local cwd="${2:-}"
	[[ -z "$lesson_id" ]] && { printf 'usage: librarian_cli lessons withdraw <lesson_id>\n'; return 1; }

	# Reject a flag-shaped token rather than treating it as cwd. The sibling
	# verbs already do this; a stray flag absorbed as a path resolves to the
	# wrong project key and the verb then reports success against a lesson it
	# never touched. Here that write-safety case can't actually arise — cwd
	# is the last positional, so an invalid one (e.g. "--force") already
	# fails project-key resolution below and returns 1 with no write. This
	# guard is a diagnostic, not a write guard: it swaps that generic "No
	# project key resolvable" for "unknown option: --force" so the caller
	# isn't sent hunting a path problem they don't have. Keep it for that
	# reason even though it looks redundant next to nominate's and pass's.
	case "$cwd" in
		--*) printf 'unknown option: %s\n' "$cwd" >&2; return 1 ;;
	esac

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	# Read the status before the call so the message can tell "took back a
	# nomination" apart from "it was already pending". librarian_lesson_unconfirm
	# returns 0 for both by design — 0 means "the lesson is pending now" — and
	# keeping that contract single-valued is what lets callers stay simple, so
	# the distinction is made here rather than by widening the return.
	#
	# A status changing between this read and the call can only misword the
	# message; the write itself is guarded inside librarian_lesson_unconfirm,
	# which re-reads the file and refuses anything that is not `confirmed`.
	local prior_status
	prior_status=$(jq -r '.status // ""' \
		"$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json" 2>/dev/null)

	librarian_lesson_unconfirm "$key" "$lesson_id" || return 1
	if [[ "$prior_status" == "pending" ]]; then
		printf 'Lesson %s was already pending; nothing to withdraw.\n' "$lesson_id"
	else
		printf 'Withdrew %s; it is pending again.\n' "$lesson_id"
	fi
}

# Usage: librarian_cli_lessons_judge <lesson_id> <verdicts-json> [cwd]
#
# Verdicts come from the judge subagents the skill dispatched. Exit 2 means the
# candidate could not be judged and stays confirmed — distinct from a rejection,
# which is a real verdict and exits 0.
librarian_cli_lessons_judge() {
	local lesson_id="" verdicts="" cwd=""
	local positional=0
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--*)
				printf 'unknown option: %s\n' "$1" >&2
				return 1
				;;
			*)
				case "$positional" in
					0) lesson_id="$1" ;;
					1) verdicts="$1" ;;
					*) cwd="$1" ;;
				esac
				positional=$((positional + 1))
				shift
				;;
		esac
	done

	if [[ -z "$lesson_id" || -z "$verdicts" ]]; then
		printf 'usage: librarian_cli lessons judge <lesson_id> <verdicts-json> [cwd]\n'
		return 1
	fi

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	librarian_lesson_judge "$key" "$lesson_id" "$verdicts"
	local rc=$?
	case "$rc" in
		0)
			printf 'Lesson %s is now %s.\n' "$lesson_id" \
				"$(jq -r '.status' "$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json")"
			# Promotion failing does not undo a correct verdict: report it and
			# leave the lesson promotable by a standalone `lessons promote`.
			librarian_lesson_promote "$key" "$lesson_id" \
				|| printf 'Lesson %s was judged but not promoted; run `lessons promote %s` to retry.\n' \
					"$lesson_id" "$lesson_id"
			;;
		2)
			printf 'Lesson %s could not be judged; it stays confirmed. Re-run to retry.\n' "$lesson_id"
			;;
		*)
			printf 'Lesson %s could not be judged (exit %d); see above.\n' "$lesson_id" "$rc"
			;;
	esac
	return $rc
}

# Usage: librarian_cli_lessons_promote <lesson_id> [cwd]
#
# Runnable standalone on purpose: promotion fails for reasons judging does not
# — a malformed author secret, absent node, a full disk — and a standalone run
# is how a correctly-judged, not-yet-promoted lesson gets reconciled.
librarian_cli_lessons_promote() {
	local lesson_id="" cwd=""
	local positional=0
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--*)
				printf 'unknown option: %s\n' "$1" >&2
				return 1
				;;
			*)
				case "$positional" in
					0) lesson_id="$1" ;;
					*) cwd="$1" ;;
				esac
				positional=$((positional + 1))
				shift
				;;
		esac
	done

	[[ -z "$lesson_id" ]] && { printf 'usage: librarian_cli lessons promote <lesson_id> [cwd]\n'; return 1; }

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	librarian_lesson_promote "$key" "$lesson_id" || return 1
	printf 'Lesson %s promoted.\n' "$lesson_id"
}

# Defer a pending candidate: it stays in the human queue, and the hold records
# a person's "not yet" so recurrence (ADR-005 step 6) will respect it. Nothing
# unattended confirms a lesson since step 5, so today the hold is read by
# nothing (ONL-112). It used to write nothing at all, which was harmless only
# while nobody but a person could confirm a lesson.
#
# Usage: librarian_cli lessons defer <lesson_id> [cwd]
librarian_cli_lessons_defer() {
	local lesson_id="${1:-}" cwd="${2:-}"
	[[ -z "$lesson_id" ]] && { printf 'usage: librarian_cli lessons defer <lesson_id> [cwd]\n'; return 1; }

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	librarian_lesson_hold "$key" "$lesson_id" defer 2>&1 || return 1
	printf 'Deferred %s; it stays in the queue, and the unattended stage will leave it alone.\n' "$lesson_id"
}

# Re-read pending candidates' versions from their projects. Costs no model
# call. A candidate whose project can't be found comes out unresolved, as at
# transform (D6), and stays in the queue.
#
# Usage: librarian_cli_lessons_reobserve <lesson_id|--all> [cwd]
librarian_cli_lessons_reobserve() {
	local target="${1:-}" cwd="${2:-}"
	[[ -z "$target" ]] && { printf 'usage: librarian_cli lessons reobserve <lesson_id|--all> [cwd]\n'; return 1; }
	case "$cwd" in --*) printf 'unknown option: %s\n' "$cwd" >&2; return 1 ;; esac

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	if [[ "$target" != "--all" ]]; then
		case "$target" in --*) printf 'unknown option: %s\n' "$target" >&2; return 1 ;; esac
		local out
		out=$(librarian_lesson_reobserve "$key" "$target") || return 1
		printf '%s  %s\n' "$target" "$out"
		return 0
	fi

	local id out n=0
	while IFS= read -r id; do
		[[ -z "$id" ]] && continue
		if out=$(librarian_lesson_reobserve "$key" "$id" 2>&1); then
			n=$((n + 1))
		fi
		printf '%s  %s\n' "$id" "$out"
	done < <(librarian_lesson_list_pending "$key" | jq -r '.[].id')
	printf 'reobserved %s pending candidates\n' "$n"
}

# One authoritative line for the whole lesson queue.
#
# Reports a count per status rather than pending alone, because the judge walk
# closes on this call. It used to close on counts the model had tallied itself
# across the loop, with nothing to check them against — every other walk in the
# skill ends on a CLI call, and this one had none to end on (ecosystem-sv3).
#
# `awaiting promotion` is the walk's fourth bucket: a lesson whose verdict is
# recorded but whose pool entry or declined row has not landed. promote()
# stamps promoted_at LAST, after the terminal record, so a terminal status with
# no stamp is exactly that state — and it must not be folded into `approved`,
# which would claim a pool entry that does not exist.
#
# The walk's remaining bucket, could-not-judge, is deliberately absent: such a
# candidate stays `confirmed`, which is indistinguishable on disk from one that
# was never judged this run. That count is run-scoped and stays the model's.
librarian_cli_lessons_status() {
	local cwd="${1:-}"
	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	local s counts=()
	for s in pending confirmed approved rejected declined kept_local; do
		counts+=("$(librarian_lesson_list_by_status "$key" "$s" | jq 'length')")
	done

	# A terminal verdict whose promote() never stamped. The SessionStart line
	# reads the same helper, so the two counts cannot drift apart.
	local awaiting
	awaiting=$(librarian_lesson_list_awaiting_promotion "$key" | grep -c .)

	printf 'lessons pending: %s, nominated: %s, approved: %s, rejected: %s, declined: %s, kept local: %s, awaiting promotion: %s\n' \
		"${counts[0]}" "${counts[1]}" "${counts[2]}" "${counts[3]}" "${counts[4]}" "${counts[5]}" "$awaiting"
}

# Replay declined artifacts back through the transform. Two reasons are
# replayable, each because a later change made the original refusal wrong:
#
#   no_versions     (default) goes back through the transform, which no
#                   longer asks the model for versions: it reads them from the
#                   project, so the refusal this decline recorded cannot recur.
#   schema_invalid  only for an artifact with no session_id. Those were
#                   refused because the transform wrote session_ids: [""]
#                   (ONL-108). Any other schema_invalid failed for a reason
#                   nothing has fixed, so its decline is written back.
#
# no_resolution is still a correct refusal and is not accepted.
#
# Arg shape follows librarian_cli_lessons_promote: options, then an optional
# trailing [cwd] positional that resolves the project key.
librarian_cli_lessons_reconsider() {
	local limit=0 cwd="" reason="no_versions"
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--limit) limit="${2:-0}"; shift 2 ;;
			--reason) reason="${2:-}"; shift 2 ;;
			--*) printf 'unknown option: %s\n' "$1" >&2; return 1 ;;
			*) cwd="$1"; shift ;;
		esac
	done

	case "$reason" in
		no_versions|schema_invalid) ;;
		*)
			printf 'cannot reconsider %s: only no_versions and schema_invalid are replayable\n' "$reason"
			return 1
			;;
	esac

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	local ids
	ids=$(librarian_lesson_remove_declined "$key" "$reason") || return 1
	[[ -z "$ids" ]] && { printf 'Nothing to reconsider: no %s declines.\n' "$reason"; return 0; }

	# remove_declined has already rewritten the file, so anything not replayed
	# here has to have its decline put back. Without that, a --limit run would
	# silently make every remaining id eligible on the next scan, unreviewed.
	local id artifact result session count=0
	while IFS= read -r id; do
		[[ -z "$id" ]] && continue
		if [[ "$limit" -gt 0 && "$count" -ge "$limit" ]]; then
			printf '%s: stopped at --limit %s\n' "$id" "$limit"
			librarian_lesson_append_declined "$key" "$id" "$reason"
			continue
		fi
		artifact=$(librarian_archivist_load_by_id "$key" "$id" 2>/dev/null)
		if [[ -z "$artifact" ]]; then
			printf '%s: artifact missing, decline kept\n' "$id"
			librarian_lesson_append_declined "$key" "$id" "$reason"
			continue
		fi
		if [[ "$reason" != "no_versions" ]]; then
			session=$(printf '%s' "$artifact" | jq -r '.session_id // ""' 2>/dev/null)
			if [[ -n "$session" ]]; then
				printf '%s: has a session, decline kept\n' "$id"
				librarian_lesson_append_declined "$key" "$id" "$reason"
				continue
			fi
		fi
		result=$(librarian_lesson_transform_one "$key" "$artifact")
		case "$result" in
			# skipped:seen means a proposal or another decline already records
			# it, which is a verdict too; writing this one back would duplicate it.
			proposed:* | declined:* | skipped:seen) printf '%s: %s\n' "$id" "$result" ;;
			*)
				# Not a verdict. transform_one writes nothing on a skip or an
				# unavailable call so a later scan can retry, but a replayed
				# artifact is older than the watermark and no scan reads it again.
				# Only the decline keeps it reachable (ONL-186).
				printf '%s: %s, decline kept\n' "$id" "${result:-unavailable}"
				librarian_lesson_append_declined "$key" "$id" "$reason"
				;;
		esac
		count=$((count + 1))
	done <<< "$ids"

	printf 'Reconsidered %s artifact(s).\n' "$count"
}

# List lessons that are approved but still held, with when each becomes
# shippable. This is the only surface between an unattended promotion and the
# pool, so it prints the claim too — an id alone is not reviewable.
#
# Arg shape follows librarian_cli_lessons_promote: options, then an optional
# trailing [cwd] positional that resolves the project key.
librarian_cli_lessons_queue() {
	local cwd=""
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--*) printf 'unknown option: %s\n' "$1" >&2; return 1 ;;
			*) cwd="$1"; shift ;;
		esac
	done

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	local dir held_dir file id shippable claim found=0
	dir=$(librarian_lessons_dir "$key")
	held_dir=$(librarian_lesson_held_dir "$key")
	if [[ -d "$held_dir" ]]; then
		for file in "${held_dir}"/*.json; do
			[[ -f "$file" ]] || continue
			found=1
			id=$(basename "$file" .json)
			shippable=$(jq -r '.shippable_after // "unknown"' \
				"${dir}/proposals/${id}.json" 2>/dev/null) || shippable="unknown"
			claim=$(jq -r '.claim // ""' "$file" 2>/dev/null)
			printf '%s  shippable %s  %s\n' "$id" "$shippable" "$claim"
		done
	fi
	[[ "$found" -eq 0 ]] && printf 'Nothing is waiting to leave this machine.\n'
	return 0
}

# Kill a held lesson before it ships. Writes a tombstone so the same content is
# not re-proposed, and a declined row so the ledger records that a human
# overrode the jury.
librarian_cli_lessons_veto() {
	local lesson_id="" reason="" cwd=""
	local positional=0
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--*) printf 'unknown option: %s\n' "$1" >&2; return 1 ;;
			*)
				case "$positional" in
					0) lesson_id="$1" ;;
					1) reason="$1" ;;
					*) cwd="$1" ;;
				esac
				positional=$((positional + 1))
				shift
				;;
		esac
	done
	[[ -z "$lesson_id" ]] && { printf 'usage: librarian_cli lessons veto <lesson_id> [reason] [cwd]\n'; return 1; }

	local key
	_librarian_cli_project_key key "$cwd"
	[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }

	local held_dir path dir artifact_id
	dir=$(librarian_lessons_dir "$key")
	held_dir=$(librarian_lesson_held_dir "$key")
	path="${held_dir}/${lesson_id}.json"

	# "not held" used to fire identically for a typo'd id, a lesson that was
	# never held (human-asserted, or judged but not yet promoted), and one
	# whose window already elapsed so it shipped — three situations a human
	# trying to stop a publication needs to tell apart.
	if [[ ! -f "$path" ]]; then
		if [[ -f "${dir}/approved/${lesson_id}.json" ]]; then
			printf 'Lesson %s has already shipped; it cannot be recalled from here.\n' \
				"$lesson_id" >&2
		elif [[ -f "${dir}/proposals/${lesson_id}.json" ]]; then
			printf 'Lesson %s is not held: it was never promoted.\n' "$lesson_id" >&2
		else
			printf 'Lesson %s is not held: no such lesson.\n' "$lesson_id" >&2
		fi
		return 1
	fi

	artifact_id=$(jq -r '.artifact_id // ""' "${dir}/proposals/${lesson_id}.json" 2>/dev/null)
	rm -f "$path" || return 1

	# The held file is gone at this point, so the lesson genuinely cannot
	# ship — returning failure here would misreport that and invite a
	# pointless re-run (a second `veto` on the same id only hits the refusal
	# above). But a lost declined-ledger row is a real defect, an audit trail
	# with a hole in it, so it must not be swallowed silently: same reasoning
	# librarian_lesson_promote's stamp-failure path uses for a failure that
	# happens AFTER its terminal record is already on disk — report it on
	# stderr, keep the success line on stdout.
	if [[ -z "$artifact_id" ]]; then
		printf 'Lesson %s vetoed, but its artifact_id could not be resolved (proposal missing or unreadable); no declined-ledger row was recorded.\n' \
			"$lesson_id" >&2
	elif ! librarian_lesson_append_declined "$key" "$artifact_id" vetoed "$reason" "" "$lesson_id"; then
		printf 'Lesson %s vetoed, but the declined-ledger row could not be written; the audit trail is incomplete.\n' \
			"$lesson_id" >&2
	fi
	# The held file is already gone, so the veto happened whether or not the
	# ledger row landed. Only whether a reason was given rides on the bus; the
	# reason is in the ledger (ONL-116).
	librarian_lesson_emit "librarian.lesson.vetoed" "$(jq -cn --arg id "$lesson_id" \
		--argjson g "$([[ -n "$reason" ]] && echo true || echo false)" \
		'{lesson_id: $id, reason_given: $g}')"
	printf 'Lesson %s vetoed; it will not leave this machine.\n' "$lesson_id"
	return 0
}

# The rubric a lesson's verdict will be recorded against, as JSON, or a
# one-line reason it has none (and exit 1). `lessons rubric` and `lessons
# judge-prompt` both resolve through here, so the criteria a judge is shown
# and the ones the recorder checks cannot come from two resolutions.
#
# Usage: _librarian_cli_lesson_rubric <lesson_id|org|public> [cwd]
_librarian_cli_lesson_rubric() {
	local target="${1:-}"
	local cwd="${2:-}"

	local visibility asserted_by="human"
	case "$target" in
		private | org | public) visibility="$target" ;;
		*)
			local key path
			_librarian_cli_project_key key "$cwd"
			[[ -z "$key" ]] && { printf 'No project key resolvable from this directory.\n'; return 1; }
			path="$(librarian_lessons_dir "$key")/proposals/${target}.json"
			[[ -f "$path" ]] || { printf 'Lesson %s not found.\n' "$target"; return 1; }
			visibility=$(jq -r '.visibility // ""' "$path" 2>/dev/null)
			asserted_by=$(jq -r '.asserted_by // "human"' "$path" 2>/dev/null)
			[[ -z "$asserted_by" || "$asserted_by" == "null" ]] && asserted_by="human"
			;;
	esac

	if [[ "$visibility" == "private" ]]; then
		printf 'private lessons run no jury, so there is no rubric to hand a judge.\n'
		return 1
	fi

	local rubric_id
	rubric_id=$(librarian_lesson_rubric_id_for_visibility "$visibility" "$asserted_by") || {
		printf 'Lesson %s has an unrecognized visibility: %s\n' "$target" "$visibility"
		return 1
	}
	librarian_lesson_rubric_get "$rubric_id" || {
		printf 'rubric %s is not defined in config.\n' "$rubric_id"
		return 1
	}
}

# Print a rubric's criteria, with their definitions, for inspection. It is not
# what judges are handed: the attended walk gives them `lessons judge-prompt`.
# Same renderer as the unattended prompt, so the two panels cannot score two
# different questions under one criterion name (ecosystem-1z07vm.6).
#
# Given a lesson id, it resolves the rubric the recorder will check that lesson
# against: visibility AND asserted_by, the same pair librarian_lesson_judge
# reads. A bare visibility resolves the human rubric. With lesson_auto on, the
# confirmed queue holds model-asserted lessons too, whose rubric adds
# `disclosure` even at org (ONL-208).
#
# Usage: librarian_cli_lessons_rubric <lesson_id|org|public> [cwd]
librarian_cli_lessons_rubric() {
	local target="${1:-}"
	local cwd="${2:-}"
	[[ -z "$target" ]] && { printf 'usage: librarian_cli lessons rubric <lesson_id|org|public>\n'; return 1; }

	local rubric
	rubric=$(_librarian_cli_lesson_rubric "$target" "$cwd") || { printf '%s\n' "$rubric"; return 1; }
	librarian_lesson_rubric_render_criteria "$rubric"
}

# The whole prompt a judge is handed for one lesson: the same text the
# unattended jury is dispatched with (librarian_lesson_judge_prompt), so the
# attended walk's judges also see observed_on, unresolved and what the scope
# kind means. A prompt the agent assembled itself left those out, and judges
# then scored a range derived by D4 as too narrow (ONL-316).
#
# Usage: librarian_cli_lessons_judge_prompt <lesson_id> [cwd]
librarian_cli_lessons_judge_prompt() {
	local lesson_id="${1:-}"
	local cwd="${2:-}"
	[[ -z "$lesson_id" ]] && { printf 'usage: librarian_cli lessons judge-prompt <lesson_id>\n'; return 1; }
	case "$lesson_id" in
		private | org | public | --*)
			printf 'judge-prompt takes a lesson id; the prompt carries the lesson itself.\n'
			return 1
			;;
	esac

	local rubric
	rubric=$(_librarian_cli_lesson_rubric "$lesson_id" "$cwd") || { printf '%s\n' "$rubric"; return 1; }

	local key path candidate prompt
	_librarian_cli_project_key key "$cwd"
	path="$(librarian_lessons_dir "$key")/proposals/${lesson_id}.json"
	candidate=$(jq -c '.candidate // empty' "$path" 2>/dev/null)
	prompt=$(librarian_lesson_judge_prompt "$candidate" "$rubric")
	[[ -z "$prompt" ]] && { printf 'Lesson %s has no candidate to judge.\n' "$lesson_id"; return 1; }
	printf '%s\n' "$prompt"
}

librarian_cli_lessons() {
	local verb="${1:-list}"
	shift || true
	case "$verb" in
		list) librarian_cli_lessons_list "$@" ;;
		show) librarian_cli_lessons_show "$@" ;;
		nominate) librarian_cli_lessons_nominate "$@" ;;
		pass) librarian_cli_lessons_pass "$@" ;;
		keep-local) librarian_cli_lessons_keep_local "$@" ;;
		withdraw) librarian_cli_lessons_withdraw "$@" ;;
		judge) librarian_cli_lessons_judge "$@" ;;
		promote) librarian_cli_lessons_promote "$@" ;;
		reconsider) librarian_cli_lessons_reconsider "$@" ;;
		queue) librarian_cli_lessons_queue "$@" ;;
		veto) librarian_cli_lessons_veto "$@" ;;
		defer) librarian_cli_lessons_defer "$@" ;;
		reobserve) librarian_cli_lessons_reobserve "$@" ;;
		status) librarian_cli_lessons_status "$@" ;;
		rubric) librarian_cli_lessons_rubric "$@" ;;
		judge-prompt) librarian_cli_lessons_judge_prompt "$@" ;;
		*) printf 'unknown lessons action: %s\n' "$verb"; return 2 ;;
	esac
}

librarian_cli() {
	local action="${1:-list}"
	shift || true
	# The skill sources these libs and calls straight in; no hook ran first, so
	# nothing has loaded config. Without this every rubric lookup missed and
	# `lessons judge` failed after its judges were already paid for (ONL-208).
	# Loaded from the working directory, which is where the skill runs.
	librarian_config_ensure_loaded "$(pwd)"
	case "$action" in
		list) librarian_cli_list "$@" ;;
		show) librarian_cli_show "$@" ;;
		accept) librarian_cli_accept "$@" ;;
		reject) librarian_cli_reject "$@" ;;
		defer) librarian_cli_defer "$@" ;;
		status) librarian_cli_status "$@" ;;
		lessons) librarian_cli_lessons "$@" ;;
		*) printf 'unknown action: %s\n' "$action"; return 2 ;;
	esac
}
