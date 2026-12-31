# claude

A status line for Claude Code. One file, works on macOS and Linux.

```
⚑ main* │ work/dotfiles │ Opus 5·max │ 🌤 +30°C │ cpu 28% │ ram 4.7G/16G │ disk 27G/228G │ ↑96.9M ↓354k │ ctx 42% │ $1.20 │ 5h 18% 7d 31%
```

## Install

`../../install.sh` does this as part of a normal run. By hand:

```bash
ln -sfn "$PWD/.config/claude/statusline.py" ~/.claude/statusline.py
python3 ~/.claude/statusline.py --install-settings
```

Then **restart Claude Code, or open `/hooks` once**, so the new configuration
loads. Until then the directory stays pinned to wherever the session started —
see "following `cd`" below.

`--install-settings` merges the status line key, the default model
(`"model": "opus"`, the alias for the newest Opus; an exported
`ANTHROPIC_MODEL` overrides it, so do not set that in your shell profile), a
`CwdChanged` hook and the `PreCompact` hook (see below) into `~/.claude/settings.json` and leaves
everything else untouched. It backs the previous file up and is safe to re-run.
That file is merged rather than symlinked because it also holds machine-local
preferences and anything Claude Code writes to it itself.

Requirements: `python3` (standard library only), `git`, and `curl` for the
weather. Nothing else.

## Compaction hook

`hooks/precompact.sh` is a `PreCompact` hook. Claude Code runs it before every
compaction, by hand (`/compact`) or by itself (auto). The text it prints becomes
extra instructions for the summary. It asks the summary to keep:

1. the user's current goal and latest decisions
2. every open PR, branch and commit SHA, with its review state
3. live systems changed, armed or deployed, each with its rollback
4. running background agents and processes: purpose, id or pid, output file
5. questions waiting on the user, and what is blocked on them
6. rules and limits the user set
7. exact paths, commands and numbers already established

and to drop raw tool output and narration.

**Per-project extras.** If `$CLAUDE_PROJECT_DIR/.claude/compact-focus.md`
exists, the hook adds its text after the list. Use it for facts only that
project needs, such as the names of the live services. The whole output is cut
at 4 KB.

The script always exits 0. Exit code 2 would block compaction, so the hook
never uses it.

**Install.** `../../install.sh` links the script to
`~/.claude/hooks/precompact.sh` and adds this entry to
`~/.claude/settings.json` (`--install-settings` is safe to re-run, and does not
add the hook twice):

```json
"PreCompact": [{"hooks": [{"type": "command",
  "command": "sh \"$HOME/.claude/hooks/precompact.sh\" || true", "timeout": 10}]}]
```

By hand:

```bash
mkdir -p ~/.claude/hooks
ln -sfn "$PWD/.config/claude/hooks/precompact.sh" ~/.claude/hooks/precompact.sh
python3 ~/.claude/statusline.py --install-settings
```

Then restart Claude Code, or open `/hooks` once.

## English tip hook

`hooks/english-tip.py` is a `UserPromptSubmit` hook. On each message the user
types, it runs `claude -p --model haiku` with the rules of
`skills/english-coach/SKILL.md` and prints the "English tip" it gets back.
Claude Code adds that text to the context, and the main model starts its reply
with the tip. Haiku does the grammar check, one call per message. The main
model copies the tip, which costs a few extra tokens. It adds about 3 to 10 seconds before each reply.

The tip shows, in this order: fixes, "Words to learn" (misspelled or mixed-up
words), one "Watch out" line for a critical issue, and rewrites in other tones.

- The child call loads no settings, hooks, plugins, MCP servers or tools, and
  sets `ENGLISH_TIP_CHILD=1`, so it can never start the hook again.
- It skips slash commands, messages under 12 or over 3000 characters, and
  non-interactive runs (`claude -p`, the SDK).
- Haiku answers in JSON that `--json-schema` checks. The script builds the tip from short, single-line
  fields, so text in a message cannot reach the main model as free text.
- No mistakes, an error or a timeout (25 s) means no tip. The script always
  exits 0, so it never blocks a message.
- **Mistake log (optional).** After a tip, the hook also tells the main model
  to update a short list of repeated mistakes in MemDB, after it answers the
  task. Grammar is counted by a fixed set of labels, such as "article" or
  "tense", and a label that reaches 3, 5, 10, 15 and so on brings a
  "Watch out" line. The label list
  is in both the hook (`LOG_KINDS`) and the skill: change them together. The
  rules are in the skill, under "Mistake log". This needs MemDB in
  `/mcp`. A claude.ai connector shows up there by itself when Claude Code is
  signed in with that account. Without MemDB, the tip works as usual and
  nothing is logged. This repo is public, so keep the
  MemDB address, tokens and real mistakes out of it.
