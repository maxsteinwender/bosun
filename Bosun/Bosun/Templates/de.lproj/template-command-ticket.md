---
description: Work a backlog ticket to its next stopping point
argument-hint: <ticket-id>, e.g. {{PREFIX}}-01
---

Work ticket **$1** from `backlog/`.

## Step 0 — read before doing anything

Read, in this order:

1. `backlog/README.md` — the protocol you are bound by
2. `CLAUDE.md` — project conventions and the checks that count as gates
3. `backlog/$1-*.md` — the ticket (or `backlog/done/$1-*.md`). If it is in `backlog/trash/$1-*.md`, it was discarded: say so and change nothing
4. The source files it cites

Announce the ticket's `status`, `mode` and `target`, and which branch of the state
machine you are about to take. Then take it.

## Step 1 — preflight

Refuse to start, and stop with a plain report, if **any** of these hold
(README section 2):

- another ticket with the same `target` is `in-progress`
  (`grep -l "status: in-progress" backlog/*.md`)
- `blocked_by` names a ticket that is not `done`
- **Entscheidung nötig** is unanswered → set `status: blocked`, commit only the
  ticket, report what the decision is and who makes it
- an acceptance criterion cannot be verified → stop and name which one
- `git status --porcelain -- backlog/` is not empty

Stopping here is a successful outcome, not a failure. Say so plainly.

## Step 2 — run the state machine

| status | do this |
|---|---|
| `open` + `mode: direct` | claim, implement, gates, Result, `review` |
| `open` + `mode: plan-first` | claim, write **Plan**, `planned`, **STOP** |
| `planned` | only if the plan was approved in chat: implement, gates, Result, `review` |
| `review` | ask {{OWNER}} for acceptance; if given, `done` + `git mv` to `backlog/done/` |
| `blocked` | report what it waits on and who. Change nothing |
| `in-progress` | report what Result already lists. Change nothing |
| `parked` | it is on hold. Say so and change nothing |

**Claim** = set `status: in-progress`, commit that one file by path, `git push`. That
commit is the lock.

Push after **every** commit this command makes (claim, plan, result, done). Never with
force, never skip hooks; if a push fails, say so and carry on locally.

## Step 3 — gates before any completion claim

Run the checks `CLAUDE.md` names (tests, build, linter). Write the commands and their
outcome into **Result**. Red gates keep the ticket `in-progress`. If `CLAUDE.md` names
no checks, say in **Result** how you verified the work instead.

## Step 4 — stop

Write **Result**: what changed, gate output, anything you deviated from and why. Set
`status: review`. Commit the ticket and the changed files by path. **Stop.**

Tell {{OWNER}} in one line where to look.

Never touch anything listed under **Nicht in Scope** — if it is broken, propose a new
ticket instead.

If the work turns out not to have an obvious right answer, escalate `direct` →
`plan-first`, write what you learned into **Plan**, and stop. Never the reverse.
