# omp setup: Codex plans and reviews, Claude Code writes the code

Migrated from a Codex CLI `config.toml` + a Claude Code "call codex to review"
skill. This file explains why each piece is shaped the way it is, so the
reasoning survives when the config is edited six months from now.

## The idea in one line

omp runs on Codex (ChatGPT login) and owns the plan, the orchestration and the
review. Whenever code has to be written, it hands the slice to the **Claude
Code CLI**, which writes it; Codex reviews what Claude wrote and sends findings
back into the same Claude session until review passes. Nothing is accepted
until it has been executed rather than merely read.

```
omp driver (openai-codex/gpt-6.1-sol)
  plan      plan-codex + plan-claude  (both Codex models today)
  code      implementer (gpt-6-sol wrapper) --> claude -p --model claude-sonnet-5-5
  review    astra-high-review (Codex)  --CHANGES_REQUIRED-->  implementer
                                          --resume <session_id>--> same Claude session
  prove     driver runs the repro / tests
```

## Tiers

The shared task-routing guide (`.config/claude/rules/task-routing.md`, loaded by
Claude Code, Codex and agy on every machine) sorts each task into trivial,
standard or hard. The full pipeline in this file is the hard tier. Smaller
tasks use less of it:

| tier | plan | code | review |
|---|---|---|---|
| trivial | none | `implementer` | none: the driver runs the tests and the lint |
| standard | short, in the `implementer` brief | `implementer` | one `sol-high-review` |
| hard | `/plan` | `/ship` | `astra-high-review` per slice, then the final gate |

Two `CHANGES_REQUIRED` verdicts on one task, or a `sol-high-review` that
recommends escalation, move the task up one tier.

For the hard tier, `astra-high-review` gives one of the two approvals that the
final gate of the guide needs. Get the second approval from another strong
model on the same head commit before the merge.

## Why cross-vendor

Same-model review shares the reviewer's blind spots with the author's.

This is not theoretical. In an earlier project, a reviewer found a time-boundary
bug. The first fix read correctly, reviewed clean, and was still wrong: only a
live test showed it, because the local clock can run ahead of the remote
service's clock. The real fix was structural: decide what is complete from the
remote service's own data, so no clock is involved.

Two lessons, both encoded below:

1. A different vendor catches what the first one structurally cannot.
2. A verdict is not proof. Running the code is proof.

## Model tiers

Since 2026-09-30 every omp model runs through omp's **built-in `openai-codex`
provider** — ChatGPT Codex over OAuth (`chatgpt.com/backend-api/codex/responses`).
The apikey.fan gateway providers (`codex`, `claude`) are commented out in
`models.yml` and kept only for rollback.

