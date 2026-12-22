# cue

Shows a lesson to the agent at the moment one of its triggers matches what the
agent just did.

## What cue shows, and when

At SessionStart, cue asks the `onlooker` CLI for the armed playbook
(`onlooker playbook --json --armed`) and stores it for the session under
`$ONLOOKER_DIR/cue/<session_id>/armed.json`.

After each `Edit`, `Write`, `MultiEdit`, `NotebookEdit` or `Bash` call, a
PostToolUse hook checks the call against that file:

- A **file trigger** matches the edited file's path, resolved with `realpath`
  and made relative to the repository root. A file outside the repository, or a
  path containing a newline, never matches.
- A **command trigger** matches a segment of the command. Quoted text is
  removed first, heredoc bodies and comments are dropped, then the command is
  split on `&&`, `||`, `;`, `|` and newlines, so
  `echo "pnpm generate:migrations"` does not match.

The matcher is the same one onlooker runs in JavaScript. The shared vectors in
`vectors/trigger-match.json` pin both.

The lesson's claim goes back to the agent as additional context:

```text
A lesson from your pool applies to what you just did (lesson <id>; trigger: your edit to <path>):
<claim>
```

For a command the parenthesis reads `trigger: a command you just ran`. The note
carries context only. It never allows, asks or denies anything.

## Limits

- At most **2 lessons** are shown per tool call. A third matching lesson waits
  for the next match.
- Each lesson is shown **once per session**. The hook claims it by creating
  `<session>/shown/<lesson_id>`, so a lesson already claimed is skipped.

## The event

Each showing records one `cue.lesson.shown` event:

| Field              | Holds                           |
| ------------------ | ------------------------------- |
| `lesson_id`        | the lesson shown                |
| `trigger_id`       | the trigger that matched        |
| `trigger_revision` | that trigger's revision         |
| `tool`             | the tool name, for example Bash |

It leaves out the file path, the command and the claim text. The log says which
lesson was shown, not what the agent was doing.

## After a showing: the window

A showing opens a **window** over the next 20 hooked calls (Edit, Write,
MultiEdit, NotebookEdit and Bash, whether they succeed or fail). The call that
showed the lesson isn't counted. For each later call cue records two things:
whether it matched any of the lesson's triggers again (a **rematch**), and
whether it failed (`PostToolUseFailure`: a non-zero Bash exit, a rejected
edit).

The window closes at the 20th call, at compaction (the note has left the
context, so later calls weren't made with the lesson in view), at session
end, or when a later session's start finds it untouched for 24 hours. A
`cue.window.closed` event records it:

| Field              | Holds                                                        |
| ------------------ | ------------------------------------------------------------ |
| `lesson_id`        | the lesson shown                                             |
| `trigger_id`       | the trigger that showed it                                   |
| `trigger_revision` | that trigger's revision                                      |
| `window_calls`     | the window's length, as configured when it opened            |
| `calls_observed`   | hooked calls after the showing, at most `window_calls`       |
| `rematches`        | calls that matched any of the lesson's triggers again        |
| `rematch_failures` | rematches that failed                                        |
| `failures`         | all failed calls in the window, the base for the line above |
| `close_reason`     | `call_limit`, `compacted`, `session_end` or `swept`          |

### Read it as an observation, not as the lesson's effect

The two numbers to report are the **post-showing rematch count** and the
**post-showing failed-rematch count**. Neither one measures the lesson's
effect, in either direction:

- **A rematch is re-exposure, not a repeated mistake.** A trigger marks where
  a mistake can happen, not the mistake. Fixing what the lesson warns about
  is itself a rematch.
- **A failed rematch is a mistake only for a lesson whose mistake shows up as
  a tool error.** A weak assertion passes, and a deploy of older code
  succeeds. The lesson record doesn't say which kind a lesson is.
- **There is no comparison group.** Every first match shows the lesson, and a
  window exists only in a session already doing the trigger's kind of work.

Below 30 windows for a lesson, show counts, not rates: at that size, a
proportion's 95% interval is wider than ±0.18.

## Configuration

Under `"cue"` in `settings.json`:

| Key                    | Default | Does                                                                     |
| ---------------------- | ------- | ------------------------------------------------------------------------ |
| `window.enabled`       | `true`  | `false` opens no window and emits no `cue.window.closed`                 |
| `window.calls`         | `20`    | The window's length, 1 to 200. Anything else falls back to 20            |
| `retention_days`       | `7`     | Days a session's cue directory is kept                                   |
| `arm_timeout_seconds`  | `10`    | How long arming waits for the `onlooker` CLI                             |

## Adding a trigger

You write a glob or command words, never a regular expression. The CLI
compiles your pattern into the regex cue matches with.

```sh
onlooker trigger add <lesson-id> --file '**/schema.ts'
onlooker trigger add <lesson-id> --command pnpm generate:migrations
```

Manage them with `onlooker trigger list [lesson-id]`,
`onlooker trigger edit <trigger-id> <pattern>` and
`onlooker trigger retire <trigger-id>`.

- **Onlooker CLI 2.24.0 is the minimum.** An older CLI has no `--armed`, so cue
  cannot arm a session with it.
- A file trigger matches only in the repository the session started in.
- `onlooker sync` brings triggers written on other machines.
- Start a new session after changing triggers: they are read when the session
  is armed.

## Known limits

- The lesson is shown **after** the tool runs, not before. cue cannot stop the
  edit it comments on.
- A lesson is **not shown again after a compaction**. The once-per-session
  record survives, but the context that held the note does not.
- A subagent's matching tool call can take the once-per-session showing, and
  the lesson then goes to the subagent's context, not the main agent's.
- Heredoc bodies and comments never match, and a command that follows a
  heredoc in the same Bash call is missed.
- ANSI-C `$'…'` quoting is not handled.
- Only the first 16 KB of a command is matched.
- A session with no `onlooker` CLI on `PATH` is not armed, and cue shows
  nothing. The failure is recorded in hook-health.
- A window counts a subagent's calls as well as the main agent's. They share
  the session.
- Only the five hooked tools count. A call through another tool, or one
  refused at a permission dialog (no hook fires for it), is neither counted
  nor failed.
- A window is lost when its session crashes and no new session starts within
  `retention_days`. That shows up as a `cue.lesson.shown` with no
  `cue.window.closed`.
