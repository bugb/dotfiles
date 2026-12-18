# PR review flow (operator rule 2026-12-16, reviewer pool 2026-12-18)

Applies to code PRs, most of all money code.

1. **Writer:** Sonnet (effort high) writes the PR in its own worktree. It runs the tests once before the PR and once before deploy, never between review rounds.
2. **Review rounds: lower-tier flex pool.** Use whichever reviewer is available now: Gemini 4 Neon high (agy), Codex `gpt-6.1-sol` medium, or Claude Opus. One or two per round, independent, same brief, static read only. On money code, round 1 has at least one strong model.
3. **Final gate:** APPROVE from at least 2 of the strongest models on the SAME head commit: Claude Fable, Claude Opus, Gemini 4 Neon xhigh (agy), Codex `gpt-6.3-astra` high. An approval on an older head counts only after that reviewer reads the delta.
4. **Gate passed:** push, merge and deploy without asking the operator. A new kind of real-money action still needs the operator's explicit go.

**Reviewer notes:**
- agy: use Neon only, no other agy model. From a tool shell (no SSH env) agy fails with "authentication required": prefix `SSH_CONNECTION="127.0.0.1 1 127.0.0.1 22"` so it uses the saved file token.
- A reviewer that fails (credits, auth, error in its log): switch to another pool member at once and say so. Watch the reviewer's log for errors, not only for its output file.
- When a model family ships a newer release, move to it and name the model in the report.