Claude is not an omp model any more. It is reached only through the Claude
Code CLI (`claude -p`, Claude's own login in `~/.claude/.credentials.json`),
and only for writing code, pinned to `--model claude-sonnet-5-5` (Sonnet 5.5).
That id needs Claude Code ≥ 2.1.285 — 2.1.280 rejected it as
`unrecognized_model` on 2026-09-30; update with `claude update`. That keeps the writer and the
reviewer on different vendors. Planning is the exception: `plan-claude` runs on
Codex `gpt-6-sol`, so plan consensus is two OpenAI models, which share more
blind spots than two vendors — lean on the "running the code is proof" rule.

### Authentication

```bash
omp login openai-codex-device   # headless / over SSH: prints a code to enter in a browser
omp login openai-codex          # when a local browser can take the redirect
~/dotfiles/.config/omp/check-models.sh   # every configured selector must print "ok"
claude -p "Reply with exactly: ok" --model claude-sonnet-5-5 --output-format json   # Claude Code logged in
```

`check-models.sh` exits non-zero and lists what the provider actually serves if
any selector is missing. The ChatGPT `prolite` plan serves (2026-09-30):
`gpt-5.5`, `gpt-5.6-{luna,sol,terra}`, `gpt-6-{astra,luna,sol}` and
`gpt-6.1-sol`. `gpt-6.1-sol` needs **omp ≥ 18.4.4** — 18.3.4's catalog lacked
it and reported the selector missing. Update with `omp update` (it needs
`~/.local/bin` on `PATH`).

### Rollback to the gateway

Uncomment the `providers:` block in `models.yml` (and drop `providers: {}`),
then rewrite `openai-codex/` back to `codex/` — and `plan-claude` to
`claude/claude-sonnet-5` — in `config.yml`, `max.yml` and `agents/*.md`.
`implementer` keeps calling the Claude Code CLI either way.

| role | model | why |
|---|---|---|
| `default` | `openai-codex/gpt-6.1-sol:high` | driver: plans, decides, integrates; the model every session starts on |
| `task` | `openai-codex/gpt-5.6-terra` | generic subagents, the cheap bulk |
| `smol` | `openai-codex/gpt-6-sol` | titles, summaries, throwaway lookups |
| `slow`, `plan` | `openai-codex/gpt-6-astra:high` | deep reasoning on request |

Big model where judgment compounds, cheap models where volume lives. Research
and mechanical edits (`scout`, `sonic`) stay on `sol` because they are most of
the token spend and gain nothing from reasoning depth.

## The agents

| agent | model | writes code? |
|---|---|---|
| `plan-codex` | `openai-codex/gpt-6-astra:high` | no |
| `plan-claude` | `openai-codex/gpt-6-sol:high` | no |
| `implementer` | `openai-codex/gpt-6-sol:medium` → **Claude Code CLI** (`claude -p --model claude-sonnet-5-5`) | Claude does |
| `astra-high-review` | `openai-codex/gpt-6-astra:high` | no |
| `sol-high-review` | `openai-codex/gpt-6-sol:high` | no |

`implementer` never edits files itself. It writes a brief to
`/tmp/omp-claude-<slice>.md`, runs `claude -p` from the repo root with
`--permission-mode bypassPermissions --output-format json` (omp already runs
`approvalMode: yolo`), then checks the result against git rather than trusting
Claude's summary: HEAD must be unchanged (Claude may not commit) and every
changed file must be inside the slice. It returns Claude's `session_id`; fix
rounds pass that back with `--resume <session_id>`, so Claude fixes its own
change with its context intact instead of a fresh session relearning it.

The reviewer is always a different vendor from the writer: Claude writes,
Codex (`astra-high-review`) reviews. Never route review to Claude.

### Why the planners default to DISAGREE

An agreeable reviewer is worth nothing. `AGREE` is defined as "I would ship this
exactly as written, and I checked its claims against the code myself". Every
disagreement must carry `file:line` or an observed behaviour as evidence.
"I would structure it differently" is explicitly banned — a style preference
costs a full round trip and buys nothing.

### Why they plan blind

Round 1 dispatches both planners in one batch so neither sees the other's
answer. Their value is failing differently; showing one the other's plan first
collapses two independent opinions into one.

### Why the implementer may not improve the plan

A plan both vendors ratified, quietly changed by the implementer, is worse than
either plan — because nobody reviewed the change. The implementer stops and
reports instead.

## The flow

```
/plan <task>
  round 1  plan-codex  ┐ parallel, blind
           plan-claude ┘
  round 2  each critiques the peer's plan (AGREE / DISAGREE + evidence)
  round 3  both AGREE      -> settled
           one disagrees   -> driver adjudicates against the code, re-run
           both disagree   -> task is underspecified, ask the user
           cap: 3 rounds, then report both positions

implementer   briefs Claude Code, which writes exactly the settled slice
astra-high-review  peer review -> APPROVE | CHANGES_REQUIRED + findings
              CHANGES_REQUIRED -> implementer --resume <session_id> -> review the FIXED state again
prove         reproduce, fix, confirm the reproduction stops triggering
```

The re-review step is load-bearing: the last change made is the one nobody has
looked at. It is how the `limit=1` pagination bug was caught — introduced *while
fixing* the reviewer's previous finding.

## Long-running work

`/ship <task>` encodes the full pipeline. The parts that matter:

- **Review per slice, not per PR.** A reviewer reading 200 lines with fresh
  context finds more than one reading 6,000 at the end, and finds it while
  reversing the decision is still cheap.
- **Parallel implement, serial review.** Independent slices go out as one batch
  with interfaces decided up front in the shared context. Two agents negotiating
  a contract mid-flight produce two different contracts.
- **No mid-flight validation.** Subagents skip formatters, linters and the test
  suite; siblings are editing concurrently and a full run trips over their
  half-finished work. The driver runs those once, at the end.
- **Context is the real budget.** Long tasks die from context exhaustion, not
  difficulty. Bulk reading goes to `sol` scouts returning compressed findings;
  payloads move as `local://` paths; the driver's context holds decisions and
  invariants, not file dumps.

## Hard problems

```bash
omp --config ~/.omp/agent/max.yml
```

Bumps every thinking stage to `max`: planners, reviewers, driver. `implementer`
stays on `medium` — it only drives Claude Code, which does the thinking. `scout` and `sonic` deliberately stay on `sol`. Per-run, so
it never leaks into ordinary work.

## Secrets

Credentials are omp's own OAuth store from `omp login` (in `agent.db`, never in
this repo). The disabled gateway block in `models.yml` still shows how a key was
resolved at request time, without a literal secret:

```yaml
apiKey: '!/bin/sed -n "s/.*\"OPENAI_API_KEY\": *\"\([^\"]*\)\".*/\1/p" $HOME/.codex/auth.json'
```

Codex CLI and omp therefore share one source of truth, and this repo stays safe
to commit. Two details in that line are deliberate:

- **`$HOME`, not a hardcoded path.** The secret command runs through a shell, so
  `$HOME` expands — verified by pointing it at a nonexistent file and watching
  auth fail, which also proves the key is resolved per request rather than
  cached. A hardcoded `/root` would work only on this box.
