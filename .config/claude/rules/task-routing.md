# Task routing and review flow

One guide for every coding agent on every machine: Claude Code, Codex and agy.
Operator rule. PR review flow 2026-12-16, reviewer pool 2026-12-18, tiers 2026-12-21.

Applies to code changes. Give each task the smallest flow that is safe for it.

## Your role

- **Main orchestrator:** a Claude Code session on Opus. Start code tasks there. It picks the tier, gives the code to a Sonnet agent, and calls Codex and agy for review.
- **Boss session:** when one session coordinates the others (see `boss-session.md`), it runs on Claude Fable and does not drive code tasks. It gives each code task to a session on Opus, which is the driver.
- **The operator gave you the task:** you are the driver. Pick the tier, then follow it.
- **Another agent called you to review:** review only. Static read, no edits. Return APPROVE or CHANGES_REQUIRED. Each finding names `file:line`, what breaks, and the fix.
- **Coder:** Claude Code writes all code, for now. A Codex or agy driver does not write the code itself. It gives the work to the Claude Code CLI (`claude -p`), then reviews the result.

## 1. Pick the tier

The tier belongs to the task, not to the repository. Check in this order:

1. **Hard**, if the change touches one of these:
   - money movement or trading logic
   - authentication, credentials or secrets
   - deletion or migration of data
   - production infrastructure or deploy scripts
   - code that publishes or sends something as the operator
   - several modules, or a design that is not clear
2. **Trivial**, if the change is small, the fix is obvious, and no hard item applies. Examples: a typo, a rename, a config value, docs.
3. **Standard**: everything else.

In doubt, pick the higher tier. Name the tier in your first reply.

## 2. Follow the tier

| | Trivial | Standard | Hard |
| --- | --- | --- | --- |
| Driver | none | Opus | Opus |
| Plan | none | short, in the task brief | Opus writes it before any code |
| Coder | Sonnet | Sonnet, effort high | Sonnet, effort high |
| Review | tests and lint | 1 reviewer, other vendor | review rounds, then the final gate |

### Trivial

1. No orchestration. The session that has the task makes the change, or gives it to one Sonnet agent.
2. Run the tests and the lint that cover the change. When they pass, the task is done. No model review.

### Standard

1. Sonnet (effort high) writes the change in its own worktree and runs the tests once before the PR.
2. One reviewer from another vendor reads the diff: Codex `gpt-6.1-sol` medium, or Gemini 4 Neon high (agy). Use Claude Opus only when both are not available, and say so.
3. APPROVE: done. CHANGES_REQUIRED: the same coder session fixes the findings, then a reviewer reads the fixed state.

### Hard

1. **Plan:** Opus writes the plan first: the files, the contracts, and what would make the change wrong. The plan goes in the PR description.
2. **Writer:** Sonnet (effort high) writes the PR in its own worktree. It runs the tests once before the PR and once before deploy, never between review rounds.
3. **Review rounds: lower-tier flex pool.** Use whichever reviewer is available now: Gemini 4 Neon high (agy), Codex `gpt-6.1-sol` medium, or Claude Opus. One or two per round, independent, same brief, static read only. On money code, round 1 has at least one strong model.
4. **Final gate:** APPROVE from 2 of these 3 on the SAME head commit: Claude Fable, Gemini 4 Neon xhigh (agy), Codex `gpt-6.3-astra` high. Two of the three always include one model that is not Claude, and Claude wrote the code. Opus drives the task, so Opus does not vote at the gate. If one of the three is not available, the other two must both approve. If two are not available, a fresh Opus reviewer can take one place, but one approval must still come from a model that is not Claude; say this in the report. An approval on an older head counts only after that reviewer reads the delta.

## 3. Move up a tier

- The tests still fail after one fix, or a reviewer returns CHANGES_REQUIRED twice on the same task: move the task up one tier and continue there.
- A reviewer who finds that the diff is riskier than its tier says so. The driver then moves the task up.

## 4. When the checks of the tier pass

- **Trivial and standard:** push and merge without asking the operator.
- **Hard:** after the final gate, push, merge and deploy without asking the operator.
- A deploy to a live system that moves money needs the hard final gate on the commit that is deployed, whatever the tier of the changes in it.
- A new kind of real-money action still needs the operator's explicit go.
- Before its gate passes, run money code and publishing code only in dry-run or paper mode, or against test accounts.

## 5. Log the task

End the final report with one line, and append the same line to `~/.local/state/agent-tasks.tsv` (not tracked; create it if it is absent). Tab-separated fields:

`date  repo  tier  coder  reviewers  review_rounds  first_pass (yes/no)  moved_up (yes/no)  tokens (if the tool reports them)`

The operator reads this log to adjust the tiers and to choose which agent gets which work.

## Reviewer notes

- agy: use Neon only, no other agy model. From a tool shell (no SSH env) agy fails with "authentication required": prefix `SSH_CONNECTION="127.0.0.1 1 127.0.0.1 22"` so it uses the saved file token.
- A reviewer that fails (credits, auth, error in its log): switch to another pool member at once and say so. Watch the reviewer's log for errors, not only for its output file.
- When a model family ships a newer release, move to it and name the model in the report.
