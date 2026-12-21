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

`--install-settings` merges two keys into `~/.claude/settings.json` and leaves
everything else untouched. It backs the previous file up and is safe to re-run.
That file is merged rather than symlinked because it also holds machine-local
preferences and anything Claude Code writes to it itself.

Requirements: `python3` (standard library only), `git`, and `curl` for the
weather. Nothing else.

## Shared rules

`rules/` holds instructions that every Claude Code session on every machine
loads, such as the reply writing style. `install.sh` links the folder to
`~/.claude/rules/shared`. Claude Code reads every `.md` file under
`~/.claude/rules/`, including through that link, at session start.

| Rule | What it does |
| --- | --- |
| [`writing-style.md`](rules/writing-style.md) | The style of every direct reply |
| [`task-routing.md`](rules/task-routing.md) | Sorts each code task into trivial, standard or hard, and sets the coder, the reviewers and the merge gate for each tier |

`task-routing.md` is also the global instruction file of the other coding
agents. `install.sh` links it to `~/.codex/AGENTS.md` (Codex) and
`~/.gemini/AGENTS.md` (agy) on each machine where that agent is set up, so the
three agents follow one flow. `sync.sh` adds the link when no `AGENTS.md` is
there yet. `./install.sh --link-agents` replaces an `AGENTS.md` that is already
there, and keeps the old file as a backup. Keep that file free of words that
only Claude Code understands.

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
    C1["Opus writes the plan"] --> C2["Sonnet, effort high<br/>writes the PR"] --> C3["review rounds<br/>agy, Codex, Opus"] --> C4["final gate<br/>2 strong approvals<br/>on the same head<br/>at least 1 not Claude"] --> C5([push, merge and deploy])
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
| [`english-coach`](skills/english-coach/SKILL.md) | Opens each reply with grammar fixes and tone rewrites of your message, then does the task |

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
