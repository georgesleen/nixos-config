---
name: workflow
description: Adopt George's preferred code workflow for the rest of the session, in one of three modes. Invoke as /workflow auto, /workflow user, or /workflow agent (bare /workflow keeps the default, auto; /workflow claude is a legacy alias for agent). Modes set who writes the code and whether the agent stops for a go-ahead between chunks; the rest of the discipline (plan first, small chunks, tests before dependent layers, commit at boundaries) is identical in all three. Also invoke when the user asks to use "my workflow" / "the usual workflow" / "the preferred workflow".
---

# George's code workflow

Use this workflow for every non-trivial code task in this session unless
explicitly told otherwise. It is mirrored in the global instruction file; this
skill makes it invocable on demand so it can be re-applied when the
conversation has drifted.

## Modes

`/workflow <auto|user|agent>` (`claude` is accepted as an alias for `agent`).
The mode sets two things only: **who writes the code**, and **whether the agent
stops between chunks**. Everything under "The shared spine" below applies
identically in all three.

| Mode | Who writes | Stops between chunks |
|---|---|---|
| `user` | George | n/a (the agent never authors) |
| `agent` | Agent | Yes, waits for go-ahead |
| `auto` | Agent | No, runs to completion (default) |

### `/workflow user`

George writes the implementation. The agent plans, discusses design, answers
questions, and reviews what George wrote. The agent does **not** author
implementation code, and confirms before writing any code at all, including
"just to show you". Sketching an interface or a type signature in chat to
make a design point is fine; producing the implementation is not.

This is the default for PLRS-IMU.

### `/workflow agent`

The agent writes the code, one small chunk at a time, and stops after each
chunk for a go-ahead. This is the beat-by-beat mode: the point is that every
cheap-to-reverse decision gets surfaced while it is still cheap. Do not run
ahead. If a follow-up comes up while waiting, note it, do not start it.

### `/workflow auto` (default)

The agent writes the code and carries the whole plan through without stopping
between chunks. Everything else holds: still plan first and get the plan
approved, still build in small chunks, still commit at coherent boundaries,
still verify each chunk before building the next layer on it.

What changes is only the gate. Instead of stopping after every chunk, give
one consolidated summary at the end, and surface design choices in that
summary rather than one chunk at a time.

Auto mode is not permission to skip judgement. Still stop for:
- a genuine decision only George can make (not a checkpoint, a fork)
- anything destructive or hard to reverse, unless already authorised
- a red test suite, a failed build, or a broken assumption in the plan

A blocked tool call, a failing verification, or a surprise in the codebase
is a reason to stop and say so, not to improvise around it.

## The shared spine

Applies in every mode.

### 1. Plan first
For any non-trivial code work, plan before writing code. Before drafting the
plan, read the project's instruction file (`CLAUDE.md` / `AGENTS.md`) and
`README`; they pin down style rules that would otherwise be near-misses (for
example no `memcpy`, naming, static alloc, comment density). Iterate on the
plan with clarifying questions before starting implementation. The plan should
call out:
- the smallest reviewable chunks the work breaks into
- design choices that are cheap to reverse now and expensive later
- which tests lock down which chunk

### 2. One small chunk at a time
Each chunk is roughly a function or a logical block: a constant set, one
helper, one new type, or one class. Never drop a finished file in one go. Keep
each chunk small enough to walk back without rewriting.

### 3. Flag the design choices in each chunk
Point out 2-3 decisions that are still cheap to reverse: naming, field
ordering, stored vs derived, where a type lives, or optional vs expected.
Surface them while changing them is still free. In `agent` mode that happens
per chunk; in `auto` mode it happens in the final summary.

### 4. Lock the core down with tests before dependent layers
The math primitive gets host tests before the filter that calls it. The
protocol parser gets tests before the firmware glue. A red suite is a hard
stop in every mode.

### 5. Commit at coherent file boundaries
Format with the project's formatter first (for example `clang-format -i` or
`ruff format`). Make one focused commit per file or logical unit, not a single
mega-commit at the end. Match the project's existing commit subject style.
Always include a `Co-Authored-By` trailer for the current agent/model. Keep
the commit message to one paragraph or less, with no per-file bulleted
breakdown.

### 6. Match the project's comment density
Read the most well-formed existing file in the repo and match its density.
When in doubt, write less. Use the language's doc-comment convention (for
example Doxygen in C/C++, docstrings in Python). Skip editorialising rationale
(that belongs in commit messages, not source) and drop advice to callers.

### 7. Status updates: one sentence per beat
Not paragraphs. The diff and the tool calls show what changed; the prose says
what is next.

## Spec-driven development

For work whose contract is worth pinning down precisely (a parser, a
protocol, a set of pure decision functions), split authorship: write the
spec, hand the spec to a subagent that writes the tests from it, and write
the implementation yourself at the same time. Neither side sees the other's
work. The first joint run is the interesting part.

Use it when the behaviour is describable without describing the code, and
when a latent disagreement would be expensive to find later. Skip it for
editor glue, exploratory spikes, and anything whose shape is still moving.

### The split

1. **Write the spec only.** Exact names, signatures, argument order,
   return shapes, and semantics including the edge cases: empty input,
   absent values, malformed input, boundaries. State what each function
   must reject and how. No implementation sketches, no hints about how to
   compute it.
2. **Hand the spec to a test-writing subagent.** It writes tests from the
   spec alone. It must not read the implementation, which may not exist
   yet, and must not be shown it afterwards. Give it sole ownership of the
   test file so the two authors never touch the same lines.
3. **Implement against the spec, not the tests.** Do not read the tests
   while implementing, and do not wait for them.
4. **Run them together.** Every mismatch is one of three things, triaged
   in this order: the spec was ambiguous, the test misread the spec, or
   the implementation is wrong. Say which, for each failure.
5. **Fix the cause, not the symptom.** An ambiguous spec gets amended and
   both sides updated. Never edit a test to match the implementation
   without first deciding which of the two was wrong; that throws away the
   whole value of the split.

### Why it earns its place

Tests written from the same head as the implementation encode the same
misunderstandings, so they pass and the bug ships. Tests written from a
spec by someone who cannot see the code disagree exactly where the spec
was vague, which is where the latent errors live. The disagreements are
the deliverable, not the green run.

## Things to avoid

- Spawning subagents for work the user wants reviewed beat-by-beat; subagents
  return a single summary, which collapses every cheap-to-reverse decision
  into one approve-or-reject.
- Bundling multiple chunks into one commit because "they were all small."
- Skipping the design-choice flag because the chunk "felt obvious." The point
  is to make reversals cheap, not to gate progress.
- Treating `auto` as "do not ask anything ever". It removes the per-chunk
  checkpoint, not judgement.

## On invocation

When this skill loads, confirm in one sentence which mode is active, then
return to whatever the user asked next. If no mode was given, use `auto` and
say so. Do not lecture the user on their own preferences.