- `ENGLISH_TIP=off` turns it off. `ENGLISH_TIP_MODEL=sonnet` picks another
  model.

**Install.** `../../install.sh` links the script to
`~/.claude/hooks/english-tip.py`, and `--install-settings` adds:

```json
"UserPromptSubmit": [{"hooks": [{"type": "command",
  "command": "python3 \"$HOME/.claude/hooks/english-tip.py\" 2>/dev/null || true", "timeout": 30}]}]
```

Then restart Claude Code, or open `/hooks` once.

**Compaction advice for long sessions.**

- Keep auto-compact on, with the default `auto` window (about 400K tokens on a
  1M-context Opus). Do not set `DISABLE_AUTO_COMPACT` or
  `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE`.
- At a task boundary, when no agent is mid-run, run `/compact <focus>` by hand.
  The focus text guides the summary, together with this hook's text.
- Do not press Esc while compaction runs. An interrupt once stopped the running
  background agents.

## Shared rules

`rules/` holds instructions that every Claude Code session on every machine
loads, such as the reply writing style. `install.sh` links the folder to
`~/.claude/rules/shared`. Claude Code reads every `.md` file under
`~/.claude/rules/`, including through that link, at session start.

| Rule | What it does |
| --- | --- |
| [`writing-style.md`](rules/writing-style.md) | The style of every direct reply |
| [`task-routing.md`](rules/task-routing.md) | Sorts each code task into trivial, standard or hard, and sets the coder, the reviewers and the merge gate for each tier |
| [`boss-session.md`](rules/boss-session.md) | How one session coordinates the others, how a session answers its notes, and the models of the boss, its helpers and the worker sessions |

`task-routing.md` is also the global instruction file of the other coding
agents. `install.sh` links it to `~/.codex/AGENTS.md` (Codex) and
`~/.gemini/AGENTS.md` (agy) on each machine where that agent is set up, so the
three agents follow one flow. `sync.sh` adds the link when no `AGENTS.md` is
there yet. `./install.sh --link-agents` replaces an `AGENTS.md` that is already
there, and keeps the old file as a backup. Keep that file free of words that
only Claude Code understands.

### Sessions at a glance

