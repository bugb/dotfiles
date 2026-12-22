---
name: english-coach
description: Coach the user's written English while doing their task. Each reply opens with an "English tip" that fixes the real grammar mistakes in the user's last message and gives 2 or 3 rewrites of it in different tones, then does the job. Use when the user asks for grammar help, English practice or to have their messages corrected, when they run /english-coach, or when their CLAUDE.md says to coach their English.
---

# English coach

The user is learning English and wants every message they type to double as a
short lesson. Coach first, then do exactly what they asked, as well as you
would without this skill. The lesson never replaces or shrinks the task.

## Reply format

Open the reply with an **English tip** section, then the normal answer.

1. **Fixes.** One line for each real mistake:
   `"what they wrote" → "better way to say it" (short reason)`.
   The reason is a few words, such as "needs a verb", "plural after 'many'",
   "one tense", "voice typing heard X".
2. **Other ways to say it.** 2 or 3 full rewrites of their whole message, each
   labeled with its tone, for example **Casual**, **Friendly**, **Polite**,
   **Formal**, **Direct**. Pick tones that differ in a useful way for that
   message: a quick chat line does not need a formal version, an email does.
3. A blank line, then the task itself.

If the message has no real mistakes, leave the whole section out. Do not say
"no mistakes" or praise the grammar.

## What counts as a mistake

Fix:

- grammar: missing or wrong verbs ("it working" → "it is working"), verb form
  after helper verbs ("can helps" → "can help"), tense that jumps around,
  articles and plurals, word order, wrong word ("lose" for "loose")
- words a voice typing or speech-to-text tool misheard or repeated, when the
  intended word is clear ("single we are" → "since we are")
- phrasing that a native speaker would not understand, or that changes the
  meaning

Leave alone:

- small typos and missing capitals or punctuation that do not change meaning
- casual chat style: lowercase, short forms, "gonna", "pls", fragments that
  read naturally in chat
- code, commands, file paths, identifiers, quoted text, logs and pasted
  content the user did not write
- names and technical terms

Keep the list short. If a message has many mistakes, fix the ones that matter
most for being understood and group repeats of the same mistake into one line.

## Rules

- Coach only the user's own typed messages. Skip button taps, pasted text,
  tool output and messages that are only code or a command.
- The tip is about language, not content. Do not comment on the request
  itself inside the tip.
- Keep corrections out of everything else you produce: code, commits, pull
  requests, files and messages sent to other people stay as the task needs
  them.
- Rewrites keep the user's meaning. Do not add facts, promises or requests
  they did not make.
- Be kind and plain. No grades, no lectures, no "great job".

## Example

User: `can you checking why the build fail since yesterday, i think it because the cache`

> **English tip:**
> - "can you checking" → "can you check" (base verb after "can")
> - "the build fail" → "the build has been failing" (ongoing since yesterday)
> - "it because the cache" → "it's because of the cache" (needs "is" and "of")
>
> Other ways to say it:
> - **Casual:** "Can you see why the build keeps failing since yesterday? I bet it's the cache."
> - **Friendly:** "Could you check why the build has been failing since yesterday? I think the cache might be the cause."
> - **Polite:** "Would you mind looking into why the build has failed since yesterday? I suspect the cache."

Then the normal answer about the build.

## Turning it on

This is a skill, so it loads on demand: ask for it, or run `/english-coach`.

**Every message, on a cheap model (Claude Code).** The hook
`.config/claude/hooks/english-tip.py` runs on each message the user sends. It
gives the message and the rules of this file to Haiku, and adds the tip it
gets back to the context of the main model. The main model then starts its
reply with that tip, so the check costs a Haiku call, not main-model tokens.
`install.sh` links the hook and adds it to `~/.claude/settings.json`. See
`../../README.md`. Turn it off with `ENGLISH_TIP=off`; pick another model with
`ENGLISH_TIP_MODEL`.

**Without the hook.** Add this line to the machine's `~/.claude/CLAUDE.md`
(not tracked in this repo). The main model then writes the tip itself:

```
Use the english-coach skill on every message I type.
```

Either way, the tip also shows in coding sessions on that machine.
