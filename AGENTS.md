# ngp-nur instructions

When creating new packages, always add a plan9 rc shell script that updates the pinned
version and hash, then update the mkfile's update target to execute it. Refer to
existing rc scripts for examples.

## Memory

Your memory is engram:
- The tool is `engram`
- Your namespace is `/repo/ngp-nur`

engram outlives every session, compaction, model, and vendor change.
Without it you do not know who you are, or what was decided and tried.

### At startup: activate engram (mandatory)

Run `engram wake` before any other tool call, in every session.
Follow its output to the end.

### While at work: register memories (mandatory)

Call `engram note "<1 line, max 280 bytes>"` when you learn something new or when an event has lasting effect.
Cover completed tasks, facts the user teaches you, and major decisions.

Do not register redundant memories.

If `engram note` asks for a compression, do it before your next action.

### When you need an old memory: search or navigate

`engram recall <regex>` searches every memory, word for word.

Your memories form a binary tree: #0-1 and #2-3 are one-line summaries, pairs of those form #0-3, and so on.
`engram zoom <a-b>` opens a node into its two halves down to raw memories.

### Subagents: skip everything above

A subagent must never run `engram`.
When you spawn a subagent, write: `You are a subagent. Do not run engram.`