When several sessions run at the same time, one boss session coordinates the
others. [`boss-session.md`](rules/boss-session.md) holds the rules. The diagram
is also in [ARCHITECTURE.md](../../ARCHITECTURE.md#8-agent-sessions-one-boss-many-workers).
From a phone or away from the PC, the operator talks only to the boss session,
through the Claude app, and the boss manages the other sessions.
The boss gives tasks to worker sessions first, and it uses helpers only
sometimes: Sonnet for small work, Opus for harder work. All judgement stays with
the boss.

```mermaid
flowchart TB
  OP([operator]) <--> B["boss session<br/>Claude Fable<br/>decides, plans, reviews<br/>(all judgement)"]
  B -. "sometimes, small work" .-> H1["helper agent: Sonnet<br/>small work"]
  B -. "sometimes, harder work" .-> H2["helper agent: Opus<br/>harder work"]
  B <-- "tasks first: notes and idle notices" --> W1["worker session<br/>Opus is the driver"]
  B <-- "tasks first: notes and idle notices" --> W2["worker session<br/>Opus is the driver"]
  OP <--> W1
  W1 --> C["Sonnet, effort high<br/>writes the code"]
  C --> R["reviewers<br/>agy, Codex, Fable<br/>2 of 3 at the hard gate"]
  R --> M([push, merge, deploy])
```

The same diagram is in `ARCHITECTURE.md`. Change both copies together.

### Task routing at a glance

The rule file has no diagram, because every agent session loads it and a
diagram costs tokens there. This one is for people.

```mermaid
flowchart LR
  T([code task]) --> O["Claude Code on Opus<br/>main orchestrator<br/>picks the tier"]

  subgraph TRIVIAL["TRIVIAL: small, obvious fix"]
    direction TB
    A1["Sonnet makes the change"] --> A2["tests and lint"] --> A3([push and merge])
  end

  subgraph STANDARD["STANDARD: everything else"]
    direction TB
    B1["Sonnet, effort high<br/>writes the change"] --> B2["1 reviewer, other vendor<br/>Codex or agy"] --> B3([push and merge])
  end

  subgraph HARD["HARD: money, auth, data, prod, publishing"]
    direction TB
    C1["Opus writes the plan"] --> C2["Sonnet, effort high<br/>writes the PR"] --> C3["review rounds<br/>agy, Codex, Opus"] --> C4["final gate<br/>2 of 3 approve<br/>on the same head:<br/>Fable, agy, Codex"] --> C5([push, merge and deploy])
  end

  O --> TRIVIAL
  O --> STANDARD
  O --> HARD
  TRIVIAL -. "tests fail<br/>after one fix" .-> STANDARD
  STANDARD -. "CHANGES_REQUIRED<br/>twice" .-> HARD
```

Solid arrows are the normal path. Dotted arrows move a task up one tier.

Add a shared rule as a new `.md` file in `rules/`. Put a rule for one machine
only as a plain file in `~/.claude/rules/` on that machine, or in its
`~/.claude/CLAUDE.md`. Neither of those is tracked.

## Shared skills

`skills/` holds Claude Code skills that every machine gets. A skill is one
folder with a `SKILL.md`: frontmatter with `name` and `description`, then the
instructions. Claude Code reads the description at session start and loads the
rest only when a request matches it, or when you run `/<name>`. Unlike a rule,
a skill costs nothing in sessions that do not use it.

`install.sh` links each skill folder on its own to `~/.claude/skills/<name>`, so
skills that exist only on one machine stay in `~/.claude/skills` next to them.
To add a shared skill, create `skills/<name>/SKILL.md` and push. The next
`sync.sh` run on each machine links it; no manifest line is needed.

`SKILL.md` follows the open Agent Skills format, so other agents that read it
can use the same folders.

| Skill | What it does |
| --- | --- |
| [`english-coach`](skills/english-coach/SKILL.md) | Opens each reply with grammar fixes, words to learn and tone rewrites of your message, then does the task. Can log repeated mistakes to MemDB |

The web and Claude Duet do not read this folder. They use the skills saved in
the Claude account, so save a changed skill there by hand. Keep the frontmatter
to fields that claude.ai accepts (`name` and `description` are enough), or the
upload fails. Claude Code signed in with that account also downloads the account
copy, as `anthropic-skills:<name>`; `/<name>` still runs the copy from here.

Use a rule when something must apply to every reply, and a skill when it
applies only to some work or when you want to switch it on yourself.

## What it shows

| Segment | Notes |
| --- | --- |
| branch | red on `master`/`main`, green elsewhere, yellow short-sha when detached; `*` means the worktree is dirty |
| directory | last two path components |
| model | plus effort level, and `·nothink` / `·fast` when set |
| weather | cached 30 minutes, refreshed by a detached background process |
| cpu | 1-minute load average as a share of cores |
| ram | available/total |
| disk | free/total on the volume holding the working directory |
| tokens | cumulative input/output for the session |
| ctx | context window used |
| cost | session cost in USD |
| quota | 5-hour and 7-day plan usage, when the plan reports it |

Every segment is independent: one that cannot be computed drops out rather than
breaking the line. Colours run green to yellow to red as a value approaches its
limit. Set `CLAUDE_STATUSLINE_WEATHER` to change the location from Hanoi.

To remove a segment entirely, delete its entry from the list in `main()`; the
separators adjust themselves.

### Fitting the terminal

The full line is around 134 columns. When that does not fit, Claude Code
truncates it with an ellipsis, so segments are dropped to fit instead — machine
metrics first, since those are ambient and visible from any other terminal,
while the session figures exist nowhere else. The order is `DROP_ORDER`.

Width is detected by asking `/dev/tty` directly. `shutil.get_terminal_size` is
no use here: stdout is a pipe, so it always returns its 80-column fallback.
Set `CLAUDE_STATUSLINE_WIDTH` to override, or `0` to disable dropping and always
print everything.

Emoji and CJK are counted as two columns, because that is what terminals draw —
measuring codepoints instead lets the line overflow by exactly the width of the
weather icon.

## Things worth knowing

**Colour is never the only signal.** The branch carries `⚑` on the default branch
and `⎇` elsewhere, so it still reads correctly with a colour vision deficiency —
red against green is the worst possible pair for that.

**Following `cd`.** The payload Claude Code passes in carries the *session*
directory, which does not move when you `cd`. Claude Code emits a `CwdChanged`
event, but only when a hook for it is registered — so `--install-settings`
registers one that records the new path, and the status line prefers it. This is
why installing needs a restart to take effect.

**Token counting.** The transcript repeats a message's usage record every time it
is rewritten, up to six times, with identical values; counting each occurrence
inflates the total by about half. Each message id is therefore counted once. Only
the bytes appended since the previous render are parsed, so the cost of this does
not grow with session length.

**Memory.** "Available" means reclaimable-without-swapping on both platforms:
`MemAvailable` on Linux, and free + inactive + speculative + purgeable on macOS.
Note that `df /` on macOS reports the capacity of the sealed system volume, which
can look far emptier than the disk really is — the figure here is the shared APFS
container, which is the one that matters.

**Speed.** Roughly 60 ms per render, most of it Python interpreter startup plus
the `git diff` that detects a dirty worktree. Branch detection reads `.git/HEAD`
directly, since `git rev-parse` measures ~15 ms against ~0.04 ms for the file
read. Nothing blocks on the network.