- **`/bin/sed`, spelled absolutely.** `jq` on this host is an omp-internal shim
  rather than a real binary, and secret resolution must not depend on the
  harness it is configuring.

## Codex TOML settings that did not migrate

| setting | why |
|---|---|
| `review_model = "gpt-5.6-astra"` | no such model on the gateway at migration; reviewers use `gpt-6-astra`. |
| `mcp_servers.github` | `/root/.local/bin/github-mcp-codex` does not exist here; omp's native `github` tool is enabled instead. |
| `[projects."<path>"]` entries | the directories do not exist on this host; `approvalMode: yolo` covers trust anyway. |
| `windows_wsl_setup_acknowledged`, `network_access`, `tui.model_availability_nux`, `notice.hide_rate_limit_model_nudge` | no omp equivalent; they are Codex-TUI bookkeeping, not behaviour. |

Everything else mapped: `model_context_window` → `contextWindow`,
`model_auto_compact_token_limit` → `compaction.thresholdTokens`,
`effective_context_window_percent` → `compaction.thresholdPercent`,
`approval_policy = "never"` + `sandbox_mode` → `tools.approvalMode: yolo`,
`model_reasoning_effort` → `defaultThinkingLevel`, `features.goals` →
`goal.enabled`, `max_concurrent_threads_per_session` → `task.maxConcurrency`,
`tui.status_line` → `statusLine`, `disable_response_storage` →
`compat.supportsStore`.

## Where these files live

This repo is the single source of truth. `~/.omp/agent` holds symlinks into it:

```
.config/omp/config.yml    ->  ~/.omp/agent/config.yml
.config/omp/models.yml    ->  ~/.omp/agent/models.yml
.config/omp/max.yml       ->  ~/.omp/agent/max.yml
.config/omp/agents/       ->  ~/.omp/agent/agents
.config/omp/commands/     ->  ~/.omp/agent/commands
```

Applied by `./install.sh --link-omp` (or `--all`), reported by `--status`, and
idempotent. `ARCHITECTURE.md` is not linked: it is documentation, not config.

Everything omp keeps in `~/.omp/agent` that is *not* linked — `agent.db`,
`history.db`, `models.db`, `sessions/`, `terminal-sessions/`, `cache/` — is
runtime state and stays out of the repo. `sessions/` in particular holds full
conversation transcripts, so tracking it would leak far more than config.

### Why symlinking config.yml is safe

omp rewrites `config.yml` whenever a setting changes (`/settings`, `/model`,
`omp config set`). If it wrote atomically — temp file plus rename — the symlink
would be **replaced by a regular file** and this repo would silently stop being
the source of truth.

It does not. Verified by pointing `~/.omp/agent/config.yml` at a scratch target,
running `omp config set` twice, and confirming both that the link survived and
that the new value landed in the target file. omp edits in place, so writes flow
through into this repo.

That makes `git diff` here the audit trail for everything omp does to its own
config.

## Files, and who owns them

```
config.yml    roles, agent model overrides, approval, compaction, status line
models.yml    the codex provider and its three models
max.yml       hard-problem overlay, loaded per run with --config
agents/       plan-codex, plan-claude, implementer, astra-high-review, sol-high-review
commands/     /plan (consensus), /review (diff review loop), /ship (full pipeline)
```

**`config.yml` is machine-owned. Never put comments in it.** The rewrite above
reserialises the YAML and **deletes every comment**. Measured, not assumed: a
single `omp config set symbolPreset unicode` removed all nine rationale comments
while leaving every value intact. That is why the reasoning lives in this file.

Everything else is hand-owned and omp does not write it: `models.yml`, `max.yml`,
`agents/*.md`, and `commands/*.md` keep their comments across runs.

## Surviving upgrades

The binary lives at `~/.local/bin/omp`; configuration lives at `~/.omp/agent`
and, through the symlinks, here. Separate trees, so upgrading the binary cannot
clobber this config. What an upgrade *can* do is migrate settings in place —
bump `setupVersion`, rename a key, write a new default.

Which is the point of keeping it in git. The protection is not that omp leaves
the files alone; it is that anything it changes shows up as a diff:

```bash
cd ~/dotfiles && git diff .config/omp   # what did the upgrade or /settings change?
git checkout .config/omp/config.yml     # reject it
```

Skim that diff after an upgrade. A migration that silently retargets a model
role is otherwise invisible until a cheap model starts doing review work.

## Setting this up on a new machine

```bash
git clone git@github.com:bugb/dotfiles.git ~/dotfiles
cd ~/dotfiles && ./install.sh --no-deps --link-omp
```

Then provide the key the codex provider reads:

```bash
mkdir -p ~/.codex && chmod 700 ~/.codex
printf '{\n  "OPENAI_API_KEY": "sk-..."\n}\n' > ~/.codex/auth.json
chmod 600 ~/.codex/auth.json
```

Claude models authenticate separately through omp's own credential store; this
repo carries no Anthropic credentials either.
